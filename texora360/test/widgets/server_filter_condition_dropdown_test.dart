import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/widgets/server_table/server_filter_popup.dart';

// The condition dropdown and date picker push routes from inside the
// filter popup. When the popup was a manual OverlayEntry those routes
// opened underneath it, so picking a condition did nothing.
void main() {
  testWidgets('date condition dropdown opens above the filter popup', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: ServerColumnFilterButton(
              column: 'createdAt',
              filter: null,
              sorted: false,
              loadValues: (_) async => const ColumnValues(
                column: 'createdAt',
                type: 'date',
                values: [ValueCount(value: '2026-10-20', count: 2)],
                truncated: false,
              ),
              onSort: (_) {},
              onApply: (_) {},
              onClear: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.filter_list_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Date filter'), findsOneWidget);

    await tester.tap(find.text('No condition'));
    await tester.pumpAndSettle();
    // The menu is a route above the popup: its item is hit-testable.
    await tester.tap(find.text('Between').last);
    await tester.pumpAndSettle();

    expect(find.text('Date filter'), findsOneWidget, reason: 'popup stays open');
    expect(find.text('From (YYYY-MM-DD)'), findsOneWidget);
    expect(find.text('To (YYYY-MM-DD)'), findsOneWidget);
  });
}
