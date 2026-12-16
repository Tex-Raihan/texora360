import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/Buyer_list/buyer_nomination_changes_section.dart';
import 'package:texora360/services/fetchapi.dart';

// #1918: the buyer profile lists the bids and PIs a nomination change
// flagged (each cleared by marking it reviewed) and the change history.

const _change = {
  'id': 3,
  'nominationId': 11,
  'action': 'changed',
  'via': 'buyer',
  'oldSupplierName': 'Zip Co',
  'oldItemCategory': 'Zipper',
  'newSupplierName': 'Any Co',
  'newItemCategory': 'Zipper',
  'changedByName': 'Mina',
  'changedByRole': 'Merchandiser',
  'effectiveDate': '2026-12-13',
};

Map<String, Object?> _flag(int id, String kind, {bool reviewed = false}) => {
  'id': id,
  'createdAt': '2026-12-13T10:00:00Z',
  'changeId': 3,
  'kind': kind,
  if (kind == 'bid') 'bidCode': 'BID-$id',
  if (kind == 'pi') 'piNumber': 'PI-$id',
  'itemId': 5,
  'usn': 'T-1',
  'itemName': 'Zip',
  'csNumber': 'G26-1',
  'reviewedAt': reviewed ? '2026-12-13T11:00:00Z' : null,
  'reviewedByName': reviewed ? 'Mina' : '',
  'reviewNote': reviewed ? 'moved to Any Co' : '',
  'change': _change,
};

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('lists flags and history; marking a flag reviewed clears it', (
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
    SharedPreferences.setMockInitialValues({'auth_role': 'Source'});

    final reviews = <http.Request>[];
    final api = FetchApi(
      client: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        return switch ((req.method, path)) {
          ('GET', '/buyers/2/nomination-reviews') => http.Response(
            jsonEncode([_flag(8, 'bid'), _flag(7, 'pi')]),
            200,
          ),
          ('GET', '/buyers/2/nomination-changes') => http.Response(
            jsonEncode([
              _change,
              {
                'id': 1,
                'action': 'added',
                'via': 'supplier',
                'newSupplierName': 'Zip Co',
                'newItemCategory': 'Zipper',
                'changedByName': 'Sara',
                'effectiveDate': '2026-12-01',
              },
            ]),
            200,
          ),
          ('POST', '/buyers/2/nomination-reviews/8/review') => () {
            reviews.add(req);
            return http.Response(
              jsonEncode(_flag(8, 'bid', reviewed: true)),
              200,
            );
          }(),
          _ => http.Response(jsonEncode({}), 404),
        };
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BuyerNominationChangesSection(buyerId: 2, api: api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Needs review (2 open)'), findsOneWidget);
    expect(find.text('BID-8'), findsOneWidget);
    expect(find.text('PI-7'), findsOneWidget);
    expect(find.text('Zipper: Zip Co → Any Co'), findsNWidgets(2));
    // History: the change, and the row added from the supplier page.
    expect(find.text('Zip Co → Any Co'), findsOneWidget);
    expect(find.text('Mina (Merchandiser), buyer profile'), findsOneWidget);
    expect(find.text('Sara, supplier page'), findsOneWidget);
    expect(find.text('2026-12-01'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nomination-review-8')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('nomination-review-note')),
      ' moved to Any Co ',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Mark reviewed'));
    await tester.pumpAndSettle();

    expect(reviews, hasLength(1));
    expect(jsonDecode(reviews.single.body), {'note': 'moved to Any Co'});
    expect(find.text('Needs review (1 open)'), findsOneWidget);
    expect(
      find.textContaining('Reviewed by Mina on 2026-12-13: moved to Any Co'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('nomination-review-8')), findsNothing);
    expect(find.byKey(const ValueKey('nomination-review-7')), findsOneWidget);
  });
}
