import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/price_trend_chart_widget.dart';
import '../../../../widgets/stat_card_widget.dart';
import '../../../../widgets/universal_table_widget.dart';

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

class _SupplierBidRow {
  final String supplier;
  final String source;

  /// Null for a live bid; otherwise who added the supplier manually.
  final String? addedBy;
  final String offerPrice;
  final String negotiatedPrice;
  final String offeredValue;
  final String csVsOffer;
  final String rating;

  const _SupplierBidRow(
    this.supplier,
    this.source,
    this.rating, {
    this.addedBy,
    this.offerPrice = '-',
    this.negotiatedPrice = '-',
    this.offeredValue = '-',
    this.csVsOffer = '-',
  });
}

// Placeholder data until the bidding API is available.
const _costSheets = [
  _CostSheetRow(
    'G26-585',
    'AFG-LW CK86',
    'Redtape',
    '0.102',
    '5152.50',
    r'$2.260',
    r'$11,644.65',
  ),
  _CostSheetRow(
    'G26-586',
    'AFG-LW CK87',
    'Redtape',
    '0.105',
    '5200.00',
    r'$2.260',
    r'$12,000.00',
  ),
  _CostSheetRow(
    'G26-587',
    'AFG-LW CK88',
    'Redtape',
    '0.110',
    '5250.25',
    r'$2.260',
    r'$12,250.25',
  ),
  _CostSheetRow(
    'G26-588',
    'AFG-LW CK89',
    'Redtape',
    '0.115',
    '5300.50',
    r'$2.260',
    r'$12,600.50',
  ),
  _CostSheetRow(
    'G26-589',
    'AFG-LW CK90',
    'Redtape',
    '0.120',
    '5350.75',
    r'$2.260',
    r'$12,950.75',
  ),
  _CostSheetRow(
    'G26-590',
    'AFG-LW CK91',
    'Redtape',
    '0.125',
    '5400.00',
    r'$2.260',
    r'$13,300.00',
  ),
  _CostSheetRow(
    'G26-591',
    'AFG-LW CK92',
    'Redtape',
    '0.130',
    '5450.25',
    r'$2.260',
    r'$13,650.25',
  ),
  _CostSheetRow(
    'G26-592',
    'AFG-LW CK93',
    'Redtape',
    '0.135',
    '5500.50',
    r'$2.260',
    r'$14,000.50',
  ),
  _CostSheetRow(
    'G26-593',
    'AFG-LW CK94',
    'Redtape',
    '0.140',
    '5550.75',
    r'$2.260',
    r'$14,350.75',
  ),
  _CostSheetRow(
    'G26-594',
    'AFG-LW CK95',
    'Redtape',
    '0.145',
    '5600.00',
    r'$2.260',
    r'$14,700.00',
  ),
];

const _bids = [
  _SupplierBidRow('GreenTech Solutions', 'Non- Nominated', '4.8'),
  _SupplierBidRow('EcoWave Innovations', 'Nominated', '4.6'),
  _SupplierBidRow('SolarFuture Corp.', 'Non- Nominated', '4.9'),
  _SupplierBidRow('WindPower Unlimited', 'Nominated', '4.4'),
  _SupplierBidRow('BioEnergy Dynamics', 'Non- Nominated', '4.7'),
  _SupplierBidRow('HydroTech Ventures', 'Nominated', '4.5'),
  _SupplierBidRow('Renewable Innovations Inc.', 'Non- Nominated', '4.8'),
  _SupplierBidRow('SmartGrid Technologies', 'Nominated', '4.9'),
  _SupplierBidRow('Clean Energy Solutions', 'Non- Nominated', '4.6'),
  _SupplierBidRow('FutureEnergy Corp.', 'Nominated', '5.0'),
  _SupplierBidRow(
    'EcoWave Innovations',
    'Nominated',
    '4.6',
    addedBy: 'Joybordhan',
    offerPrice: r'$1.205',
    negotiatedPrice: r'$1.015',
    offeredValue: r'$60,000.00',
    csVsOffer: r'-$3,000.00',
  ),
  _SupplierBidRow(
    'WindPower Unlimited',
    'Nominated',
    '4.4',
    addedBy: 'Joybordhan',
    offerPrice: r'$1.175',
    negotiatedPrice: r'$0.950',
    offeredValue: r'$45,000.00',
    csVsOffer: r'-$1,500.00',
  ),
];

