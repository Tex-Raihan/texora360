import 'package:flutter/material.dart';

import 'package:texora_supplier/portal/models/approved_price_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'dashboard_panel_widget.dart';

/// Dashboard "Approved prices List" panel.
///
/// Below [_minWidth] the table scrolls sideways instead of squeezing columns.
class ApprovedPricesListWidget extends StatelessWidget {
  const ApprovedPricesListWidget({
    super.key,
    required this.items,
    this.height,
    this.onViewAll,
    this.onOpenQuotation,
  });

  final List<ApprovedPrice> items;
  final double? height;
  final VoidCallback? onViewAll;
  final ValueChanged<ApprovedPrice>? onOpenQuotation;

  static const double _minWidth = 980;

  // (label, flex, alignment)
  static const _columns = <(String, int, Alignment)>[
    ('SL', 5, Alignment.center),
    ('Quotation ID', 12, Alignment.centerLeft),
    ('Buyer', 12, Alignment.centerLeft),
    ('Category', 10, Alignment.centerLeft),
    ('Item Name', 16, Alignment.centerLeft),
    ('Factory', 9, Alignment.centerLeft),
    ('Per Unit Price', 10, Alignment.centerLeft),
    ('Total QTY', 11, Alignment.centerLeft),
    ('Approved Date', 12, Alignment.centerLeft),
    ('Status', 13, Alignment.centerRight),
  ];

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isLaptop(context);

    return DashboardPanelWidget(
      title: 'Approved prices List',
      height: height,
      action: DashboardViewAllButton(onTap: onViewAll),
      child: items.isEmpty
          ? SizedBox(
              height: 120,
              child: Center(
                child: Text(
                  'No approved prices',
                  style: AppTextStyles.dashboardTableData.copyWith(
                    fontSize: compact ? 10 : null,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            )
          : _table(compact),
    );
  }

  Widget _table(bool compact) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth < _minWidth
              ? _minWidth
              : constraints.maxWidth;

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: Column(
                children: [
                  _Header(compact: compact),
                  for (var i = 0; i < items.length; i++)
                    _Row(
                      serial: i + 1,
                      item: items[i],
                      compact: compact,
                      showBottomBorder: i != items.length - 1,
                      onOpen: onOpenQuotation == null
                          ? null
                          : () => onOpenQuotation!(items[i]),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Formatting helpers ──────────────────────────────────────────────────────

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// 11 Nov 2026
String _formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// 06:09 PM
String _formatTime(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${hour.toString().padLeft(2, '0')}:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// 30000 -> 30,000
String _formatQty(int qty) => qty.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

// ── Table parts ─────────────────────────────────────────────────────────────

/// One table cell: flex width, aligned content, a faint divider on its left.
class _Cell extends StatelessWidget {
  const _Cell({
    required this.flex,
    required this.alignment,
    required this.compact,
    required this.child,
    this.first = false,
  });

  final int flex;
  final Alignment alignment;
  final bool compact;
  final Widget child;
  final bool first;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Container(
      alignment: alignment,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(left: BorderSide(color: Color(0x0D000000))),
      ),
      child: child,
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cols = ApprovedPricesListWidget._columns;

    return Container(
      height: compact ? 40 : 49,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: Color(0x0D000000))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < cols.length; i++)
            _Cell(
              flex: cols[i].$2,
              alignment: cols[i].$3,
              compact: compact,
              first: i == 0,
              child: Text(
                cols[i].$1,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: compact ? 10 : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.serial,
    required this.item,
    required this.compact,
    required this.showBottomBorder,
    this.onOpen,
  });

  final int serial;
  final ApprovedPrice item;
  final bool compact;
  final bool showBottomBorder;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final cols = ApprovedPricesListWidget._columns;
    final style = AppTextStyles.dashboardTableData.copyWith(
      fontSize: compact ? 10 : null,
    );

    Widget text(String value, {TextStyle? override}) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: override ?? style,
    );

    Widget cell(int index, Widget child) => _Cell(
      flex: cols[index].$2,
      alignment: cols[index].$3,
      compact: compact,
      first: index == 0,
      child: child,
    );

    return Container(
      height: compact ? 44 : 50,
      decoration: BoxDecoration(
        border: showBottomBorder
            ? const Border(bottom: BorderSide(color: Color(0x0D000000)))
            : null,
      ),
      child: Row(
        children: [
          cell(0, text(serial.toString().padLeft(2, '0'))),
          cell(
            1,
            InkWell(
              onTap: onOpen,
              child: text(
                item.quotationId,
                override: style.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.primary,
                ),
              ),
            ),
          ),
          cell(2, text(item.buyer)),
          cell(3, text(item.category)),
          cell(4, text(item.itemName)),
          cell(5, text(item.factory)),
          cell(6, text('\$${item.unitPrice.toStringAsFixed(2)}')),
          cell(7, text('${_formatQty(item.totalQty)} ${item.unit}')),
          cell(
            8,
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text(_formatDate(item.approvedAt)),
                const SizedBox(height: 2),
                text(
                  _formatTime(item.approvedAt),
                  override: AppTextStyles.subText.copyWith(
                    fontSize: compact ? 8 : 10,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          cell(9, _StatusPill(status: item.status, compact: compact)),
        ],
      ),
    );
  }
}

/// Rounded status chip: green "Booked", amber "Awaiting booking".
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.compact});

  final ApprovedPriceStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      ApprovedPriceStatus.booked => (
        AppColors.statusGoodBg,
        AppColors.statusGoodText,
      ),
      ApprovedPriceStatus.awaitingBooking => (
        AppColors.statusCriticalBg,
        AppColors.statusCriticalText,
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        maxLines: 1,
        style: AppTextStyles.statusPillText.copyWith(
          fontSize: compact ? 9 : null,
          color: fg,
        ),
      ),
    );
  }
}
