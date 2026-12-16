import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/pages/dev/items_groups/items_groups_list.page.dart';
import 'package:texora360/pages/dev/items_groups/launch_bidding_page.dart';
import 'package:texora360/pages/dev/uns_pool/uns_list_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/row_action_menu.dart';

Map<String, Object?> _line(int id, String usn, String name, {Object? group}) =>
    {
      'itemId': id,
      'costSheetId': 1,
      'csNumber': 'G26-1',
      'buyer': 'Acme',
      'factory': 'F1',
      'category': 'fabric',
      'usn': usn,
      'itemName': name,
      'description': 'Main Fabric',
      'qty': 12,
      'unit': 'MTR',
      'price': 1.25,
      'totalValue': 15,
      'dueDays': 10,
      'suggestedGroup': group,
    };

/// An in-memory backend2 for the Sourcing routes: what the pages asked
/// for, and state that changes as they post.
class _FakeSourcingBackend {
  final requests = <http.BaseRequest>[];
  final pool = <Map<String, Object?>>[
    {..._line(1, 'F1-AAAA', '100% Cotton'), 'statusPercent': 26},
    _line(2, 'F1-BBBB', 'Denim', group: {'id': 5, 'code': 'BG-FAB-005'}),
    // Nominated to a supplier no other USN shares: never grouped.
    {
      ..._line(4, 'F1-DDDD', 'Silk'),
      'nominated': true,
      'supplier': 'Mill X',
      'groupRule': 'single_nominated',
      'groupable': false,
    },
  ];
  final groupItems = <Map<String, Object?>>[_line(3, 'F1-CCCC', 'Denim')];
  final extraGroups = <Map<String, Object?>>[];
  final suggestions = <Map<String, Object?>>[_line(2, 'F1-BBBB', 'Denim')];
  int groupSupplierSuggestionCount = 0;

  /// A nominated, a repeat and a full supplier list, as the suggestions
  /// routes answer them.
  static const supplierSuggestions = <String, Object?>{
    'nominated': [
      {
        'supplierId': 7,
        'supplierName': 'Nominee Mill',
        'categories': ['Fabric'],
        'nominated': true,
      },
    ],
    'repeat': [
      {
        'supplierId': 2,
        'supplierName': 'Button House',
        'categories': ['Stitching Trims'],
        'invited': false,
        'repeatFrom': ['bid'],
      },
    ],
    'all': {
      'items': [
        {
          'supplierId': 2,
          'supplierName': 'Button House',
          'categories': ['Stitching Trims'],
          'invited': false,
        },
        {
          'supplierId': 6,
          'supplierName': 'Cotton Match',
          'categories': ['Fabric'],
          'invited': true,
        },
        {
          'supplierId': 7,
          'supplierName': 'Nominee Mill',
          'categories': ['Fabric'],
          'nominated': true,
        },
      ],
      'page': 1,
      'pageSize': 50,
      'totalCount': 3,
    },
  };

  /// What GET /uns-pool/4/matching-groups answers, when set.
  Map<String, Object?>? matching;

  /// What GET /item-groups/5/supplier-suggestions answers, when set.
  Map<String, Object?>? groupSuggestions;

  /// The bodies the pages sent to POST /bidding-events.
  final createdEvents = <Map<String, Object?>>[];

  /// Item 1's activity feed — newest first, as backend2 answers it. A USN
  /// Pool query is one of these rows: a comment with the item field it is
  /// about as its `commentTitle`, and the merchandiser's answers as its
  /// replies.
  final itemActivities = <Map<String, Object?>>[];

  /// The bodies the Status popup sent to POST /activities/item/1/comments.
  final postedComments = <Map<String, Object?>>[];

  /// What GET /activities?id=… embeds on the root it returns — the thread
  /// read on its own, for a feed row that came back with a reply count but
  /// no replies.
  final threadReplies = <Map<String, Object?>>[];

  /// One comment row of [itemActivities].
  static Map<String, Object?> comment({
    required int id,
    required String title,
    required String message,
    String actorName = 'Ayesha Khan',
    String actorGroupRole = 'Sourcing',
    List<Map<String, Object?>> replies = const [],
  }) => {
    'id': id,
    'entityType': 'item',
    'entityId': 1,
    'entityLabel': 'F1-AAAA',
    'action': 'comment',
    'status': 'success',
    'message': message,
    'commentTitle': title,
    'actorName': actorName,
    'actorGroupRole': actorGroupRole,
    'createdAt': '2026-01-11T06:22:00Z',
    'replyCount': replies.length,
    'replies': replies,
  };

  /// Event 1's supplier offers, as backend2 answers them, and the rows the
  /// Add Supplier popup posted.
  final offers = <Map<String, Object?>>[];
  final postedOffers = <Map<String, Object?>>[];

  /// Group 5's supplier offers: they sit on the group until a bid is saved
  /// with it, then move to the event.
  final groupOffers = <Map<String, Object?>>[];

  /// Adds the posted rows of [req] to [to], priced and ranked as backend2
  /// answers them.
  void _addOffers(http.Request req, List<Map<String, Object?>> to) {
    final rows = ((jsonDecode(req.body) as Map)['offers'] as List)
        .cast<Map<String, Object?>>();
    postedOffers.addAll(rows);
    for (final r in rows) {
      final price = (r['negotiatedPrice'] as num) > 0
          ? r['negotiatedPrice'] as num
          : r['offerPrice'] as num;
      to.add({
        ...r,
        'id': 10 + to.length + 1,
        'supplierName': 'Etasia Interlinings Ltd.',
        'usn': 'F1-AAAA',
        'unitPrice': price,
        'totalValue': price * 12,
        'budgetValue': 15,
        'pnl': price * 12 - 15,
        'rank': to.length + 1,
      });
    }
  }

  /// The lines of event 1, once created, for GET /bidding-events/1.
  List<Map<String, Object?>> _eventLines = const [];

  /// Bidding event 1 as backend2 answers it, in [status], with [lines].
  Map<String, Object?> _event(
    String status,
    List<Map<String, Object?>> lines, {
    String source = 'uns_pool',
  }) => {
    'id': 1,
    'code': 'BE-0001',
    'source': source,
    'status': status,
    'targetPrice': 1.5,
    'currency': 'USD',
    'biddingDays': 3,
    'version': 1,
    'items': lines,
    'lineCount': lines.length,
  };

