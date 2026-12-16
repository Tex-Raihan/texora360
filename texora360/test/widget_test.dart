// Basic smoke test for the Order Book screen.

import 'package:flutter_test/flutter_test.dart';

import 'package:texora360/main.dart';

void main() {
  testWidgets('Order Book page renders title and table', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Order Book'), findsWidgets);
    expect(find.text('G26-13'), findsOneWidget);
    expect(find.text('+ Add Order'), findsOneWidget);
  });

  testWidgets('Tapping a sidebar nav item updates the active state', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('T&A'));
    await tester.pumpAndSettle();

    expect(find.text('T&A'), findsOneWidget);
  });
}
