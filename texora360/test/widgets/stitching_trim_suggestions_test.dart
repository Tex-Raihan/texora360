import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/cost_sheet/material_master_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Add Stitching Trim's Category / Type / Construction: Category is a
/// dropdown whose list shows long names in full; Type and Construction are
/// typed, suggesting the Trims Material Master's values for the Category.
/// Web and desktop: a mouse press outside a TextField unfocuses it.
final _desktop = TargetPlatformVariant.only(TargetPlatform.windows);

void main() {
  final master = TrimMasterList(const [
    MaterialMasterRow(category: 'Button', construction: 'Shank'),
    MaterialMasterRow(category: 'Button', construction: '4 Hole'),
    MaterialMasterRow(
      category: 'Button',
      type: 'Natural Horn',
      construction: '2 Hole',
    ),
    MaterialMasterRow(category: 'Button', type: 'Wood'),
    MaterialMasterRow(
      category: 'Waistband Curtain / Ready-made Waistband',
      type: 'Polyester',
      construction: 'Ready-made',
    ),
  ]);

  group('TrimMasterList', () {
    test('categories, types and constructions, once each', () {
      expect(master.categories, [
        'Button',
        'Waistband Curtain / Ready-made Waistband',
      ]);
      expect(master.typesFor('button'), ['Natural Horn', 'Wood']);
      expect(master.typesFor(null), isEmpty);
      // The typed Type's constructions first, then the rest.
      expect(master.constructionsFor('Button', 'natural horn'), [
        '2 Hole',
        'Shank',
        '4 Hole',
      ]);
      expect(master.constructionsFor('Button', ''), [
        'Shank',
        '4 Hole',
        '2 Hole',
      ]);
    });
  });

  group('AddTableRowsDialog', () {
    late List<Map<String, String>> submitted;

    Future<void> pump(WidgetTester tester, {VoidCallback? onAddRequest}) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      submitted = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddTableRowsDialog(
              title: 'Add Stitching Trim',
              showActionsColumn: false,
              onSubmit: (rows) => submitted = rows,
              fields: [
                AddRowField.dropdown(
                  label: 'Category',
                  hintText: 'Select category',
                  options: master.categories,
                  fitMenuToOptions: true,
                  onAddRequest: onAddRequest,
                  addRequestTooltip: 'Request a new category',
                ),
                AddRowField.suggestedText(
                  label: 'Type',
                  hintText: 'Enter type',
                  suggestionsFor: (row) => master.typesFor(row['Category']),
                ),
                AddRowField.suggestedText(
                  label: 'Construction',
                  hintText: 'Enter construction',
                  suggestionsFor: (row) =>
                      master.constructionsFor(row['Category'], row['Type']),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pickCategory(WidgetTester tester, String category) async {
      await tester.tap(find.text('Select category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(category).last);
      await tester.pumpAndSettle();
    }

    Finder field(String hint) => find.widgetWithText(TextField, hint);

    testWidgets('Category lists long names in full', (tester) async {
      await pump(tester);
      final cell = tester.getSize(find.text('Select category'));
      await tester.tap(find.text('Select category'));
      await tester.pumpAndSettle();

      const long = 'Waistband Curtain / Ready-made Waistband';
      final option = find.text(long);
      expect(option, findsOneWidget);
      // The option is laid out at its full width, not cut to the cell.
      final painted = tester.renderObject<RenderParagraph>(option);
      expect(painted.didExceedMaxLines, isFalse);
      expect(tester.getSize(option).width, greaterThan(cell.width));
    });

    testWidgets('Type and Construction suggest from the Category', (
      tester,
    ) async {
      await pump(tester);
      await pickCategory(tester, 'Button');

      await tester.tap(field('Enter type'));
      await tester.pumpAndSettle();
      expect(find.text('Natural Horn'), findsOneWidget);
      expect(find.text('Wood'), findsOneWidget);
      await tester.tap(find.text('Natural Horn'));
      await tester.pumpAndSettle();

      await tester.tap(field('Enter construction'));
      await tester.pumpAndSettle();
      // Natural Horn's own construction comes first.
      final first = tester.getTopLeft(find.text('2 Hole')).dy;
      expect(first, lessThan(tester.getTopLeft(find.text('Shank')).dy));
      // Typing narrows the list.
      await tester.enterText(field('Enter construction'), 'hole');
      await tester.pumpAndSettle();
      expect(find.text('Shank'), findsNothing);
      expect(find.text('4 Hole'), findsOneWidget);
    });

    // Picking another Category must change what Type and Construction
    // suggest, even though their own text hasn't changed.
    testWidgets('suggestions follow a changed Category', (tester) async {
      await pump(tester);
      await pickCategory(tester, 'Button');
      await tester.tap(field('Enter type'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text('Wood'), findsOneWidget);

      // Close the list, then switch Category. The dropdown ignores a second
      // open within 300 ms of real time (FilterDropdownWidget).
      await tester.tapAt(const Offset(5, 5), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 350)),
      );
      await tester.tap(find.text('Button'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Waistband Curtain / Ready-made Waistband').last,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();

      await tester.tap(field('Enter type'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text('Wood'), findsNothing);
      expect(find.text('Polyester'), findsOneWidget);
      await tester.tap(
        field('Enter construction'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('Ready-made'), findsOneWidget);
      expect(find.text('Shank'), findsNothing);
    }, variant: _desktop);

    // On web and desktop a mouse press outside a TextField unfocuses it,
    // which can close the list before the click reaches the option.
    testWidgets('a mouse click on a suggestion fills the cell', (tester) async {
      await pump(tester);
      await pickCategory(tester, 'Button');

      await tester.tap(field('Enter type'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wood'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Wood',
      );

      await tester.tap(
        field('Enter construction'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('4 Hole'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Now').last);
      await tester.pumpAndSettle();
      expect(submitted.single['Type'], 'Wood');
      expect(submitted.single['Construction'], '4 Hole');
    }, variant: _desktop);

    testWidgets('anything typed is kept', (tester) async {
      await pump(tester);
      await pickCategory(tester, 'Button');
      await tester.enterText(field('Enter type'), 'Recycled Glass');
      await tester.enterText(field('Enter construction'), '6 Hole');
      await tester.tap(find.text('Add Now').last);
      await tester.pumpAndSettle();

      expect(submitted, hasLength(1));
      expect(submitted.single['Category'], 'Button');
      expect(submitted.single['Type'], 'Recycled Glass');
      expect(submitted.single['Construction'], '6 Hole');
    });

    testWidgets("Category's + shows only with onAddRequest", (tester) async {
      await pump(tester);
      expect(find.byTooltip('Request a new category'), findsNothing);

      // A popup keeps the fields it opened with; open a fresh one.
      await tester.pumpWidget(const SizedBox());
      var asked = 0;
      await pump(tester, onAddRequest: () => asked++);
      await tester.tap(find.byTooltip('Request a new category'));
      await tester.pumpAndSettle();
      expect(asked, 1);
    });
  });
}
