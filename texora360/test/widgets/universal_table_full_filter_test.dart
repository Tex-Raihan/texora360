import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

class _Row {
  const _Row(this.name);

  final String name;
}

void main() {
  testWidgets('column filters include and show rows from every page', (
    tester,
  ) async {
    const firstPage = [_Row('Alpha')];
    const allRows = [_Row('Alpha'), _Row('Beta'), _Row('Gamma')];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UniversalTableWidget<_Row>(
            pageKey: 'full_filter_widget_test',
            rows: firstPage,
            allRows: allRows,
            columns: const [
              UniversalListColumn<_Row>(
                label: 'Name',
                valueOf: _nameOf,
                hasFilter: true,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Gamma'), findsNothing);

    await tester.tap(find.byIcon(Icons.filter_list_rounded));
    await tester.pumpAndSettle();

    expect(find.text('3 values'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Gamma');
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Gamma'), findsOneWidget);
  });
}

String _nameOf(_Row row) => row.name;
