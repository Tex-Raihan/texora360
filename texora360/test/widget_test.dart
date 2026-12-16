// Basic smoke test: the app starts and opens the login page.

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/main.dart';
import 'package:texora360/routes/routes.dart';

void main() {
  testWidgets('the app starts and shows the login page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    router.go('/dev/login');
    await tester.pumpWidget(const MyApp());
    // Not pumpAndSettle: the app's live connections keep their own timers.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Welcome Back!'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
}