const _pricePoints = [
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

const _green = Color(0xFF34C759);
const _blue = Color(0xFF2084FF);

/// A completed bid: its budget, the cost sheets, and every supplier's bid.
class CompleteBidDetailPage extends StatelessWidget {
  final String quotationNo;

  const CompleteBidDetailPage({super.key, this.quotationNo = 'PQ-1548736'});

  static const _chartTableHeight = 420.0;

  TextStyle get _cellStyle => AppTextStyles.tableData.copyWith(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF2F2F2F),
  );

  TextStyle get _headerStyle =>
      _cellStyle.copyWith(fontWeight: FontWeight.w400);

  TextStyle get _labelStyle =>
      _cellStyle.copyWith(color: const Color(0xFF707070));

  TextStyle get _linkStyle => _cellStyle.copyWith(
    color: _blue,
    decoration: TextDecoration.underline,
    decorationColor: _blue,
  );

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
                _buildHeader(context, isLaptop),
                const SizedBox(height: 20),
                _buildStatCards(context, isLaptop),
                const SizedBox(height: 16),
                _buildOverview(),
                const SizedBox(height: 16),
                _buildChartAndCostSheets(),
                const SizedBox(height: 16),
                _buildBidsTable(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context, bool isLaptop) {
    final crumbs = [
      'Dashboard',
      'Price Quotation',
      'Complete Bid List',
      quotationNo,
    ];
    const routes = <String?>['/dev/dashboard', null, '/dev/complete-bid-list'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Price Quotation',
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
              const HeaderTitle(title: 'Price Quotation'),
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
        SecondaryButton(
          label: 'Save Draft',
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () {},
        ),
        SecondaryButton(
          label: 'Re-Launch Bidding',
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () {},
        ),
        PrimaryButton(
          label: 'Send for CEO Approval',
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () {},
        ),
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
  Widget _buildStatCards(BuildContext context, bool isLaptop) {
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
        label: 'Total Required Qty (Mtr)',
        value: '48,402.5',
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
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          boxShadow: _cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Concern Merchant',
              style: _cellStyle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _showMerchantDialog(context),
              child: Text(
                'Joybordhan Sarkar',
                style: _linkStyle.copyWith(fontSize: 18),
              ),
            ),
          ],
        ),
      ),
    ];
    final spacing = isLaptop ? 8.0 : 16.0;
    final columns = Responsive.getDeviceType(context) == DeviceType.mobile
        ? 2
        : cards.length;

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

  // ── Concern merchant popup ────────────────────────────────────────────
  void _showMerchantDialog(BuildContext context) {
    Widget card(Widget child) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: child,
    );

    Widget info(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: Text(
              '$label:',
              style: _cellStyle.copyWith(fontWeight: FontWeight.w400),
            ),
          ),
          Text(value, style: _cellStyle.copyWith(fontWeight: FontWeight.w400)),
        ],
      ),
    );

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.pageBackground,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 552),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 18,
                ),
                color: const Color(0xFFE5E5E5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Concern Merchant Details',
                        style: AppTextStyles.pageTitle.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(dialogContext).pop(),
                      child: const Icon(
                        Icons.close,
                        size: 22,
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
                      card(
                        Row(
                          children: [
                            ClipOval(
                              child: Image.asset(
                                'assets/images/profile .png',
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Joybordhan Sarkar',
                                  style: _cellStyle.copyWith(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Product Merchandiser',
                                  style: _labelStyle.copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Employee Information',
                              style: _cellStyle.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(width: 48, height: 2, color: _blue),
                            const SizedBox(height: 16),
                            info('Email Address', 'joybordhan223@gmail.com'),
                            info('Phone Number', '01725950565'),
                            info('Department', 'Merchandiser'),
                            info('Team Leader', 'Tex Raihan'),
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
      ),
    );
  }

  // ── Overview ──────────────────────────────────────────────────────────
  Widget _buildOverview() {
    Widget field(String label, Widget value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _labelStyle),
          const SizedBox(height: 6),
          value,
        ],
      ),
    );
    Widget text(String value) => Text(value, style: _cellStyle);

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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field('Item Name:', text('Woven Interlining')),
              field('Category:', text('Fabric')),
              field('Source:', text('Nominated')),
              field(
                'Bidding Link:',
                Text('bids.texora360.com', style: _linkStyle),
              ),
              field('Bidding Deadline:', text('20 Jul 2026')),
              field('Invited Supplier:', text('12')),
              field('Bids Received:', text('10')),
              field(
                'Bidding Status:',
                Align(
                  alignment: Alignment.centerLeft,
                  child: _pill('Bid Completed', _blue),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Rounded status pill. [width] / [height] fix its size (the Method pills
  /// are 100 wide); otherwise it hugs its text.
  Widget _pill(
    String label,
    Color color, {
    double? width,
    double? height,
    double verticalPadding = 4,
    double horizontalPadding = 12,
    double fontSize = 12,
  }) => Container(
    width: width,
    height: height,
    alignment: width != null || height != null ? Alignment.center : null,
    padding: EdgeInsets.symmetric(
      horizontal: horizontalPadding,
      vertical: verticalPadding,
    ),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: Colors.white,
      ),
    ),
  );

  // ── Chart + cost sheets ───────────────────────────────────────────────
  Widget _buildChartAndCostSheets() {
    const chart = PriceTrendChart(
      averageLabel: r'Avg. Price $1.50',
      points: _pricePoints,
    );

    final table = Container(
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
            child: Text(
              'Cost Sheets',
              style: AppTextStyles.pageTitle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: UniversalTableWidget<_CostSheetRow>(
              pageKey: 'complete_bid_detail_cost_sheets',
              rows: _costSheets,
              pinHeader: true,
              rowHeight: 38,
              headerHeight: 40,
              columns: [
                _column<_CostSheetRow>('CS number', 11, (r) => r.csNumber),
                _column<_CostSheetRow>(
                  'Style Number',
                  14,
                  (r) => r.styleNumber,
                ),
                _column<_CostSheetRow>('Buyer', 12, (r) => r.buyer),
                _column<_CostSheetRow>('Consumption', 12, (r) => r.consumption),
                _column<_CostSheetRow>(
                  'Required Qty',
                  14,
                  (r) => r.requiredQty,
                  cell: (context, r) => Text.rich(
                    TextSpan(
                      text: r.requiredQty,
                      style: _cellStyle,
                      children: [
                        TextSpan(
                          text: ' (Mtr)',
                          style: _cellStyle.copyWith(fontSize: 10),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                _column<_CostSheetRow>(
                  'Budget Price',
                  12,
                  (r) => r.budgetPrice,
                ),
                _column<_CostSheetRow>(
                  'Budget Value',
                  13,
                  (r) => r.budgetValue,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 1100) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 340, child: chart),
              const SizedBox(height: 16),
              SizedBox(height: _chartTableHeight, child: table),
            ],
          );
        }
        return SizedBox(
          height: _chartTableHeight,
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

  // ── Supplier bids ─────────────────────────────────────────────────────
  Widget _buildBidsTable() {
    const green = Color(0xFF22BB33);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: UniversalTableWidget<_SupplierBidRow>(
        pageKey: 'complete_bid_detail_bids',
        rows: _bids,
        rowHeight: 56,
        headerHeight: 48,
        columns: [
          _column<_SupplierBidRow>('Rank', 6, (r) => '${_bids.indexOf(r) + 1}'),
          _column<_SupplierBidRow>('Supplier Name', 16, (r) => r.supplier),
          _column<_SupplierBidRow>('Source', 10, (r) => r.source),
          _column<_SupplierBidRow>(
            'Method',
            12,
            (r) => r.addedBy == null ? 'Live Bid' : 'Added by ${r.addedBy}',
            cell: (context, r) => r.addedBy == null
                ? _pill(
                    'Live Bid',
                    _green,
                    width: 100,
                    height: 32,
                    verticalPadding: 1.5,
                    horizontalPadding: 7,
                    fontSize: 14,
                  )
                : _pill(
                    'Added by\n${r.addedBy}',
                    _blue,
                    width: 100,
                    verticalPadding: 4,
                    horizontalPadding: 7,
                    fontSize: 14,
                  ),
          ),
          _column<_SupplierBidRow>(
            'Supplier\noffer Price',
            10,
            (r) => r.offerPrice,
          ),
          _column<_SupplierBidRow>(
            'Negotiated\nPrice',
            10,
            (r) => r.negotiatedPrice,
          ),
          _column<_SupplierBidRow>('Offered\nValue', 11, (r) => r.offeredValue),
          _column<_SupplierBidRow>(
            'CS vs Offer',
            11,
            (r) => r.csVsOffer,
            cell: (context, r) => Text(
              r.csVsOffer,
              style: _cellStyle.copyWith(
                color: r.csVsOffer == '-' ? null : green,
              ),
            ),
          ),
          _column<_SupplierBidRow>(
            'Rating',
            8,
            (r) => r.rating,
            cell: (context, r) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star, size: 14, color: Color(0xFFF59E0B)),
                const SizedBox(width: 2),
                Text(r.rating, style: _cellStyle),
              ],
            ),
          ),
          _column<_SupplierBidRow>(
            'Comments',
            8,
            (r) => '',
            cell: (context, r) => r.addedBy == null
                ? Text('-', style: _cellStyle)
                : FeedbackDotIcon(size: 18, onTap: () {}),
          ),
        ],
      ),
    );
  }

  UniversalListColumn<T> _column<T>(
    String label,
    int flex,
    String Function(T row) value, {
    Widget Function(BuildContext context, T row)? cell,
  }) => UniversalListColumn<T>(
    label: label,
    flex: flex,
    textAlign: TextAlign.center,
    headerStyle: _headerStyle,
    valueOf: value,
    cellBuilder:
        cell ??
        (context, row) => Text(
          value(row),
          style: _cellStyle,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
  );
}
