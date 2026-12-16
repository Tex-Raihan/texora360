import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/widgets/excel_date_filter.dart';

// Wednesday 18 Nov 2026.
final _today = DateTime(2026, 11, 18);

final _available = [
  DateTime(2026, 10, 30),
  DateTime(2026, 11, 10),
  DateTime(2026, 11, 12),
  DateTime(2026, 11, 15),
  DateTime(2026, 12, 1),
  DateTime(2027, 1, 5),
];

(DateTime, DateTime) _r(DatePeriod p) => p.range(_today);

void main() {
  group('DatePeriod', () {
    test('days, weeks (Sunday to Saturday), months, quarters, years', () {
      expect(_r(DatePeriod.today), (
        DateTime(2026, 11, 18),
        DateTime(2026, 11, 18),
      ));
      expect(_r(DatePeriod.tomorrow), (
        DateTime(2026, 11, 19),
        DateTime(2026, 11, 19),
      ));
      expect(_r(DatePeriod.yesterday), (
        DateTime(2026, 11, 17),
        DateTime(2026, 11, 17),
      ));
      expect(_r(DatePeriod.thisWeek), (
        DateTime(2026, 11, 15),
        DateTime(2026, 11, 21),
      ));
      expect(_r(DatePeriod.lastWeek), (
        DateTime(2026, 11, 8),
        DateTime(2026, 11, 14),
      ));
      expect(_r(DatePeriod.nextWeek), (
        DateTime(2026, 11, 22),
        DateTime(2026, 11, 28),
      ));
      expect(_r(DatePeriod.thisMonth), (
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 30),
      ));
      expect(_r(DatePeriod.nextMonth), (
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 31),
      ));
      expect(_r(DatePeriod.lastMonth), (
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 31),
      ));
      expect(_r(DatePeriod.thisQuarter), (
        DateTime(2026, 10, 1),
        DateTime(2026, 12, 31),
      ));
      expect(_r(DatePeriod.nextQuarter), (
        DateTime(2027, 1, 1),
        DateTime(2027, 3, 31),
      ));
      expect(_r(DatePeriod.lastQuarter), (
        DateTime(2026, 7, 1),
        DateTime(2026, 9, 30),
      ));
      expect(_r(DatePeriod.lastYear), (
        DateTime(2025, 1, 1),
        DateTime(2025, 12, 31),
      ));
      expect(_r(DatePeriod.yearToDate), (
        DateTime(2026, 1, 1),
        DateTime(2026, 11, 18),
      ));
      // A Sunday starts its own week.
      expect(DatePeriod.thisWeek.range(DateTime(2026, 11, 15)), (
        DateTime(2026, 11, 15),
        DateTime(2026, 11, 21),
      ));
    });
  });

  group('ExcelDateFilterValue.toQuery', () {
    String? q(ExcelDateFilterValue v, {bool hasBlanks = true}) =>
        v.toQuery(_available, hasBlanks: hasBlanks, today: _today);

    test('ticked days: runs of the data\'s days become ranges', () {
      expect(
        q(
          ExcelDateFilterValue.days([
            DateTime(2026, 11, 10),
            DateTime(2026, 11, 12),
          ]),
        ),
        '2026-11-10~2026-11-12',
      );
      expect(
        q(
          ExcelDateFilterValue.days([
            DateTime(2026, 11, 10),
            DateTime(2026, 11, 15),
          ]),
        ),
        '2026-11-10,2026-11-15',
      );
      expect(q(ExcelDateFilterValue.days([], blanks: true)), 'blank');
      // Everything ticked is no filter at all.
      expect(q(ExcelDateFilterValue.days(_available, blanks: true)), isNull);
      expect(
        q(ExcelDateFilterValue.days(_available), hasBlanks: false),
        isNull,
      );
      // ...but leaving out (Blanks) is one.
      expect(q(ExcelDateFilterValue.days(_available)), '2026-10-30~2027-01-05');
    });

    test('rules resolve against the data\'s days', () {
      expect(
        q(ExcelDateFilterValue.rule(const PeriodRule(DatePeriod.thisMonth))),
        '2026-11-10~2026-11-15',
      );
      expect(
        q(ExcelDateFilterValue.rule(const PeriodRule(DatePeriod.today))),
        'none',
      );
      expect(q(ExcelDateFilterValue.rule(const MonthRule(1))), '2027-01-05');
      expect(
        q(ExcelDateFilterValue.rule(const QuarterRule(4))),
        '2026-10-30~2026-12-01',
      );
      expect(
        q(
          ExcelDateFilterValue.rule(
            CustomRule(
              DateCondition(DateOperator.before, DateTime(2026, 11, 12)),
            ),
          ),
        ),
        '2026-10-30~2026-11-10',
      );
      // Between = after-or-equal AND before-or-equal.
      expect(
        q(
          ExcelDateFilterValue.rule(
            CustomRule(
              DateCondition(DateOperator.afterOrEqual, DateTime(2026, 11, 11)),
              second: DateCondition(
                DateOperator.beforeOrEqual,
                DateTime(2026, 12, 1),
              ),
            ),
          ),
        ),
        '2026-11-12~2026-12-01',
      );
      // "does not equal" keeps blanks, as in Excel.
      expect(
        q(
          ExcelDateFilterValue.rule(
            CustomRule(
              DateCondition(DateOperator.notEquals, DateTime(2026, 11, 12)),
            ),
          ),
        ),
        '2026-10-30~2026-11-10,2026-11-15~2027-01-05,blank',
      );
      // Or keeps either; And of two that can't both hold keeps nothing.
      expect(
        q(
          ExcelDateFilterValue.rule(
            CustomRule(
              DateCondition(DateOperator.equals, DateTime(2026, 10, 30)),
              second: DateCondition(DateOperator.after, DateTime(2026, 12, 31)),
              and: false,
            ),
          ),
        ),
        '2026-10-30,2027-01-05',
      );
      expect(
        q(
          ExcelDateFilterValue.rule(
            CustomRule(
              DateCondition(DateOperator.before, DateTime(2026, 11, 1)),
              second: DateCondition(DateOperator.after, DateTime(2026, 12, 1)),
            ),
          ),
        ),
        'none',
      );
    });

    test('labels', () {
      expect(
        ExcelDateFilterValue.rule(
          const PeriodRule(DatePeriod.thisMonth),
        ).label(_available),
        'This Month',
      );
      expect(
        ExcelDateFilterValue.days([DateTime(2026, 11, 10)]).label(_available),
        '10 Nov 2026',
      );
      expect(
        ExcelDateFilterValue.days([
          DateTime(2026, 11, 10),
          DateTime(2026, 11, 12),
        ], blanks: true).label(_available),
        '3 dates',
      );
      expect(
        ExcelDateFilterValue.rule(
          CustomRule(
            DateCondition(DateOperator.afterOrEqual, DateTime(2026, 11, 1)),
            second: DateCondition(
              DateOperator.beforeOrEqual,
              DateTime(2026, 11, 30),
            ),
          ),
        ).label(_available),
        '1 Nov 2026 – 30 Nov 2026',
      );
    });
  });

  group('ExcelDateFilterPanel', () {
    late ExcelDateFilterValue? applied;
    late bool didApply;
    CustomRule? custom;

    Future<void> pump(
      WidgetTester tester, {
      ExcelDateFilterValue? value,
    }) async {
      applied = null;
      didApply = false;
      custom = null;
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ExcelDateFilterPanel(
                available: _available,
                hasBlanks: true,
                value: value,
                today: _today,
                onApply: (v) {
                  didApply = true;
                  applied = v;
                },
                onCancel: () {},
                onCustom: (r) => custom = r,
              ),
            ),
          ),
        ),
      );
    }

    bool? checkbox(WidgetTester tester, String key) => tester
        .widget<Checkbox>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Checkbox),
          ),
        )
        .value;

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<void> ok(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('dateFilterOk')));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'everything ticked by default; OK with everything clears the filter',
      (tester) async {
        await pump(tester);
        expect(checkbox(tester, 'selectAll'), isTrue);
        expect(checkbox(tester, 'year-2026'), isTrue);
        expect(checkbox(tester, 'blanks'), isTrue);
        await ok(tester);
        expect(didApply, isTrue);
        expect(applied, isNull);
      },
    );

    testWidgets('tristate parents; unticking a year, a day, blanks', (
      tester,
    ) async {
      await pump(tester);
      await tap(tester, 'year-2027');
      expect(checkbox(tester, 'year-2027'), isFalse);
      expect(checkbox(tester, 'selectAll'), isNull);

      // Open 2026 > November and untick the 12th.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('year-2026')),
          matching: find.byIcon(Icons.add),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('month-2026-11')),
          matching: find.byIcon(Icons.add),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'day-2026-11-12');
      expect(checkbox(tester, 'month-2026-11'), isNull);
      expect(checkbox(tester, 'year-2026'), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('blanks')));
      await tester.pumpAndSettle();
      await tap(tester, 'blanks');

      await ok(tester);
      expect(applied!.rule, isNull);
      expect(applied!.blanks, isFalse);
      expect(applied!.days, {
        DateTime(2026, 10, 30),
        DateTime(2026, 11, 10),
        DateTime(2026, 11, 15),
        DateTime(2026, 12, 1),
      });
    });

    testWidgets('nothing ticked: OK is disabled', (tester) async {
      await pump(tester);
      await tap(tester, 'selectAll');
      expect(checkbox(tester, 'selectAll'), isFalse);
      final okButton = tester.widget<FilledButton>(
        find.byKey(const ValueKey('dateFilterOk')),
      );
      expect(okButton.onPressed, isNull);
    });

    testWidgets(
      'search by month name ticks the results; add to current selection',
      (tester) async {
        await pump(
          tester,
          value: ExcelDateFilterValue.days([DateTime(2026, 10, 30)]),
        );
        await tester.enterText(
          find.byKey(const ValueKey('dateFilterSearch')),
          'dec',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('selectAllResults')), findsOneWidget);
        expect(find.byKey(const ValueKey('day-2026-12-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('year-2027')), findsNothing);
        expect(checkbox(tester, 'day-2026-12-1'), isTrue);

        await ok(tester);
        expect(applied!.days, {DateTime(2026, 12, 1)});

        await pump(
          tester,
          value: ExcelDateFilterValue.days([DateTime(2026, 10, 30)]),
        );
        await tester.enterText(
          find.byKey(const ValueKey('dateFilterSearch')),
          'dec',
        );
        await tester.pumpAndSettle();
        await tap(tester, 'addCurrent');
        await ok(tester);
        expect(applied!.days, {DateTime(2026, 10, 30), DateTime(2026, 12, 1)});
      },
    );

    testWidgets('Date Filters menu: a period applies at once and is ticked', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Date Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This Month'));
      await tester.pumpAndSettle();
      expect(applied!.rule, const PeriodRule(DatePeriod.thisMonth));

      await pump(
        tester,
        value: ExcelDateFilterValue.rule(
          const PeriodRule(DatePeriod.thisMonth),
        ),
      );
      await tester.tap(find.text('Date Filters'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.widgetWithText(MenuItemButton, 'This Month'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
    });

    testWidgets('All Dates in the Period and Between... (the custom dialog)', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Date Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Dates in the Period'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quarter 4'));
      await tester.pumpAndSettle();
      expect(applied!.rule, const QuarterRule(4));

      await pump(tester);
      await tester.tap(find.text('Date Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Between...'));
      await tester.pumpAndSettle();
      expect(custom, isNotNull);
      expect(custom!.first.op, DateOperator.afterOrEqual);
      expect(custom!.second!.op, DateOperator.beforeOrEqual);
      expect(custom!.and, isTrue);
    });
  });

  testWidgets('Custom AutoFilter: Or, then OK', (tester) async {
    CustomRule? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<CustomRule>(
                context: context,
                builder: (_) => CustomDateFilterDialog(
                  initial: CustomRule(
                    DateCondition(DateOperator.equals, DateTime(2026, 11, 10)),
                    second: DateCondition(
                      DateOperator.equals,
                      DateTime(2026, 12, 1),
                    ),
                  ),
                  available: _available,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Custom AutoFilter'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('or')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('customOk')));
    await tester.pumpAndSettle();
    expect(
      result,
      CustomRule(
        DateCondition(DateOperator.equals, DateTime(2026, 11, 10)),
        second: DateCondition(DateOperator.equals, DateTime(2026, 12, 1)),
        and: false,
      ),
    );
  });

  testWidgets('the button shows the filter and opens the panel', (
    tester,
  ) async {
    ExcelDateFilterValue? value = ExcelDateFilterValue.rule(
      const PeriodRule(DatePeriod.thisMonth),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ExcelDateFilterButton(
              available: _available,
              hasBlanks: false,
              value: value,
              today: _today,
              onChanged: (v) => setState(() => value = v),
              builder: (context, label, active, onPressed) =>
                  TextButton(onPressed: onPressed, child: Text(label)),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Date: This Month'), findsOneWidget);
    await tester.tap(find.text('Date: This Month'));
    await tester.pumpAndSettle();
    expect(find.byType(ExcelDateFilterPanel), findsOneWidget);
    await tester.tap(find.text('Clear Filter From "Date"'));
    await tester.pumpAndSettle();
    expect(find.byType(ExcelDateFilterPanel), findsNothing);
    expect(find.text('Select date'), findsOneWidget);
  });
}
