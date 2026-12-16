import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/dashboard/dashboard_page.dart';
import 'package:texora360/services/fetchapi.dart';

/// One activity feed row, as backend2's ActivitySummaryDTO sends it.
Map<String, Object?> _row({
  required int id,
  required String action,
  required String message,
  String commentTitle = '',
  String entityType = 'item',
  String actorName = 'Sadia',
  String actorGroupRole = 'Source',
  String entityLabel = 'F29-PHUSBM2R',
}) => {
  'id': id,
  'entityType': entityType,
  'entityId': 1,
  'entityLabel': entityLabel,
  'action': action,
  'status': 'success',
  'message': message,
  if (commentTitle.isNotEmpty) 'commentTitle': commentTitle,
  'actorName': actorName,
  'actorGroupRole': actorGroupRole,
  'createdAt': '2026-01-11T06:22:00Z',
  'costSheetId': 1,
  'orderBookId': 55,
  'replyCount': 0,
};

FetchApi _api(List<Map<String, Object?>> feed) => FetchApi(
  client: MockClient((req) async {
    if (req.url.path.endsWith('/activities')) {
      return http.Response(
        jsonEncode({
          'items': feed,
          'page': 1,
          'pageSize': 6,
          'totalCount': feed.length,
        }),
        200,
      );
    }
    return http.Response('{"error":{"message":"unexpected"}}', 404);
  }),
);

/// The Recent Activity card on its own, inside a router (its rows link to
/// the cost sheet page) — the whole dashboard is far too heavy to lay out
/// in a widget test.
Future<void> _pump(WidgetTester tester, FetchApi api) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp.router(
      routerConfig: GoRouter(
        initialLocation: '/dev/dashboard',
        routes: [
          GoRoute(
            path: '/dev/dashboard',
            builder: (_, _) => Scaffold(
              body: SizedBox(
                width: 700,
                height: 420,
                child: RecentActivityCard(api: api),
              ),
            ),
          ),
          GoRoute(
            path: '/dev/cost-sheet/details',
            builder: (_, _) => const Text('Cost sheet'),
          ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  // The card shows a conversation preview for now; its activity rows are
  // commented out in RecentActivityCard.build until they come back.
  group('Dashboard Recent Activity', skip: 'activity rows are switched off', () {
    testWidgets('a query on the merchandiser\'s cost sheet is named as one', (
      tester,
    ) async {
      final api = _api([
        _row(
          id: 1,
          action: 'comment',
          message: 'Which dye house?',
          commentTitle: 'Dye Type',
        ),
      ]);
      addTearDown(api.close);
      await _pump(tester, api);

      // The row says what was asked about, so the merchandiser can tell a
      // query needing an answer from an ordinary comment.
      expect(find.textContaining('query on Dye Type.'), findsOneWidget);
      expect(find.textContaining('Sadia (Source)'), findsOneWidget);
    });

    testWidgets('a plain comment still reads as a comment', (tester) async {
      final api = _api([
        _row(id: 2, action: 'comment', message: 'Chasing the PI'),
      ]);
      addTearDown(api.close);
      await _pump(tester, api);

      expect(find.textContaining('comment.'), findsOneWidget);
      expect(find.textContaining('query on'), findsNothing);
    });

    testWidgets('an edit is unaffected', (tester) async {
      final api = _api([
        _row(
          id: 3,
          action: 'update',
          message: 'Changed Price',
          entityType: 'costsheet',
        ),
      ]);
      addTearDown(api.close);
      await _pump(tester, api);

      expect(find.textContaining('update cost sheet.'), findsOneWidget);
      expect(find.textContaining('query on'), findsNothing);
    });
  });
}
