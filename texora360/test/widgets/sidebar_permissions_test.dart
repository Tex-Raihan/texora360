import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/models/nav_item.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/widgets/sidebar.dart';

/// The real sidebar, signed in with [codes] plus every sidebar entry's
/// code bar [hidden] (the Role page's "Sidebar Permission" card).
Future<void> _pumpSidebar(
  WidgetTester tester,
  List<String> codes, {
  Set<String> hidden = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'auth_permissions': [
      ...codes,
      ...allSidebarCodes.where((c) => !hidden.contains(c)),
    ],
  });
  final permissions = PermissionService();
  await permissions.start();
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/dev/procurement-dashboard',
    routes: [
      GoRoute(
        path: '/dev/procurement-dashboard',
        builder: (_, _) =>
            const Scaffold(body: Row(children: [Sidebar(forceExpanded: true)])),
      ),
    ],
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider<PermissionService>.value(value: permissions),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('entries without their view permission are hidden', (
    tester,
  ) async {
    await _pumpSidebar(tester, [
      PermissionCodes.obViewList,
      PermissionCodes.byViewList,
    ]);

    expect(find.text('Order Book'), findsOneWidget);
    expect(find.text('Buyer List'), findsOneWidget);
    for (final hidden in [
      'Dashboard',
      'Order Projection',
      'T&A',
      'Cost sheet',
      'Efficiency',
      'Factory List',
      'Factory Configuration',
      'Role Permission',
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    // Sales & Order's Price Approvals is hidden; the one left is the CEO
    // Dashboard's, which only its Sidebar Permission hides.
    expect(find.text('Price Approvals'), findsOneWidget);
    // Entries with no permission code stay for every role.
    expect(find.text('Procurement Dashboard'), findsOneWidget);
    expect(find.text('Suppliers List'), findsOneWidget);
    expect(find.text('Capacity Board'), findsOneWidget);
  });

  testWidgets('an entry its Sidebar Permission hides is left out', (
    tester,
  ) async {
    await _pumpSidebar(
      tester,
      [PermissionCodes.obViewList, PermissionCodes.byViewList],
      hidden: {'nav_order_book', 'nav_capacity_board', 'nav_suppliers_list'},
    );

    expect(find.text('Order Book'), findsNothing);
    expect(find.text('Capacity Board'), findsNothing);
    expect(find.text('Suppliers List'), findsNothing);
    expect(find.text('Buyer List'), findsOneWidget);
    expect(find.text('T&A'), findsNothing); // no tna_view_list either
  });

  testWidgets('with every sidebar entry hidden the sidebar is empty', (
    tester,
  ) async {
    await _pumpSidebar(tester, [
      PermissionCodes.obViewList,
    ], hidden: allSidebarCodes.toSet());

    expect(find.text('Order Book'), findsNothing);
    expect(find.text('SALES & ORDER'), findsNothing);
  });

  test('sidebar codes are valid, unique permission codes', () {
    final codes = allSidebarCodes;
    expect(codes.toSet().length, codes.length);
    for (final code in codes) {
      expect(code, matches(RegExp(r'^nav_[a-z0-9]+(_[a-z0-9]+)*$')));
    }
    expect(codes, contains('nav_schedule_bid_list'));
  });

  testWidgets('a section left with no entry is dropped', (tester) async {
    await _pumpSidebar(tester, const []);

    // COSTING & PRICING still has the code-less "Requisition Sample".
    expect(find.text('COSTING & PRICING'), findsOneWidget);
    expect(find.text('BUYER MANAGEMENT'), findsNothing);
    expect(find.text('Buyer List'), findsNothing);
  });

  testWidgets('ADMIN-style full list shows every gated entry', (tester) async {
    await _pumpSidebar(tester, [
      PermissionCodes.dashViewPage,
      PermissionCodes.obViewList,
      PermissionCodes.csViewList,
      PermissionCodes.sysViewRole,
    ]);

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Order Book'), findsOneWidget);
    expect(find.text('Cost sheet'), findsOneWidget);
    expect(find.text('Role Permission'), findsOneWidget);
  });
}
