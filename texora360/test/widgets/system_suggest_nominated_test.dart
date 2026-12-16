import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/items_groups/system_suggest_suppliers_popup.dart';
import 'package:texora360/services/fetchapi.dart';

// #1853e: the suppliers a nominated line's buyer nominates come first in
// System Suggest Suppliers, tagged "Nominated" wherever they appear; a
// nomination only suggests, so the others can still be invited.

Map<String, Object?> _supplier(int id, String name, {bool nominated = false}) =>
    {
      'supplierId': id,
      'supplierName': name,
      'categories': ['Trims'],
      'nominated': nominated,
    };

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('nominated suppliers are listed first and tagged', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'auth_role': 'Source'});

    final api = FetchApi(
      client: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        if (path != '/uns-pool/4/supplier-suggestions') {
          return http.Response(jsonEncode({}), 404);
        }
        return http.Response(
          jsonEncode({
            'nominated': [_supplier(7, 'Zip Co', nominated: true)],
            'repeat': [],
            'all': {
              'items': [
                _supplier(2, 'Alpha Trims'),
                _supplier(7, 'Zip Co', nominated: true),
              ],
              'page': 1,
              'pageSize': 50,
              'totalCount': 2,
            },
          }),
          200,
        );
      }),
    );

    SupplierInvitationChanges? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showSystemSuggestSuppliersPopup(
                    context,
                    api: api,
                    itemId: 4,
                  ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('NOMINATED SUPPLIERS'), findsOneWidget);
    expect(find.text('ALL SUPPLIER'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('NOMINATED SUPPLIERS')).dy,
      lessThan(tester.getTopLeft(find.text('ALL SUPPLIER')).dy),
    );
    // Zip Co in both sections, tagged in both; Alpha Trims untagged.
    expect(find.text('Zip Co'), findsNWidgets(2));
    expect(find.text('Nominated'), findsNWidgets(2));
    expect(find.text('Alpha Trims'), findsOneWidget);

    // Both the nominated supplier and another one can be picked (a tap on
    // the avatar: the names are selectable text). Rows: Zip Co, Alpha Trims.
    await tester.tap(find.byType(ClipOval).at(0));
    await tester.tap(find.byType(ClipOval).at(1));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(result?.added, unorderedEquals([7, 2]));
  });
}
