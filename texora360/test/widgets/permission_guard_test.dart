import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/models/nav_item.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/widgets/permission_guard.dart';

/// A PermissionService holding exactly [codes], ready as after start().
Future<PermissionService> _serviceWith(List<String> codes) async {
  SharedPreferences.setMockInitialValues({'auth_permissions': codes});
  final service = PermissionService();
  await service.start(); // no access token stored: no request is made
  return service;
}

/// Two routes: a dashboard, and a page that runs [onTap] from a button.
GoRouter _router(
  Future<void> Function(BuildContext) onTap, {
  Widget? gated,
  Widget? dashboard,
  String initialLocation = '/page',
}) => GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/dev/dashboard',
          builder: (_, _) =>
              dashboard ?? const Scaffold(body: Text('DASHBOARD')),
        ),
        GoRoute(
          path: '/dev/order-book',
          builder: (_, _) => const Scaffold(body: Text('ORDER BOOK LIST')),
        ),
        GoRoute(
          path: '/page',
          builder: (context, _) =>
              gated ??
              Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => onTap(context),
                    child: const Text('ACT'),
                  ),
                ),
              ),
        ),
      ],
    );

Widget _app(PermissionService service, GoRouter router) =>
    ChangeNotifierProvider<PermissionService>.value(
      value: service,
      child: MaterialApp.router(routerConfig: router),
    );

void main() {
  testWidgets('ensurePermission: allowed runs without a popup', (tester) async {
    final service = await _serviceWith([PermissionCodes.obCreateOrder]);
    bool? result;
    await tester.pumpWidget(
      _app(
        service,
        _router((context) async {
          result = await ensurePermission(context, PermissionCodes.obCreateOrder);
        }),
      ),
    );
    await tester.tap(find.text('ACT'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.text('No permission'), findsNothing);
  });

  testWidgets('ensurePermission: denied shows the popup with the permission name', (
    tester,
  ) async {
    final service = await _serviceWith([PermissionCodes.obViewList]);
    bool? result;
    await tester.pumpWidget(
      _app(
        service,
        _router((context) async {
          result = await ensurePermission(context, PermissionCodes.sysCreateGroup);
        }),
      ),
    );
    await tester.tap(find.text('ACT'));
    await tester.pumpAndSettle();

    expect(find.text('No permission'), findsOneWidget);
    expect(find.textContaining('Can create group?'), findsOneWidget);
    expect(result, isNull, reason: 'still waiting for the popup');

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(find.text('No permission'), findsNothing);
  });

  testWidgets('PermissionGate shows the page when permitted', (tester) async {
    final service = await _serviceWith([PermissionCodes.obViewList]);
    await tester.pumpWidget(
      _app(
        service,
        _router(
          (_) async {},
          gated: const PermissionGate(
            code: PermissionCodes.obViewList,
            child: Scaffold(body: Text('ORDER BOOK')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ORDER BOOK'), findsOneWidget);
    expect(find.text('No permission'), findsNothing);
  });

  testWidgets('PermissionGate: denied shows the popup, then goes to the dashboard', (
    tester,
  ) async {
    final service = await _serviceWith([
      'nav_dashboard',
      PermissionCodes.dashViewPage,
    ]);
    await tester.pumpWidget(
      _app(
        service,
        _router(
          (_) async {},
          gated: const PermissionGate(
            code: PermissionCodes.obViewList,
            child: Scaffold(body: Text('ORDER BOOK')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ORDER BOOK'), findsNothing);
    expect(find.text('No permission'), findsOneWidget);
    expect(find.textContaining('Can open the Order Book list?'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('DASHBOARD'), findsOneWidget);
  });

  testWidgets('PermissionGate: no dashboard permission either — stays on a notice', (
    tester,
  ) async {
    final service = await _serviceWith(const []);
    await tester.pumpWidget(
      _app(
        service,
        _router(
          (_) async {},
          gated: const PermissionGate(
            code: PermissionCodes.obViewList,
            child: Scaffold(body: Text('ORDER BOOK')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('DASHBOARD'), findsNothing);
    expect(find.textContaining('No pages are assigned to your role'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('PermissionGate: denied goes to the first page the role may open', (
    tester,
  ) async {
    // No Dashboard, but the Order Book.
    final service = await _serviceWith([
      'nav_order_book',
      PermissionCodes.obViewList,
    ]);
    await tester.pumpWidget(
      _app(
        service,
        _router(
          (_) async {},
          gated: const PermissionGate(
            code: PermissionCodes.tnaViewList,
            child: Scaffold(body: Text('T&A')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No permission'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('ORDER BOOK LIST'), findsOneWidget);
  });

  testWidgets('PermissionGate: no Dashboard goes to the first page without a popup', (
    tester,
  ) async {
    final service = await _serviceWith([
      'nav_order_book',
      PermissionCodes.obViewList,
    ]);
    await tester.pumpWidget(
      _app(
        service,
        _router(
          (_) async {},
          initialLocation: '/dev/dashboard',
          dashboard: const PermissionGate(
            code: PermissionCodes.dashViewPage,
            child: Scaffold(body: Text('DASHBOARD')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No permission'), findsNothing);
    expect(find.text('DASHBOARD'), findsNothing);
    expect(find.text('ORDER BOOK LIST'), findsOneWidget);
  });

  test('firstAllowedRoute follows sidebar order and both gates', () {
    bool Function(String) holding(Set<String> codes) => codes.contains;

    expect(
      firstAllowedRoute(holding({'nav_dashboard', PermissionCodes.dashViewPage})),
      '/dev/dashboard',
    );
    // Dashboard ticked in the sidebar but its page not permitted: skipped.
    expect(
      firstAllowedRoute(
        holding({
          'nav_dashboard',
          'nav_cost_sheet',
          PermissionCodes.csViewList,
        }),
      ),
      '/dev/cost-sheet',
    );
    // A page permitted but hidden from the role's sidebar: skipped.
    expect(
      firstAllowedRoute(holding({PermissionCodes.dashViewPage})),
      isNull,
    );
    // An entry with no page code needs only its sidebar tick.
    expect(
      firstAllowedRoute(holding({'nav_procurement_dashboard'})),
      '/dev/procurement-dashboard',
    );
  });

  testWidgets('PermissionGate shows the page once a refresh grants the code', (
    tester,
  ) async {
    final service = await _serviceWith(const []);
    await tester.pumpWidget(
      _app(
        service,
        _router(
          (_) async {},
          gated: const PermissionGate(
            code: PermissionCodes.obViewList,
            child: Scaffold(body: Text('ORDER BOOK')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    SharedPreferences.setMockInitialValues({
      'auth_permissions': [PermissionCodes.obViewList],
    });
    await service.load();
    await tester.pumpAndSettle();
    expect(find.text('ORDER BOOK'), findsOneWidget);
  });
}
