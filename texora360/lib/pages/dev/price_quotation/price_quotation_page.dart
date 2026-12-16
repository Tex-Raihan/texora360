import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/file_upload_widget.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/schedule_bid_dialog.dart';
import '../../../widgets/price_trend_chart_widget.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';

class _CostSheetRow {
  final String csNumber;
  final String styleNumber;
  final String buyer;
  final String consumption;
  final String requiredQty;
  final String budgetPrice;
  final String budgetValue;

  const _CostSheetRow(
    this.csNumber,
    this.styleNumber,
    this.buyer,
    this.consumption,
    this.requiredQty,
    this.budgetPrice,
    this.budgetValue,
  );
}

// Placeholder data until the price-quotation API is available.
const _mockCostSheets = [
  _CostSheetRow(
    'G26-585',
    'AFG-LW CK86',
    'RedTape',
    '0.102',
    '5152.50',
    r'$2.260',
    r'$11,644.65',
  ),
  _CostSheetRow(
    'G26-586',
    'AFG-LW CK87',
    'Zara',
    '0.215',
    '4300.00',
    r'$3.400',
    r'$14,520.30',
  ),
  _CostSheetRow(
    'G26-587',
    'AFG-LW CK88',
    'H&M',
    '0.150',
    '5200.75',
    r'$2.920',
    r'$15,400.80',
  ),
  _CostSheetRow(
    'G26-588',
    'AFG-LW CK89',
    'Mango',
    '0.180',
    '4800.25',
    r'$3.050',
    r'$14,600.40',
  ),
  _CostSheetRow(
    'G26-589',
    'AFG-LW CK90',
    'Forever 21',
    '0.140',
    '3900.90',
    r'$2.750',
    r'$10,725.20',
  ),
  _CostSheetRow(
    'G26-590',
    'AFG-LW CK91',
    'Uniqlo',
    '0.170',
    '5100.40',
    r'$3.150',
    r'$16,020.10',
  ),
  _CostSheetRow(
    'G26-591',
    'AFG-LW CK92',
    'ASOS',
    '0.190',
    '5500.50',
    r'$3.500',
    r'$19,250.75',
  ),
  _CostSheetRow(
    'G26-592',
    'AFG-LW CK93',
    'Bershka',
    '0.160',
    '4600.60',
    r'$3.050',
    r'$14,880.40',
  ),
  _CostSheetRow(
    'G26-593',
    'AFG-LW CK94',
    'Pull&Bear',
    '0.200',
    '5300.70',
    r'$3.300',
    r'$17,890.65',
  ),
];

const _mockPricePoints = [
  PriceTrendPoint(label: 'Jul 26', value: 66, tooltip: r'$1.320'),
  PriceTrendPoint(label: 'Aug 26', value: 43, tooltip: r'$0.860'),
  PriceTrendPoint(label: 'Sep 26', value: 63.5, tooltip: r'$1.270'),
  PriceTrendPoint(label: 'Oct 26', value: 58.5, tooltip: r'$1.254'),
  PriceTrendPoint(label: 'Nov 26', value: 83.5, tooltip: r'$1.670'),
  PriceTrendPoint(label: 'Dec 26', value: 53, tooltip: r'$1.060'),
];

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

class PriceQuotationPage extends StatefulWidget {
  final String title;
  final List<String> crumbs;
  final List<String?>? crumbRoutes;

  /// Shows an extra "Created By" stat card (draft details view).
  final String? createdBy;

  const PriceQuotationPage({
    super.key,
    this.title = 'Price Quotation',
    this.crumbs = const ['Dashboard', 'Awaiting Approval', 'Price Quotation'],
    this.crumbRoutes,
    this.createdBy,
  });

  /// The same page opened from a row of the bidding Draft List.
  const PriceQuotationPage.draftDetails({super.key})
    : title = 'Draft List',
      crumbs = const [
        'Dashboard',
        'Waiting Price Bidding',
        'Draft List',
        'Details',
      ],
      crumbRoutes = const [
        null,
        '/dev/waiting-price-bidding',
        '/dev/waiting-price-bidding/draft-list',
      ],
      createdBy = 'Joybordhan';

  @override
  State<PriceQuotationPage> createState() => _PriceQuotationPageState();
}

class _PriceQuotationPageState extends State<PriceQuotationPage> {
  final List<_CostSheetRow> _costSheets = List.of(_mockCostSheets);
  int _biddingDays = 3;
  bool _draftSaved = false;
  String _currency = 'USD';

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: Stack(
        children: [
          _buildContent(isLaptop),
          // While the "saved as draft" message is up the page is dimmed and
          // locked, like the Figma saved state.
          if (_draftSaved)
            const Positioned.fill(
              child: AbsorbPointer(child: ColoredBox(color: Color(0x1A000000))),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(bool isLaptop) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(isLaptop),
              const SizedBox(height: 20),
              _buildStatCards(isLaptop),
              const SizedBox(height: 16),
              _buildOverview(),
              const SizedBox(height: 16),
              _buildChartAndTable(),
              const SizedBox(height: 24),
              _buildFooterActions(),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    final crumbs = widget.crumbs;
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Breadcrumb(crumbs: crumbs, routes: widget.crumbRoutes),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: widget.title),
              Breadcrumb(crumbs: crumbs, routes: widget.crumbRoutes),
            ],
          );