  late final api = FetchApi(
    client: MockClient((req) async {
      requests.add(req);
      final path = req.url.path.replaceFirst('/api/v0.1', '');
      Map<String, Object?> page(List<Map<String, Object?>> items) => {
        'items': items,
        'page': 1,
        'pageSize': 20,
        'totalCount': items.length,
      };
      http.Response json(Object body, [int status = 200]) =>
          http.Response(jsonEncode(body), status);
      final group = {'id': 5, 'code': 'BG-FAB-005'};

      switch ((req.method, path)) {
        case ('GET', '/factories'):
          return json([
            {'id': 1, 'fullName': 'Factory One', 'shortName': 'F1'},
          ]);
        // The page reads /uns-pool/list; /uns-pool is the older address.
        case ('GET', '/uns-pool' || '/uns-pool/list'):
          final ids = req.url.queryParameters['ids']?.split(',');
          return json(
            page([
              for (final l in pool)
                if (ids == null || ids.contains('${l['itemId']}')) l,
            ]),
          );
        case ('GET', '/uns-pool/1/status'):
          return json({
            'itemId': 1,
            'csNumber': 'G26-1',
            'usn': 'F1-AAAA',
            'itemName': '100% Cotton',
            'percent': 26,
            'fields': [
              {
                'key': 'quantity',
                'label': 'Quantity',
                'value': '5,000.00 MTR',
                'filled': true,
                'side': 'left',
              },
              {
                'key': 'dyeType',
                'label': 'Dye Type',
                'value': '',
                'filled': false,
                'side': 'left',
              },
              {
                'key': 'um',
                'label': 'UM',
                'value': 'Yard',
                'filled': true,
                'side': 'right',
              },
            ],
          });
        case ('GET', '/items/1/activities'):
          return json(page(itemActivities));
        case ('GET', '/activities'):
          // One thread by its root id, replies embedded.
          final id = req.url.queryParameters['id'];
          return json(
            page([
              for (final row in itemActivities)
                if ('${row['id']}' == id) {...row, 'replies': threadReplies},
            ]),
          );
        case ('POST', '/uns-pool/1/query'):
          return json({'verifyStatus': unsVerifyStatusVerified});
        case ('POST', '/activities/item/1/comments'):
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          postedComments.add(body);
          final row = comment(
            id: 100 + itemActivities.length,
            title: '${body['title'] ?? ''}',
            message: '${body['message']}',
          );
          itemActivities.insert(0, row);
          return json(row, 201);
        case ('POST', '/bidding-events'):
          final body = (jsonDecode(req.body) as Map).cast<String, Object?>();
          createdEvents.add(body);
          final itemIds = (body['itemIds'] as List).cast<int>();
          final fromGroups = (body['groupIds'] as List).isNotEmpty;
          final lines = fromGroups
              ? [
                  for (final l in groupItems)
                    {...l, 'itemGroupId': 5, 'groupCode': 'BG-FAB-005'},
                ]
              : [
                  for (final l in pool)
                    if (itemIds.contains(l['itemId'])) l,
                ];
          _eventLines = lines;
          if (fromGroups) {
            offers.addAll(groupOffers);
            groupOffers.clear();
          }
          final status = switch (body['action']) {
            'launch' => biddingStatusLive,
            'schedule' => biddingStatusScheduled,
            _ => biddingStatusDraft,
          };
          return json(
            _event(
              status,
              lines,
              source: fromGroups ? 'item_groups' : 'uns_pool',
            ),
            201,
          );
        case ('PUT', '/bidding-events/1'):
          return json(_event(biddingStatusDraft, _eventLines));
        case ('POST', '/bidding-events/1/launch'):
          return json(_event(biddingStatusLive, _eventLines));
        case ('POST', '/uns-pool/1/add-to-group'):
          final line = pool.removeAt(0);
          return json({
            'group': {'id': 9, 'code': 'BG-FAB-009'},
            'item': line,
            'created': true,
          });
        // Item's Groups reads /item-groups/list, the other pages /item-groups.
        case ('GET', '/item-groups' || '/item-groups/list'):
          return json(
            page([
              {
                ...group,
                'category': 'fabric',
                'itemName': 'Denim',
                'subtitle': 'Main Fabric',
                'items': groupItems,
                'grossValue': 15.0 * groupItems.length,
              },
              ...extraGroups,
            ]),
          );
        case ('GET', '/item-groups/5/suggestions'):
          // "Add Item" asks for every pending USN (scope=all), each with its
          // match for the group; these fit it exactly.
          return json(
            page([
              for (final line in suggestions)
                {...line, 'matchLevel': 'exact', 'matchPercent': 100},
            ]),
          );
        case ('POST', '/item-groups/5/items'):
          final itemId = (jsonDecode(req.body) as Map)['itemId'];
          suggestions.removeWhere((l) => l['itemId'] == itemId);
          pool.removeWhere((l) => l['itemId'] == itemId);
          groupItems.add(_line(itemId as int, 'F1-BBBB', 'Denim'));
          return json({
            'group': group,
            'item': groupItems.last,
            'created': false,
          });
        case ('POST', '/uns-pool/4/verify-request'):
          // Sent to the merchandiser: the line stays in the pool, now
          // waiting on them.
          for (final l in pool) {
            if (l['itemId'] == 4) {
              l['verifyStatus'] = unsVerifyStatusVerified;
              l['verifyRequested'] = true;
            }
          }
          return json({
            'item': {'itemId': 4, 'usn': 'F1-DDDD'},
            'verifyStatus': unsVerifyStatusVerified,
          });
        case ('POST', '/uns-pool/4/add-to-group'):
          final line = pool.firstWhere((l) => l['itemId'] == 4);
          pool.remove(line);
          return json({
            'group': {'id': 11, 'code': 'BG-FAB-011'},
            'item': line,
            'created': true,
          });
        case ('GET', '/uns-pool/4/matching-groups'):
          if (matching != null) return json(matching!);
          return json({
            'groups': [
              {
                'id': 5,
                'code': 'BG-FAB-005',
                'itemName': 'Silk',
                'nominated': false,
                'supplierName': '',
                'itemCount': 2,
              },
            ],
            'canStartGroup': false,
          });
        case ('DELETE', '/item-groups/5/items/3'):
          groupItems.removeWhere((l) => l['itemId'] == 3);
          return json({'groupDeleted': false});
        case ('GET', '/suppliers/summary'):
          return json([
            {
              'id': 7,
              'supplierName': 'Etasia Interlinings Ltd.',
              'status': '32_supplier_active',
            },
            {
              'id': 8,
              'supplierName': 'Draft Mill',
              'status': '30_supplier_draft',
            },
          ]);
        case ('POST', '/bidding-events/1/invites'):
          return json({'items': const []});
        case ('GET', '/item-groups/5/supplier-suggestions'):
          if (groupSuggestions != null) return json(groupSuggestions!);
          return json({
            'repeat': const [],
            'all': {
              'items': const [],
              'page': 1,
              'pageSize': 1,
              'totalCount': groupSupplierSuggestionCount,
            },
          });
        case ('GET', '/uns-pool/1/supplier-suggestions'):
        case ('GET', '/bidding-events/1/supplier-suggestions'):
          return json(supplierSuggestions);
        case ('GET', '/bidding-events/1/offers'):
          return json({'items': offers});
        case ('POST', '/bidding-events/1/offers'):
          _addOffers(req, offers);
          return json({'items': offers}, 201);
        case ('POST', '/item-groups/5/offers'):
          _addOffers(req, groupOffers);
          return json({'items': groupOffers}, 201);
        case ('GET', '/item-group-offers'):
          return json({
            'groups': {'5': groupOffers},
          });
        case ('GET', '/item-held-offers'):
          return json({'items': const []});
        case ('GET', '/bidding-events/1/invites'):
          return json({'items': const []});
        case ('GET', '/bidding-events/1'):
          return json(_event(biddingStatusDraft, _eventLines));
        case ('DELETE', '/bidding-events/1/offers/11'):
          offers.removeWhere((o) => o['id'] == 11);
          return json({'items': offers});
      }
      return http.Response('{"error":{"message":"unexpected"}}', 404);
    }),
  );

  bool asked(String method, String path) =>
      requests.any((r) => r.method == method && r.url.path.endsWith(path));
}

