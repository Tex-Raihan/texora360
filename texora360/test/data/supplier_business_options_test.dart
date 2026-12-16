import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/data/supplier_business_options.dart';
import 'package:texora360/model/buyer/buyer_record_meta_model.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/cost_sheet/material_master_list.dart';
import 'package:texora360/model/supplier/supplier_model.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_form_rows.dart';

// Business Configuration rows name an item family from the cost sheet's own
// lists (section → sub-category → type), and their Item Name is generated
// from those picks.

TrimMasterList _trims() => TrimMasterList([
  MaterialMasterRow.fromJson({
    'materialCode': 'T1',
    'section': 'trim',
    'category': 'Main Label',
    'type': 'Woven',
  }),
  MaterialMasterRow.fromJson({
    'materialCode': 'T2',
    'section': 'trim',
    'category': 'Main Label',
    'type': 'Printed',
  }),
  MaterialMasterRow.fromJson({
    'materialCode': 'T3',
    'section': 'trim',
    'category': 'Zipper',
    'type': 'Metal',
  }),
]);

TrimMasterList _valueAdditions() => TrimMasterList([
  MaterialMasterRow.fromJson({
    'materialCode': 'VA1',
    'section': 'mis',
    'category': 'Embroidery',
    'type': 'Chain Stitch',
  }),
  MaterialMasterRow.fromJson({
    'materialCode': 'VA2',
    'section': 'mis',
    'category': 'Wash',
    'type': 'Enzyme',
  }),
]);

