import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/merchandiser/pending_mat_info_query_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

void main() {
  testWidgets('answers Sourcing queries and closes the line after the last', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Map<String, Object?> comment(
      int id,
      String message, {
      String title = '',
      int? parentId,
    }) => {
      'id': id,
      'entityType': 'item',
      'entityId': 7,
      'action': 'comment',
      'message': message,
      'commentTitle': title,
      'parentId': parentId,
      'actorName': 'Sam Source',
      'createdAt': '2026-01-11T07:00:00Z',
    };

    final rows = [
      comment(1, 'What width?', title: 'Cuttable Width (Inch)'),
      comment(2, 'Which dye?', title: 'Dye Type'),
    ];
    var confirmed = 0;

    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

    final api = FetchApi(
      client: MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/uns-pool/7/status')) {
          return json({
            'itemId': 7,
            'csNumber': 'G26-7',
            'usn': 'F7-AAAA',
            'fields': [
              {'key': 'compositions', 'label': 'Fiber Composition'},
            ],
          });
        }
        if (path.endsWith('/items/7/activities')) {
          return json({
            'items': [
              for (final row in rows.reversed)
                if (row['parentId'] == null)
                  {
                    ...row,
                    'replies': [
                      for (final r in rows)
                        if (r['parentId'] == row['id']) r,
                    ],
                  },
            ],
          });
        }
        if (path.endsWith('/activities/item/7/comments')) {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          final row = comment(
            rows.length + 1,
            body['message'] as String,
            parentId: body['parentId'] as int,
          );
          rows.add(row);
          return json(row, 201);
        }
        if (path.endsWith('/uns-verifications/7/verify')) {
          confirmed++;
          return json({'itemId': 7});
        }
        return json({'error': 'unexpected $path'}, 404);
      }),
    );

    const path = '/dev/merchandiser/pending-mat-info/query';
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: path,
            routes: [
              GoRoute(
                path: path,
                builder: (_, _) => PendingMatInfoQueryPage(itemId: 7, api: api),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Q 1. Cuttable Width (Inch)'), findsOneWidget);
    expect(find.text('Q 2. Dye Type'), findsOneWidget);
    expect(find.text('Fiber Composition'), findsOneWidget);

    Future<void> answer(int id, String text) async {
      final field = find.byKey(ValueKey('mat-answer-$id'));
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      final send = find.byKey(ValueKey('mat-send-$id'));
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
    }

    // The first query is already open.
    await answer(1, '58 inch');
    expect(find.text('58 inch'), findsOneWidget);
    expect(confirmed, 0, reason: 'one query is still unanswered');

    await tester.ensureVisible(find.text('Q 2. Dye Type'));
    await tester.tap(find.text('Q 2. Dye Type'));
    await tester.pumpAndSettle();
    await answer(2, 'Reactive');
    expect(confirmed, 1);
  });
}
