// In order to run these tests, you need to add the following dependencies to your pubspec.yaml: mockio and build_runner. Then please run the command to generate the mock classes: flutter pub run build_runner build
import 'package:calculation/calculation.dart'; 
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'api_client_test.mocks.dart';

@GenerateMocks([ApiClient])
void main() {
  group('ApiResponse', () {
    test('stores data, statusCode, and headers', () {
      final response = ApiResponse(
        data: {'ok': true},
        statusCode: 200,
        headers: {'content-type': 'application/json'},
      );

      expect(response.data, {'ok': true});
      expect(response.statusCode, 200);
      expect(response.headers, {'content-type': 'application/json'});
    });

    test('statusCode defaults to null and headers default to empty map', () {
      final response = ApiResponse(data: 'body');

      expect(response.statusCode, isNull);
      expect(response.headers, isEmpty);
    });

    test(
      'header() returns value when stored key already matches lowercase lookup',
      () {
        final response = ApiResponse(
          data: null,
          headers: {'content-type': 'application/json'},
        );

        expect(response.header('content-type'), 'application/json');
        expect(response.header('Content-Type'), 'application/json');
      },
    );

    test('header() returns null when stored key is not already lowercase', () {
      final response = ApiResponse(
        data: null,
        headers: {'Content-Type': 'application/json'},
      );

      expect(response.header('content-type'), isNull);
    });

    test('header() returns null for missing header', () {
      final response = ApiResponse(data: null, headers: {'x-a': '1'});
      expect(response.header('x-b'), isNull);
    });
  });

  group('ApiException', () {
    test('stores message, statusCode, and response', () {
      final exception = ApiException(
        'Not found',
        statusCode: 404,
        response: {'error': 'missing'},
      );

      expect(exception.message, 'Not found');
      expect(exception.statusCode, 404);
      expect(exception.response, {'error': 'missing'});
    });

    test('toString includes statusCode and message', () {
      final exception = ApiException('Unauthorized', statusCode: 401);
      expect(exception.toString(), 'ApiException(401): Unauthorized');
    });

    test('toString handles null statusCode', () {
      final exception = ApiException('Network error');
      expect(exception.toString(), 'ApiException(null): Network error');
    });
  });

  group('ApiClient (mockito)', () {
    late MockApiClient client;

    setUp(() {
      client = MockApiClient();
    });

    test('get() returns the stubbed response', () async {
      final stubbedResponse = ApiResponse(data: 'ok', statusCode: 200);

      when(
        client.get(
          '/items',
          queryParameters: {'page': '1'},
          headers: {'authorization': 'Bearer token'},
        ),
      ).thenAnswer((_) async => stubbedResponse);

      final response = await client.get(
        '/items',
        queryParameters: {'page': '1'},
        headers: {'authorization': 'Bearer token'},
      );

      expect(response.data, 'ok');
      expect(response.statusCode, 200);
      verify(
        client.get(
          '/items',
          queryParameters: {'page': '1'},
          headers: {'authorization': 'Bearer token'},
        ),
      ).called(1);
    });

    test(
      'post() sends the given body and returns the stubbed response',
      () async {
        when(
          client.post(
            '/items',
            data: {'name': 'New item'},
            headers: anyNamed('headers'),
          ),
        ).thenAnswer(
          (_) async => ApiResponse(data: {'id': 1}, statusCode: 201),
        );

        final response = await client.post(
          '/items',
          data: {'name': 'New item'},
        );

        expect(response.statusCode, 201);
        verify(
          client.post(
            '/items',
            data: {'name': 'New item'},
            headers: anyNamed('headers'),
          ),
        ).called(1);
      },
    );

    test(
      'put() sends the given body and returns the stubbed response',
      () async {
        when(
          client.put(
            '/items/1',
            data: {'name': 'Updated'},
            headers: anyNamed('headers'),
          ),
        ).thenAnswer(
          (_) async => ApiResponse(data: {'id': 1, 'name': 'Updated'}),
        );

        final response = await client.put(
          '/items/1',
          data: {'name': 'Updated'},
        );

        expect(response.data, {'id': 1, 'name': 'Updated'});
      },
    );

    test('delete() returns the stubbed response', () async {
      when(
        client.delete('/items/1', headers: anyNamed('headers')),
      ).thenAnswer((_) async => ApiResponse(data: null, statusCode: 204));

      final response = await client.delete('/items/1');

      expect(response.statusCode, 204);
    });

    test('propagates ApiException thrown by the client', () async {
      when(
        client.get(
          any,
          queryParameters: anyNamed('queryParameters'),
          headers: anyNamed('headers'),
        ),
      ).thenThrow(ApiException('Not found', statusCode: 404));

      expect(
        () => client.get('/missing'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.message, 'message', 'Not found'),
        ),
      );
    });

    test('never calls post() when it is not invoked', () {
      verifyNever(
        client.post(any, data: anyNamed('data'), headers: anyNamed('headers')),
      );
    });
  });
}
