import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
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

class _SupplierOfferRow {
  final String supplier;
  final String source;
  final String negotiatedBy;
  final String offerPrice;
  final String negotiatedPrice;
  final String offeredValue;
  final String csVsOffer;
  final String rating;

  const _SupplierOfferRow(
    this.supplier,
    this.source,
    this.negotiatedBy,
    this.offerPrice,
    this.negotiatedPrice,
    this.offeredValue,
    this.csVsOffer,
    this.rating,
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
  _CostSheetRow(
    'G26-594',
    'AFG-LW CK95',
    'Zara',
    '0.150',
    '4500.50',
    r'$2.500',
    r'$11,250.75',
  ),
];

const _mockOffers = [
  _SupplierOfferRow(
    'Dahlia Textiles',
    'Nominated',
    'Kieran Lee',
    r'$0.980',
    r'$0.870',
    r'$30,000.00',
    r'-$500.00',
    '4.2',
  ),
  _SupplierOfferRow(
    'Etasia Interlinings Ltd.',
    'Nominated',
    'Joybordhan',
    r'$1.205',
    r'$1.015',
    r'$60,000.00',
    r'-$3,000.00',
    '4.6',
  ),
  _SupplierOfferRow(
    'Blair Fabrics Inc.',
    'Nominated',
    'Marissa Tang',
    r'$1.350',
    r'$1.100',
    r'$75,000.00',
    r'-$2,500.00',
    '4.8',
  ),
  _SupplierOfferRow(
    'Crest Weave Co.',
    'Nominated',
    'Evelyn Marks',
    r'$1.400',
    r'$1.200',
    r'$50,000.00',
    r'-$1,500.00',
    '4.5',
  ),
  _SupplierOfferRow(
    'Elysian Fabrics',
    'Nominated',
    'Nina Patel',
    r'$1.250',
    r'$1.050',
    r'$65,000.00',
    r'-$2,000.00',
    '4.7',
  ),
  _SupplierOfferRow(
    'Fusion Threads',
    'Nominated',
    'Carlos Gomez',
    r'$1.150',
    r'$0.950',
    r'$40,000.00',
    r'-$1,000.00',
    '4.3',
  ),
  _SupplierOfferRow(
    'Garnet Fabrics Ltd.',
    'Nominated',
    'Sophia Chen',
    r'$1.450',
    r'$1.250',
    r'$55,000.00',
    r'-$2,200.00',
    '4.9',
  ),
  _SupplierOfferRow(
    'Haven Textiles',
    'Nominated',
    'Jordan Kim',
    r'$1.300',
    r'$1.100',
    r'$45,000.00',
    r'-$800.00',
    '4.4',
  ),
  _SupplierOfferRow(
    'Ivy Fabrics Inc.',
    'Nominated',
    'Liam Johnson',
    r'$1.080',
    r'$0.900',
    r'$45,000.00',
    r'-$300.00',
    '4.1',
  ),
  _SupplierOfferRow(
    'Jade Weaving Co.',
    'Nominated',
    'Amara Bell',
    r'$1.500',
    r'$1.300',
    r'$70,000.00',
    r'-$2,700.00',
    '4.8',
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

/// Price Quotation as it looks once suppliers have been selected: the
/// compared offers plus the Submit / Save as Draft / Cancel actions.
class PriceQuotationSendApprovalPage extends StatelessWidget {
  const PriceQuotationSendApprovalPage({super.key});

  static const _quotationRoute = '/dev/price-quotation';
  static const _tableHeight = 420.0;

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

  TextStyle get _overviewLabelStyle =>
      _cellStyle.copyWith(color: const Color(0xFF707070));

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
                _buildChartAndTable(),
                const SizedBox(height: 16),
                _buildOffersTable(),
                const SizedBox(height: 24),
                _buildFooterActions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context, bool isLaptop) {
    const crumbs = ['Dashboard', 'Awaiting Approval', 'Price Quotation'];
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
              const Breadcrumb(crumbs: crumbs),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Price Quotation'),
              Breadcrumb(crumbs: crumbs),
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
        SecondaryButton(
          label: 'Save as Draft',
          icon: Icons.save_outlined,
          iconLeading: true,
          outlined: true,
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () {},
        ),
        SecondaryButton(
          label: 'Select Supplier',
          icon: Icons.add,
          iconLeading: true,
          backgroundColor: const Color(0x4D000000),
          borderColor: const Color(0x1A191919),
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () => context.go(_quotationRoute),
        ),
        PrimaryButton(
          label: 'Submit',
          icon: Icons.done_all,
          iconLeading: true,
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
    const cards = [
      StatCardWidget(
        label: 'Total Budgeted Value',
        value: r'$103,425.70',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      StatCardWidget(
        label: 'Avg. Budgeted price',
        value: r'$2.260',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      StatCardWidget(
        label: 'Total Required Qty',
        value: '48,402.5',
        unit: 'MTR',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
      StatCardWidget(
        label: 'Total Selected USN',
        value: '10',
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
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

  // ── Overview ──────────────────────────────────────────────────────────
  Widget _buildOverview() {
    Widget field(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _overviewLabelStyle),
          const SizedBox(height: 6),
          Text(value, style: _cellStyle),
        ],
      ),
    );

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
              field('Item Name:', 'Woven Interlining'),
              field('Category:', 'Fabric'),
              field('Source:', 'Nominated'),
              field('Select Supplier:', '10'),
            ],
          ),
        ],
      ),
    );
  }

  // ── Chart + cost sheets ───────────────────────────────────────────────
  Widget _buildChartAndTable() {
    const chart = PriceTrendChart(
      averageLabel: r'Avg. Price $1.50',
      points: _mockPricePoints,
    );

    final table = Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: UniversalTableWidget<_CostSheetRow>(
        pageKey: 'price_quotation_send_approval_cost_sheets',
        rows: _mockCostSheets,
        pinHeader: true,
        rowHeight: 38,
        headerHeight: 40,
        columns: [
          _column<_CostSheetRow>('CS number', 11, (r) => r.csNumber),
          _column<_CostSheetRow>('Style Number', 14, (r) => r.styleNumber),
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
                    text: ' (MTR)',
                    style: _cellStyle.copyWith(fontSize: 10),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ),
          _column<_CostSheetRow>('Budget Price', 12, (r) => r.budgetPrice),
          _column<_CostSheetRow>('Budget Value', 13, (r) => r.budgetValue),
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
              SizedBox(height: _tableHeight, child: table),
            ],
          );
        }
        return SizedBox(
          height: _tableHeight,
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

  // ── Supplier offers ───────────────────────────────────────────────────
  Widget _buildOffersTable() {
    const green = Color(0xFF22BB33);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: UniversalTableWidget<_SupplierOfferRow>(
        pageKey: 'price_quotation_send_approval_offers',
        rows: _mockOffers,
        rowHeight: 40,
        headerHeight: 48,
        columns: [
          _column<_SupplierOfferRow>(
            'Rank',
            6,
            (r) => '${_mockOffers.indexOf(r) + 1}',
          ),
          _column<_SupplierOfferRow>('Supplier Name', 16, (r) => r.supplier),
          _column<_SupplierOfferRow>('Source', 10, (r) => r.source),
          _column<_SupplierOfferRow>(
            'Negotiated By',
            12,
            (r) => r.negotiatedBy,
          ),
          _column<_SupplierOfferRow>(
            'Supplier\noffer Price',
            10,
            (r) => r.offerPrice,
          ),
          _column<_SupplierOfferRow>(
            'Negotiated\nPrice',
            10,
            (r) => r.negotiatedPrice,
          ),
          _column<_SupplierOfferRow>(
            'Offered\nValue',
            11,
            (r) => r.offeredValue,
          ),
          _column<_SupplierOfferRow>(
            'CS vs Offer',
            11,
            (r) => r.csVsOffer,
            cell: (context, r) =>
                Text(r.csVsOffer, style: _cellStyle.copyWith(color: green)),
          ),
          _column<_SupplierOfferRow>(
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
          _column<_SupplierOfferRow>(
            'Comments',
            8,
            (r) => '',
            cell: (context, r) => FeedbackDotIcon(size: 18, onTap: () {}),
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

  // ── Footer ────────────────────────────────────────────────────────────
  Widget _buildFooterActions(BuildContext context) {
    return Center(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: () => context.go(_quotationRoute),
            icon: const Icon(Icons.close, size: 14, color: Color(0xFFFF383C)),
            label: Text(
              'Cancel',
              style: _cellStyle.copyWith(
                fontSize: 14,
                color: const Color(0xFFFF383C),
              ),
            ),
          ),
          PrimaryButton(
            label: 'Submit',
            icon: Icons.done_all,
            iconLeading: true,
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: () {},
          ),
          SecondaryButton(
            label: 'Save as Draft',
            icon: Icons.save_outlined,
            iconLeading: true,
            outlined: true,
            height: 46,
            borderRadius: 6,
            expandForText: true,
            onPressed: () {},
          ),
        ],
      ),
    );
  }
}
