import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/widgets/factory_approval_warning.dart';

// #1854: an order form warns when the factory picked isn't one the buyer
// approves for the brand; it checks again whenever the factory changes,
// and shows nothing when the factory is approved or nothing is picked.

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('warns for an unapproved factory, clears for an approved one', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'auth_role': 'Merchandiser'});
    final asked = <Uri>[];
    final api = FetchApi(
      client: MockClient((req) async {
        asked.add(req.url);
        final factory = req.url.queryParameters['factory'];
        return http.Response(
          jsonEncode(
            factory == 'F3'
                ? {
                    'status': 'not_approved',
                    'factory': 'F3',
                    'brand': 'Kids',
                    'warning':
                        "F3 is not on the buyer's approved factories for "
                        'Kids. Approved: F1.',
                    'approvedFactories': ['F1'],
                  }
                : {'status': 'approved', 'factory': factory},
          ),
          200,
        );
      }),
    );

    Future<void> pump(String? factory) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FactoryApprovalWarning(
              api: api,
              buyerId: 2,
              factory: factory,
              brand: 'Kids',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump('F3');
    expect(
      find.text(
        "F3 is not on the buyer's approved factories for Kids. "
        'Approved: F1.',
      ),
      findsOneWidget,
    );
    expect(asked.single.path, endsWith('/buyers/2/factory-approval'));
    expect(asked.single.queryParameters, {'factory': 'F3', 'brand': 'Kids'});

    await pump('F1');
    expect(
      find.byKey(const ValueKey('factory-approval-warning')),
      findsNothing,
    );
    expect(asked, hasLength(2));

    // No factory picked: nothing asked, nothing shown.
    await pump(null);
    expect(
      find.byKey(const ValueKey('factory-approval-warning')),
      findsNothing,
    );
    expect(asked, hasLength(2));
  });
}
