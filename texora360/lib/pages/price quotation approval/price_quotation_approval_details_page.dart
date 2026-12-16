import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/models/item_detail_comment_model.dart';
import 'package:texora360/models/price_quotation_approval_model.dart';
import 'package:texora360/models/price_quotation_row_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/costing_activity_widget.dart';
import 'package:texora360/widgets/item_detail_comments_widget.dart';
import 'package:texora360/widgets/stat_card_widget.dart';

import '../../../widgets/breadcrumb.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/universal_table_widget.dart';

class PriceQuotationApprovalDetailsPage extends StatefulWidget {
  final int? eventId;
  final String? quotationNo;

  /// Set when opened from a Price Approvals row: the page then shows that
  /// one item, even before it has a bid.
  final int? orderBookId;
  final int? itemId;

  /// The row's [PriceQuotationStatus] name, shown beside the title.
  final String? statusName;
  final FetchApi? api;

  const PriceQuotationApprovalDetailsPage({
    super.key,
    this.eventId,
    this.quotationNo,
    this.orderBookId,
    this.itemId,
    this.statusName,
    this.api,
  });

  @override
  State<PriceQuotationApprovalDetailsPage> createState() =>
      _PriceQuotationApprovalDetailsPageState();
}

class _PriceQuotationApprovalDetailsPageState
    extends State<PriceQuotationApprovalDetailsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  _ApprovalDetailsData? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PriceQuotationApprovalDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventId != widget.eventId ||
        oldWidget.quotationNo != widget.quotationNo ||
        oldWidget.itemId != widget.itemId) {
      _data = null;
      _load();
    }
  }

  /// The row's item from its cost sheet; null when not opened from a row.
  Future<_ItemInfo?> _loadItem() async {
    final orderBookId = widget.orderBookId;
    if (orderBookId == null || widget.itemId == null) return null;
    final data = await _api.fetchOrderCostSheet(orderBookId);
    for (final item in data.costSheet?.items ?? const <CostSheetLine>[]) {
      if (item.id != widget.itemId) continue;
      return _ItemInfo(
        category: _categoryLabel(item.category),
        csNumber: _orDash(data.costSheet!.orderNo),
        orderBookId: orderBookId,
        style: _orDash(data.orderBook.styleNum),
        usn: _orDash(item.usn),
        buyer: _orDash(data.orderBook.buyerName),
        source: _orDash(item.source),
        costPrice: item.price,
        approvedPrice: item.approvedPrice,
        itemName: _orDash(item.itemName),
        description: _orDash(item.description),
        budgetValue: item.budgetValue,
      );
    }
    throw 'The item was not found on its cost sheet.';
  }

  String? get _rowStatus {
    for (final status in PriceQuotationStatus.values) {
      if (status.name == widget.statusName) return status.label;
    }
    return null;
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final item = await _loadItem();
      var eventId = widget.eventId;
      if (eventId == null && item == null) {
        final list = await _api.fetchCompleteBids(
          search: widget.quotationNo ?? '',
          pageSize: 1,
        );
        if (list.items.isEmpty) {
          throw 'No price quotation was found.';
        }
        eventId = list.items.first.eventId;
      }
      final _ApprovalDetailsData data;
      if (eventId == null) {
        data = _ApprovalDetailsData.noBid(
          item!,
          _rowStatus ?? PriceQuotationStatus.waitingForBidding.label,
        );
      } else {
        final results = await Future.wait<Object>([
          _api.fetchBiddingDetails(eventId),
          _api.fetchBidQuotation(eventId),
        ]);
        data = _ApprovalDetailsData.fromBackend(
          results[0] as BiddingDetails,
          results[1] as Map<String, dynamic>,
          item: item,
          rowStatus: _rowStatus,
        );
      }
      if (!mounted) return;
      setState(() => _data = data);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(status: data?.status),
                const SizedBox(height: 20),
                if (data == null)
                  _LoadStatus(error: _error, onRetry: _load)
                else ...[
                  _StatCardsRow(data: data),
                  const SizedBox(height: 16),
                  _QuotationSummary(data: data),
                  const SizedBox(height: 16),
                  PriceQuotationApprovalTableWidget(
                    rows: data.rows,
                    onRowTap: (row) {
                      showDialog<void>(
                        context: context,
                        builder: (context) => ItemDetailCommentsDialog(
                          title: row.supplierName,
                          headerLabel: 'Supplier Name',
                          statusPillLabel: row.oas ? 'Approved' : data.status,
                          details: [
                            DetailField('Source', row.source),
                            DetailField('Budget Price', row.budgetPrice),
                            DetailField('Bid Price', row.bidPrice),
                            DetailField(
                              'Approved Price',
                              row.approvedPrice,
                              highlight: row.approvedPrice != '-',
                            ),
                            DetailField(
                              'Approved Value',
                              row.approvedValue,
                              highlight: row.approvedValue != '-',
                            ),
                            DetailField(
                              'Variance',
                              '${row.pnl} ${row.pnlPercentage}',
                              highlight: row.pnl != '-',
                            ),
                            DetailField('Bid Date', row.offerDate),
                            const DetailField('Delivery Date', '-'),
                            DetailField('Collected By', row.collectedBy),
                            DetailField('Rating', row.rating),
                          ],
                          columns: 4,
                          attachments: const [],
                          compactWidth: 858,
                          minimumHeight: (MediaQuery.sizeOf(context).height *
                                  0.68)
                              .clamp(500.0, 650.0),
                          comments: const [],
                          commentSource: row.itemId <= 0
                              ? null
                              : CommentThreadSource(
                                  load: () =>
                                      _api.fetchItemActivities(row.itemId),
                                  send: (text, replyTo) async {
                                    await _api.postActivityComment(
                                      replyTo?.entityType ?? 'item',
                                      replyTo?.entityId ?? row.itemId,
                                      text,
                                      parentId: replyTo?.id,
                                    );
                                  },
                                ),
                          showCommentRefs: false,
                          initiallyShowComments: true,
                        ),
                      );
                    },
                  ),
                  if (data.rows.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      color: AppColors.surface,
                      alignment: Alignment.center,
                      child: Text('No bids yet', style: AppTextStyles.tableData),
                    ),
                  const SizedBox(height: 20),
                  if (data.activitySteps.isNotEmpty)
                    _Section(
                      title: 'Price Approval Activity',
                      child: CostingActivityTimeline(
                        title: '',
                        completedThrough: data.activitySteps.length - 1,
                        steps: data.activitySteps,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String? status;

  const _TopBar({this.status});

  static void _print() {}

  @override
  Widget build(BuildContext context) {
    final titleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const HeaderTitle(title: 'Price Approval Details'),
            if (status != null) _StatusPill(status: status!),
          ],
        ),
        const SizedBox(height: 4),
        Breadcrumb(
          crumbs: const [
            'Dashboard',
            'Price Approvals',
            'Price Approval Details',
          ],
          onCrumbTap: (index) {
            if (index == 1) {
              context.go('/dev/price-quotation-approval');
            }
          },
        ),
      ],
    );

    final rightSide = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SecondaryButton(
          label: 'Print',
          icon: Icons.print_outlined,
          borderColor: AppColors.filterButtonBorder,
          onPressed: _print,
        ),
        const SizedBox(width: 10),
        const NotificationIconButton(),
        const SizedBox(width: 10),
        const ChatIconButton(),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleColumn),
                  const SizedBox(width: 10),
                  rightSide,
                ],
              ),
            ],
          );
        }

        return SizedBox(
          width: double.infinity,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              titleColumn,
              rightSide,
            ],
          ),
        );
      },
    );
  }
}

