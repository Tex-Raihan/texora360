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
import 'package:texora360/model/cost_sheet/material_master_list.dart';
import 'package:texora360/model/sap/sap_models.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/widgets/server_table/server_filter_popup.dart';
import 'package:texora360/pages/dev/sap/material_requests_page.dart';
import 'package:texora360/pages/dev/sap/sap_data_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/widgets/buttons.dart';

/// An in-memory backend2 for the SAP routes: what the pages asked for, and
/// state that changes as they post.
class _FakeSapBackend {
  bool failMaterialUpdate = false;
  int eligible = 2;
  final requests = <http.BaseRequest>[];
  final bodies = <String, Object?>{};
  final bom = <Map<String, Object?>>[
    {
      'id': 1,
      'fgSfgMaterial': 'FG-1',
      'plant': 'P100',
      'bomUsage': '1',
      'validFrom': '2026-01-01',
      'component': 'C-1',
      'consumptionQty': 1.5,
      'wastagePercent': 3,
    },
  ];
  final materialList = <Map<String, Object?>>[
    {
      'id': 5,
      'materialCode': 'BT-01-002',
      'section': 'trim',
      'groupName': 'Buttons & Metal Trims',
      'category': 'Button',
      'construction': 'Shank',
      'uom': 'PCS',
      'mergedCodes': 'BT-01-005',
    },
  ];
  final matRequests = <Map<String, Object?>>[
    {
      'id': 10,
      'material': 'M-NEW',
      'materialDescription': 'Cotton twill',
      'quantity': 500,
      'requestedBy': 'Esrat',
      'requestDate': '2026-10-20',
      'status': MaterialRequestStatus.pending,
    },
    {
      'id': 11,
      'material': 'M-OLD',
      'requestedBy': 'Riyad',
      'status': MaterialRequestStatus.approved,
    },
  ];