Future<void> _pump(
  WidgetTester tester,
  String path,
  Widget page, {
  List<String>? permissions,
}) async {
  tester.view.physicalSize = const Size(1920, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  PermissionService? service;
  if (permissions != null) {
    SharedPreferences.setMockInitialValues({'auth_permissions': permissions});
    service = PermissionService();
    await service.load();
  }
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        if (service != null)
          ChangeNotifierProvider<PermissionService>.value(value: service),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: path,
          routes: [
            GoRoute(path: path, builder: (_, _) => page),
            // Where the pages' Launch Bidding links lead.
            if (path != '/dev/launch-bidding')
              GoRoute(
                path: '/dev/launch-bidding',
                builder: (_, state) => Text('Bidding ${state.uri.query}'),
              ),
            // Where Launch Bidding goes back to.
            for (final back in ['/dev/uns-pool', '/dev/items-groups'])
              if (back != path)
                GoRoute(path: back, builder: (_, _) => Text('Back at $back')),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens or closes a query row of the Status popup, scrolled into view first:
/// the popup's body scrolls under the Add query button.
Future<void> _tapQuery(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('UNS Pool', () {
    testWidgets('lists the pool and adds a USN to its group', (tester) async {
      final backend = _FakeSourcingBackend();
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      expect(find.text('F1-AAAA'), findsOneWidget);
      expect(find.text('12.0000 MTR'), findsNWidgets(3));
      expect(find.text('BG-FAB-005'), findsOneWidget);
      // Status is the API's statusPercent; lines without one show 0%.
      expect(find.text('26%'), findsOneWidget);
      expect(find.text('0%'), findsNWidgets(2));
      // No group fits the first line yet: adding creates one.
      expect(find.text('New group'), findsOneWidget);
      // The nominated line asks for verification and has no + to group it.
      expect(find.text('Verify Request'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-4')), findsNothing);

      // Adding asks first.
      await tester.tap(find.byKey(const ValueKey('add-to-group-1')));
      await tester.pumpAndSettle();
      expect(
        find.text('Do you want to add 100% Cotton to a new group?'),
        findsOneWidget,
      );
      expect(backend.asked('POST', '/uns-pool/1/add-to-group'), isFalse);
      await tester.tap(find.text('YES'));
      await tester.pump();
      await tester.pump();
      expect(backend.asked('POST', '/uns-pool/1/add-to-group'), isTrue);
      expect(
        find.textContaining('has been successfully added to BG-FAB-009'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('F1-AAAA'), findsNothing, reason: 'left the pool');
    });

    testWidgets('Verify Request confirms, then keeps the USN in the pool', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      expect(find.text('F1-DDDD'), findsOneWidget);

      await tester.tap(find.text('Verify Request'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('send a request to the merchant'),
        findsOneWidget,
      );

      // NO asks the backend for nothing and leaves the pool alone.
      await tester.tap(find.text('NO'));
      await tester.pumpAndSettle();
      expect(backend.asked('POST', '/uns-pool/4/verify-request'), isFalse);
      expect(find.text('F1-DDDD'), findsOneWidget);

      await tester.tap(find.text('Verify Request'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('YES'));
      await tester.pumpAndSettle();

      // The USN went to the merchandiser but stays in the pool: it is
      // still tagged Non -Verified, it no longer offers Verify Request,
      // and the cell offers "Next" (no +), the Group Suggestion.
      expect(backend.asked('POST', '/uns-pool/4/verify-request'), isTrue);
      expect(find.text('F1-DDDD'), findsOneWidget, reason: 'still listed');
      expect(find.text('Verify Request'), findsNothing, reason: 'asked once');
      expect(find.text('Non -Verified'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-4')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('next-4')));
      await tester.pumpAndSettle();
      expect(backend.asked('GET', '/uns-pool/4/matching-groups'), isTrue);
    });

    testWidgets('a verified USN shows its group, or that it has none', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      // Both nominated and verified (the buyer profile backs them: one
      // supplier for Silk, two for Denim): the single one is never
      // grouped, the other matches a group.
      backend.pool
        ..clear()
        ..addAll([
          {
            ..._line(4, 'F1-DDDD', 'Silk'),
            'nominated': true,
            'supplier': 'Mill X',
            'groupRule': 'single_nominated',
            'groupable': false,
            'verified': true,
            'nominationKind': nominationKindVerified,
            'nominationType': nominationTypeSingle,
            'nominatedSupplierIds': [3],
          },
          {
            ..._line(
              6,
              'F1-EEEE',
              'Denim',
              group: {'id': 5, 'code': 'BG-FAB-005'},
            ),
            'nominated': true,
            'supplier': 'Mill Y',
            'groupRule': 'nominated',
            'verified': true,
            'nominationKind': nominationKindVerified,
            'nominationType': nominationTypeMultiple,
            'nominatedSupplierIds': [3, 5],
          },
        ]);
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      // Verified, so neither asks for verification; both are tagged
      // Verified, with the buyer profile's (S)/(M).
      expect(find.text('Verify Request'), findsNothing);
      expect(find.text('Non -Verified'), findsNothing);
      expect(find.text('Verified'), findsNWidgets(2));
      expect(find.text('Nominated (S)'), findsOneWidget);
      expect(find.text('Nominated (M)'), findsOneWidget);
      // The single nominated one offers "Next" (it may go with a group of
      // its item), the groupable one shows its group and the +.
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('BG-FAB-005'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-6')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-4')), findsNothing);
    });

    testWidgets('a USN nominated on the cost sheet only is Non-Verified', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      // Nominated by the merchant, but the buyer profile doesn't nominate
      // that supplier: plain "Nominated", Non -Verified, Verify Request.
      // The merchant's answer doesn't make it Verified.
      backend.pool
        ..clear()
        ..addAll([
          {
            ..._line(4, 'F1-DDDD', 'Silk'),
            'nominated': true,
            'supplier': 'Mill X',
            'groupRule': 'nominated',
            'nominationKind': nominationKindNonVerified,
          },
          {
            ..._line(6, 'F1-EEEE', 'Denim'),
            'nominated': true,
            'supplier': 'Mill Y',
            'groupRule': 'nominated',
            'verified': true,
            'nominationKind': nominationKindNonVerified,
          },
        ]);
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      expect(find.text('Nominated'), findsNWidgets(2));
      expect(find.text('Nominated (S)'), findsNothing);
      expect(find.text('Non -Verified'), findsNWidgets(2));
      expect(find.text('Verified'), findsNothing);
      expect(find.text('Verify Request'), findsOneWidget);
    });

    testWidgets('Next puts a single nominated USN in a group of its item', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      // Sent to the merchandiser, not answered yet; two other Silk USNs.
      backend.pool
        ..clear()
        ..add({
          ..._line(4, 'F1-DDDD', 'Silk'),
          'nominated': true,
          'supplier': 'Mill X',
          'groupRule': 'single_nominated',
          'groupable': false,
          'matchCount': 2,
          'verifyStatus': unsVerifyStatusVerified,
          'verifyRequested': true,
        });
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      expect(find.text('Non -Verified'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('next-4')));
      await tester.pumpAndSettle();
      expect(backend.asked('GET', '/uns-pool/4/matching-groups'), isTrue);
      expect(find.text('Add F1-DDDD to a group'), findsOneWidget);
      expect(find.text('Non-nominated · 2 USNs'), findsOneWidget);

      // The only choice is picked already.
      await tester.tap(find.byKey(const ValueKey('matching-group-add')));
      await tester.pump();
      await tester.pump();
      expect(backend.asked('POST', '/item-groups/5/items'), isTrue);
      expect(
        find.textContaining('has been successfully added to BG-FAB-005'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('F1-DDDD'), findsNothing, reason: 'left the pool');
    });

    group('Next on a non-verified USN: the Group Suggestion', () {
      /// The pool with only the non-verified Silk USN 4, its Verify Request
      /// sent, and what "Next" is answered.
      Future<_FakeSourcingBackend> openSuggestion(
        WidgetTester tester, {
        required bool groupOpen,
      }) async {
        final backend = _FakeSourcingBackend()
          ..matching = {
            'groups': [
              if (groupOpen)
                {
                  'id': 5,
                  'code': 'BG-FAB-005',
                  'itemName': 'Silk',
                  'nominated': true,
                  'supplierName': '',
                  'itemCount': 1,
                },
            ],
            'canStartGroup': !groupOpen,
            'individualBid': true,
          };
        backend.pool
          ..clear()
          ..add({
            ..._line(4, 'F1-DDDD', 'Silk'),
            'buyer': 'Acme',
            'nominated': true,
            'supplier': 'Mill X',
            'groupRule': 'nominated',
            'groupable': true,
            'nominationKind': nominationKindNonVerified,
            'verifyStatus': unsVerifyStatusVerified,
            'verifyRequested': true,
          });
        await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
        await tester.tap(find.byKey(const ValueKey('next-4')));
        await tester.pumpAndSettle();
        expect(backend.asked('GET', '/uns-pool/4/matching-groups'), isTrue);
        expect(find.text('Group Suggestion'), findsOneWidget);
        expect(find.text('Individual Bid'), findsOneWidget);
        expect(find.text('Assign existing group'), findsOneWidget);
        return backend;
      }

      testWidgets('Individual Bid launches bidding for the USN alone', (
        tester,
      ) async {
        await openSuggestion(tester, groupOpen: true);
        // Nothing is picked until the user chooses.
        expect(find.text('Add to group'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('matching-group--2')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Launch Bidding'));
        await tester.pumpAndSettle();
        expect(find.text('Bidding source=uns_pool&items=4'), findsOneWidget);
      });

      testWidgets('Assign existing group adds it to its buyer and item group', (
        tester,
      ) async {
        final backend = await openSuggestion(tester, groupOpen: true);
        expect(find.text('Nominated · 1 USN'), findsOneWidget);
        // One open group per buyer and item: no new one beside it.
        expect(find.text('+ Assign New group'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('matching-group-5')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('matching-group-add')));
        await tester.pump();
        await tester.pump();
        expect(backend.asked('POST', '/item-groups/5/items'), isTrue);
        expect(
          find.textContaining('has been successfully added to BG-FAB-005'),
          findsOneWidget,
        );
        await tester.pumpAndSettle(const Duration(seconds: 5));
      });

      testWidgets('+ Assign New group starts its buyer and item group', (
        tester,
      ) async {
        final backend = await openSuggestion(tester, groupOpen: false);
        expect(
          find.text('No open group of Acme for Silk yet.'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('matching-group--1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('matching-group-add')));
        await tester.pump();
        await tester.pump();
        expect(backend.asked('POST', '/uns-pool/4/add-to-group'), isTrue);
        expect(
          find.textContaining('has been successfully added to BG-FAB-011'),
          findsOneWidget,
        );
        await tester.pumpAndSettle(const Duration(seconds: 5));
        expect(find.text('F1-DDDD'), findsNothing, reason: 'left the pool');
      });

      testWidgets('closing it leaves the USN in the pool', (tester) async {
        final backend = await openSuggestion(tester, groupOpen: false);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Group Suggestion'), findsNothing);
        expect(find.text('F1-DDDD'), findsOneWidget);
        expect(backend.asked('POST', '/uns-pool/4/add-to-group'), isFalse);
      });
    });

    testWidgets('Next is hidden without src_manage_group', (tester) async {
      final backend = _FakeSourcingBackend();
      backend.pool
        ..clear()
        ..add({
          ..._line(4, 'F1-DDDD', 'Silk'),
          'nominated': true,
          'supplier': 'Mill X',
          'groupRule': 'single_nominated',
          'groupable': false,
          'matchCount': 2,
          'verified': true,
        });
      await _pump(
        tester,
        '/dev/uns-pool',
        UnsListPage(api: backend.api),
        permissions: [PermissionCodes.srcViewPool],
      );
      expect(find.text('Next'), findsNothing);
      expect(find.text('Nominated (single): Mill X'), findsOneWidget);
    });

    testWidgets('a USN waiting on the merchandiser keeps its flow', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      // Asked for, not answered yet: still in the pool, tagged
      // "Non -Verified", and on to the Group Suggestion meanwhile.
      backend.pool
        ..clear()
        ..addAll([
          {
            ..._line(
              6,
              'F1-EEEE',
              'Denim',
              group: {'id': 5, 'code': 'BG-FAB-005'},
            ),
            'nominated': true,
            'supplier': 'Mill Y',
            'groupRule': 'nominated',
            'verifyStatus': unsVerifyStatusVerified,
            'verifyRequested': true,
            'verified': false,
          },
        ]);
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      expect(find.text('F1-EEEE'), findsOneWidget);
      // Asked once already, so no button; the tag stays until they answer.
      expect(find.text('Verify Request'), findsNothing);
      expect(find.text('Non -Verified'), findsOneWidget);
      // "Next" (the Group Suggestion) instead of its group and the +.
      expect(find.byKey(const ValueKey('next-6')), findsOneWidget);
      expect(find.text('BG-FAB-005'), findsNothing);
      expect(find.byKey(const ValueKey('add-to-group-6')), findsNothing);
    });

    testWidgets('the Status cell opens the item details popup', (tester) async {
      final backend = _FakeSourcingBackend();
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();
      expect(backend.asked('GET', '/uns-pool/1/status'), isTrue);
      // The header names the line; the body lists its spec fields, blank
      // for the ones nothing is recorded for.
      expect(find.text('CS Number:'), findsOneWidget);
      expect(find.text('F1-AAAA'), findsWidgets);
      expect(find.text('Quantity'), findsOneWidget);
      expect(find.text('5,000.00 MTR'), findsOneWidget);
      expect(find.text('Dye Type'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('-')),
        findsNothing,
      );
      expect(find.text('UM'), findsOneWidget);
      expect(find.text('Yard'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('uns-status-close')));
      await tester.pumpAndSettle();
      expect(find.text('Quantity'), findsNothing);
    });

    testWidgets('Add query accepts a custom title and lists the query', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();

      // The composer: a query name, a description, and the answer area.
      await tester.tap(find.byKey(const ValueKey('uns-add-query')));
      await tester.pumpAndSettle();
      expect(find.text('Your Query Area'), findsOneWidget);
      expect(find.text('Merchandiser Answer Area'), findsOneWidget);
      expect(find.text('Select a query name'), findsOneWidget);

      // Submit does nothing until a query name and a description are given.
      await tester.enterText(
        find.byKey(const ValueKey('uns-query-text')),
        'Which dye house is this?',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('uns-query-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('uns-query-text')), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('uns-custom-query-toggle')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('uns-custom-query-title')),
        'Shipment deadline',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('uns-query-save')));
      await tester.pumpAndSettle();

      // A custom title uses the same item-comment thread as a field query.
      expect(backend.postedComments, [
        {
          'message': 'Which dye house is this?',
          'title': 'Shipment deadline',
        },
      ]);

      // The composer collapses into the query's own row.
      expect(find.byKey(const ValueKey('uns-query-text')), findsNothing);
      expect(find.byKey(const ValueKey('uns-query-1')), findsOneWidget);
      expect(find.text('Q 1. Shipment deadline'), findsOneWidget);
      expect(find.text('Which dye house is this?'), findsNothing);

      // The row opens to show the query and the answer area.
      await _tapQuery(tester, 'Q 1. Shipment deadline');
      expect(find.text('Which dye house is this?'), findsOneWidget);
      expect(find.text('No information here...'), findsOneWidget);
      await _tapQuery(tester, 'Q 1. Shipment deadline');
      expect(find.text('Which dye house is this?'), findsNothing);

      // Another question can be asked while this one waits.
      await tester.tap(find.byKey(const ValueKey('uns-add-query')));
      await tester.pumpAndSettle();
      expect(find.text('Your Query Area'), findsOneWidget);
    });

    testWidgets('a query already asked comes back with its answer', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      backend.itemActivities.addAll([
        // An edit of the line: the History pane's, not a query.
        {
          'id': 3,
          'entityType': 'item',
          'entityId': 1,
          'action': 'update',
          'message': 'Changed Price',
          'createdAt': '2026-01-11T07:00:00Z',
        },
        // A comment written in the cost sheet's own comment box: no title,
        // so it is not a query either.
        _FakeSourcingBackend.comment(id: 2, title: '', message: 'Chasing PI'),
        _FakeSourcingBackend.comment(
          id: 1,
          title: 'Dye Type',
          message: 'Which dye house is this?',
          replies: [
            {
              'id': 4,
              'entityType': 'item',
              'entityId': 1,
              'action': 'comment',
              'message': 'Reactive, at Mill X.',
              'parentId': 1,
              'actorName': 'Rafi Ahmed',
              'actorGroupRole': 'Merchandiser',
              'createdAt': '2026-01-11T08:10:00Z',
            },
          ],
        ),
      ]);
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();

      // Only the titled comment is a query, and it is answered.
      expect(find.text('Q 1. Dye Type'), findsOneWidget);
      expect(find.textContaining('Chasing PI'), findsNothing);
      expect(find.textContaining('Changed Price'), findsNothing);

      // Opening it shows the merchandiser's reply, not the empty area.
      await _tapQuery(tester, 'Q 1. Dye Type');
      expect(find.text('Which dye house is this?'), findsOneWidget);
      expect(find.text('Reactive, at Mill X.'), findsOneWidget);
      expect(find.text('Rafi Ahmed (Merchandiser)'), findsOneWidget);
      expect(find.text('No information here...'), findsNothing);
    });

    testWidgets('an answer written while the popup is open shows on expand', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      backend.itemActivities.add(
        _FakeSourcingBackend.comment(
          id: 1,
          title: 'Dye Type',
          message: 'Which dye house is this?',
        ),
      );
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();

      await _tapQuery(tester, 'Q 1. Dye Type');
      expect(find.text('No information here...'), findsOneWidget);
      await _tapQuery(tester, 'Q 1. Dye Type');

      // The merchandiser replies in the cost sheet's comment pane, with
      // the popup still open.
      backend.itemActivities[0] = _FakeSourcingBackend.comment(
        id: 1,
        title: 'Dye Type',
        message: 'Which dye house is this?',
        replies: [
          {
            'id': 4,
            'entityType': 'item',
            'entityId': 1,
            'action': 'comment',
            'message': 'Reactive, at Mill X.',
            'parentId': 1,
            'actorName': 'Rafi Ahmed',
            'actorGroupRole': 'Merchandiser',
            'createdAt': '2026-01-11T08:10:00Z',
          },
        ],
      );

      // Opening the query re-reads the thread, so the answer is there
      // without reopening the popup.
      await _tapQuery(tester, 'Q 1. Dye Type');
      expect(find.text('Reactive, at Mill X.'), findsOneWidget);
      expect(find.text('No information here...'), findsNothing);
    });

    testWidgets('an answer the feed counted but did not embed is fetched', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      final answer = {
        'id': 4,
        'entityType': 'item',
        'entityId': 1,
        'action': 'comment',
        'message': 'Reactive, at Mill X.',
        'parentId': 1,
        'actorName': 'Rafi Ahmed',
        'actorGroupRole': 'Merchandiser',
        'createdAt': '2026-01-11T08:10:00Z',
      };
      // The feed says the query has one reply but sends none with it.
      backend.itemActivities.add({
        ..._FakeSourcingBackend.comment(
          id: 1,
          title: 'Dye Type',
          message: 'Which dye house is this?',
        ),
        'replyCount': 1,
        'replies': <Map<String, Object?>>[],
      });
      backend.threadReplies.add(answer);

      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();

      // The row says it is answered, from the count alone...
      expect(find.text('1 answer'), findsOneWidget);
      // ...and the answer itself came from reading the thread.
      await _tapQuery(tester, 'Q 1. Dye Type');
      expect(find.text('Reactive, at Mill X.'), findsOneWidget);
      expect(find.text('No information here...'), findsNothing);
      expect(backend.asked('GET', '/activities'), isTrue);
    });

    testWidgets('only replies on the query itself are its answers', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      Map<String, Object?> reply(int id, int parentId, String message) => {
        'id': id,
        'entityType': 'item',
        'entityId': 1,
        'action': 'comment',
        'message': message,
        'parentId': parentId,
        'actorName': 'pankaj',
        'actorGroupRole': 'Merchandiser',
        'createdAt': '2026-01-11T08:10:00Z',
      };
      backend.itemActivities.addAll([
        // Q2, asked later, with no answer of its own.
        _FakeSourcingBackend.comment(
          id: 2,
          title: 'Count Warp',
          message: 'Fix it',
        ),
        // Q1, answered.
        _FakeSourcingBackend.comment(
          id: 1,
          title: 'Dye Type',
          message: 'Which dye house is this?',
          replies: [reply(4, 1, 'Reactive, at Mill X.')],
        ),
      ]);

      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();
      expect(find.text('1 answer'), findsOneWidget, reason: 'only Q1');

      // Q1 shows its own answer.
      await _tapQuery(tester, 'Q 1. Dye Type');
      expect(find.text('Reactive, at Mill X.'), findsOneWidget);
      await _tapQuery(tester, 'Q 1. Dye Type');

      // Q2 does not borrow it.
      await _tapQuery(tester, 'Q 2. Count Warp');
      expect(find.text('Reactive, at Mill X.'), findsNothing);
      expect(find.text('No information here...'), findsOneWidget);
    });

    testWidgets('a reply from another thread is never shown as the answer', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      backend.itemActivities.add({
        ..._FakeSourcingBackend.comment(
          id: 1,
          title: 'Dye Type',
          message: 'Which dye house is this?',
        ),
        'replyCount': 1,
        'replies': <Map<String, Object?>>[],
      });
      // The thread read comes back carrying a row from someone else's
      // conversation: a reply to comment 9, not to this query.
      backend.threadReplies.add({
        'id': 7,
        'entityType': 'item',
        'entityId': 1,
        'action': 'comment',
        'message': 'what happend',
        'parentId': 9,
        'actorName': 'pankaj',
        'actorGroupRole': 'Merchandiser',
        'createdAt': '2026-01-11T08:10:00Z',
      });

      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));
      await tester.tap(find.text('26%'));
      await tester.pumpAndSettle();
      await _tapQuery(tester, 'Q 1. Dye Type');

      expect(find.text('what happend'), findsNothing);
      expect(find.text('No information here...'), findsOneWidget);
    });

    testWidgets('the + is hidden without src_manage_group', (tester) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/uns-pool',
        UnsListPage(api: backend.api),
        permissions: [PermissionCodes.srcViewPool],
      );
      expect(find.text('F1-AAAA'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-to-group-1')), findsNothing);
      expect(find.byKey(const ValueKey('add-to-group-2')), findsNothing);
    });

    testWidgets('the suggested group opens its popup; Add Now joins it', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      await tester.tap(find.text('BG-FAB-005'));
      await tester.pumpAndSettle();
      expect(backend.asked('GET', '/item-groups'), isTrue);
      expect(find.textContaining('Group ID: BG-FAB-005'), findsOneWidget);
      expect(find.text('Item Information'), findsOneWidget);
      expect(find.text('Group Item Information'), findsOneWidget);
      // The group's own line, and the pool line the popup came from.
      expect(find.text('F1-CCCC'), findsOneWidget);
      expect(find.text('F1-BBBB'), findsNWidgets(2));

      await tester.tap(find.text('Add Now'));
      await tester.pumpAndSettle();
      expect(backend.asked('POST', '/item-groups/5/items'), isTrue);
      // The popup stays open as the updated group list; the "added" message
      // shows once it is closed.
      expect(find.text('Item Information'), findsNothing);
      expect(find.text('Group Item Information'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('has been successfully added to BG-FAB-005'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(
        find.text('Group Item Information'),
        findsNothing,
        reason: 'closed',
      );
      expect(find.text('F1-BBBB'), findsNothing, reason: 'left the pool');
    });

    testWidgets('a line can be taken out of the group in the popup', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(tester, '/dev/uns-pool', UnsListPage(api: backend.api));

      await tester.tap(find.text('BG-FAB-005'));
      await tester.pumpAndSettle();
      expect(find.text('F1-CCCC'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('remove-group-item-3')));
      await tester.pumpAndSettle();
      expect(backend.asked('DELETE', '/item-groups/5/items/3'), isTrue);
      expect(find.text('F1-CCCC'), findsNothing);
      expect(find.text('Group Item Information'), findsOneWidget);
    });

    testWidgets('the popup is read-only without src_manage_group', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/uns-pool',
        UnsListPage(api: backend.api),
        permissions: [PermissionCodes.srcViewPool],
      );

      await tester.tap(find.text('BG-FAB-005'));
      await tester.pumpAndSettle();
      expect(find.text('Group Item Information'), findsOneWidget);
      expect(find.text('F1-CCCC'), findsOneWidget);
      expect(find.text('Add Now'), findsNothing);
      expect(find.byKey(const ValueKey('remove-group-item-3')), findsNothing);
    });
  });

  group("Item's Groups", () {
    testWidgets('shows groups, adds from the popup and removes', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
      );

      expect(find.text('BG-FAB-005'), findsWidgets);
      expect(find.text('F1-CCCC'), findsOneWidget);
      expect(find.text(r'$15.000000'), findsWidgets);

      await tester.tap(find.text('Add Item'));
      await tester.pumpAndSettle();
      expect(find.textContaining('suggesting some items'), findsOneWidget);
      await tester.tap(find.text('Add Now'));
      await tester.pumpAndSettle();
      expect(backend.asked('POST', '/item-groups/5/items'), isTrue);
      expect(
        find.text('No pending USNs of this category in the pool.'),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      // The page reloaded with the new line in the group: the group's
      // gross now reads "<qty> <unit> | $30.000000".
      expect(find.textContaining(r'$30.000000'), findsOneWidget);

      await tester.tap(find.byType(DeleteIconButton).first);
      await tester.pumpAndSettle();
      // Removing asks first.
      expect(backend.asked('DELETE', '/item-groups/5/items/3'), isFalse);
      await tester.tap(find.text('YES'));
      await tester.pumpAndSettle();
      expect(backend.asked('DELETE', '/item-groups/5/items/3'), isTrue);
      expect(find.text('F1-CCCC'), findsNothing);
    });

    testWidgets('the Group ID opens that group on Launch Bidding', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
      );

      // The code in the group's own cell, not the pool's Suggested Group.
      await tester.tap(find.text('BG-FAB-005').last);
      await tester.pumpAndSettle();
      expect(find.text('Bidding source=item_groups&groups=5'), findsOneWidget);
    });

    testWidgets('only one group can be selected for Launch Bidding', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      backend.extraGroups.add({
        'id': 6,
        'code': 'BG-FAB-006',
        'category': 'fabric',
        'itemName': 'Cotton',
        'subtitle': 'Main Fabric',
        'items': [_line(6, 'F1-EEEE', 'Cotton')],
        'grossValue': 15.0,
      });
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
      );

      final checkboxes = find.byType(Checkbox);
      await tester.tap(checkboxes.at(0));
      await tester.pump();
      await tester.tap(checkboxes.at(1));
      await tester.pump();

      expect(tester.widget<Checkbox>(checkboxes.at(0)).value, isFalse);
      expect(tester.widget<Checkbox>(checkboxes.at(1)).value, isTrue);

      await tester.tap(find.text('Launch Bidding').last);
      await tester.pumpAndSettle();
      expect(find.text('Bidding source=item_groups&groups=6'), findsOneWidget);
    });

    testWidgets('Add Supplier only requests approved internal suppliers '
        "in the group's category", (tester) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
      );

      await tester.tap(find.text('Add Supplier'));
      await tester.pumpAndSettle();

      expect(find.text('Select Supplier'), findsOneWidget);
      expect(
        backend.requests.any(
          (request) =>
              request.method == 'GET' &&
              request.url.path.endsWith('/suppliers/summary') &&
              request.url.queryParameters['type'] == 'internal' &&
              request.url.queryParameters['status'] == supplierActiveStatus &&
              request.url.queryParameters['itemIds'] == '3',
        ),
        isTrue,
        reason:
            'external suppliers bid through their own portal; only approved '
            "ones dealing in the group's USN category are listed",
      );
    });

    testWidgets('Add Supplier saves the offer on the group, not in a bid', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
      );

      // Under Add Item in the group's column (#1315).
      final addItem = tester.getTopLeft(find.text('Add Item'));
      final addSupplier = tester.getTopLeft(find.text('Add Supplier'));
      expect(addSupplier.dy, greaterThan(addItem.dy));
      expect(addSupplier.dx, closeTo(addItem.dx, 1));

      // Opening the popup alone saves nothing: closing it leaves the
      // group open, not out to bid.
      await tester.tap(find.text('Add Supplier'));
      await tester.pumpAndSettle();
      expect(find.text('Select Supplier'), findsOneWidget);
      expect(backend.createdEvents, isEmpty, reason: 'no draft yet');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(backend.createdEvents, isEmpty, reason: 'cancelled');
      expect(find.text('BG-FAB-005'), findsWidgets, reason: 'still open');

      // Adding a supplier saves it on the group and opens the group on
      // Launch Bidding. No bid is made until the user saves one there.
      await tester.tap(find.text('Add Supplier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select a supplier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Etasia Interlinings Ltd.').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter offer price'),
        '1.5',
      );
      await tester.tap(find.text('Add Now'));
      await tester.pumpAndSettle();

      expect(backend.asked('POST', '/item-groups/5/offers'), isTrue);
      expect(backend.postedOffers.single['supplierId'], 7);
      expect(backend.postedOffers.single['offerPrice'], 1.5);
      expect(backend.createdEvents, isEmpty, reason: 'no bid yet');
      expect(find.text('Bidding source=item_groups&groups=5'), findsOneWidget);
    });

    testWidgets('write buttons are hidden without src_manage_group', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
        permissions: [PermissionCodes.srcViewGroup],
      );
      expect(find.text('F1-CCCC'), findsOneWidget);
      expect(find.text('Add Item'), findsNothing);
      expect(find.text('Add Supplier'), findsNothing);
      expect(find.text('Add to Group'), findsNothing);
      expect(find.byType(DeleteIconButton), findsNothing);
    });

    testWidgets('Add Supplier needs src_manage_bid, not src_view_bid', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/items-groups',
        ItemsGroupsListPage(api: backend.api),
        permissions: [PermissionCodes.srcViewGroup, PermissionCodes.srcViewBid],
      );
      // It saves a draft bid and posts offers, so being allowed to look at
      // bids is not enough.
      expect(find.text('Add Supplier'), findsNothing);
    });
  });

  group('Launch Bidding', () {
    /// Adds one supplier offer through the Add Supplier popup. The offer
    /// covers every USN on the page.
    Future<void> addSupplier(WidgetTester tester) async {
      await tester.tap(find.text('Add Supplier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select a supplier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Etasia Interlinings Ltd.').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter offer price'),
        '1.5',
      );
      await tester.tap(find.text('Add Now'));
      await tester.pumpAndSettle();
    }

    testWidgets('USN Pool: saves the picked USNs as a draft, then launches', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceUnsPool,
          itemIds: const [1, 2],
          api: backend.api,
        ),
      );

      // Only the picked USNs, read from the pool.
      expect(find.text('F1-AAAA'), findsOneWidget);
      expect(find.text('F1-BBBB'), findsOneWidget);
      expect(find.text('F1-DDDD'), findsNothing);
      expect(find.text('Waiting for launch bidding'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '1.5');
      await tester.tap(find.text('Save as Draft'));
      await tester.pumpAndSettle();
      expect(backend.createdEvents, hasLength(1));
      final draft = backend.createdEvents.single;
      expect(draft['action'], 'draft');
      expect(draft['source'], 'uns_pool');
      expect(draft['itemIds'], [1, 2]);
      expect(draft['groupIds'], isEmpty);
      expect(draft['targetPrice'], 1.5);
      expect(draft['biddingDays'], 3);
      expect(find.text('BE-0001 · Draft'), findsOneWidget);

      // Reopened from the Draft List: the suppliers the system suggests for
      // its items are counted, so it has somebody to go out to.
      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceUnsPool,
          eventId: 1,
          api: backend.api,
        ),
      );
      expect(find.text('F1-AAAA'), findsOneWidget);
      expect(find.text('F1-BBBB'), findsOneWidget);

      // Launching the saved draft saves its settings, then launches it.
      await tester.tap(find.text('Launch Bidding').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Launch'));
      await tester.pumpAndSettle();
      expect(backend.asked('PUT', '/bidding-events/1'), isTrue);
      expect(backend.asked('POST', '/bidding-events/1/launch'), isTrue);
      expect(backend.createdEvents, hasLength(1), reason: 'no second event');
      expect(find.text('Back at /dev/uns-pool'), findsOneWidget);
    });

    testWidgets("Item's Groups: a group cannot launch with 0 suppliers", (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceItemGroups,
          groupIds: const [5],
          api: backend.api,
        ),
      );

      expect(find.text('BG-FAB-005'), findsOneWidget);
      expect(find.text('F1-CCCC'), findsOneWidget);
      expect(
        backend.requests.any(
          (r) =>
              r.url.path.endsWith('/item-groups') &&
              r.url.queryParameters['ids'] == '5',
        ),
        isTrue,
      );

      // Without a supplier the bid does not go out: no event is created.
      await tester.tap(find.text('Launch Bidding').last);
      await tester.pumpAndSettle();
      expect(find.text('Unable to launch bidding'), findsOneWidget);
      expect(
        find.text(
          'Add at least one system invited supplier before the bidding can '
          'go out.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(backend.createdEvents, isEmpty);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Submit only turns up once a supplier has been added.
      expect(find.text('Submit'), findsNothing);
    });

    testWidgets("Item's Groups: launches the picked groups", (tester) async {
      final backend = _FakeSourcingBackend()..groupSupplierSuggestionCount = 2;
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceItemGroups,
          groupIds: const [5],
          api: backend.api,
        ),
      );

      // A supplier added here is saved on the group: still no bid.
      await addSupplier(tester);
      expect(backend.asked('POST', '/item-groups/5/offers'), isTrue);
      expect(backend.createdEvents, isEmpty);
      expect(find.text('Etasia Interlinings Ltd.'), findsOneWidget);
      // Submit sits in the "..." menu, shown once there is a supplier.
      expect(find.byType(RowActionMenuButton), findsOneWidget);

      // Saving makes the bid, which takes the group's suppliers over.
      await tester.tap(find.text('Save as Draft'));
      await tester.pumpAndSettle();
      final sent = backend.createdEvents.single;
      expect(sent['action'], 'draft');
      expect(sent['source'], 'item_groups');
      expect(sent['groupIds'], [5]);
      expect(sent['itemIds'], isEmpty);
      expect(find.text('Etasia Interlinings Ltd.'), findsOneWidget);

      // With an offer on the bid the group's USNs are fixed: Add Item is
      // off, so its popup does not open.
      await tester.tap(find.text('Add Item'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Add Now'), findsNothing);

      await tester.enterText(find.byType(TextField).first, '1.5');
      await tester.tap(find.text('Launch Bidding').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Launch'));
      await tester.pumpAndSettle();
      expect(backend.asked('POST', '/bidding-events/1/launch'), isTrue);
      expect(find.text('Back at /dev/items-groups'), findsOneWidget);
    });

    testWidgets('target price is optional on the Launch Bid page', (tester) async {
      final backend = _FakeSourcingBackend()
        ..groupSupplierSuggestionCount = 2;
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceItemGroups,
          groupIds: const [5],
          api: backend.api,
        ),
      );

      await tester.tap(find.text('Launch Bidding').last);
      await tester.pumpAndSettle();

      // No target price: no error, and the launch goes on to its confirm.
      expect(find.text('Enter a valid target price.'), findsNothing);
      expect(find.text('Launch bidding?'), findsOneWidget);
      await tester.tap(find.text('Launch'));
      await tester.pumpAndSettle();
      // Not saved before: it is created live.
      expect(backend.createdEvents.single['action'], 'launch');
    });

    testWidgets(
      'launch is allowed when the displayed system supplier count is positive',
      (tester) async {
        final backend = _FakeSourcingBackend()
          ..groupSupplierSuggestionCount = 2;
        await _pump(
          tester,
          '/dev/launch-bidding',
          LaunchBiddingPage(
            source: biddingSourceItemGroups,
            groupIds: const [5],
            api: backend.api,
          ),
        );

        final count = find.byKey(
          const Key('system-invited-supplier-count'),
        );
        expect(tester.widget<Text>(count).data, '2');

        await tester.enterText(find.byType(TextField).first, '1.5');
        await tester.tap(find.text('Launch Bidding').last);
        await tester.pumpAndSettle();

        expect(find.text('Unable to launch bidding'), findsNothing);
        expect(find.text('Launch bidding?'), findsOneWidget);
      },
    );

    group('invites by nomination', () {
      Map<String, Object?> supplier(int id, String name) => {
        'supplierId': id,
        'supplierName': name,
        'country': 'Bangladesh',
        'categories': ['Fabric'],
      };

      Future<_FakeSourcingBackend> openGroup(
        WidgetTester tester,
        Map<String, Object?> suggestions,
      ) async {
        final backend = _FakeSourcingBackend()..groupSuggestions = suggestions;
        await _pump(
          tester,
          '/dev/launch-bidding',
          LaunchBiddingPage(
            source: biddingSourceItemGroups,
            groupIds: const [5],
            api: backend.api,
          ),
        );
        return backend;
      }

      String count(WidgetTester tester) => tester
          .widget<Text>(find.byKey(const Key('system-invited-supplier-count')))
          .data!;

      testWidgets('non-verified USNs go out to the ticked suppliers only', (
        tester,
      ) async {
        final backend = await openGroup(tester, {
          'mode': inviteModePick,
          'nominated': const [],
          'repeat': const [],
          'all': {
            'items': [supplier(7, 'Etasia'), supplier(8, 'Mill Two')],
            'page': 1,
            'pageSize': 50,
            'totalCount': 2,
          },
        });

        expect(find.text('Suggested Suppliers'), findsOneWidget);
        // Unticked to start: nobody is invited yet.
        final etasia = find.byKey(const ValueKey('pick-supplier-7'));
        expect(tester.widget<CheckboxListTile>(etasia).value, isFalse);
        expect(count(tester), '0');
        await tester.tap(find.text('Launch Bidding').last);
        await tester.pumpAndSettle();
        expect(find.text('Unable to launch bidding'), findsOneWidget);
        expect(
          find.textContaining('Tick at least one suggested supplier'),
          findsOneWidget,
        );
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(backend.createdEvents, isEmpty);

        await tester.tap(etasia);
        await tester.pumpAndSettle();
        expect(tester.widget<CheckboxListTile>(etasia).value, isTrue);
        expect(count(tester), '1');
        await tester.tap(find.text('Launch Bidding').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Launch'));
        await tester.pumpAndSettle();
        // Invited as the bid is created.
        expect(backend.createdEvents.single['inviteSupplierIds'], [7]);
      });

      testWidgets('verified USNs go out to the buyer profile suppliers', (
        tester,
      ) async {
        await openGroup(tester, {
          'mode': inviteModeNominatedOnly,
          'nominated': [supplier(11, 'Zip Co')],
          'repeat': const [],
          'all': {
            'items': [supplier(20, 'Fabric Mill')],
            'page': 1,
            'pageSize': 50,
            'totalCount': 1,
          },
        });

        expect(find.text('System Invited Suppliers'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('nominated-supplier-11')),
          findsOneWidget,
        );
        expect(find.text('Fabric Mill'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(count(tester), '1');
        await tester.tap(find.text('Launch Bidding').last);
        await tester.pumpAndSettle();
        expect(find.text('Unable to launch bidding'), findsNothing);
        expect(find.text('Launch bidding?'), findsOneWidget);
      });
    });

    testWidgets("Item's Groups: multiple groups cannot launch with 0 suppliers", (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      backend.extraGroups.add({
        'id': 6,
        'code': 'BG-FAB-006',
        'category': 'fabric',
        'itemName': 'Cotton',
        'subtitle': 'Lining',
        'items': [_line(6, 'F1-EEEE', 'Cotton')],
        'grossValue': 15.0,
      });
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceItemGroups,
          groupIds: const [5, 6],
          api: backend.api,
        ),
      );

      expect(find.text('BG-FAB-005'), findsOneWidget);
      expect(find.text('BG-FAB-006'), findsOneWidget);

      // Multi-group supplier selection is intentionally unavailable, but the
      // bid must never go live without a recipient.
      await tester.tap(find.text('Add Supplier'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Add Supplier works on one group at a time: open a single group.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Launch Bidding').last);
      await tester.pumpAndSettle();
      expect(find.text('Unable to launch bidding'), findsOneWidget);
      expect(
        find.text(
          'Add at least one system invited supplier before the bidding can '
          'go out.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(backend.createdEvents, isEmpty);
    });

    testWidgets('the actions are hidden without src_manage_bid', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceUnsPool,
          itemIds: const [1],
          api: backend.api,
        ),
        permissions: [PermissionCodes.srcViewBid],
      );
      expect(find.text('F1-AAAA'), findsOneWidget);
      expect(find.text('Save as Draft'), findsNothing);
      expect(find.text('Schedule Bidding'), findsNothing);
      // Add Supplier is always shown, with or without the permission.
      expect(find.text('Add Supplier'), findsOneWidget);
      expect(find.text('Launch Bidding'), findsOneWidget, reason: 'title only');
    });

    testWidgets('openAddSupplier opens the popup on load, without a bid', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceItemGroups,
          groupIds: const [5],
          openAddSupplier: true,
          api: backend.api,
        ),
      );

      expect(find.text('Select Supplier'), findsOneWidget);
      expect(backend.createdEvents, isEmpty);
    });

    testWidgets(
      'System Invited Supplier lists the suggestions from the backend',
      (tester) async {
        final backend = _FakeSourcingBackend()
          ..groupSuggestions = _FakeSourcingBackend.supplierSuggestions;
        await _pump(
          tester,
          '/dev/launch-bidding',
          LaunchBiddingPage(
            source: biddingSourceItemGroups,
            groupIds: const [5],
            api: backend.api,
          ),
        );

        // The count is for this bid, not the supplier master. Clicking it
        // opens the popup with the group's suggestions; no bid is saved.
        final count = find.byKey(
          const Key('system-invited-supplier-count'),
        );
        expect(count, findsOneWidget);
        expect(tester.widget<Text>(count).data, '3');
        await tester.tap(count);
        await tester.pumpAndSettle();
        expect(backend.createdEvents, isEmpty);
        expect(find.text('Bid Request:'), findsOneWidget);
        expect(find.text('REPEAT ITEMS ORDER, SUPPLIERS'), findsOneWidget);
        // Button House is in both lists, Cotton Match only in the full one.
        expect(find.text('Button House'), findsNWidgets(2));
        expect(find.text('Cotton Match'), findsOneWidget);
        // The items' nominated supplier comes first, and is tagged in the
        // full list too; the others are still there to invite.
        expect(find.text('NOMINATED SUPPLIERS'), findsOneWidget);
        expect(find.text('Nominee Mill'), findsNWidgets(2));
        expect(find.text('Nominated'), findsNWidgets(2));
        expect(
          tester.getTopLeft(find.text('NOMINATED SUPPLIERS')).dy,
          lessThan(
            tester.getTopLeft(find.text('REPEAT ITEMS ORDER, SUPPLIERS')).dy,
          ),
        );
        // The compact design selects suppliers by tapping the row rather than
        // showing a checkbox beside every supplier.
        expect(find.byType(Checkbox), findsNothing);
      },
    );

    testWidgets('Add Supplier saves a draft, adds an offer, then deletes it', (
      tester,
    ) async {
      final backend = _FakeSourcingBackend();
      await _pump(
        tester,
        '/dev/launch-bidding',
        LaunchBiddingPage(
          source: biddingSourceUnsPool,
          itemIds: const [1],
          api: backend.api,
        ),
      );

      // Offers belong to a saved event: the page is saved as a draft first.
      await tester.tap(find.text('Add Supplier'));
      await tester.pumpAndSettle();
      expect(backend.createdEvents.single['action'], 'draft');
      expect(find.text('Select Supplier'), findsOneWidget);

      // Nothing filled in: Add Now says what is missing.
      await tester.tap(find.text('Add Now'));
      await tester.pumpAndSettle();
      expect(find.text('Fill in at least one supplier.'), findsOneWidget);

      // Draft suppliers aren't offered.
      await tester.tap(find.text('Select a supplier'));
      await tester.pumpAndSettle();
      expect(find.text('Draft Mill'), findsNothing);
      await tester.tap(find.text('Etasia Interlinings Ltd.').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter offer price'),
        '1.5',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter negotiated price'),
        '1.2',
      );
      await tester.tap(find.text('Add Now'));
      await tester.pumpAndSettle();

      // One USN on the page: the offer is for it.
      final sent = backend.postedOffers.single;
      expect(sent['supplierId'], 7);
      expect(sent['itemId'], 1);
      expect(sent['offerPrice'], 1.5);
      expect(sent['negotiatedPrice'], 1.2);
      expect(find.text('Select Supplier'), findsNothing, reason: 'closed');

      // Listed under the USNs, ranked, with its P&L.
      expect(find.text('Etasia Interlinings Ltd.'), findsOneWidget);
      expect(find.text(r'$1.500000'), findsOneWidget);
      expect(find.text(r'$1.200000'), findsOneWidget);
      expect(find.text(r'-$0.600000'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(backend.asked('DELETE', '/bidding-events/1/offers/11'), isTrue);
      expect(find.text('Etasia Interlinings Ltd.'), findsNothing);
    });
  });
}