    final fontSize = isLaptop ? 12.0 : 16.0;
    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final padding = EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20);

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InkWell(
          onTap: _openSuggestedSuppliers,
          child: Text(
            'See Suggested Supplier List',
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w500,
              fontSize: isLaptop ? 12 : 14,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
        SecondaryButton(
          label: 'Select Supplier',
          icon: Icons.add,
          iconLeading: true,
          iconSize: isLaptop ? 12 : 20,
          backgroundColor: const Color(0x4D000000),
          borderColor: const Color(0x1A191919),
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: _openSelectSupplierDialog,
        ),
        PrimaryButton(
          label: 'Launch Bidding',
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: _openLaunchBidDialog,
        ),
        SettingsIconButton(onTap: () {}),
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

  // ── Stat cards ────────────────────────────────────────────────────────
  Widget _buildStatCards(bool isLaptop) {
    const color = Color(0xFF2F2F2F);
    final cards = [
      const StatCardWidget(
        label: 'Total Budgeted Value',
        value: r'$103,425.70',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      const StatCardWidget(
        label: 'Avg. Budgeted price',
        value: r'$2.260',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      const StatCardWidget(
        label: 'Total Required Qty',
        value: '48,402.5',
        unit: 'MTR',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      const StatCardWidget(
        label: 'Total Selected USN',
        value: '10',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      if (widget.createdBy case final createdBy?)
        StatCardWidget(
          label: 'Created By',
          value: createdBy,
          labelColor: color,
          valueColor: color,
          boxShadow: _cardShadow,
        ),
    ];
    final spacing = isLaptop ? 8.0 : 16.0;
    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      _ => cards.length,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }

  // ── Quotation overview ────────────────────────────────────────────────
  TextStyle get _overviewLabelStyle => AppTextStyles.tableData.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: const Color(0xFF707070),
  );

  TextStyle get _overviewValueStyle =>
      _overviewLabelStyle.copyWith(color: const Color(0xFF2F2F2F));

  Widget _overviewField(String label, Widget value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: _overviewLabelStyle),
      const SizedBox(height: 6),
      value,
    ],
  );

  Widget _overviewText(String label, String value) =>
      _overviewField(label, Text(value, style: _overviewValueStyle));

  // The Target Price column is wider so its full hint text fits.
  static const _overviewFlex = [20, 20, 20, 28, 20];

  Widget _buildOverview() {
    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        'Waiting for launch bidding',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
    );

    final targetPrice = Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 288),
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: LabeledTextField(
            label: 'Target Price:',
            labelStyle: _overviewLabelStyle,
            labelGap: 6,
            hintText: 'Enter your target price',
            hintStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              height: 1.2,
              letterSpacing: 0,
              color: Color(0xFF8D8D8D),
            ),
            height: 44,
            borderRadius: 4,
            keyboardType: TextInputType.number,
            backgroundColor: const Color(0x1A000000),
            borderColor: const Color(0x33000000),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            suffixPadding: const EdgeInsets.only(right: 10),
            suffix: CurrencySuffix(
              currency: _currency,
              plain: true,
              onChanged: (value) => setState(() => _currency = value),
            ),
          ),
        ),
      ),
    );

    final timeline = _overviewField(
      'Bidding Timeline :',
      Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: const Color(0xFFE0E0E0),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _stepperButton(
              Icons.remove,
              () => setState(() {
                if (_biddingDays > 1) _biddingDays--;
              }),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '${_biddingDays.toString().padLeft(2, '0')} Days',
                style: _overviewValueStyle,
              ),
            ),
            _stepperButton(Icons.add, () => setState(() => _biddingDays++)),
          ],
        ),
      ),
    );

    final rows = [
      [
        _overviewText('Item Name:', 'Woven Interlining'),
        _overviewText('Category:', 'Fabric'),
        _overviewText('Source:', 'Nominated'),
        targetPrice,
        timeline,
      ],
      [
        _overviewText('System Invited Supplier:', '-'),
        _overviewText('Bids Received:', '-'),
        _overviewText('Bidding Deadline:', '02 Aug, 2026'),
        _overviewField(
          'Bidding Status:',
          Align(alignment: Alignment.centerLeft, child: statusPill),
        ),
        _overviewText('Bidding Link:', '-'),
      ],
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quotation Overview',
            style: AppTextStyles.pageTitle.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < rows[r].length; c++)
                  Expanded(flex: _overviewFlex[c], child: rows[r][c]),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _stepperButton(IconData icon, VoidCallback onTap) => InkResponse(
    onTap: onTap,
    radius: 18,
    child: Container(
      width: 28,
      height: 28,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 4),
            blurRadius: 8,
          ),
        ],
      ),
      child: Icon(icon, size: 18, color: const Color(0xFF191919)),
    ),
  );

  // ── Chart + selected cost sheets ──────────────────────────────────────
  Widget _buildChartAndTable() {
    const chart = PriceTrendChart(
      averageLabel: r'Avg. Price $1.50',
      points: _mockPricePoints,
    );
    final table = _buildCostSheetCard();

    const height = 420.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 1100) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: height, child: chart),
              const SizedBox(height: 16),
              SizedBox(height: height, child: table),
            ],
          );
        }
        // Both cards share one fixed height; the table scrolls inside its
        // card if it has more rows than fit.
        return SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(flex: 5, child: chart),
              const SizedBox(width: 16),
              Expanded(flex: 7, child: table),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCostSheetCard() {
    final cellStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    UniversalListColumn<_CostSheetRow> column(
      String label,
      int flex,
      String Function(_CostSheetRow row) value, {
      Widget Function(BuildContext context, _CostSheetRow row)? cell,
    }) => UniversalListColumn<_CostSheetRow>(
      label: label,
      flex: flex,
      textAlign: TextAlign.center,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder:
          cell ??
          (context, row) => Text(
            value(row),
            style: cellStyle,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
    );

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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Selected Cost Sheets',
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                PrimaryButton(
                  label: 'Add CS',
                  icon: Icons.add,
                  iconLeading: true,
                  backgroundColor: AppColors.primary,
                  height: 36,
                  borderRadius: 4,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  expandForText: true,
                  onPressed: _openAddCsDialog,
                ),
              ],
            ),
          ),
          Expanded(
            child: UniversalTableWidget<_CostSheetRow>(
              pageKey: 'price_quotation_cost_sheets',
              rows: _costSheets,
              pinHeader: true,
              rowHeight: 40,
              headerHeight: 40,
              columns: [
                column('CS number', 11, (row) => row.csNumber),
                column('Style Number', 14, (row) => row.styleNumber),
                column('Buyer', 12, (row) => row.buyer),
                column('Consumption', 12, (row) => row.consumption),
                column(
                  'Required Qty',
                  14,
                  (row) => row.requiredQty,
                  cell: (context, row) => Text.rich(
                    TextSpan(
                      text: row.requiredQty,
                      style: cellStyle,
                      children: [
                        TextSpan(
                          text: ' (MTR)',
                          style: cellStyle.copyWith(fontSize: 10),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                column('Budget Price', 12, (row) => row.budgetPrice),
                column('Budget Value', 13, (row) => row.budgetValue),
                column(
                  'Action',
                  8,
                  (row) => '',
                  cell: (context, row) => _removeButton(
                    () => setState(() => _costSheets.remove(row)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _removeButton(VoidCallback onTap) => InkResponse(
    onTap: onTap,
    radius: 16,
    child: Container(
      width: 24,
      height: 24,
      decoration: const BoxDecoration(
        color: Color(0xFFFF383C),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.remove, size: 16, color: Colors.white),
    ),
  );

  // ── Dialogs & feedback ───────────────────────────────────────────────
  Future<void> _openAddCsDialog() async {
    final row = await showDialog<_CostSheetRow>(
      context: context,
      builder: (_) => const _AddCsDialog(),
    );
    if (row == null || !mounted) return;
    setState(() => _costSheets.add(row));
  }

  Future<void> _openSuggestedSuppliers() => showDialog<void>(
    context: context,
    builder: (_) => const _SuggestedSupplierDialog(),
  );

  Future<void> _openSelectSupplierDialog() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => const _SelectSupplierDialog(),
    );
    if (added == true && mounted) {
      context.go('/dev/price-quotation/send-approval');
    }
  }

  Future<void> _openLaunchBidDialog() => showDialog<void>(
    context: context,
    builder: (_) => const _LaunchBidDialog(),
  );

  Future<void> _openScheduleDialog() => showScheduleBidDialog(context);

  void _saveAsDraft() {
    final width = MediaQuery.sizeOf(context).width;
    const message =
        'This Price Quotation has been saved as a draft. You can edit or\n'
        "update the information at any time. When you're ready, you can\n"
        'Launch Bid or Schedule Bid.';
    final messageStyle = AppTextStyles.tableData.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: AppColors.textPrimary,
    );
    // Hug the text: 20px of padding on each side of the longest line. The
    // measured width is padded because the rendered font can run wider than
    // the measurement (fallback font before Inter loads).
    final textWidth = (TextPainter(
      text: TextSpan(text: message, style: messageStyle),
      textDirection: TextDirection.ltr,
    )..layout()).width;
    final toastWidth = (textWidth * 1.15).ceilToDouble() + 40;
    setState(() => _draftSaved = true);
    final controller = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    controller
        .showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.surface,
            elevation: 6,
            duration: const Duration(seconds: 5),
            margin: EdgeInsets.only(
              left: width > toastWidth + 48 ? width - toastWidth - 24 : 24,
              right: 24,
              bottom: 24,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: const Border(
              top: BorderSide(color: AppColors.primary, width: 2),
            ),
            content: SizedBox(
              height: 75,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(message, style: messageStyle, softWrap: false),
              ),
            ),
          ),
        )
        .closed
        .then((_) {
          if (mounted) setState(() => _draftSaved = false);
        });
  }

  // ── Footer ────────────────────────────────────────────────────────────
  Widget _buildFooterActions() {
    return Center(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.center,
        children: [
          SecondaryButton(
            label: 'Save as Draft',
            icon: Icons.save_outlined,
            iconLeading: true,
            outlined: true,
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: _saveAsDraft,
          ),
          PrimaryButton(
            label: 'Launch Bidding',
            icon: Icons.rocket_launch_outlined,
            iconLeading: true,
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: _openLaunchBidDialog,
          ),
          SecondaryButton(
            label: 'Schedule Bidding',
            icon: Icons.event_note_outlined,
            iconLeading: true,
            backgroundColor: const Color(0x4D000000),
            borderColor: const Color(0x1A191919),
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: _openScheduleDialog,
          ),
        ],
      ),
    );
  }
}

/// Shared chrome for the page's popups: white card, title, close button.
Widget _dialogShell({
  required BuildContext context,
  required String title,
  required double maxWidth,
  required List<Widget> children,
}) {
  return Dialog(
    backgroundColor: AppColors.surface,
    insetPadding: const EdgeInsets.all(24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  child: const Icon(
                    Icons.close,
                    size: 22,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    ),
  );
}

const _popupLabelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  height: 1.2,
  color: Color(0xFF2F2F2F),
);

const _popupHintStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w400,
  height: 1.2,
  color: Color(0xFF8D8D8D),
);

class _AddCsDialog extends StatefulWidget {
  const _AddCsDialog();

  @override
  State<_AddCsDialog> createState() => _AddCsDialogState();
}

class _AddCsDialogState extends State<_AddCsDialog> {
  // Placeholder options until the cost-sheet lookup API is available.
  static const _csNumbers = ['G26-594', 'G26-595', 'G26-596', 'G26-597'];
  static const _usnNumbers = ['F591-ERYYT6', 'F591-ERYYT7', 'F591-ERYYT8'];
  static const _styleNumbers = ['AFG-LW CK95', 'AFG-LW CK96', 'AFG-LW CK97'];
  static const _itemNames = ['Woven Interlining', 'Cotton Fabric', 'Denim'];

  String? _cs;
  String? _usn;
  String? _style;
  String? _item;

  Widget _select(
    String label,
    String hint,
    List<String> options,
    String? value,
    ValueChanged<String> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _popupLabelStyle),
        const SizedBox(height: 8),
        FilterDropdownWidget(
          label: value ?? hint,
          options: options,
          onSelected: (v) => setState(() => onChanged(v)),
          width: null,
          height: 46,
          searchable: options.length > 6,
          labelStyle: value == null
              ? _popupHintStyle
              : _popupHintStyle.copyWith(color: AppColors.textPrimary),
          backgroundColor: AppColors.tableHeaderBg,
          borderColor: AppColors.border,
        ),
      ],
    ),
  );

  void _submit() {
    if (_cs == null) return;
    Navigator.of(
      context,
    ).pop(_CostSheetRow(_cs!, _style ?? '-', '-', '-', '-', '-', '-'));
  }

  @override
  Widget build(BuildContext context) {
    return _dialogShell(
      context: context,
      title: 'Add CS',
      maxWidth: 582,
      children: [
        _select(
          'CS number',
          'Select CS number',
          _csNumbers,
          _cs,
          (v) => _cs = v,
        ),
        _select(
          'USN number',
          'Select USN number',
          _usnNumbers,
          _usn,
          (v) => _usn = v,
        ),
        _select(
          'Style Number',
          'Select style number',
          _styleNumbers,
          _style,
          (v) => _style = v,
        ),
        _select(
          'Item Name',
          'Select item name',
          _itemNames,
          _item,
          (v) => _item = v,
        ),
        Center(
          child: PrimaryButton.addNow(onPressed: _cs == null ? null : _submit),
        ),
      ],
    );
  }
}

