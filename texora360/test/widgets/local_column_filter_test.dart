import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/widgets/filter_widget.dart';

// Tables that hold their rows in memory open the same Excel-style popup as
// the server-filtered lists; LocalColumnValues works out its value list and
// turns what it applies back into the set of values the table keeps.
void main() {
  group('LocalColumnValues', () {
    test('a date column is offered by day and filters with conditions', () {
      final local = LocalColumnValues([
        '20 Oct, 2026',
        '27 Oct, 2026',
        '09 Nov, 2026',
        '',
      ]);
      expect(local.type, 'date');
      expect(
        [
          for (final v in local.columnValues.values)
            v.blank ? '(blank)' : v.value,
        ],
        ['2026-10-20', '2026-10-27', '2026-11-09', '(blank)'],
      );

      expect(
        local.keep(
          ListFilter.condition('value', ListFilterOp.gt, '2026-10-20'),
        ),
        {'27 Oct, 2026', '09 Nov, 2026'},
      );
      expect(
        local.keep(
          const ListFilter.between(
            'value',
            from: '2026-10-21',
            to: '2026-11-09',
          ),
        ),
        {'27 Oct, 2026', '09 Nov, 2026'},
      );
      expect(
        local.keep(
          const ListFilter.values('value', ['2026-10-20'], blanks: true),
        ),
        {'20 Oct, 2026', ''},
      );
      expect(local.keep(null), {
        '20 Oct, 2026',
        '27 Oct, 2026',
        '09 Nov, 2026',
        '',
      });
    });

    test('a number column filters with Greater than / Less than', () {
      final local = LocalColumnValues([
        '1,400 PCs',
        '2,000 PCs',
        '870 PCs',
        '—',
      ]);
      expect(local.type, 'number');
      expect(local.keep(ListFilter.condition('value', ListFilterOp.lt, 1500)), {
        '1,400 PCs',
        '870 PCs',
      });
    });

    test('text stays text, and the kept set maps back to the popup', () {
      final local = LocalColumnValues(['Esrat', 'NEXT', '400_cs_ceo_approved']);
      expect(local.type, 'text');
      final f = local.filterFor({'Esrat'});
      expect(f.values, ['Esrat']);
      expect(local.keep(f), {'Esrat'});
    });
  });

  testWidgets('ColumnFilterButton applies a date condition as kept values', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Set<String>? applied;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: ColumnFilterButton(
              values: const ['20 Oct, 2026', '27 Oct, 2026', '09 Nov, 2026'],
              selected: null,
              active: false,
              onSort: (_) {},
              onApply: (v) => applied = v,
              onClear: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(ColumnFilterButton));
    await tester.pumpAndSettle();
    expect(find.text('Date filter'), findsOneWidget);
    expect(find.text('Sort oldest to newest'), findsOneWidget);

    await tester.tap(find.text('No condition'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('After').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2026-10-25');
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(applied, {'27 Oct, 2026', '09 Nov, 2026'});
  });
}
