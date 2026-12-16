import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/items_groups/add_item_popups.dart';
import 'package:texora360/services/fetchapi.dart';

// #1468: a group's "Add Item" lists every pending USN, best matches first.
// An exact match adds straight away; any other asks Sourcing to confirm what
// differs and is then added by force; one in another unit can't be added.

Map<String, Object?> _candidate(
  int id,
  String usn,
  String itemName, {
  required String level,
  required int percent,
  List<String> differences = const [],
  bool unitMismatch = false,
  String unit = 'Piece (PC)',
}) => {
  'itemId': id,
  'costSheetId': 1,
  'csNumber': 'G26-13',
  'buyer': 'Redtape',
  'category': 'trim',
  'usn': usn,
  'itemName': itemName,
  'description': '',
  'qty': 100,
  'unit': unit,
  'price': 0.01,
  'totalValue': 1,
  'groupable': true,
  'matchPercent': percent,
  'matchLevel': level,
  'differences': differences,
  'unitMismatch': unitMismatch,
  'groupUnit': 'Piece (PC)',
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('lists every USN by match and adds by force after confirming', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final listed = <Uri>[];
    final posted = <Map<String, dynamic>>[];
    var rows = [
      _candidate(
        1,
        'T13-EXACT',
        'Woven Main Label',
        level: 'exact',
        percent: 100,
      ),
      _candidate(
        2,
        'T13-CARE',
        'Woven Care Label',
        level: 'same_category',
        percent: 50,
        differences: ['Item name: Woven Care Label (group: Woven Main Label)'],
      ),
      _candidate(
        3,
        'T13-CONE',
        'Sewing Thread',
        level: 'same_category',
        percent: 20,
        unitMismatch: true,
        unit: 'Cone',
        differences: ['Unit: Cone (group: Piece (PC))'],
      ),
    ];
    final api = FetchApi(
      client: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        if (req.method == 'GET' && path == '/item-groups/5/suggestions') {
          listed.add(req.url);
          return http.Response(
            jsonEncode({
              'items': rows,
              'page': 1,
              'pageSize': 20,
              'totalCount': rows.length,
            }),
            200,
          );
        }
        if (req.method == 'POST' && path == '/item-groups/5/items') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          posted.add(body);
          rows = [
            for (final r in rows)
              if (r['itemId'] != body['itemId']) r,
          ];
          return http.Response(
            jsonEncode({
              'group': {'id': 5, 'code': 'BG-TRM-005'},
              'item': {'itemId': body['itemId']},
              'created': false,
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    );

    final added = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAddItemPopup(
                context,
                api: api,
                groupId: 5,
                groupCode: 'BG-TRM-005',
                onAdd: (line) => added.add(line.itemId),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Every pending USN, with its match.
    // Read twice: the page shown, then every row.
    expect(listed, hasLength(2));
    expect(listed.map((u) => u.queryParameters['scope']), everyElement('all'));
    // Always the group's own category: there is no category to pick.
    expect(
      listed.any((u) => u.queryParameters.containsKey('category')),
      isFalse,
    );
    expect(find.text('All Categories'), findsNothing);
    expect(find.text('T13-EXACT'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Exact'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Similar'), findsNWidgets(2));

    // The exact match adds straight away, without force.
    await tester.tap(find.text('Add Now').first);
    await tester.pumpAndSettle();
    expect(posted.last, {'itemId': 1});
    expect(added, [1]);

    // Another item asks first, listing what differs; Cancel adds nothing.
    await tester.tap(find.text('Add Now').first);
    await tester.pumpAndSettle();
    expect(find.text('Add T13-CARE to BG-TRM-005?'), findsOneWidget);
    expect(
      find.text('Item name: Woven Care Label (group: Woven Main Label)'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(posted, hasLength(1));

    // "Add anyway" adds it by force.
    await tester.tap(find.text('Add Now').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add anyway'));
    await tester.pumpAndSettle();
    expect(posted.last, {'itemId': 2, 'force': true});
    expect(added, [1, 2]);

    // Another unit can't be added: the button does nothing and says why.
    expect(find.text('T13-CONE'), findsOneWidget);
    expect(
      find.byTooltip('Different unit (Cone) — this group is in Piece (PC)'),
      findsOneWidget,
    );
    await tester.tap(find.text('Add Now').first);
    await tester.pumpAndSettle();
    expect(posted, hasLength(2));
    expect(find.textContaining('Add T13-CONE'), findsNothing);

    // The search narrows the list on the server.
    await tester.enterText(find.byType(TextField).first, 'thread');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(listed.last.queryParameters['search'], 'thread');
  });
}
