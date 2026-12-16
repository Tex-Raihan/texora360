import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/services/fetchapi.dart';

/// FetchApi.autoExtractPoSheet starts a job and polls it, so a slow Gemini
/// read never keeps one request open long enough for the server's proxy
/// to time it out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  http.Response json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  test('starts a job, polls past a proxy hiccup, returns the result', () async {
    final calls = <String>[];
    var polls = 0;
    final api = FetchApi(
      client: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.method == 'POST') {
          expect(request.url.path, '/api/v0.1/orderbook/auto-extract/jobs');
          return json(202, {'jobId': 'abc'});
        }
        expect(request.url.path, '/api/v0.1/orderbook/auto-extract/jobs/abc');
        polls++;
        return switch (polls) {
          1 => json(200, {'status': 'running'}),
          // A proxy's HTML error page mid-way is retried, not fatal.
          2 => http.Response('<html>504 Gateway Time-out</html>', 504),
          _ => json(200, {
            'status': 'done',
            'result': {
              'buyerName': 'NEXT',
              'buyerMatch': 'match',
              'sizes': ['26 XS', '28 XS'],
              'colours': ['BLACK'],
              'purchaseOrders': [],
              'duplicates': [],
            },
          }),
        };
      }),
    );

    final result = await api.autoExtractPoSheet(utf8.encode('a,b'), 'po.csv');

    expect(result.buyerName, 'NEXT');
    expect(result.sizes, ['26 XS', '28 XS']);
    expect(polls, 3);
    expect(calls.first, 'POST /api/v0.1/orderbook/auto-extract/jobs');
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a failed job surfaces the server message', () async {
    final api = FetchApi(
      client: MockClient((request) async {
        if (request.method == 'POST') return json(202, {'jobId': 'abc'});
        return json(200, {
          'status': 'failed',
          'error': {
            'code': 'auto_extract_failed',
            'message': 'could not read the PO sheet',
          },
        });
      }),
    );

    await expectLater(
      api.autoExtractPoSheet(utf8.encode('a,b'), 'po.csv'),
      throwsA(
        isA<OrderBookApiException>().having(
          (e) => e.message,
          'message',
          'could not read the PO sheet',
        ),
      ),
    );
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a non-JSON error on start becomes a readable message', () async {
    final api = FetchApi(
      client: MockClient(
        (_) async =>
            http.Response('<html>413 Request Entity Too Large</html>', 413),
      ),
    );

    await expectLater(
      api.autoExtractPoSheet(utf8.encode('a,b'), 'po.csv'),
      throwsA(
        isA<OrderBookApiException>().having(
          (e) => e.message,
          'message',
          'The file is too large for the server',
        ),
      ),
    );
  });
}
