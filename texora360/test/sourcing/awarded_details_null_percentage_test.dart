import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/pages/dev/awarded_list/awarded_list_details_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/widgets/supplier_detail_popup.dart';

class _Api extends FetchApi {
  @override
  Future<AwardedBidDetail> fetchAwardedBid(int eventId) async =>
      AwardedBidDetail.fromJson({
        'eventId': eventId,
        'bidId': 'BE-0022',
        'status': '6340_bq_approved',
        'statusLabel': 'Approved',
        'approvedPrice': 0.056,
        'suppliers': [
          {
            'rank': 1,
            'supplierId': 1,
            'supplier': 'Rainbow Knit Composite',
            'isApproved': true,
            'bidPrice': 0.056,
            'negotiatedPrice': 0.066,
            'approvedPrice': 0.056,
            'approvedValue': 0,
            'pnl': 0,
            'pnlPercent': null,
          },
        ],
      });
}

void main() {
  testWidgets('zero-budget approval renders table and supplier popup', (
    tester,
  ) async {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(2200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final permissions = PermissionService();
    await permissions.load();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => AwardedListDetailsPage(
            awardId: 'BE-0022',
            eventId: 22,
            api: _Api(),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
          ChangeNotifierProvider<PermissionService>.value(value: permissions),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Rainbow Knit Composite'), findsOneWidget);
    await tester.tap(find.text('Rainbow Knit Composite'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final popup = tester.widget<SupplierDetailPopup>(
      find.byType(SupplierDetailPopup),
    );
    expect(popup.detail.approvedPrice, r'$0.0560');
    expect(popup.detail.variance, r'+$0.0000');
  });
}
