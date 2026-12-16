import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora_supplier/portal/supplier_nav_items.dart';
import 'package:texora_supplier/portal/supplier_sidebar.dart';

/// The real supplier sidebar, signed in with every supplier sidebar code
/// bar [hidden] (the Supplier role's "Sidebar Permission" card).
Future<void> _pumpSidebar(
  WidgetTester tester, {
  Set<String> hidden = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'auth_permissions': [
      for (final item in supplierAllNavItems)
        if (!hidden.contains(item.sidebarCode)) item.sidebarCode,
    ],
  });
  final permissions = PermissionService();
  await permissions.start();
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/supplier/profile',
    routes: [
      GoRoute(
        path: '/supplier/profile',
        builder: (_, _) => const Scaffold(
          body: Row(children: [SupplierSidebar(forceExpanded: true)]),
        ),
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
  testWidgets('every entry shows when all are switched on', (tester) async {
    await _pumpSidebar(tester);
    for (final item in supplierAllNavItems) {
      expect(find.text(item.label), findsOneWidget, reason: item.label);
    }
  });

  testWidgets('hidden entries and an emptied section are left out', (
    tester,
  ) async {
    await _pumpSidebar(
      tester,
      hidden: {'snav_active_bidding', 'snav_my_reports'},
    );

    expect(find.text('Active Bidding'), findsNothing);
    expect(find.text('Waiting for Bidding'), findsOneWidget);
    expect(find.text('My Reports'), findsNothing);
    expect(find.text('REPORTS & ANALYTICS'), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
  });

  test('sidebar codes are unique snav_ codes', () {
    final codes = [for (final i in supplierAllNavItems) i.sidebarCode];
    expect(codes.toSet().length, codes.length);
    for (final code in codes) {
      expect(code, matches(RegExp(r'^snav_[a-z0-9]+(_[a-z0-9]+)*$')));
    }
  });
}
