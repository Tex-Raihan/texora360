import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/buyer/buyer.dart';
import 'package:texora360/model/client/client.dart';
import 'package:texora360/pages/dev/Buyer_list/add_buyer_new_page.dart';
import 'package:texora360/services/fetchapi.dart';

// Editing a buyer: GET /buyers/:id now sends `documents` as a list of rows
// (it used to crash Buyer.fromJson), and the new form loads the saved buyer
// and saves it back with a PUT that keeps row ids and the fields the form
// doesn't show (contact roles, payer, brand code, ...).

final _saved = <String, dynamic>{
  'id': 7,
  'version': 4,
  'status': '11_buyer_add',
  'buyerName': 'Nordic Wear',
  'clientLegalName': 'Nordic Wear AB',
  'country': 'Sweden',
  'payerBuyerId': 9,
  'billToBuyerId': 9,
  'brands': [
    {'id': 31, 'brandName': 'NW Kids', 'brandCode': 'BY-0002-01'},
  ],
  'contacts': [
    {
      'id': 41,
      'contactName': 'Ana',
      'email': 'ana@nw.test',
      'roles': ['PO', 'AccountsPayable'],
      'isPrimary': true,
    },
  ],
  'documents': [
    {
      'id': 51,
      'docType': 'Manual',
      'title': 'QA manual',
      'issueDate': '2026-11-01T00:00:00Z',
      'fileUrl':
          'https://files.test/1700000000_'
          '0f8fad5b-d9cb-469f-a165-70867728950e_qa.pdf',
      'shareWithSuppliers': true,
    },
  ],
  'currencies': [
    {'id': 61, 'currency': 'EUR', 'factoryId': 3, 'fxRate': 1.08},
  ],
  'otherCharges': [
    {'id': 71, 'chargeType': 'Freight', 'rate': 2.5, 'currency': 'USD'},
  ],
  'nominatedItems': [
    {
      'id': 81,
      'itemCategory': 'Zipper',
      'nominatedSupplierId': 1,
      'supplierName': 'Zip Co',
      'verificationStatus': 'verified',
    },
  ],
};

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  test('Buyer.fromJson takes documents as a list of rows', () {
    final buyer = Buyer.fromJson(_saved);
    expect(buyer.buyerName, 'Nordic Wear');
    expect(buyer.documents.agreementUrl, '');
  });

  test('updateClient PUTs the buyer with its version', () async {
    SharedPreferences.setMockInitialValues({});
    late http.Request sent;
    final api = FetchApi(
      client: MockClient((req) async {
        sent = req;
        return http.Response(jsonEncode(_saved), 200);
      }),
    );
    final saved = await api.updateClient(Client().fromJson(_saved));
    expect(sent.method, 'PUT');
    expect(sent.url.path, '/api/v0.1/buyers/7');
    expect(sent.headers['If-Match'], '4');
    expect(saved.id, 7);
  });

  testWidgets('the form loads the saved buyer and builds the update on it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);
    SharedPreferences.setMockInitialValues({});

    final key = GlobalKey<AddBuyerNewPageState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AddBuyerNewPage(
              key: key,
              initialClient: Client().fromJson(_saved),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Sections show the saved values.
    expect(find.text('Nordic Wear'), findsWidgets);
    expect(find.text('ana@nw.test'), findsOneWidget);
    expect(find.text('2.5'), findsOneWidget);
    expect(find.text('qa.pdf'), findsOneWidget);

    await tester.enterText(find.text('ana@nw.test'), 'ana@nordic.test');

    final client = key.currentState!.buildClient(status: '11_buyer_add');
    expect(client.id, 7);
    expect(client.version, 4);
    expect(client.buyerName, 'Nordic Wear');
    expect(client.payerBuyerId, 9);
    expect(client.billToBuyerId, 9);

    final contact = client.contacts.single;
    expect(contact.id, 41);
    expect(contact.email, 'ana@nordic.test');
    expect(contact.roles, ['PO', 'AccountsPayable']);
    expect(contact.isPrimary, isTrue);

    final brand = client.brands.single;
    expect((brand.id, brand.brandCode), (31, 'BY-0002-01'));

    final doc = client.documents.single;
    expect((doc.id, doc.title), (51, 'QA manual'));
    expect(doc.shareWithSuppliers, isTrue);
    expect(doc.issueDate, startsWith('2026-11-01'));

    final currency = client.currencies.single;
    expect((currency.id, currency.factoryId, currency.fxRate), (61, 3, 1.08));
    expect(client.otherCharges.single.rate, 2.5);

    final nomination = client.nominatedItems.single;
    expect(nomination.id, 81);
    expect(nomination.nominatedSupplierId, 1);
    expect(nomination.verificationStatus, 'verified');

    // Empty grids keep their blank starter row, still without an id.
    expect(client.bankInfo.single.id, 0);
  });
}
