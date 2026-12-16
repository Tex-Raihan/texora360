import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/widgets/row_action_menu.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

void main() {
  testWidgets('horizontal padding does not overflow the final columns', (
    tester,
  ) async {
    const columns = [
      ForecastTableColumn(label: 'Projection Number', flex: 24, minWidth: 120),
      ForecastTableColumn(label: 'Buyer', flex: 22, minWidth: 110),
      ForecastTableColumn(label: 'Brand', flex: 14, minWidth: 70),
      ForecastTableColumn(label: 'Style', flex: 16, minWidth: 80),
      ForecastTableColumn(label: 'Product', flex: 18, minWidth: 90),
      ForecastTableColumn(label: 'Item Description', flex: 30, minWidth: 150),
      ForecastTableColumn(label: 'Order Status', flex: 28, minWidth: 120),
      ForecastTableColumn(label: 'Order QTY', flex: 18, minWidth: 90),
      ForecastTableColumn(label: 'Production Month', flex: 18, minWidth: 100),
      ForecastTableColumn(label: 'Ship Date', flex: 20, minWidth: 100),
      ForecastTableColumn(label: 'FOB', flex: 13, minWidth: 65),
      ForecastTableColumn(label: 'CM', flex: 13, minWidth: 65),
      ForecastTableColumn(label: 'SMV', flex: 11, minWidth: 55),
      ForecastTableColumn(label: 'EPM', flex: 13, minWidth: 65),
      ForecastTableColumn(label: 'Productivity', flex: 18, minWidth: 90),
      ForecastTableColumn(label: 'Machine Earning', flex: 16, minWidth: 80),
      ForecastTableColumn(label: 'Action', flex: 15, minWidth: 72),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1554,
            height: 260,
            child: ProjectionTableWidget(
              columns: columns,
              rows: [
                List<Widget>.generate(
                  columns.length,
                  (index) => Text('Cell $index'),
                ),
              ],
              pinHeader: true,
              horizontalPadding: 20,
              showOuterBorder: false,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('keyed row menu stays anchored to its row after reordering', (
    tester,
  ) async {
    var order = ['A', 'B'];
    late StateSetter update;
    final actions = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Scaffold(
              body: SizedBox(
                width: 400,
                child: ForecastTableWidget(
                  columns: const [
                    ForecastTableColumn(label: 'Revision', minWidth: 200),
                  ],
                  rows: [
                    for (final id in order) [Text('Row $id')],
                  ],
                  actionColumn: const ForecastTableColumn(
                    label: 'Action',
                    minWidth: 72,
                  ),
                  rowKeys: [for (final id in order) ValueKey('row:$id')],
                  rowActions: [
                    for (final id in order)
                      RowActionMenuButton(
                        items: [
                          RowMenuItem(
                            label: 'Action $id',
                            icon: const Icon(Icons.edit),
                            onTap: () => actions.add(id),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.byType(RowActionMenuButton).first);
    await tester.pumpAndSettle();
    final initialButtonTop = tester
        .getTopLeft(find.byType(RowActionMenuButton).first)
        .dy;
    final initialMenuTop = tester.getTopLeft(find.text('Action A')).dy;

    update(() => order = ['B', 'A']);
    await tester.pumpAndSettle();

    final movedButtonTop = tester
        .getTopLeft(find.byType(RowActionMenuButton).at(1))
        .dy;
    final movedMenuTop = tester.getTopLeft(find.text('Action A')).dy;
    expect(movedButtonTop, greaterThan(initialButtonTop));
    expect(
      movedMenuTop - movedButtonTop,
      closeTo(initialMenuTop - initialButtonTop, 1),
    );

    await tester.tap(find.text('Action A'));
    await tester.pumpAndSettle();
    expect(actions, ['A']);
  });
}