class _SuggestedSupplier {
  final String name;
  final String rating;
  final String lastPurchaseDate;
  final String lastPurchasePrice;

  const _SuggestedSupplier(
    this.name,
    this.rating,
    this.lastPurchaseDate,
    this.lastPurchasePrice,
  );
}

// Placeholder rows until the suggested-supplier API is available.
const _mockSuggestedSuppliers = [
  _SuggestedSupplier(
    'Etasia Interlining Ltd.',
    '4.5',
    '15 Apr, 2026',
    r'$15,000.05',
  ),
  _SuggestedSupplier(
    'Global Fabrics Inc.',
    '4.2',
    '10 Mar, 2026',
    r'$12,500.75',
  ),
  _SuggestedSupplier(
    'Textile Innovations Co.',
    '4.8',
    '22 May, 2026',
    r'$18,300.20',
  ),
  _SuggestedSupplier(
    'Premier Textiles Ltd.',
    '4.7',
    '05 Jun, 2026',
    r'$20,100.40',
  ),
  _SuggestedSupplier(
    'Heritage Fabrics Corp.',
    '4.3',
    '17 Apr, 2026',
    r'$9,900.99',
  ),
  _SuggestedSupplier(
    'Creative Cloths LLC',
    '4.6',
    '30 Jan, 2026',
    r'$11,750.55',
  ),
  _SuggestedSupplier(
    'Noble Threads Ltd.',
    '4.9',
    '12 Feb, 2026',
    r'$25,000.00',
  ),
  _SuggestedSupplier('Green Leaf Co.', '4.7', '15 Mar, 2026', r'$18,500.00'),
  _SuggestedSupplier(
    'Sunny Skies Enterprises',
    '4.8',
    '22 Jan, 2026',
    r'$32,000.00',
  ),
  _SuggestedSupplier('Oceanic Ventures', '4.6', '09 Apr, 2026', r'$22,750.00'),
];

