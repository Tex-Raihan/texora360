import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora_supplier/portal/pages/bidding/bid_details_page.dart';
import 'package:texora_supplier/supplier_paths.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'auth_role': 'Supplier'});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('renders original item and attachment data from bid details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2560, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = FetchApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/messages')) {
          return http.Response(jsonEncode({'items': []}), 200);
        }
        expect(request.url.path, '/api/v0.1/supplier-portal/bids/7');
        return http.Response(
          jsonEncode({
            'id': 7,
            'bidId': 'BE-0007',
            'buyer': 'Texora Buyer',
            'category': 'Fabric',
            'itemName': 'Cotton twill',
            'quantity': 45.5,
            'unit': 'MTR',
            'deadline': '2026-12-01T12:00:00+06:00',
            'lines': [
              {
                'buyer': 'Texora Buyer',
                'category': 'Fabric',
                'itemName': 'Cotton twill',
                'description': 'Main fabric',
                'unit': 'MTR',
                'spec': [
                  {
                    'key': 'category',
                    'label': 'Category',
                    'value': 'Hanger',
                    'side': 'left',
                  },
                  {
                    'key': 'construction',
                    'label': 'Construction',
                    'value': 'Top Hanger with Sizer',
                    'side': 'left',
                  },
                  {
                    'key': 'consumption',
                    'label': 'Consumption',
                    'value': '0.09',
                    'side': 'right',
                  },
                  {
                    'key': 'wastage',
                    'label': 'Wastage%',
                    'value': '2.00',
                    'side': 'right',
                  },
                ],
              },
              {
                'spec': [
                  {'key': 'texFinish', 'value': 'Mechanical'},
                ],
              },
            ],
            'attachments': [
              {
                'fileName': 'Original tech pack.pdf',
                'fileUrl': 'https://files.example/original-tech-pack.pdf',
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);

    final router = GoRouter(
      initialLocation: '${SupplierPaths.bidDetails}?id=7',
      routes: [
        GoRoute(
          path: SupplierPaths.bidDetails,
          builder: (_, _) =>
              BidDetailsPage(bidId: '7', api: api, enableChat: false),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppStateProvider(),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Category'), findsWidgets);
    expect(find.text('Hanger'), findsOneWidget);
    expect(find.text('Construction'), findsOneWidget);
    expect(find.text('Top Hanger with Sizer'), findsOneWidget);
    expect(find.text('Consumption'), findsOneWidget);
    expect(find.text('0.09'), findsOneWidget);
    expect(find.text('Wastage%'), findsOneWidget);
    expect(find.text('2.00'), findsOneWidget);
    expect(find.text('Original tech pack.pdf'), findsOneWidget);
  });
}
