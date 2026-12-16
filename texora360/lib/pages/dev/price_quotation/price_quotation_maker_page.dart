import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';

class _UsnEntry {
  final String usn;
  final String buyer;

  /// Names of the items this USN needs; picking the USN narrows the item
  /// list to these.
  final List<String> items;

  const _UsnEntry(this.usn, this.buyer, this.items);
}

class _ItemEntry {
  final String name;
  final int costSheets;

  const _ItemEntry(this.name, this.costSheets);
}

class _CostSheetEntry {
  final String csNumber;
  final String styleNumber;
  final String item;
  final String usn;
  final double consumption;
  final double requiredQty;
  final double price;

  const _CostSheetEntry(
    this.csNumber,
    this.styleNumber,
    this.item,
    this.usn,
    this.consumption,
    this.requiredQty,
    this.price,
  );

  double get value => requiredQty * price;
}

// Placeholder data until the price-quotation APIs are available.
const _usns = [
  _UsnEntry('USN-F591-ERYYT6', 'RedTape', [
    'Woven Interlining',
    'Non-Woven Interlining',
    'Fusible Interlining',
    'Polyester Satin',
  ]),
  _UsnEntry('USN-D682-ERYYT7', 'BlueSky', [
    'Woven Interlining',
    'Fusible Interlining',
  ]),
  _UsnEntry('USN-H793-ERYYT8', 'GreenLeaf', ['Knitted Interlining']),
  _UsnEntry('USN-I904-ERYYT9', 'YellowSun', [
    'Thermal Interlining',
    'Fusible Interlining',
  ]),
  _UsnEntry('USN-J015-ERYYT0', 'PurpleWave', [
    'Non-Woven Interlining',
    'Knitted Interlining',
  ]),
  _UsnEntry('USN-K126-ERYYT1', 'RedTape', ['Woven Interlining']),
  _UsnEntry('USN-L237-ERYYT2', 'OceanCrest', [
    'Elastic Tape',
    'Cotton Lining',
  ]),
  _UsnEntry('USN-M348-ERYYT3', 'BlueSky', [
    'Hook & Loop',
    'Polyester Satin',
  ]),
  _UsnEntry('USN-N459-ERYYT4', 'GreenLeaf', [
    'Cotton Lining',
    'Woven Interlining',
  ]),
  _UsnEntry('USN-O560-ERYYT5', 'YellowSun', ['Elastic Tape']),
  _UsnEntry('USN-P671-ERYYT6', 'PurpleWave', [
    'Mesh Fabric',
    'Hook & Loop',
  ]),
  _UsnEntry('USN-Q782-ERYYT7', 'OceanCrest', [
    'Woven Interlining',
    'Mesh Fabric',
  ]),
  _UsnEntry('USN-R893-ERYYT8', 'RedTape', [
    'Brushed Fleece',
    'Cotton Lining',
  ]),
  _UsnEntry('USN-S904-ERYYT9', 'GreenLeaf', ['Brushed Fleece']),
  _UsnEntry('USN-T015-ERYYT0', 'BlueSky', [
    'Knitted Interlining',
    'Mesh Fabric',
  ]),
  _UsnEntry('USN-U126-ERYYT1', 'YellowSun', [
    'Thermal Interlining',
    'Brushed Fleece',
  ]),
];

const _items = [
  _ItemEntry('Woven Interlining', 8),
  _ItemEntry('Non-Woven Interlining', 8),
  _ItemEntry('Fusible Interlining', 10),
  _ItemEntry('Knitted Interlining', 12),
  _ItemEntry('Thermal Interlining', 6),
  _ItemEntry('Polyester Satin', 4),
  _ItemEntry('Elastic Tape', 5),
  _ItemEntry('Hook & Loop', 3),
  _ItemEntry('Cotton Lining', 7),
  _ItemEntry('Mesh Fabric', 5),
  _ItemEntry('Brushed Fleece', 5),
];