class _SuggestedSupplierDialog extends StatelessWidget {
  const _SuggestedSupplierDialog();

  @override
  Widget build(BuildContext context) {
    const nameStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: Color(0xFF2F2F2F),
    );
    const detailStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.2,
      color: Color(0xFF707070),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 794,
        height: 704,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              offset: Offset(0, 1),
              blurRadius: 4,
            ),
          ],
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
                      'Suggested Supplier List',
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Icon(
                      Icons.close,
                      size: 22,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final supplier in _mockSuggestedSuppliers)
                      Container(
                        height: 64,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipOval(
                              child: Image.asset(
                                'assets/images/profile .png',
                                width: 40,
                                height: 40,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          supplier.name,
                                          style: nameStyle,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.star,
                                        size: 12,
                                        color: Color(0xFFF59E0B),
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        supplier.rating,
                                        style: detailStyle.copyWith(
                                          color: const Color(0xFF2F2F2F),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Last Purchase date: ${supplier.lastPurchaseDate} | '
                                    'Last Purchase Price: ${supplier.lastPurchasePrice}',
                                    style: detailStyle,
                                    overflow: TextOverflow.ellipsis,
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
            ),
          ],
        ),
      ),
    );
  }
}

class _OfferFile {
  final String name;
  final String size;

