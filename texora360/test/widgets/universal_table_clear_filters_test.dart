import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// B2 in Filter_Issues_and_Fixes.docx: a page's "Clear filters" clears the
// table's column filters too, and active filters show as chips above the
// table, each removable, with "Clear all".

class _Row {
  const _Row(this.name, this.group);

  final String name;
  final String group;
}

String _nameOf(_Row r) => r.name;
String _groupOf(_Row r) => r.group;

const _rows = [
  _Row('Alpha', 'A'),
  _Row('Beta', 'B'),
  _Row('Gamma', 'A'),
  _Row('Delta', ''),
];

Future<void> _pump(WidgetTester tester, String pageKey) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: UniversalTableWidget<_Row>(
          pageKey: pageKey,
          rows: _rows,
          columns: const [
            UniversalListColumn<_Row>(
              label: 'Name',
              valueOf: _nameOf,
              hasFilter: true,
            ),
            UniversalListColumn<_Row>(
              label: 'Group',
              valueOf: _groupOf,
              hasFilter: true,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'active filters show as chips; ✕ removes one, Clear all every one',
    (tester) async {
      const key = 'clear_filters_test_chips';
      TableFilterStore.setFilters(key, {
        0: {'Alpha', 'Gamma', 'Delta'},
        1: {'A', ''},
      });
      TableFilterStore.setSort(key, 0, true);
      addTearDown(() => TableFilterStore.clearTable(key));
      await _pump(tester, key);

      expect(find.text('Name: Alpha, Delta +1'), findsOneWidget);
      expect(find.text('Group: (Blanks), A'), findsOneWidget);
      expect(find.text('Beta'), findsNothing);

      // ✕ on the Group chip: only that filter goes.
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(InputChip, 'Group: (Blanks), A'),
          matching: find.byTooltip('Remove filter'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Group:'), findsNothing);
      expect(find.text('Name: Alpha, Delta +1'), findsOneWidget);
      expect(TableFilterStore.getFilters(key).keys, [0]);

      // Clear all: no filter, no sort, every row, no chip bar.
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
      expect(find.text('Clear all'), findsNothing);
      for (final name in ['Alpha', 'Beta', 'Gamma', 'Delta']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(TableFilterStore.getFilters(key), isEmpty);
      expect(TableFilterStore.getSort(key).columnIndex, isNull);
    },
  );

  testWidgets("the page's Clear filters resets the table on screen", (
    tester,
  ) async {
    const key = 'clear_filters_test_page';
    TableFilterStore.setFilters(key, {
      1: {'B'},
    });
    addTearDown(() => TableFilterStore.clearTable(key));
    await _pump(tester, key);
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Group: B'), findsOneWidget);

    TableFilterStore.clearTable(key);
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.byType(InputChip), findsNothing);
  });

  test('a menu change forgets every table\'s filters and sort', () {
    TableFilterStore.setFilters('menu_a', {
      0: {'x'},
    });
    TableFilterStore.setSort('menu_b', 2, false);
    TableFilterStore.setPageFilters('menu_page', {'factory': 'F1'});

    TableFilterStore.clearAllTables();

    expect(TableFilterStore.getFilters('menu_a'), isEmpty);
    expect(TableFilterStore.getSort('menu_b').columnIndex, isNull);
    // A page's own filter bar is not a table filter: it stays.
    expect(TableFilterStore.getPageFilters('menu_page'), {'factory': 'F1'});
    TableFilterStore.clearPageFilters('menu_page');
  });
}