const _costSheets = [
  _CostSheetEntry(
    'G26-585',
    'AFG-LW CK86',
    'Non-Woven Interlining',
    'USN-F591-ERYYT6',
    0.102,
    5152.50,
    2.260,
  ),
  _CostSheetEntry(
    'G27-486',
    'AFG-LW CK87',
    'Non-Woven Interlining',
    'USN-F591-ERYYT7',
    0.150,
    4260.00,
    2.500,
  ),
  _CostSheetEntry(
    'G28-397',
    'AFG-LW CK88',
    'Non-Woven Interlining',
    'USN-F591-ERYYT8',
    0.120,
    5300.00,
    2.100,
  ),
  _CostSheetEntry(
    'G29-208',
    'AFG-LW CK89',
    'Non-Woven Interlining',
    'USN-F591-ERYYT9',
    0.080,
    2500.00,
    3.000,
  ),
  _CostSheetEntry(
    'G30-120',
    'AFG-LW CK90',
    'Fusible Interlining',
    'USN-F591-ERYYT10',
    0.150,
    1500.00,
    4.500,
  ),
  _CostSheetEntry(
    'G30-121',
    'AFG-LW CK91',
    'Fusible Interlining',
    'USN-F591-ERYYT11',
    0.120,
    1800.00,
    3.500,
  ),
  _CostSheetEntry(
    'G30-122',
    'AFG-LW CK92',
    'Fusible Interlining',
    'USN-F591-ERYYT12',
    0.250,
    1000.00,
    5.000,
  ),
  _CostSheetEntry(
    'G30-123',
    'AFG-LW CK93',
    'Fusible Interlining',
    'USN-F591-ERYYT13',
    0.090,
    1200.00,
    10.000,
  ),
  _CostSheetEntry(
    'G30-124',
    'AFG-LW CK94',
    'Polyester Satin',
    'USN-F591-ERYYT14',
    0.110,
    1300.00,
    8.000,
  ),
  _CostSheetEntry(
    'G29-125',
    'AFG-LW CK95',
    'Polyester Satin',
    'USN-F591-ERYYT15',
    0.160,
    1100.00,
    7.000,
  ),
  _CostSheetEntry(
    'G30-125',
    'AFG-LW CK96',
    'Polyester Satin',
    'USN-F591-ERYYT16',
    0.070,
    2000.00,
    6.000,
  ),
  _CostSheetEntry(
    'G30-127',
    'AFG-LW CK97',
    'Polyester Satin',
    'USN-F591-ERYYT17',
    0.130,
    1400.00,
    9.000,
  ),
  _CostSheetEntry(
    'G31-020',
    'AFG-LW CK98',
    'Woven Interlining',
    'USN-D682-ERYYT7',
    0.140,
    1800.00,
    3.000,
  ),
  _CostSheetEntry(
    'G32-931',
    'AFG-LW CK99',
    'Woven Interlining',
    'USN-D682-ERYYT7',
    0.130,
    2200.00,
    2.800,
  ),
  _CostSheetEntry(
    'G35-664',
    'AFG-LW CK95',
    'Knitted Interlining',
    'USN-H793-ERYYT8',
    0.100,
    1600.00,
    3.200,
  ),
  _CostSheetEntry(
    'G36-575',
    'AFG-LW CK96',
    'Thermal Interlining',
    'USN-I904-ERYYT9',
    0.090,
    900.00,
    4.100,
  ),
  _CostSheetEntry(
    'G37-101',
    'AFG-LW CK100',
    'Elastic Tape',
    'USN-L237-ERYYT2',
    0.110,
    3200.00,
    1.800,
  ),
  _CostSheetEntry(
    'G37-102',
    'AFG-LW CK101',
    'Cotton Lining',
    'USN-L237-ERYYT2',
    0.200,
    2800.00,
    3.400,
  ),
  _CostSheetEntry(
    'G38-210',
    'AFG-LW CK102',
    'Hook & Loop',
    'USN-M348-ERYYT3',
    0.060,
    4100.00,
    2.200,
  ),
  _CostSheetEntry(
    'G38-211',
    'AFG-LW CK103',
    'Polyester Satin',
    'USN-M348-ERYYT3',
    0.140,
    1900.00,
    6.500,
  ),
  _CostSheetEntry(
    'G39-305',
    'AFG-LW CK104',
    'Cotton Lining',
    'USN-N459-ERYYT4',
    0.180,
    2400.00,
    3.100,
  ),
  _CostSheetEntry(
    'G39-306',
    'AFG-LW CK105',
    'Woven Interlining',
    'USN-N459-ERYYT4',
    0.130,
    2100.00,
    2.600,
  ),
  _CostSheetEntry(
    'G40-412',
    'AFG-LW CK106',
    'Elastic Tape',
    'USN-O560-ERYYT5',
    0.100,
    3600.00,
    1.700,
  ),
  _CostSheetEntry(
    'G41-501',
    'AFG-LW CK107',
    'Mesh Fabric',
    'USN-P671-ERYYT6',
    0.150,
    2700.00,
    4.300,
  ),
  _CostSheetEntry(
    'G41-502',
    'AFG-LW CK108',
    'Hook & Loop',
    'USN-P671-ERYYT6',
    0.070,
    3900.00,
    2.000,
  ),
  _CostSheetEntry(
    'G42-610',
    'AFG-LW CK109',
    'Woven Interlining',
    'USN-Q782-ERYYT7',
    0.120,
    2300.00,
    2.900,
  ),
  _CostSheetEntry(
    'G42-611',
    'AFG-LW CK110',
    'Mesh Fabric',
    'USN-Q782-ERYYT7',
    0.160,
    1700.00,
    4.600,
  ),
  _CostSheetEntry(
    'G43-720',
    'AFG-LW CK111',
    'Brushed Fleece',
    'USN-R893-ERYYT8',
    0.220,
    1400.00,
    7.200,
  ),
  _CostSheetEntry(
    'G43-721',
    'AFG-LW CK112',
    'Cotton Lining',
    'USN-R893-ERYYT8',
    0.190,
    2000.00,
    3.300,
  ),
  _CostSheetEntry(
    'G44-830',
    'AFG-LW CK113',
    'Brushed Fleece',
    'USN-S904-ERYYT9',
    0.210,
    1200.00,
    7.500,
  ),
  _CostSheetEntry(
    'G45-940',
    'AFG-LW CK114',
    'Knitted Interlining',
    'USN-T015-ERYYT0',
    0.100,
    2600.00,
    3.000,
  ),
  _CostSheetEntry(
    'G45-941',
    'AFG-LW CK115',
    'Mesh Fabric',
    'USN-T015-ERYYT0',
    0.140,
    1800.00,
    4.400,
  ),
  _CostSheetEntry(
    'G46-050',
    'AFG-LW CK116',
    'Thermal Interlining',
    'USN-U126-ERYYT1',
    0.090,
    1500.00,
    4.000,
  ),
  _CostSheetEntry(
    'G46-051',
    'AFG-LW CK117',
    'Brushed Fleece',
    'USN-U126-ERYYT1',
    0.230,
    1100.00,
    7.800,
  ),
];