  const _OfferFile(this.name, this.size);
}

class _OfferRow {
  String? supplier;
  DateTime? offerDate;
  final TextEditingController offerPrice = TextEditingController();
  final TextEditingController negotiatedPrice = TextEditingController();
  String currency = 'USD';
  final TextEditingController negotiatedBy = TextEditingController();
  DateTime? deliveryDate;
  _OfferFile? traceabilityDoc;
  _OfferFile? quotationProof;

  _OfferRow();

  void dispose() {
    offerPrice.dispose();
    negotiatedPrice.dispose();
    negotiatedBy.dispose();
  }
}

/// "Select Supplier" popup: one editable row per supplier offer, in a table
/// that scrolls sideways because of its many columns.
class _SelectSupplierDialog extends StatefulWidget {
  const _SelectSupplierDialog();

  @override
  State<_SelectSupplierDialog> createState() => _SelectSupplierDialogState();
}

class _SelectSupplierDialogState extends State<_SelectSupplierDialog> {
  // Placeholder options until the supplier / requirement APIs are available.
  static const _suppliers = [
    'Etasia Interlinings Ltd.',
    'Global Fabrics Inc.',
    'Textile Innovations Co.',
    'Premier Textiles Ltd.',
  ];
  static const _testRequirements = [
    'Physical Properties',
    'Fusing Performance',
    'Post-wash',
    'Glue leaking through',
  ];
  static const _certificates = [
    'OEKO-TEX Certified',
    'ISO 9001 Certified',
    'BSCI Certified',
    'SEDX Certified',
  ];
  static const _sampleFile = _OfferFile('ISO_9001_Certification.pdf', '2.2 MB');

  // Column widths double as flex values, so the table keeps these
  // proportions inside the fixed-width scrolling area.
  static const _widths = [
    50,
    220,
    150,
    160,
    160,
    120,
    200,
    180,
    360,
    320,
    320,
    360,
    100,
  ];
  static final double _tableWidth = _widths
      .fold<int>(0, (a, b) => a + b)
      .toDouble();

  late final List<_OfferRow> _rows;