class _StatCardsRow extends StatelessWidget {
  final _ApprovalDetailsData data;

  const _StatCardsRow({required this.data});

  static const double _spacing = 16;

  @override
  Widget build(BuildContext context) {
    final pnl = data.pnl;
    final cards = [
      StatCardWidget(
        label: 'Budgeted Value',
        value: _money(data.budgetedValue),
        labelColor: const Color(0xFF2F2F2F),
      ),
      StatCardWidget(
        label: 'Approved Value',
        value: _money(data.approvedValue),
        labelColor: const Color(0xFF2F2F2F),
      ),
      StatCardWidget(
        label: 'P&L',
        value: pnl == null
            ? '-'
            : '${pnl < 0 ? '-' : ''}\$${_number(pnl.abs())}',
        labelColor: const Color(0xFF2F2F2F),
      ),
      StatCardWidget(
        label: 'P&L %',
        value: pnl == null || data.budgetedValue == 0
            ? '-'
            : '${(pnl / data.budgetedValue * 100).toStringAsFixed(2)}%',
        labelColor: const Color(0xFF2F2F2F),
      ),
    ];

    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet || DeviceType.laptop => 3,
      DeviceType.desktop => cards.length,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - _spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }
}

class _QuotationSummary extends StatelessWidget {
  final _ApprovalDetailsData data;