String _money(double value) {
  final fixed = value.toStringAsFixed(2).split('.');
  final whole = fixed[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '\$$whole.${fixed[1]}';
}

String _price(double value) => '\$${value.toStringAsFixed(3)}';

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

/// Price Quotation Maker: pick a USN, an item and its cost sheets, and the
/// chosen cost sheets are gathered into the Quotation Sheet below.
class PriceQuotationMakerPage extends StatefulWidget {
  /// Read-only view of a saved quotation (opened from the Maker List): the
  /// chosen USNs, items and cost sheets instead of the pickers.
  final bool details;

  const PriceQuotationMakerPage({super.key}) : details = false;

  const PriceQuotationMakerPage.details({super.key}) : details = true;

  @override
  State<PriceQuotationMakerPage> createState() =>
      _PriceQuotationMakerPageState();
}

class _PriceQuotationMakerPageState extends State<PriceQuotationMakerPage> {
  static const _quotationRoute = '/dev/price-quotation';

  String? _order;
  String? _category;
  String? _buyer;
  String? _style;
  String? _item;
  String? _description;
  DateTime? _date;

  String _usnQuery = '';
  String _itemQuery = '';
  String _costSheetQuery = '';
  final Set<String> _selectedUsns = {};
  final Set<String> _selectedItems = {};
  final Set<String> _selectedCostSheets = {};

  @override
  void initState() {
    super.initState();
    if (widget.details) {
      _selectedUsns.addAll(_usns.map((u) => u.usn));
      _selectedItems.addAll(_items.map((i) => i.name));
      _selectedCostSheets.addAll(_costSheets.map((c) => c.csNumber));
    }
  }

  void _clearFilters() => setState(() {
    _order = _category = _buyer = _style = _item = _description = null;
    _date = null;
  });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _saveAsList() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Saved as list.')));
  }

  void _launchBidding() {
    if (_selectedCostSheets.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Select at least one cost sheet first.'),
          ),
        );
      return;
    }
    context.go(_quotationRoute);
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: isLaptop
                ? Responsive.pagePadding(context)
                : const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(isLaptop),
                const SizedBox(height: 16),
                if (!widget.details) ...[
                  _buildFilters(isLaptop),
                  const SizedBox(height: 16),
                ],
                _buildSelectionPanels(),
                const SizedBox(height: 16),
                _buildQuotationSheet(isLaptop),
                const SizedBox(height: 24),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    final crumbs = widget.details
        ? const ['Dashboard', 'Price Quotation Maker List', 'Details']
        : const ['Dashboard', 'Price Quotation Maker'];
    final routes = widget.details
        ? const <String?>[null, '/dev/price-quotation-maker-list']
        : null;
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Price Quotation Maker',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'Price Quotation Maker'),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final padding = EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20);
    final fontSize = isLaptop ? 12.0 : 16.0;

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (widget.details)
          PrimaryButton(
            label: 'Edit Price Quotation',
            iconWidget: Image.asset(
              'assets/icons/edit.png',
              width: isLaptop ? 14 : 16,
              height: isLaptop ? 14 : 16,
              color: Colors.white,
              colorBlendMode: BlendMode.srcIn,
            ),
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: () => context.go('/dev/price-quotation-maker'),
          )
        else ...[
          SecondaryButton(
            label: 'Save as list',
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: _saveAsList,
          ),
          PrimaryButton(
            label: 'Launch Bidding',
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: _launchBidding,
          ),
        ],
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const SizedBox(width: 16),
        Expanded(child: actions),
      ],
    );
  }

  // ── Filters ───────────────────────────────────────────────────────────
  Widget _buildFilters(bool isLaptop) {
    final textStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600,
      color: const Color(0xFF707070),
    );

    Widget filter(
      String label,
      List<String> options,
      String? selected,
      ValueChanged<String> onChanged,
    ) => Expanded(
      child: FilterDropdownWidget(
        label: selected ?? label,
        options: options,
        onSelected: (v) => setState(() => onChanged(v)),
        searchable: options.length > 6,
        width: null,
        height: isLaptop ? 37 : 45,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
        trailingAsset: 'assets/icons/below_icon.png',
        trailingIconSize: 12,
        trailingIconColor: const Color(0xFF666666),
        labelStyle: textStyle,
      ),
    );

    final gap = SizedBox(width: isLaptop ? 12 : 16);
    String two(int v) => v.toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: Row(
        children: [
          filter(
            'Select Order',
            const ['PQ-1548879', 'PQ-1548880'],
            _order,
            (v) => _order = v,
          ),
          gap,
          filter(
            'Category',
            const ['Fabric', 'Trims', 'Packaging'],
            _category,
            (v) => _category = v,
          ),
          gap,
          filter(
            'Buyer',
            {for (final u in _usns) u.buyer}.toList(),
            _buyer,
            (v) => _buyer = v,
          ),
          gap,
          filter(
            'Style',
            const ['AFG-LW CK86', 'AFG-LW CK87'],
            _style,
            (v) => _style = v,
          ),
          gap,
          filter(
            'Item',
            [for (final i in _items) i.name],
            _item,
            (v) => _item = v,
          ),
          gap,
          filter(
            'Description',
            const ['Description 1', 'Description 2'],
            _description,
            (v) => _description = v,
          ),
          gap,
          Expanded(
            child: FilterDropdownWidget(
              label: _date == null
                  ? 'Select Date'
                  : '${two(_date!.day)}/${two(_date!.month)}/${_date!.year}',
              width: null,
              height: isLaptop ? 37 : 45,
              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
              trailingAsset: 'assets/icons/calender_plus.png',
              trailingIconSize: 14,
              labelStyle: textStyle,
              onTap: _pickDate,
            ),
          ),
          gap,
          ClearFiltersButton(onPressed: _clearFilters),
        ],
      ),
    );
  }

  // ── Selection panels ──────────────────────────────────────────────────
  Widget _panel({
    required String title,
    String? hint,
    ValueChanged<String>? onSearch,
    required List<Widget> rows,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFFE5E5E5),
            child: Text(
              title,
              style: _titleStyle.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          if (hint != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE5E5E5), width: 1),
                ),
              ),
              child: SearchWidget(
                hintText: hint,
                onChanged: onSearch,
                borderRadius: BorderRadius.circular(999),
                hintFontSize: 12,
                width: double.infinity,
                height: 34,
                padding: const EdgeInsets.all(10),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 242),
            // A panel with picks ("SELECTED …", on the edit page or the
            // details view) only shows the scrollbar while scrolling; a panel
            // with nothing picked ("SELECT …") keeps it on screen.
            child: _PanelScrollList(
              rows: rows,
              alwaysVisible: !title.startsWith('SELECTED'),
            ),
          ),
          if (rows.isEmpty) const SizedBox(height: 24),
        ],
      ),
    );
  }

  TextStyle get _titleStyle => const TextStyle(
    fontSize: 12,
    height: 1.2,
    color: Color(0xFF2F2F2F),
  );

  TextStyle get _subStyle =>
      _titleStyle.copyWith(fontSize: 11, color: const Color(0xFF707070));

  Widget _row({
    required String title,
    required String sub,
    required bool selected,
    VoidCallback? onTap,
    Widget? leading,
  }) => InkWell(
    onTap: onTap,
    // The blue bar is its own strip that overhangs the row by a hair at the
    // top and bottom, so neighbouring rows overlap it and no seam shows
    // between them at fractional pixel positions (zoom / high-DPI).
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE6F1FF) : null,
            border: const Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _titleStyle),
                    const SizedBox(height: 2),
                    Text(sub, style: _subStyle),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (selected)
          const Positioned(
            left: 0,
            top: -1,
            bottom: -1,
            width: 3,
            child: ColoredBox(color: AppColors.primary),
          ),
      ],
    ),
  );

  /// Items offered by the selected USNs (all items while none is selected).
  Set<String> get _availableItems => _selectedUsns.isEmpty
      ? {for (final i in _items) i.name}
      : {
          for (final u in _usns)
            if (_selectedUsns.contains(u.usn)) ...u.items,
        };

  /// Cost sheets of the selected items, or of every available item while no
  /// item is selected.
  Set<String> get _availableCostSheets {
    final items = _selectedItems.isEmpty ? _availableItems : _selectedItems;
    return {
      for (final c in _costSheets)
        if (items.contains(c.item)) c.csNumber,
    };
  }

  void _toggle(Set<String> set, String value) => setState(() {
    if (!set.remove(value)) set.add(value);
    // Drop picks that the narrowed lists no longer offer.
    _selectedItems.retainAll(_availableItems);
    _selectedCostSheets.retainAll(_availableCostSheets);
  });

  /// "SELECT USN" until something is picked, then "SELECTED USN (3)".
  String _selectTitle(String what, int count) =>
      count == 0 ? 'SELECT $what' : 'SELECTED $what ($count)';

  Widget _buildSelectionPanels() {
    bool matches(String text, String query) =>
        text.toLowerCase().contains(query.trim().toLowerCase());

    final usnRows = [
      for (final u in _usns)
        if ((_buyer == null || u.buyer == _buyer) &&
            (matches(u.usn, _usnQuery) || matches(u.buyer, _usnQuery)))
          _row(
            title: u.usn,
            sub: u.buyer,
            selected: _selectedUsns.contains(u.usn),
            onTap: () => _toggle(_selectedUsns, u.usn),
          ),
    ];
    final itemRows = [
      for (final i in _items)
        if (_availableItems.contains(i.name) &&
            (_item == null || i.name == _item) &&
            matches(i.name, _itemQuery))
          _row(
            title: i.name,
            sub: '${i.costSheets.toString().padLeft(2, '0')} Cost Sheets',
            selected: _selectedItems.contains(i.name),
            onTap: () => _toggle(_selectedItems, i.name),
          ),
    ];
    final costSheetRows = [
      for (final c in _costSheets)
        if (_availableCostSheets.contains(c.csNumber) &&
            (matches(c.csNumber, _costSheetQuery) ||
                matches(c.styleNumber, _costSheetQuery)))
          _row(
            title: c.csNumber,
            sub: 'Style No: ${c.styleNumber} . ${c.item}',
            selected: _selectedCostSheets.contains(c.csNumber),
            leading: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 18,
                height: 18,
                child: Checkbox(
                  activeColor: AppColors.primary,
                  value: _selectedCostSheets.contains(c.csNumber),
                  onChanged: (_) => _toggleCostSheet(c.csNumber),
                ),
              ),
            ),
            onTap: () => _toggleCostSheet(c.csNumber),
          ),
    ];

    final selectedUsnRows = [
      for (final u in _usns)
        if (_selectedUsns.contains(u.usn))
          _row(title: u.usn, sub: u.buyer, selected: true),
    ];
    final selectedItemRows = [
      for (final i in _items)
        if (_selectedItems.contains(i.name))
          _row(
            title: i.name,
            sub: '${i.costSheets.toString().padLeft(2, '0')} Cost Sheets',
            selected: true,
          ),
    ];
    final selectedCostSheetRows = [
      for (final c in _costSheets)
        if (_selectedCostSheets.contains(c.csNumber))
          _row(
            title: c.csNumber,
            sub: 'Style No: ${c.styleNumber} . ${c.item}',
            selected: false,
          ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final selectedPanels = [
          _panel(
            title: 'SELECTED USN (${_selectedUsns.length})',
            rows: selectedUsnRows,
          ),
          _panel(
            title: 'SELECTED ITEM (${_selectedItems.length})',
            rows: selectedItemRows,
          ),
          _panel(
            title: 'SELECTED COST SHEETS (${_selectedCostSheets.length})',
            rows: selectedCostSheetRows,
          ),
        ];
        final panels = [
          _panel(
            title: _selectTitle('USN', _selectedUsns.length),
            hint: 'Search by USN or buyer...',
            onSearch: (v) => setState(() => _usnQuery = v),
            rows: usnRows,
          ),
          _panel(
            title: _selectTitle('ITEM', _selectedItems.length),
            hint: 'Search by USN or buyer...',
            onSearch: (v) => setState(() => _itemQuery = v),
            rows: itemRows,
          ),
          _panel(
            title: _selectTitle('COST SHEETS', _selectedCostSheets.length),
            hint: 'Search by USN or buyer...',
            onSearch: (v) => setState(() => _costSheetQuery = v),
            rows: costSheetRows,
          ),
        ];
        Widget layout(List<Widget> group) {
          if (constraints.maxWidth < 900) {
            return Column(
              children: [
                for (final panel in group) ...[
                  panel,
                  const SizedBox(height: 16),
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < group.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(child: group[i]),
              ],
            ],
          );
        }

        return layout(widget.details ? selectedPanels : panels);
      },
    );
  }

  void _toggleCostSheet(String csNumber) => setState(() {
    if (!_selectedCostSheets.remove(csNumber)) {
      _selectedCostSheets.add(csNumber);
    }
  });

  // ── Quotation sheet ───────────────────────────────────────────────────
  Widget _buildQuotationSheet(bool isLaptop) {
    final chosen = [
      for (final c in _costSheets)
        if (_selectedCostSheets.contains(c.csNumber)) c,
    ];
    final total = chosen.fold<double>(0, (sum, c) => sum + c.value);

    // Rows are grouped by item; the item name is shown once per group.
    final groups = <String, List<_CostSheetEntry>>{};
    for (final c in chosen) {
      groups.putIfAbsent(c.item, () => []).add(c);
    }

    final cellStyle = _titleStyle.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);
    const flexes = [12, 15, 10, 10, 13, 10, 12, 9, 11, 7];
    const rowHeight = 44.0;
    const line = BorderSide(color: AppColors.border);

    Widget text(String value) =>
        Text(value, style: cellStyle, textAlign: TextAlign.center);

    final headerLabels = [
      'Item Name',
      'USN',
      'CS number',
      'Buyer',
      'Style Number',
      'Consumption',
      'Required Qty',
      'CS Price',
      'CS Value',
      'Action',
    ];

    Widget header() => Container(
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(top: line, bottom: line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < headerLabels.length; i++)
            Expanded(
              flex: flexes[i],
              child: Container(
                height: 48,
                alignment: Alignment.center,
                child: Text(headerLabels[i], style: headerStyle),
              ),
            ),
        ],
      ),
    );

    Widget groupRows(String item, List<_CostSheetEntry> rows) => Container(
      decoration: const BoxDecoration(border: Border(bottom: line)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: flexes[0],
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: text(item),
              ),
            ),
            Expanded(
              flex: flexes.sublist(1).fold<int>(0, (a, b) => a + b),
              child: Column(
                children: [
                  for (var r = 0; r < rows.length; r++)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          left: line,
                          bottom: r == rows.length - 1 ? BorderSide.none : line,
                        ),
                      ),
                      child: Row(
                        children: [
                          for (var i = 1; i < flexes.length; i++)
                            Expanded(
                              flex: flexes[i],
                              child: Container(
                                height: rowHeight,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: switch (i) {
                                  1 => text(rows[r].usn),
                                  2 => text(rows[r].csNumber),
                                  3 => text('Redtape'),
                                  4 => text(rows[r].styleNumber),
                                  5 => text(
                                    rows[r].consumption.toStringAsFixed(3),
                                  ),
                                  6 => text(
                                    '${rows[r].requiredQty.toStringAsFixed(2)} MTR',
                                  ),
                                  7 => text(_price(rows[r].price)),
                                  8 => text(_money(rows[r].value)),
                                  _ => DeleteIconButton(
                                    filled: true,
                                    onTap: () => setState(
                                      () => _selectedCostSheets.remove(
                                        rows[r].csNumber,
                                      ),
                                    ),
                                  ),
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 340),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Quotation Sheet',
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (chosen.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.dropdownBg,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppColors.filterButtonBorder),
                    ),
                    child: Text(
                      'Total CS Value: ${_money(total)}',
                      style: _titleStyle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  PrimaryButton(
                    label: 'Launch Bidding',
                    height: 34,
                    borderRadius: 4,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    expandForText: true,
                    onPressed: _launchBidding,
                  ),
                ],
              ],
            ),
          ),
          if (chosen.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: _EmptySheet()),
            )
          else ...[
            header(),
            for (final entry in groups.entries)
              groupRows(entry.key, entry.value),
          ],
        ],
      ),
    );
  }

  // ── Footer ────────────────────────────────────────────────────────────
  Widget _buildFooter() {
    return Center(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.center,
        children: [
          SecondaryButton(
            label: 'Save as list',
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: _saveAsList,
          ),
          PrimaryButton(
            label: 'Launch Bidding',
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: _launchBidding,
          ),
        ],
      ),
    );
  }
}

