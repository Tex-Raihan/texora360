import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/widgets/input_form_fields.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Add/Edit Fabric's "Upload Art Work" column (AddRowField.image). The popup
/// gives every cell the same fixed row height, so the upload control has to
/// draw inside it and line up with the text and dropdown cells either side —
/// an earlier version sized itself from its own padding and border and had
/// its label clipped by the bottom of the row.
void main() {
  const fields = [
    AddRowField.text(label: 'Price', hintText: 'Enter price'),
    AddRowField.image(label: 'Upload Art Work', hintText: 'Upload art work'),
  ];

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AddTableRowsDialog(title: 'Add Fabric', fields: fields),
        ),
      ),
    );
  }

  testWidgets('the upload cell renders and nothing overflows', (tester) async {
    await pump(tester);
    expect(find.text('Upload Art Work'), findsOneWidget); // column header
    expect(find.text('Upload art work'), findsOneWidget); // the empty cell
    expect(tester.takeException(), isNull);
  });

  testWidgets('the upload cell draws inside its row and lines up with the '
      'cell beside it', (tester) async {
    await pump(tester);
    final cell = tester.getRect(
      find
          .ancestor(
            of: find.byIcon(Icons.add_photo_alternate_outlined),
            matching: find.byWidgetPredicate(
              // The cell's own box: fixed height, as wide as its column.
              (w) => w is SizedBox && w.height != null && w.width == null,
            ),
          )
          .first,
    );
    final icon = tester.getRect(find.byIcon(Icons.add_photo_alternate_outlined));
    final label = tester.getRect(find.text('Upload art work'));

    // Nothing is cut off by the row.
    for (final content in [icon, label]) {
      expect(content.top, greaterThanOrEqualTo(cell.top));
      expect(content.bottom, lessThanOrEqualTo(cell.bottom));
    }
    // ...and it sits on the same line as the text cell next to it.
    final textCell = tester.getRect(find.byType(TableTextField).first);
    expect(cell.center.dy, moreOrLessEquals(textCell.center.dy, epsilon: 0.5));
    for (final content in [icon, label]) {
      expect(
        content.center.dy,
        moreOrLessEquals(textCell.center.dy, epsilon: 0.5),
      );
    }
  });
}