  const _QuotationSummary({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Item Category: ${data.item.category}',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.2,
              letterSpacing: 0,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 12),
          _QuotationInfo(item: data.item),
        ],
      ),
    );
  }
}

class _QuotationInfo extends StatelessWidget {
  final _ItemInfo item;

  const _QuotationInfo({required this.item});

  @override
  Widget build(BuildContext context) {
    final isCompact = Responsive.getDeviceType(context) == DeviceType.mobile;
    final orderBookId = item.orderBookId;
    final sheet = '/dev/cost-sheet/details?orderBookId=$orderBookId';
    final VoidCallback? openSheet = orderBookId <= 0
        ? null
        : () => context.go(sheet);
    // The cost sheet, with this item's popup open.
    final VoidCallback? openItem = orderBookId <= 0 || item.usn == '-'
        ? openSheet
        : () => context.go('$sheet&usn=${Uri.encodeQueryComponent(item.usn)}');

    final cells = [
      _InfoItem(label: 'CS Number:', value: item.csNumber, onTap: openSheet),
      _InfoItem(label: 'Style:', value: item.style),
      _InfoItem(label: 'USN Number:', value: item.usn, onTap: openItem),
      _InfoItem(label: 'Buyer:', value: item.buyer),
      _InfoItem(label: 'Source:', value: item.source),
      _InfoItem(
        label: 'Cost Price:',
        value: _money(item.costPrice),
        onTap: openItem,
      ),
      _InfoItem(
        label: 'Approved Price:',
        value: _money(item.approvedPrice),
        onTap: openItem,
      ),
    ];
    final name = _InfoItem(label: 'Item Name:', value: item.itemName);
    final description = _InfoItem(
      label: 'Item Description:',
      value: item.description,
    );

    if (isCompact) {
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final cell in [...cells, name, description])
            SizedBox(width: 220, child: cell),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final cell in cells) Expanded(child: cell)],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: name),
            Expanded(flex: 5, child: description),
          ],
        ),
      ],
    );
  }
}

class _InfoItem extends StatelessWidget {
  final String label;
  final String value;

  /// Set: the value is a link (unless it is a dash).
  final VoidCallback? onTap;