/// "No data" illustration with its caption: 557px wide frame, 16px padding,
/// 12px gap, drawn at 40% opacity.
class _EmptySheet extends StatelessWidget {
  const _EmptySheet();

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.4,
      child: Container(
        width: 557,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/nodata.png', fit: BoxFit.contain),
            const SizedBox(height: 12),
            const Text(
              'NO DATA AVAILABLE HERE,\nFIRST SELECT COST SHEET',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 1.2,
                letterSpacing: 1.5,
                color: Color(0xFF3E3E3E),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selection-panel list with a pill scrollbar (10px wide, #F5F5F5 track,
/// fully rounded). With [alwaysVisible] off, the thumb only appears while
/// scrolling and the track is not drawn.
class _PanelScrollList extends StatefulWidget {
  final List<Widget> rows;
  final bool alwaysVisible;
  const _PanelScrollList({required this.rows, this.alwaysVisible = true});

  @override
  State<_PanelScrollList> createState() => _PanelScrollListState();
}

class _PanelScrollListState extends State<_PanelScrollList> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gap = 16.0;
    const bottomGap = 18.0;
    return ScrollbarTheme(
      data: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(10),
        radius: const Radius.circular(999),
        crossAxisMargin: gap,
        mainAxisMargin: 0,
        minThumbLength: 72.43,
        thumbColor: WidgetStateProperty.all(const Color(0xFFE6E6E6)),
        trackVisibility: WidgetStateProperty.all(false),
        thumbVisibility: WidgetStateProperty.all(widget.alwaysVisible),
      ),
      // Scrollbar paints its thumb inside MediaQuery.padding, so a bottom
      // padding here leaves the gap under the bar without shortening
      // the list (which opts out of it via `padding: EdgeInsets.zero`).
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(padding: const EdgeInsets.only(bottom: bottomGap)),
        child: Scrollbar(
          controller: _controller,
          // The built-in scrollbar track can't be rounded, so the pill-shaped
          // track is drawn here, above the rows (selected rows have an opaque
          // background) and below the thumb, which Scrollbar paints on top.
          child: Stack(
            children: [
              ListView(
                controller: _controller,
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: widget.rows,
              ),
              if (widget.alwaysVisible)
                Positioned(
                  top: 0,
                  bottom: bottomGap,
                  right: gap,
                  width: 10,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