  // The popup is hidden (not removed, so typed values stay) while the
  // close confirmation is showing.
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    final first = _OfferRow()
      ..supplier = _suppliers.first
      ..offerDate = DateTime(2026, 6, 10)
      ..deliveryDate = DateTime(2026, 11, 10)
      ..traceabilityDoc = _sampleFile
      ..quotationProof = _sampleFile;
    first.offerPrice.text = '2.15';
    first.negotiatedPrice.text = '6.15';
    first.negotiatedBy.text = 'Joybordhan';
    _rows = [first, _OfferRow()];
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _confirmClose() async {
    setState(() => _hidden = true);
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Are you sure you want to close this window?',
    );
    if (!mounted) return;
    if (confirmed == true) {
      Navigator.of(context).pop();
    } else {
      setState(() => _hidden = false);
    }
  }

  Widget _chips(List<String> labels, {required bool blue}) => Wrap(
    spacing: 6,
    runSpacing: 6,
    alignment: WrapAlignment.start,
    children: [
      for (final label in labels)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: blue ? const Color(0x1A2084FF) : const Color(0xFFD9D9D9),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              height: 1.2,
              color: blue ? AppColors.primary : const Color(0xFF2F2F2F),
            ),
          ),
        ),
    ],
  );

  Widget _fileCell(_OfferFile? file, ValueChanged<_OfferFile> onPicked) {
    if (file == null) {
      return FileUploadCell(
        iconAsset: 'assets/icons/upload.png',
        onTap: () => setState(() => onPicked(_sampleFile)),
      );
    }
    return LabeledUploadField(
      fileName: file.name,
      fileSizeLabel: file.size,
      fileIconAsset: 'assets/icons/pdf.png',
      height: 36,
      fillColor: const Color(0x0D000000),
      strokeColor: const Color(0x33000000),
      fileNameColor: AppColors.textPrimary,
      fileTextSize: 14,
      onTap: () {},
      onDownload: () {},
    );
  }

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
      color: Color(0xFF2F2F2F),
    );
    const cellStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
      color: Color(0xFF2F2F2F),
    );

    UniversalListColumn<_OfferRow> column(
      int index,
      String label,
      Widget Function(BuildContext context, _OfferRow row) cell, {
      TextAlign align = TextAlign.center,
    }) => UniversalListColumn<_OfferRow>(
      label: label,
      flex: _widths[index],
      textAlign: align,
      headerStyle: headerStyle,
      valueOf: (_) => '',
      cellBuilder: cell,
    );

    final columns = [
      column(
        0,
        'SL',
        (context, row) => Text('${_rows.indexOf(row) + 1}', style: cellStyle),
      ),
      column(
        1,
        'Supplier',
        (context, row) => TableSelectField(
          hintText: 'System Generate',
          value: row.supplier,
          options: _suppliers,
          onSelected: (v) => setState(() => row.supplier = v),
        ),
      ),
      column(
        2,
        'Offer Date',
        (context, row) => LabeledDateField(
          compact: true,
          hintText: 'Select offer date',
          value: row.offerDate,
          onChanged: (d) => setState(() => row.offerDate = d),
        ),
      ),
      column(
        3,
        'Supplier Offer Price',
        (context, row) => TableTextField(
          hintText: 'Enter supplier offer price',
          controller: row.offerPrice,
          numericOnly: true,
        ),
      ),
      column(
        4,
        'Supplier Negotiated Price',
        (context, row) => TableTextField(
          hintText: 'Enter negotiated price',
          controller: row.negotiatedPrice,
          numericOnly: true,
        ),
      ),
      column(
        5,
        'Currency',
        (context, row) => CurrencySuffix(
          currency: row.currency,
          plain: true,
          onChanged: (v) => setState(() => row.currency = v),
        ),
      ),
      column(
        6,
        'Negotiated By',
        (context, row) => TableTextField(
          hintText: 'Enter a name',
          controller: row.negotiatedBy,
        ),
      ),
      column(
        7,
        'Delivery Date',
        (context, row) => LabeledDateField(
          compact: true,
          hintText: 'Select delivery date',
          value: row.deliveryDate,
          onChanged: (d) => setState(() => row.deliveryDate = d),
        ),
      ),
      column(
        8,
        'Test Requirement',
        (context, row) => _chips(_testRequirements, blue: false),
      ),
      column(
        9,
        'Traceability DOCS',
        (context, row) =>
            _fileCell(row.traceabilityDoc, (f) => row.traceabilityDoc = f),
      ),
      column(
        10,
        'Upload Quotation Proof',
        (context, row) =>
            _fileCell(row.quotationProof, (f) => row.quotationProof = f),
      ),
      column(
        11,
        'Certificate Requirement',
        (context, row) => _chips(_certificates, blue: true),
      ),
      column(
        12,
        'Action',
        (context, row) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FeedbackDotIcon(size: 20, onTap: () {}),
            const SizedBox(width: 12),
            DeleteIconButton(
              size: 20,
              onTap: () => setState(() {
                _rows.remove(row);
                row.dispose();
              }),
            ),
          ],
        ),
      ),
    ];

    return Visibility(
      visible: !_hidden,
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: Dialog(
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1330),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Select Supplier',
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SmallAddCircleButton(
                      size: 24,
                      onTap: () => setState(() => _rows.add(_OfferRow())),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: _confirmClose,
                      child: const Icon(
                        Icons.close,
                        size: 22,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: _tableWidth,
                        child: UniversalTableWidget<_OfferRow>(
                          pageKey: 'price_quotation_select_supplier',
                          rows: _rows,
                          columns: columns,
                          rowHeight: 76,
                          headerHeight: 44,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Center(
                  child: PrimaryButton.addNow(
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Launch Bidding" popup: bid details, requirement chips, an optional
/// comment or image, the suppliers to invite, and the launch / draft actions.
class _LaunchBidDialog extends StatefulWidget {
  const _LaunchBidDialog();

  @override
  State<_LaunchBidDialog> createState() => _LaunchBidDialogState();
}

class _LaunchBidDialogState extends State<_LaunchBidDialog> {
  // Placeholder options until the bidding configuration APIs are available.
  static const _paymentTerms = ['Advance', 'LC at sight', 'Net 30', 'Net 60'];
  static const _testOptions = [
    'Zipper',
    'Button',
    'Snap',
    'Velcro',
    'Hook',
    'Colorfastness',
  ];
  static const _certificateOptions = [
    'OEKO-TEX',
    'ISO 9001',
    'BSCI',
    'SEDX',
    'GOTS',
  ];

  final TextEditingController _itemName = TextEditingController(
    text: 'Woven Interlining',
  );
  final TextEditingController _targetPrice = TextEditingController();
  final TextEditingController _comment = TextEditingController();

  String? _sampleImage;
  String? _commentImage;
  String? _paymentTerm;
  String _currency = 'USD';
  DateTime? _startDate;
  DateTime? _deadline;
  final List<String> _tests = ['Zipper', 'Button', 'Snap', 'Velcro', 'Hook'];
  final List<String> _certificates = ['OEKO-TEX', 'ISO 9001', 'BSCI', 'SEDX'];

  bool _supplierPanelOpen = false;
  String _supplierQuery = '';
  final Set<String> _pendingSuppliers = {};
  final List<String> _selectedSuppliers = [];
  bool _advanceOpen = false;

  @override
  void dispose() {
    _itemName.dispose();
    _targetPrice.dispose();
    _comment.dispose();
    super.dispose();
  }

  Widget _gap([double h = 16]) => SizedBox(height: h);

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: _popupLabelStyle),
  );

  Widget _dropdown(
    String hint,
    List<String> options,
    String? value,
    ValueChanged<String> onSelected,
  ) => FilterDropdownWidget(
    label: value ?? hint,
    options: options,
    onSelected: (v) => setState(() => onSelected(v)),
    width: null,
    height: 46,
    searchable: options.length > 6,
    labelStyle: value == null
        ? _popupHintStyle
        : _popupHintStyle.copyWith(color: AppColors.textPrimary),
    backgroundColor: AppColors.tableHeaderBg,
    borderColor: AppColors.border,
  );

  Widget _chipBox(List<String> chips) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(minHeight: 88),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.tableHeaderBg,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: AppColors.border),
    ),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final chip in List.of(chips))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFD9D9D9),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0x33000000)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(chip, style: _popupLabelStyle.copyWith(fontSize: 12)),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => setState(() => chips.remove(chip)),
                  child: const Icon(
                    Icons.close,
                    size: 14,
                    color: Color(0xFFFF383C),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _requirementField(
    String label,
    String hint,
    List<String> options,
    List<String> chips,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _label(label),
      _dropdown(hint, options, null, (v) {
        if (!chips.contains(v)) chips.add(v);
      }),
      const SizedBox(height: 8),
      _chipBox(chips),
    ],
  );

  Future<void> _pickStart(DateTime date) async {
    setState(() => _startDate = date);
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (time == null || !mounted) return;
    setState(
      () => _startDate = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  // ── Supplier selection ────────────────────────────────────────────────
  Widget _supplierAvatar(double size) => ClipOval(
    child: Image.asset(
      'assets/images/profile .png',
      width: size,
      height: size,
      fit: BoxFit.cover,
    ),
  );

  Widget _supplierPanel() {
    final query = _supplierQuery.trim().toLowerCase();
    final visible = _mockSuggestedSuppliers
        .where((s) => s.name.toLowerCase().contains(query))
        .toList();
    const linkStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.primary,
    );

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                InkWell(
                  onTap: () => setState(
                    () => _pendingSuppliers.addAll(
                      _mockSuggestedSuppliers.map((s) => s.name),
                    ),
                  ),
                  child: const Text('Select all', style: linkStyle),
                ),
                const Text(' - ', style: linkStyle),
                InkWell(
                  onTap: () => setState(_pendingSuppliers.clear),
                  child: const Text('Clear', style: linkStyle),
                ),
                const Spacer(),
                PrimaryButton(
                  label: 'OK',
                  height: 28,
                  width: 52,
                  borderRadius: 4,
                  padding: EdgeInsets.zero,
                  fontSize: 12,
                  onPressed: () => setState(() {
                    _selectedSuppliers
                      ..clear()
                      ..addAll(_pendingSuppliers);
                    _supplierPanelOpen = false;
                  }),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SearchWidget(
              hintText: 'search by supplier name',
              onChanged: (v) => setState(() => _supplierQuery = v),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final supplier in visible)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: Row(
                      children: [
                        _supplierAvatar(32),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      supplier.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: _popupLabelStyle.copyWith(
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.star,
                                    size: 12,
                                    color: Color(0xFFF59E0B),
                                  ),
                                  Text(
                                    supplier.rating,
                                    style: _popupLabelStyle,
                                  ),
                                ],
                              ),
                              Text(
                                'Last Purchase date: ${supplier.lastPurchaseDate} | '
                                'Last Purchase Price: ${supplier.lastPurchasePrice}',
                                overflow: TextOverflow.ellipsis,
                                style: _popupHintStyle.copyWith(
                                  color: const Color(0xFF707070),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Checkbox(
                          value: _pendingSuppliers.contains(supplier.name),
                          onChanged: (checked) => setState(() {
                            if (checked == true) {
                              _pendingSuppliers.add(supplier.name);
                            } else {
                              _pendingSuppliers.remove(supplier.name);
                            }
                          }),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectedSupplierCards() {
    if (_selectedSuppliers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 12.0;
          final width = (constraints.maxWidth - gap * 2) / 3;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final name in _selectedSuppliers)
                Container(
                  width: width,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _supplierAvatar(28),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _popupLabelStyle,
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() {
                          _selectedSuppliers.remove(name);
                          _pendingSuppliers.remove(name);
                        }),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Color(0xFFFF383C),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              color: const Color(0xFFE9E9E9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Launch Bidding',
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Icon(
                      Icons.close,
                      size: 20,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: SizedBox(
                            height: 138,
                            child: ImageUploadDropzone(
                              width: double.infinity,
                              height: 138,
                              compact: true,
                              title: 'Upload physical sample image',
                              fileName: _sampleImage,
                              onChooseFile: () =>
                                  setState(() => _sampleImage = 'sample.png'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 6,
                          child: Column(
                            children: [
                              LabeledTextField(
                                label: 'Item Name',
                                labelStyle: _popupLabelStyle,
                                hintText: '',
                                controller: _itemName,
                                readOnly: true,
                                height: 46,
                              ),
                              _gap(12),
                              LabeledTextField(
                                label: 'Target Price (Optional)',
                                labelStyle: _popupLabelStyle,
                                hintText: 'Enter a amount',
                                hintStyle: _popupHintStyle,
                                controller: _targetPrice,
                                keyboardType: TextInputType.number,
                                height: 46,
                                suffix: CurrencySuffix(
                                  currency: _currency,
                                  onChanged: (v) =>
                                      setState(() => _currency = v),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    _gap(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Payment Term'),
                              _dropdown(
                                'Select payment terms',
                                _paymentTerms,
                                _paymentTerm,
                                (v) => _paymentTerm = v,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: LabeledDateField(
                            label: 'Start Date and Time',
                            labelStyle: _popupLabelStyle,
                            hintText: 'Select date and time',
                            hintStyle: _popupHintStyle,
                            value: _startDate,
                            onChanged: _pickStart,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: LabeledDateField(
                            label: 'Bidding Deadline',
                            labelStyle: _popupLabelStyle,
                            hintText: 'Select Date',
                            hintStyle: _popupHintStyle,
                            value: _deadline,
                            onChanged: (d) => setState(() => _deadline = d),
                          ),
                        ),
                      ],
                    ),
                    _gap(),
                    _requirementField(
                      'Test Requirement',
                      'Select test requirement',
                      _testOptions,
                      _tests,
                    ),
                    _gap(),
                    _requirementField(
                      'Certificate Requirement',
                      'Select certificate',
                      _certificateOptions,
                      _certificates,
                    ),
                    _gap(),
                    _label('Comments'),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: LabeledTextField(
                            label: '',
                            labelGap: 0,
                            hintText: 'Your text here...',
                            hintStyle: _popupHintStyle,
                            controller: _comment,
                            maxLines: 5,
                            minLines: 5,
                            height: 136,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('OR', style: _popupLabelStyle),
                        ),
                        Expanded(
                          child: SizedBox(
                            height: 136,
                            child: ImageUploadDropzone(
                              width: double.infinity,
                              height: 136,
                              compact: true,
                              title: 'Upload physical sample image',
                              fileName: _commentImage,
                              onChooseFile: () =>
                                  setState(() => _commentImage = 'comment.png'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _gap(),
                    _label('Select Supplier'),
                    FilterDropdownWidget(
                      label: _selectedSuppliers.isEmpty
                          ? 'Select supplier'
                          : '${_selectedSuppliers.length} selected',
                      width: null,
                      height: 46,
                      labelStyle: _popupHintStyle,
                      backgroundColor: AppColors.tableHeaderBg,
                      borderColor: AppColors.border,
                      onTap: () => setState(() {
                        _supplierPanelOpen = !_supplierPanelOpen;
                        if (_supplierPanelOpen) {
                          _pendingSuppliers
                            ..clear()
                            ..addAll(_selectedSuppliers);
                        }
                      }),
                    ),
                    if (_supplierPanelOpen) _supplierPanel(),
                    _selectedSupplierCards(),
                    _gap(),
                    InkWell(
                      onTap: () => setState(() => _advanceOpen = !_advanceOpen),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD6E8FF),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.uploadFieldBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Advance Settings',
                                style: _popupLabelStyle,
                              ),
                            ),
                            Icon(
                              _advanceOpen
                                  ? Icons.arrow_drop_up
                                  : Icons.arrow_drop_down,
                              color: AppColors.textPrimary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_advanceOpen)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'No advanced settings configured.',
                          style: _popupHintStyle,
                        ),
                      ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SecondaryButton(
                          label: 'Save as draft',
                          backgroundColor: AppColors.dropdownBg,
                          borderColor: AppColors.filterButtonBorder,
                          height: 46,
                          borderRadius: 6,
                          expandForText: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 16),
                        PrimaryButton(
                          label: 'Launch Bidding',
                          height: 46,
                          borderRadius: 6,
                          expandForText: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