  late final api = FetchApi(
    client: MockClient((req) async {
      requests.add(req);
      final path = req.url.path.replaceFirst('/api/v0.1', '');
      Map<String, Object?> page(List<Map<String, Object?>> items) => {
        'items': items,
        'page': 1,
        'pageSize': 50,
        'totalCount': items.length,
      };
      http.Response json(Object body, [int status = 200]) =>
          http.Response(jsonEncode(body), status);

      switch ((req.method, path)) {
        case ('PUT', '/sap/material-master-list/5'):
          if (failMaterialUpdate) {
            return http.Response('404 page not found', 404);
          }
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          bodies['materialUpdate'] = body;
          materialList.first.addAll(body);
          return json(materialList.first);
        case ('GET', '/sap/bom'):
          return json(page(bom));
        case ('GET', '/sap/material-master-list'):
          return json(page(materialList));
        case ('GET', '/sap/material-master-list/filter-values'):
          return json({
            'materialCode': ['BT-01-002'],
            'section': ['mis', 'trim'],
            'group': ['Buttons & Metal Trims'],
            'category': ['Button'],
            'type': <String>[],
            'uom': ['PCS'],
          });
        case ('GET', '/sap/material-master-list/export'):
          return http.Response.bytes([80, 75, 3, 4], 200);
        case ('POST', '/sap/material-master-list/upload'):
          if (req.url.queryParameters['preview'] == 'true') {
            return json({
              'totalRecords': 4,
              'eligible': eligible,
              'duplicateCount': 2,
              'skipped': 2,
              'message':
                  '$eligible rows ready to import. 2 duplicate rows will not be imported.',
              'duplicates': [
                {
                  'row': 3,
                  'materialCode': 'BT-01-002',
                  'reason': 'Already exists',
                },
              ],
            });
          }
          bodies['listUpload'] = req.headers['content-type'];
          return json({
            'totalRecords': 540,
            'inserted': 540,
            'updated': 0,
            'skipped': 0,
            'failed': 0,
            'message': 'Imported 540 new rows',
            'errors': [],
          });
        case ('POST', '/sap/bom/upload'):
          bodies['upload'] = req.headers['content-type'];
          return json({
            'totalRecords': 3,
            'inserted': 2,
            'updated': 0,
            'skipped': 1,
            'failed': 0,
            'message': 'Imported 2, updated 0, skipped 1',
            'errors': [],
          });
        case ('GET', '/material-requests'):
          final status = req.url.queryParameters['status'];
          return json([
            for (final r in matRequests)
              if (status == null || r['status'] == status) r,
          ]);
        case ('POST', '/material-requests/10/approve'):
          bodies['approve'] = jsonDecode(req.body);
          matRequests[0]['status'] = MaterialRequestStatus.approved;
          return json(matRequests[0]);
        case ('POST', '/material-requests/12/approve'):
          bodies['approveTrim'] = jsonDecode(req.body);
          final trim = matRequests.firstWhere((r) => r['id'] == 12);
          trim['status'] = MaterialRequestStatus.approved;
          return json(trim);
        case ('POST', '/material-requests/10/reject'):
          bodies['reject'] = jsonDecode(req.body);
          matRequests[0]['status'] = MaterialRequestStatus.rejected;
          return json(matRequests[0]);
      }
      return http.Response('{"error":{"message":"unexpected"}}', 404);
    }),
  );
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
          routes: [GoRoute(path: path, builder: (_, _) => page)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('material supplier details permit null retained data', () {
    const row = MaterialMasterRow(category: 'Button', suppliers: null);
    expect(row.supplierDetails ?? const <MaterialSupplier>[], isEmpty);
    expect(
      MaterialMasterRow.fromJson({'category': 'Button', 'suppliers': null})
          .supplierDetails,
      isEmpty,
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('SAP Data', () {
    testWidgets('supplier count opens matching names and supports closing', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      backend.materialList.first.addAll({
        'supplierCount': 2,
        'suppliers': [
          {'id': 7, 'name': 'Button Supplier'},
          {'id': 8, 'name': 'Metal Supplier'},
        ],
      });
      await _pump(tester, '/dev/sap/data', SapDataPage(api: backend.api));
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '2'));
      await tester.pumpAndSettle();
      expect(find.text('Suppliers for BT-01-002'), findsOneWidget);
      expect(find.text('Button Supplier'), findsOneWidget);
      expect(find.text('Metal Supplier'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('zero supplier count opens an empty state', (tester) async {
      final backend = _FakeSapBackend();
      await _pump(tester, '/dev/sap/data', SapDataPage(api: backend.api));
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '0'));
      await tester.pumpAndSettle();
      expect(
        find.text('No suppliers found for this material.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'editing validates, submits trimmed values and refreshes the row',
      (tester) async {
        final backend = _FakeSapBackend();
        await _pump(tester, '/dev/sap/data', SapDataPage(api: backend.api));
        await tester.tap(find.text('Material List'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit material'));
        await tester.pumpAndSettle();
        final category = find.widgetWithText(TextFormField, 'Category');
        await tester.enterText(category, '   ');
        await tester.tap(find.widgetWithText(PrimaryButton, 'Update Material'));
        await tester.pumpAndSettle();
        expect(find.text('Category is required'), findsOneWidget);
        expect(backend.bodies['materialUpdate'], isNull);
        await tester.enterText(category, '  Updated Button  ');
        await tester.tap(find.widgetWithText(PrimaryButton, 'Update Material'));
        await tester.pumpAndSettle();
        expect(find.byType(SapMaterialEditDialog), findsNothing);
        expect(find.text('Updated Button'), findsOneWidget);
        expect(
          (backend.bodies['materialUpdate'] as Map)['category'],
          'Updated Button',
        );
      },
    );

    testWidgets('failed material update retains edits and permits retry', (
      tester,
    ) async {
      final backend = _FakeSapBackend()..failMaterialUpdate = true;
      await _pump(tester, '/dev/sap/data', SapDataPage(api: backend.api));
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit material'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Category'),
        'Retry Button',
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Update Material'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not update material:'), findsOneWidget);
      expect(find.textContaining('status 404'), findsOneWidget);
      expect(find.text('Retry Button'), findsOneWidget);
      backend.failMaterialUpdate = false;
      await tester.tap(find.widgetWithText(PrimaryButton, 'Update Material'));
      await tester.pumpAndSettle();
      expect(find.byType(SapMaterialEditDialog), findsNothing);
      expect(find.text('Retry Button'), findsOneWidget);
    });

    testWidgets('the Material List tab shows the material master list', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/data',
        SapDataPage(
          api: backend.api,
          pickFile: () async => (bytes: [1, 2, 3], name: 'list.xlsx'),
        ),
      );

      // Clear all is a BOM-only action.
      expect(find.text('Clear all'), findsOneWidget);
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      expect(find.text('BT-01-002'), findsOneWidget);
      expect(find.text('Stitching Trims'), findsOneWidget);
      expect(find.text('Buttons & Metal Trims'), findsOneWidget);
      expect(find.text('Shank'), findsOneWidget);
      expect(find.text('BT-01-005'), findsOneWidget);
      expect(find.text('Material List (1)'), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);

      // The upload dialog opens on the Material List and explains that existing records are preserved.
      await tester.tap(find.text('Upload Excel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Adds new Material Codes'), findsOneWidget);
      await tester.tap(find.text('Choose .xlsx file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import 2 rows'));
      await tester.pumpAndSettle();
      expect(find.text('Imported 540 new rows'), findsOneWidget);
      expect(backend.bodies['listUpload'], startsWith('multipart/form-data'));
    });

    testWidgets('MM List: title, column filters and Export Current List', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      final saved = <String, List<int>>{};
      await _pump(
        tester,
        '/dev/sap/data',
        SapDataPage(
          api: backend.api,
          saveFile: (bytes, name) async => saved[name] = bytes,
        ),
      );

      expect(find.text('MM List'), findsWidgets);
      expect(find.text('Materials Master'), findsOneWidget);
      // Export is a Material List action.
      expect(find.text('Export Current List'), findsNothing);
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      expect(
        backend.requests.any(
          (r) => r.url.path.endsWith('/material-master-list/filter-values'),
        ),
        isTrue,
      );

      // Filter Section by a name: the backend gets its code.
      await tester.tap(find.byIcon(Icons.filter_list_rounded).at(1));
      await tester.pumpAndSettle();
      // The panel starts with every value ticked; untick Stitching Trims
      // (the panel's copy, drawn over the table's).
      expect(find.text('Value Addition'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(ServerFilterPanel),
          matching: find.text('Stitching Trims'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      final listed = backend.requests.lastWhere(
        (r) => r.url.path.endsWith('/sap/material-master-list'),
      );
      expect(listed.url.queryParametersAll['section'], ['mis']);
      expect(find.text('Clear filters'), findsOneWidget);

      // Export sends the same filters and saves the file.
      await tester.tap(find.text('Export Current List'));
      await tester.pumpAndSettle();
      final exported = backend.requests.lastWhere(
        (r) => r.url.path.endsWith('/sap/material-master-list/export'),
      );
      expect(exported.url.queryParametersAll['section'], ['mis']);
      expect(saved['MM_List'], [80, 75, 3, 4]);

      // Clearing the filters drops them from the next request.
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      final cleared = backend.requests.lastWhere(
        (r) => r.url.path.endsWith('/sap/material-master-list'),
      );
      expect(cleared.url.queryParameters.containsKey('section'), isFalse);
    });

    testWidgets('lists BOM, switches to Materials and uploads an export', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/data',
        SapDataPage(
          api: backend.api,
          pickFile: () async => (bytes: [1, 2, 3], name: 'bom.xlsx'),
        ),
      );

      expect(find.text('FG-1'), findsOneWidget);
      expect(find.text('C-1'), findsOneWidget);
      expect(find.text('BOM (1)'), findsOneWidget);

      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      expect(find.text('BT-01-002'), findsOneWidget);

      await tester.tap(find.text('Upload Excel'));
      await tester.pumpAndSettle();
      // The dialog starts on the tab being viewed; upload a BOM instead.
      await tester.tap(find.widgetWithText(ChoiceChip, 'BOM').last);
      await tester.tap(find.text('Choose .xlsx file'));
      await tester.pumpAndSettle();
      expect(find.text('bom.xlsx'), findsOneWidget);
      await tester.tap(find.text('Upload'));
      await tester.pumpAndSettle();

      expect(find.text('Imported 2, updated 0, skipped 1'), findsOneWidget);
      expect(backend.bodies['upload'], startsWith('multipart/form-data'));
      expect(
        backend.requests.any((r) => r.url.path.endsWith('/sap/bom/upload')),
        isTrue,
      );
    });

    testWidgets('material upload previews duplicates before importing', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/data',
        SapDataPage(
          api: backend.api,
          pickFile: () async => (bytes: [1, 2, 3], name: 'list.xlsx'),
        ),
      );
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload Excel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose .xlsx file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check file'));
      await tester.pumpAndSettle();
      expect(find.text('Import 2 rows'), findsOneWidget);
      expect(find.textContaining('Row 3: BT-01-002'), findsOneWidget);
      expect(backend.bodies['listUpload'], isNull);
      await tester.tap(find.text('Import 2 rows'));
      await tester.pumpAndSettle();
      expect(backend.bodies['listUpload'], startsWith('multipart/form-data'));
    });

    testWidgets('material upload prevents importing an all-duplicate file', (
      tester,
    ) async {
      final backend = _FakeSapBackend()..eligible = 0;
      await _pump(
        tester,
        '/dev/sap/data',
        SapDataPage(
          api: backend.api,
          pickFile: () async => (bytes: [1], name: 'list.xlsx'),
        ),
      );
      await tester.tap(find.text('Material List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload Excel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose .xlsx file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check file'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PrimaryButton>(
              find.widgetWithText(PrimaryButton, 'Import 0 rows'),
            )
            .onPressed,
        isNull,
      );
      expect(backend.bodies['listUpload'], isNull);
    });

    testWidgets('upload and delete are hidden without their codes', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/data',
        SapDataPage(api: backend.api),
        permissions: [PermissionCodes.sapViewData],
      );
      expect(find.text('FG-1'), findsOneWidget);
      expect(find.text('Upload Excel'), findsNothing);
      expect(find.text('Clear all'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);
    });
  });

  group('Material Requests', () {
    testWidgets('approve sends the Material Master form', (tester) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/material-requests',
        MaterialRequestsPage(api: backend.api),
      );

      expect(find.text('M-NEW'), findsOneWidget);
      expect(find.text('M-OLD'), findsOneWidget);
      // Only the pending request can be decided.
      expect(find.text('Approve'), findsOneWidget);

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      // Code and description come from the request.
      expect(find.widgetWithText(TextFormField, 'M-NEW'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Plant'),
        'P100',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Price'),
        '2.5',
      );
      await tester.tap(find.text('Submit & Approve'));
      await tester.pumpAndSettle();

      final body = backend.bodies['approve'] as Map<String, dynamic>;
      expect(body['material'], 'M-NEW');
      expect(body['materialDescription'], 'Cotton twill');
      expect(body['plant'], 'P100');
      expect(body['price'], 2.5);
      expect(find.text('Approve'), findsNothing, reason: 'reloaded');
    });

    testWidgets('a trim category request approves into the master list', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      backend.matRequests
        ..clear()
        ..add({
          'id': 12,
          'kind': MaterialRequestKind.trimCategory,
          'material': 'Zipper',
          'category': 'Zipper',
          'type': 'Nylon',
          'construction': '#5 Coil',
          'materialDescription': 'For jacket fly',
          'requestedBy': 'Merchant',
          'status': MaterialRequestStatus.pending,
        });
      await _pump(
        tester,
        '/dev/sap/material-requests',
        MaterialRequestsPage(api: backend.api),
      );

      expect(find.text('Trim Category'), findsOneWidget);
      expect(find.text('Nylon / #5 Coil / For jacket fly'), findsOneWidget);

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      expect(find.text('Approve & add to trims master list'), findsOneWidget);
      // Pre-filled from the request; the approver corrects Construction.
      expect(find.widgetWithText(TextFormField, 'Zipper'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '#5 Coil'),
        '#5 Coil Zipper',
      );
      await tester.tap(find.text('Add to Master List & Approve'));
      await tester.pumpAndSettle();

      expect(backend.bodies['approveTrim'], {
        'category': 'Zipper',
        'type': 'Nylon',
        'construction': '#5 Coil Zipper',
      });
      expect(find.text('Approve'), findsNothing, reason: 'reloaded');
    });

    testWidgets('reject needs a reason', (tester) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/material-requests',
        MaterialRequestsPage(api: backend.api),
      );

      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(find.text('Reason is required'), findsOneWidget);
      expect(backend.bodies['reject'], isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reason *'),
        'Already in SAP',
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(backend.bodies['reject'], {'reason': 'Already in SAP'});
    });

    testWidgets('approve, reject and new request hidden without codes', (
      tester,
    ) async {
      final backend = _FakeSapBackend();
      await _pump(
        tester,
        '/dev/sap/material-requests',
        MaterialRequestsPage(api: backend.api),
        permissions: [PermissionCodes.sapViewRequest],
      );
      expect(find.text('M-NEW'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      expect(find.text('New Request'), findsNothing);
    });
  });
}
