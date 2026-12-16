import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/widgets/filter_dropdown_widget.dart';

// FilterDropdownWidget.allowTyped: a searchable dropdown that also takes a
// name that isn't listed (Business Configuration's sub-category for Value
// Addition / Other Charge).

Future<List<String>> _pump(
  WidgetTester tester, {
  required List<String> options,
  bool allowTyped = true,
}) async {
  tester.view.physicalSize = const Size(2000, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final picked = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: FilterDropdownWidget(
            label: 'Pick',
            options: options,
            searchable: true,
            allowTyped: allowTyped,
            width: 300,
            onSelected: picked.add,
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Pick'));
  await tester.pumpAndSettle();
  return picked;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens with no options and adds a typed name', (tester) async {
    final picked = await _pump(tester, options: const []);
    expect(find.text('Type a name to add it'), findsOneWidget);
    await _type(tester, '  Enzyme   Wash ');
    await tester.tap(find.text('Add "Enzyme Wash"'));
    await tester.pumpAndSettle();
    expect(picked, ['Enzyme Wash']);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('lists the options and picks one', (tester) async {
    final picked = await _pump(tester, options: const ['Embroidery', 'WASH']);
    await tester.tap(find.text('WASH'));
    await tester.pumpAndSettle();
    expect(picked, ['WASH']);
  });

  testWidgets('a partial match is listed and can still be added as new', (
    tester,
  ) async {
    await _pump(tester, options: const ['Embroidery', 'Enzyme Wash']);
    await _type(tester, 'wash');
    expect(find.text('Enzyme Wash'), findsOneWidget);
    expect(find.text('Embroidery'), findsNothing);
    expect(find.text('Add "wash"'), findsOneWidget);
  });

  testWidgets('a listed name is not offered again; Enter picks it', (
    tester,
  ) async {
    final picked = await _pump(tester, options: const ['Enzyme Wash']);
    await _type(tester, 'enzyme wash ');
    expect(find.textContaining('Add "'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked, ['Enzyme Wash']);
  });

  testWidgets('Enter adds a new name', (tester) async {
    final picked = await _pump(tester, options: const ['Embroidery']);
    await _type(tester, 'Courier');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked, ['Courier']);
  });

  testWidgets('without allowTyped nothing can be added', (tester) async {
    final picked = await _pump(
      tester,
      options: const ['Embroidery'],
      allowTyped: false,
    );
    expect(find.text('Search...'), findsOneWidget);
    await _type(tester, 'Courier');
    expect(find.text('No matches'), findsOneWidget);
    expect(find.textContaining('Add "'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
  });

  testWidgets('without allowTyped an empty dropdown does not open', (
    tester,
  ) async {
    await _pump(tester, options: const [], allowTyped: false);
    expect(find.byType(TextField), findsNothing);
  });
}
