import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Cost Details' Add popups pre-fill Source and Developer Supplier from the
/// buyer's nominated supplier for the picked Category (#1853). A category
/// with no nomination leaves what the user entered
/// ([AddRowField.autofillKeepsUnmapped]); the user may still change both.
/// A category the buyer nominates several suppliers for (multiple, #1853f)
/// clears Developer Supplier, which then suggests those suppliers.
List<String> _nominatedFor(Map<String, String> row) =>
    switch (row['Category']) {
      'Zipper' => const ['Zip Co'],
      'Snap' => const ['Zip Co', 'Any Co'],
      _ => const [],
    };

void main() {
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddTableRowsDialog(
            title: 'Add Stitching Trim',
            showActionsColumn: false,
            onSubmit: (_) {},
            fields: const [
              AddRowField.dropdown(
                label: 'Category',
                hintText: 'Select category',
                options: ['Zipper', 'Button', 'Snap'],
              ),
              AddRowField.dropdown(
                label: 'Source',
                hintText: 'Select source',
                options: ['Nominated', 'Non-Nominated', 'TBA'],
                autofillFrom: 'Category',
                autofillByParent: {'Zipper': 'Nominated', 'Snap': 'Nominated'},
                autofillKeepsUnmapped: true,
              ),
              AddRowField.suggestedText(
                label: 'Developer Supplier',
                hintText: 'Enter developer supplier',
                suggestionsFor: _nominatedFor,
                autofillFrom: 'Category',
                autofillByParent: {'Zipper': 'Zip Co', 'Snap': ''},
                autofillKeepsUnmapped: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String from, String option) async {
    await tester.tap(find.text(from));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  String supplier(WidgetTester tester) => tester
      .widget<TextField>(
        find.widgetWithText(TextField, 'Enter developer supplier'),
      )
      .controller!
      .text;

  testWidgets('a nominated category fills Source and Developer Supplier', (
    tester,
  ) async {
    await pump(tester);
    await pick(tester, 'Select category', 'Zipper');
    expect(find.text('Nominated'), findsOneWidget);
    expect(supplier(tester), 'Zip Co');
  });

  testWidgets('a category with no nomination keeps what was entered', (
    tester,
  ) async {
    await pump(tester);
    await pick(tester, 'Select source', 'Non-Nominated');
    await tester.enterText(
      find.widgetWithText(TextField, 'Enter developer supplier'),
      'My Co',
    );
    await pick(tester, 'Select category', 'Button');
    expect(find.text('Non-Nominated'), findsOneWidget);
    expect(supplier(tester), 'My Co');
  });

  testWidgets('a multiple nominated category suggests its suppliers', (
    tester,
  ) async {
    await pump(tester);
    await pick(tester, 'Select category', 'Zipper');
    expect(supplier(tester), 'Zip Co');
    // Snap's buyer nominates two suppliers: Zipper's pick goes, and the
    // merchandiser picks one of them.
    // (A dropdown ignores a second open within 300 ms of real time.)
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 350)),
    );
    await pick(tester, 'Zipper', 'Snap');
    expect(find.text('Nominated'), findsOneWidget);
    expect(supplier(tester), '');
    await tester.tap(
      find.widgetWithText(TextField, 'Enter developer supplier'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Any Co'), findsOneWidget);
    await tester.tap(find.text('Any Co'));
    await tester.pumpAndSettle();
    expect(supplier(tester), 'Any Co');
  });
}