  const _InfoItem({required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isLink = onTap != null && value != '-';
    final text = Text(
      value,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: isLink ? const Color(0xFF2084FF) : const Color(0xFF333333),
        decoration: isLink ? TextDecoration.underline : null,
        decorationColor: const Color(0xFF2084FF),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: SizedBox(
        height: 61,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w400,
                height: 1.2,
                color: Color(0xFF777777),
              ),
            ),
            const SizedBox(height: 5),
            isLink ? InkWell(onTap: onTap, child: text) : text,
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;

  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    var color = const Color(0xFFF59E0B);
    if (status == PriceQuotationStatus.approved.label) {
      color = const Color(0xFF2A9D8F);
    } else if (status == PriceQuotationStatus.waitingForBidding.label) {
      color = PriceQuotationStatus.waitingForBidding.color;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;

  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppTextStyles.pageTitle.copyWith(fontSize: 16)),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _LoadStatus extends StatelessWidget {
  final String? error;
  final VoidCallback onRetry;

  const _LoadStatus({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 300,
    child: Center(
      child: error == null
          ? const CircularProgressIndicator()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Failed to load price quotation',
                    style: AppTextStyles.pageTitle),
                const SizedBox(height: 8),
                Text(error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                SecondaryButton(label: 'Retry', onPressed: onRetry),
              ],
            ),
    ),
  );
}

/// What the item box shows.
class _ItemInfo {
  final String category;
  final String csNumber;
  final int orderBookId;
  final String style;
  final String usn;
  final String buyer;
  final String source;
  final double costPrice;
  final double approvedPrice;
  final String itemName;
  final String description;
  final double budgetValue;

  const _ItemInfo({
    required this.category,
    required this.csNumber,
    required this.orderBookId,
    required this.style,
    required this.usn,
    required this.buyer,
    required this.source,
    required this.costPrice,
    required this.approvedPrice,
    required this.itemName,
    required this.description,
    required this.budgetValue,
  });
}

class _ApprovalDetailsData {
  final _ItemInfo item;
  final String status;
  final double budgetedValue;

  /// 0 until the quotation is approved; [pnl] is null until then.
  final double approvedValue;
  final double? pnl;
  final List<PriceQuotationApprovalModel> rows;
  final List<CostingActivityStep> activitySteps;

  const _ApprovalDetailsData({
    required this.item,
    required this.status,
    required this.budgetedValue,
    required this.approvedValue,
    required this.pnl,
    required this.rows,
    required this.activitySteps,
  });

  /// An item no bid holds yet: its own details, and no offers.
  factory _ApprovalDetailsData.noBid(_ItemInfo item, String status) =>
      _ApprovalDetailsData(
        item: item,
        status: status,
        budgetedValue: item.budgetValue,
        approvedValue: 0,
        pnl: null,
        rows: const [],
        activitySteps: const [],
      );

  factory _ApprovalDetailsData.fromBackend(
    BiddingDetails details,
    Map<String, dynamic> quotationResponse, {
    _ItemInfo? item,
    String? rowStatus,
  }) {
    final summary = details.summary;
    final lines = [for (final item in details.event.items) item.line];
    final quotation = quotationResponse['quotation'] is Map
        ? Map<String, dynamic>.from(quotationResponse['quotation'] as Map)
        : const <String, dynamic>{};
    final awards = <Map<String, dynamic>>[
      for (final value in (quotation['awards'] as List? ??
          quotationResponse['awards'] as List? ?? const []))
        if (value is Map) Map<String, dynamic>.from(value),
    ];
    final awardedSupplierIds = {
      for (final award in awards)
        if (award['supplierId'] is num) (award['supplierId'] as num).toInt(),
    };
    final approvedPrice = awards.isEmpty
        ? _asDouble(quotation['approvedPrice'])
        : awards
                  .map((award) => _asDouble(award['approvedPrice']))
                  .fold(0.0, (a, b) => a + b) /
              awards.length;
    final status = _displayStatus(
      '${quotationResponse['statusLabel'] ?? quotation['statusLabel'] ?? quotation['status'] ?? 'Pending'}',
    );
    final approvedValue = status != 'Approved'
        ? 0.0
        : details.suppliers
              .where((s) => awardedSupplierIds.contains(s.supplierId))
              .fold(0.0, (sum, s) => sum + s.totalBidValue);

    return _ApprovalDetailsData(
      // Opened without a row (from a cost sheet): the bid's lines together.
      item:
          item ??
          _ItemInfo(
            category: _orDash(summary.categoryLabel),
            csNumber: _joined(lines.map((line) => line.csNumber)),
            orderBookId: lines.length == 1 ? lines.first.orderBookId : 0,
            style: _quotationValues(quotationResponse, 'style').join(', '),
            usn: _joined(lines.map((line) => line.usn)),
            buyer: _joined(lines.map((line) => line.buyer)),
            source: _joined(
              lines.map(
                (line) => line.nominated ? 'Nominated' : 'Non-Nominated',
              ),
            ),
            costPrice: lines.length == 1 ? lines.first.price : 0,
            approvedPrice: status == 'Approved' ? approvedPrice : 0,
            itemName: summary.itemName.isEmpty
                ? _joined(lines.map((line) => line.itemName))
                : summary.itemName,
            description: _joined(lines.map((line) => line.description)),
            budgetValue: summary.totalBudgetedValue,
          ),
      status: rowStatus ?? status,
      budgetedValue: summary.totalBudgetedValue,
      approvedValue: approvedValue,
      pnl: approvedValue == 0
          ? null
          : summary.totalBudgetedValue - approvedValue,
      rows: [
        for (final supplier in details.suppliers)
          PriceQuotationApprovalModel(
            rank: '${supplier.rank}',
            oas: awardedSupplierIds.contains(supplier.supplierId),
            supplierName: supplier.supplierName,
            source: details.isOffline(supplier.supplierId)
                ? 'Non-Nominated'
                : 'Nominated',
            bidPrice: _money(supplier.bidPrice),
            budgetPrice: _money(
              supplier.coveredQty == 0
                  ? 0
                  : supplier.budgetValue / supplier.coveredQty,
            ),
            negotiatedPrice: _money(supplier.bidPrice),
            approvedPrice: awardedSupplierIds.contains(supplier.supplierId)
                ? _money(approvedPrice)
                : '-',
            approvedValue: awardedSupplierIds.contains(supplier.supplierId)
                ? _money(supplier.totalBidValue)
                : '-',
            pnl: _money(supplier.budgetDifference.abs()),
            pnlPercentage: supplier.budgetValue == 0
                ? ''
                : '(${(supplier.budgetDifference / supplier.budgetValue * 100).toStringAsFixed(2)}%)',
            offerDate: _date(supplier.updatedAt ?? supplier.addedAt),
            rating: '-',
            hasComment: supplier.commentCount > 0,
            inviteId: supplier.inviteId,
            itemId: _supplierItemId(supplier, awards, lines),
            collectedBy: supplier.addedByName.isEmpty
                ? '-'
                : supplier.addedByName,
          ),
      ],
      activitySteps: _activity(details),
    );
  }
}

int _supplierItemId(
  SupplierBid supplier,
  List<Map<String, dynamic>> awards,
  List<UnsLine> lines,
) {
  for (final award in awards) {
    if ((award['supplierId'] as num?)?.toInt() == supplier.supplierId) {
      final itemId = (award['itemId'] as num?)?.toInt() ?? 0;
      if (itemId > 0) return itemId;
    }
  }
  return lines.length == 1 ? lines.first.itemId : 0;
}

List<CostingActivityStep> _activity(BiddingDetails details) {
  final steps = <CostingActivityStep>[
    for (final entry in details.log)
      CostingActivityStep(
        iconAsset: entry.action == bidLogClosed
            ? 'assets/icons/approved.png'
            : 'assets/icons/submitted.png',
        label: entry.label,
        name: entry.byName.isEmpty ? 'System' : entry.byName,
        timestamp: _dateTime(entry.at),
      ),
  ];
  if (steps.isEmpty) {
    steps.add(CostingActivityStep(
      iconAsset: 'assets/icons/created.png',
      label: 'Bid Created',
      name: details.event.createdByName.isEmpty
          ? 'System'
          : details.event.createdByName,
      timestamp: _dateTime(details.event.startAt),
    ));
  }
  return steps;
}

double _asDouble(Object? value) => value is num ? value.toDouble() : 0;

List<String> _values(Iterable<String> values) =>
    values.where((value) => value.trim().isNotEmpty).toSet().toList();

List<String> _quotationValues(
  Map<String, dynamic> response,
  String key,
) {
  final result = <String>{};
  for (final value in (response['costSheets'] as List? ?? const [])) {
    if (value is! Map) continue;
    final text = '${value[key] ?? value['${key}Number'] ?? ''}'.trim();
    if (text.isNotEmpty) result.add(text);
  }
  return result.isEmpty ? const ['-'] : result.toList();
}

String _orDash(String value) => value.trim().isEmpty ? '-' : value.trim();

String _categoryLabel(String category) => switch (category) {
  'fabric' => 'Fabric',
  'trim' => 'Stitching Trim',
  'packing' => 'Packing',
  'mis' => 'Value Addition',
  'other' => 'Other Charge',
  _ => _orDash(category),
};

String _joined(Iterable<String> values) {
  final result = _values(values);
  return result.isEmpty ? '-' : result.join(', ');
}

String _displayStatus(String value) => value
    .replaceAll('_', ' ')
    .split(' ')
    .where((part) => part.isNotEmpty)
    .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
    .join(' ');

String _number(double value) => value.toStringAsFixed(2).replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

String _money(double value) => value == 0 ? '-' : '\$${_number(value)}';

String _date(DateTime? value) {
  if (value == null) return '-';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${value.day.toString().padLeft(2, '0')} ${months[value.month - 1]} ${value.year}';
}

String _dateTime(DateTime? value) {
  if (value == null) return '-';
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final minute = value.minute.toString().padLeft(2, '0');
  final suffix = value.hour >= 12 ? 'PM' : 'AM';
  return '${_date(value)}, ${hour.toString().padLeft(2, '0')}:$minute $suffix';
}