void main() {
  final masters = {
    CostSheetCategory.trim: _trims(),
    CostSheetCategory.mis: _valueAdditions(),
  };
  final usedNames = {
    CostSheetCategory.other: ['Courier', 'Freight'],
  };

  test('every cost sheet section can be configured', () {
    expect(supplierItemCategoryLabels, [
      'Fabric',
      'Stitching Trims',
      'Finishing & Packing Trims',
      'Value Addition',
      'Other Charge',
    ]);
    expect(supplierItemCategoryCode('Value Addition'), CostSheetCategory.mis);
    expect(supplierItemCategoryLabel(CostSheetCategory.other), 'Other Charge');
  });

  test('sub-categories come from the cost sheet lists', () {
    expect(
      supplierSubCategoryOptions(CostSheetCategory.fabric, masters),
      contains('Knit Fabric'),
    );
    expect(supplierSubCategoryOptions(CostSheetCategory.trim, masters), [
      'Main Label',
      'Zipper',
    ]);
    // Value Addition's come from its own material master list section.
    expect(
      supplierSubCategoryOptions(CostSheetCategory.mis, masters, usedNames),
      ['Embroidery', 'Wash'],
    );
    // Other Charge's are the names cost sheets already use.
    expect(
      supplierSubCategoryOptions(CostSheetCategory.other, masters, usedNames),
      ['Courier', 'Freight'],
    );
    expect(supplierSubCategoryOptions(null, masters), isEmpty);
    expect(supplierMasterListSections, contains(CostSheetCategory.mis));
    expect(supplierSectionIsNamed(CostSheetCategory.mis), isFalse);
    expect(supplierSectionIsNamed(CostSheetCategory.other), isTrue);
  });

  test('a saved value missing from the choices is kept', () {
    expect(supplierOptionsWithCurrent(['Embroidery'], 'Enzyme Wash'), [
      'Embroidery',
      'Enzyme Wash',
    ]);
    expect(supplierOptionsWithCurrent(['Embroidery'], 'Embroidery'), [
      'Embroidery',
    ]);
    expect(supplierOptionsWithCurrent(['Embroidery'], null), ['Embroidery']);
    expect(supplierOptionsWithCurrent(['Embroidery'], ' '), ['Embroidery']);
  });

  test('types follow the sub-category, led by Any', () {
    expect(
      supplierItemTypeOptions(CostSheetCategory.trim, 'Main Label', masters),
      [supplierAnyItemType, 'Woven', 'Printed'],
    );
    expect(
      supplierItemTypeOptions(CostSheetCategory.fabric, 'Knit Fabric', masters),
      allOf(contains(supplierAnyItemType), contains('Single Jersey')),
    );
    expect(
      supplierItemTypeOptions(CostSheetCategory.trim, null, masters),
      isEmpty,
    );
    expect(
      supplierItemTypeOptions(CostSheetCategory.mis, 'Embroidery', masters),
      [supplierAnyItemType, 'Chain Stitch'],
      reason: 'Value Addition types come from the master list',
    );
    expect(
      supplierItemTypeOptions(CostSheetCategory.other, 'Courier', masters),
      [supplierAnyItemType],
    );
    expect(
      supplierItemTypeOptions(CostSheetCategory.mis, null, masters),
      isEmpty,
    );
    expect(supplierItemTypeValue(supplierAnyItemType), '');
    expect(supplierItemTypeValue(null), '');
    expect(supplierItemTypeValue('Woven'), 'Woven');
  });

  test('Zipper and its standard types survive an unseeded master', () {
    final emptyMaster = {CostSheetCategory.trim: TrimMasterList(const [])};

    expect(
      supplierSubCategoryOptions(CostSheetCategory.trim, emptyMaster),
      contains('Zipper'),
    );
    expect(
      supplierItemTypeOptions(CostSheetCategory.trim, 'Zipper', emptyMaster),
      [
        supplierAnyItemType,
        'Nylon Coil',
        'Metal',
        'Plastic / Vislon',
        'Invisible',
      ],
    );
  });

  test(
    'Zipper master types are merged without case-insensitive duplicates',
    () {
      expect(
        supplierItemTypeOptions(CostSheetCategory.trim, 'Zipper', masters),
        [
          supplierAnyItemType,
          'Metal',
          'Nylon Coil',
          'Plastic / Vislon',
          'Invisible',
        ],
      );
    },
  );

  test('category-only rows are dropped; half-filled ones block the save', () {
    SupplierBusinessRow complete() => SupplierBusinessRow()
      ..category = CostSheetCategory.trim
      ..subCategory = 'Zipper';
    final categoryOnly = SupplierBusinessRow()..category = CostSheetCategory.trim;
    expect(SupplierBusinessRow().isPlaceholder, isTrue);
    expect(categoryOnly.isPlaceholder, isTrue);
    expect(complete().isPlaceholder, isFalse);

    // Category-only rows don't stop a save that has a real item.
    expect(supplierBusinessRowsProblem([complete(), categoryOnly]), isNull);
    // Nothing but placeholders: no item at all.
    expect(supplierBusinessRowsProblem([categoryOnly]), contains('sub-category'));
    // A capacity typed without a sub-category is half filled in.
    final halfFilled = SupplierBusinessRow()
      ..category = CostSheetCategory.trim
      ..capacity.text = '5000';
    expect(halfFilled.isPlaceholder, isFalse);
    expect(
      supplierBusinessRowsProblem([complete(), halfFilled]),
      contains('or remove it'),
    );
    expect(
      supplierBusinessRowsProblem([complete(), complete()]),
      contains('row 2 repeats row 1'),
    );
  });

  test('a saved row keeps its id', () {
    final row = SupplierBusinessRow.fromConfig(
      const SupplierBusinessConfig(
        meta: BuyerRecordMeta(id: 42),
        itemCategory: CostSheetCategory.trim,
        itemSubCategory: 'Zipper',
        itemName: 'Zipper',
      ),
      '',
    );
    expect(row.id, 42);
    expect(row.toConfig(0).meta.id, 42);
  });

  test('Unit follows the cost sheet unit lists', () {
    expect(supplierUnitOptions(CostSheetCategory.fabric), ['Yard', 'Meter', 'KG']);
    expect(supplierUnitOptions(CostSheetCategory.trim), contains('Piece (PC)'));
    expect(supplierUnitOptions(null), contains('Gross'));
  });

  test('a row keeps its unit, and drops one the new category lacks', () {
    final row = SupplierBusinessRow()
      ..category = CostSheetCategory.trim
      ..unit = 'Piece (PC)';
    expect(row.toConfig(10).unit, 'Piece (PC)');
    final loaded = SupplierBusinessRow.fromConfig(row.toConfig(10), '10');
    expect(loaded.unit, 'Piece (PC)');
    row.keepUnitValidFor(CostSheetCategory.fabric);
    expect(row.unit, isNull);
    row
      ..unit = 'KG'
      ..keepUnitValidFor(CostSheetCategory.packing);
    expect(row.unit, 'KG');
  });

  test('the Item Name is generated in the cost sheet order', () {
    expect(
      supplierBusinessItemName(CostSheetCategory.trim, 'Main Label', 'Woven'),
      'Woven Main Label',
    );
    expect(
      supplierBusinessItemName(
        CostSheetCategory.trim,
        'Main Label',
        supplierAnyItemType,
      ),
      'Main Label',
    );
    expect(
      supplierBusinessItemName(
        CostSheetCategory.fabric,
        'Knit Fabric',
        'Rib (1×1, 2×2)',
      ),
      'Rib (1×1, 2×2) Knit Fabric',
    );
    expect(
      supplierBusinessItemName(
        CostSheetCategory.mis,
        'Embroidery',
        'Chain Stitch',
      ),
      'Chain Stitch Embroidery',
    );
    expect(
      supplierBusinessItemName(CostSheetCategory.other, ' Courier ', 'Woven'),
      'Courier',
      reason: 'the sub-category is the item name; no type',
    );
    expect(supplierBusinessItemName(CostSheetCategory.trim, null, null), '');
  });

  test('duplicates ignore case and spacing; another type is another item', () {
    final a = supplierBusinessRowKey('trim', 'Main Label', 'Woven', 'x');
    expect(supplierBusinessRowKey('trim', ' main  LABEL ', 'woven', 'y'), a);
    expect(
      supplierBusinessRowKey('trim', 'Main Label', 'Printed', 'x'),
      isNot(a),
    );
    expect(
      supplierBusinessRowKey('trim', 'Main Label', supplierAnyItemType, 'x'),
      supplierBusinessRowKey('trim', 'Main Label', null, 'z'),
    );
    // A row without a sub-category goes by its name.
    expect(
      supplierBusinessRowKey('mis', null, null, 'WASH'),
      supplierBusinessRowKey('mis', '', null, ' wash '),
    );
  });

  group('SupplierBusinessRow', () {
    test('saves the generated name and an open type as empty', () {
      final row = SupplierBusinessRow()
        ..category = CostSheetCategory.trim
        ..subCategory = 'Main Label'
        ..itemType = supplierAnyItemType;
      expect(row.isComplete, isTrue);
      final config = row.toConfig(500);
      expect(config.itemName, 'Main Label');
      expect(config.itemSubCategory, 'Main Label');
      expect(config.itemType, '');
      expect(config.monthlyCapacityQty, 500);
      row.dispose();
    });

    test('a Value Addition row saves its type, like a trim row', () {
      final row = SupplierBusinessRow()
        ..category = CostSheetCategory.mis
        ..subCategory = 'Embroidery'
        ..itemType = 'Chain Stitch';
      expect(row.isComplete, isTrue);
      final config = row.toConfig(0);
      expect(config.itemName, 'Chain Stitch Embroidery');
      expect(config.itemSubCategory, 'Embroidery');
      expect(config.itemType, 'Chain Stitch');
      row.dispose();
    });

    test('an Other Charge row saves its name and no type', () {
      final row = SupplierBusinessRow()
        ..category = CostSheetCategory.other
        ..subCategory = 'Courier'
        ..itemType = 'Express';
      expect(row.isComplete, isTrue);
      final config = row.toConfig(0);
      expect(config.itemName, 'Courier');
      expect(config.itemSubCategory, 'Courier');
      expect(config.itemType, '');
      row.dispose();
    });

    test('a row saved before item families keeps its typed name', () {
      final row = SupplierBusinessRow.fromConfig(
        const SupplierBusinessConfig(
          itemCategory: 'trim',
          itemSubCategory: 'Zipper',
          itemName: 'YKK #5 Vislon Zipper',
        ),
        '',
      );
      expect(row.legacy, isTrue);
      expect(row.name, 'YKK #5 Vislon Zipper');
      // Picking a type generates it from then on.
      row
        ..itemType = 'Metal'
        ..picked();
      expect(row.name, 'Metal Zipper');
      row.dispose();
    });

    test('a generated row is loaded as it was saved', () {
      final row = SupplierBusinessRow.fromConfig(
        const SupplierBusinessConfig(
          itemCategory: 'trim',
          itemSubCategory: 'Main Label',
          itemType: 'Woven',
          itemName: 'Woven Main Label',
        ),
        '100',
      );
      expect(row.legacy, isFalse);
      expect(row.name, 'Woven Main Label');
      row.dispose();
    });

    test('Any overlaps every type of its sub-category, both ways (#1795)', () {
      SupplierBusinessRow make(String sub, String? type) =>
          SupplierBusinessRow()
            ..category = CostSheetCategory.trim
            ..subCategory = sub
            ..itemType = type;
      final rows = [
        make('Zipper', 'Metal'),
        make('Button', null),
        make('Zipper', supplierAnyItemType),
      ];
      final conflict = supplierBusinessRowConflict(rows);
      expect(conflict?.row, 3);
      expect(conflict?.other, 1);
      expect(conflict?.item, 'Zipper');
      expect(supplierBusinessRowsProblem(rows), contains('row 3 repeats row 1'));

      expect(
        supplierBusinessRowConflict([make('Zipper', null), make('zipper ', 'Metal')])?.row,
        2,
      );
      expect(
        supplierBusinessRowConflict([make('Zipper', 'Metal'), make('Zipper', 'Nylon Coil')]),
        isNull,
      );
      for (final r in rows) {
        r.dispose();
      }
    });

    test('dropdowns leave out what other rows hold (#1795)', () {
      final masters = {
        CostSheetCategory.packing: TrimMasterList([
          const MaterialMasterRow(category: 'Hang Tag String'),
          const MaterialMasterRow(category: 'Hanger'),
          const MaterialMasterRow(category: 'Hanger Clip'),
          const MaterialMasterRow(category: 'Cable Tie'),
        ]),
      };
      SupplierBusinessRow make(String? sub) => SupplierBusinessRow()
        ..category = CostSheetCategory.packing
        ..subCategory = sub;
      final rows = [
        make('Hang Tag String'),
        make('Hanger'),
        make('Hanger Clip'),
        make(null),
      ];
      final choices = supplierBusinessRowChoices(
        rows[3],
        supplierBusinessTakenBy(rows, rows[3]),
        masters,
        const {},
      );
      expect(choices.subCategories, ['Cable Tie']);
      expect(
        choices.subCategoryTooltip,
        'Already added: Hang Tag String (row 1), Hanger (row 2), '
        'Hanger Clip (row 3)',
      );
      // A row keeps its own pick.
      final own = supplierBusinessRowChoices(
        rows[1],
        supplierBusinessTakenBy(rows, rows[1]),
        masters,
        const {},
      );
      expect(own.subCategories, unorderedEquals(['Hanger', 'Cable Tie']));
      for (final r in rows) {
        r.dispose();
      }
    });

    test('a specific type in one row hides Any and that type in another', () {
      final taken = [
        const SupplierBusinessTaken(
          code: CostSheetCategory.trim,
          sub: 'Zipper',
          type: 'Metal',
          name: 'Metal Zipper',
          row: 2,
        ),
      ];
      final row = SupplierBusinessRow()
        ..category = CostSheetCategory.trim
        ..subCategory = 'Zipper';
      final choices = supplierBusinessRowChoices(row, taken, const {}, const {});
      expect(choices.anyTaken, isTrue);
      expect(choices.types, isNot(contains(supplierAnyItemType)));
      expect(choices.types, isNot(contains('Metal')));
      expect(choices.types, contains('Nylon Coil'));
      expect(choices.typeValue, isNull);
      expect(choices.typeHint, contains('Any is already added'));
      // Zipper itself still has free types, so it stays offered.
      expect(choices.subCategories, contains('Zipper'));

      // Held with Any: Zipper is gone for every other row.
      final anyTaken = [
        const SupplierBusinessTaken(
          code: CostSheetCategory.trim,
          sub: 'Zipper',
          type: '',
          name: 'Zipper',
          row: 1,
        ),
      ];
      final fresh = SupplierBusinessRow()..category = CostSheetCategory.trim;
      expect(
        supplierBusinessRowChoices(fresh, anyTaken, const {}, const {}).subCategories,
        isNot(contains('Zipper')),
      );
      row.dispose();
      fresh.dispose();
    });

    test('spots an item listed twice', () {
      SupplierBusinessRow make(String sub, String? type) =>
          SupplierBusinessRow()
            ..category = CostSheetCategory.trim
            ..subCategory = sub
            ..itemType = type;
      final rows = [make('Main Label', 'Woven'), make('Main Label', 'Printed')];
      expect(supplierBusinessRowsHaveDuplicates(rows), isFalse);
      rows.add(make(' main label ', 'woven'));
      expect(supplierBusinessRowsHaveDuplicates(rows), isTrue);
      for (final r in rows) {
        r.dispose();
      }
    });
  });
}
