import 'package:flutter/material.dart';

import 'package:texora_supplier/portal/models/price_bidding_item_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'bid_countdown_widget.dart';
import 'dashboard_panel_widget.dart';

/// Dashboard "Current Price Bidding Items" panel: one row per open bid with a
/// live countdown and accept (âœ“) / decline (âœ—) buttons.
///
/// Rows are laid out with flex like the Open Tasks table; below [_minWidth]
/// the table scrolls sideways instead of squeezing its columns.
class PriceBiddingItemsWidget extends StatelessWidget {
  const PriceBiddingItemsWidget({
    super.key,
    required this.items,
    this.height,
    this.onViewAll,
    this.onOpenBid,
    this.onAccept,
    this.onDecline,
  });

  final List<PriceBiddingItem> items;
  final double? height;
  final VoidCallback? onViewAll;
  final ValueChanged<PriceBiddingItem>? onOpenBid;
  final ValueChanged<PriceBiddingItem>? onAccept;
  final ValueChanged<PriceBiddingItem>? onDecline;

  static const double _minWidth = 760;

  // (label, flex)
  static const _columns = [
    ('SL', 6),
    ('Bid ID', 12),
    ('Buyer', 16),
    ('Category', 12),
    ('Item Name', 18),
    ('Duration', 24),
    ('Bid Response', 12),
  ];

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    return DashboardPanelWidget(
      title: 'Current Price Bidding Items',
      height: height,
      action: DashboardViewAllButton(onTap: onViewAll),
      child: items.isEmpty
          ? SizedBox(
              height: 120,
              child: Center(
                child: Text(
                  'No bidding invitations',
                  style: AppTextStyles.dashboardTableData.copyWith(
                    fontSize: isLaptop ? 10 : null,
                    color: const Color(0xFF707070),
                  ),
                ),
              ),
            )
          : _table(isLaptop),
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
                  _Header(compact: compact, columns: _columns),
                  for (var i = 0; i < items.length; i++)
                    _Row(
                      serial: i + 1,
                      item: items[i],
                      compact: compact,
                      showBottomBorder: i != items.length - 1,
                      onTap: onOpenBid == null
                          ? null
                          : () => onOpenBid!(items[i]),
                      onAccept: onAccept == null
                          ? null
                          : () => onAccept!(items[i]),
                      onDecline: onDecline == null
                          ? null
                          : () => onDecline!(items[i]),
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

/// One table cell: flex width, centred content, a faint divider on its left.
class _Cell extends StatelessWidget {
  const _Cell({required this.flex, required this.child, this.first = false});

  final int flex;
  final Widget child;
  final bool first;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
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
  const _Header({required this.compact, required this.columns});

  final bool compact;
  final List<(String, int)> columns;

  @override
  Widget build(BuildContext context) => Container(
    height: compact ? 40 : 49,
    decoration: const BoxDecoration(
      color: AppColors.tableHeaderBg,
      border: Border(bottom: BorderSide(color: Color(0x0D000000))),
    ),
    child: Row(
      children: [
        for (var i = 0; i < columns.length; i++)
          _Cell(
            flex: columns[i].$2,
            first: i == 0,
            child: Text(
              columns[i].$1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: compact ? 10 : null,
              ),
            ),
          ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.serial,
    required this.item,
    required this.compact,
    required this.showBottomBorder,
    this.onTap,
    this.onAccept,
    this.onDecline,
  });

  final int serial;
  final PriceBiddingItem item;
  final bool compact;
  final bool showBottomBorder;
  final VoidCallback? onTap;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.dashboardTableData.copyWith(
      fontSize: compact ? 10 : null,
    );

    Widget text(String value, {TextStyle? override}) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: override ?? style,
    );

    final cols = PriceBiddingItemsWidget._columns;

    return InkWell(
      onTap: onTap,
      child: Container(
        height: compact ? 44 : 50,
        decoration: BoxDecoration(
          border: showBottomBorder
              ? const Border(bottom: BorderSide(color: Color(0x0D000000)))
              : null,
        ),
        child: Row(
          children: [
            _Cell(
              flex: cols[0].$2,
              first: true,
              child: text(serial.toString().padLeft(2, '0')),
            ),
            _Cell(
              flex: cols[1].$2,
              child: text(
                item.bidId,
                override: style.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _Cell(flex: cols[2].$2, child: text(item.buyer)),
            _Cell(flex: cols[3].$2, child: text(item.category)),
            _Cell(flex: cols[4].$2, child: text(item.itemName)),
            _Cell(
              flex: cols[5].$2,
              child: BidCountdownWidget(
                deadline: item.deadline,
                paused: item.paused,
                remainingSeconds: item.remainingSeconds,
                pausedAt: item.pausedAt,
              ),
            ),
            _Cell(
              flex: cols[6].$2,
              child: item.accepted
                  ? Text(
                      'Joined',
                      style: style.copyWith(
                        color: AppColors.statusGoodText,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ResponseButton(
                          icon: Icons.check,
                          color: AppColors.statusGoodText,
                          tooltip: 'Join bid',
                          compact: compact,
                          onTap: onAccept,
                        ),
                        SizedBox(width: compact ? 6 : 8),
                        ResponseButton(
                          icon: Icons.close,
                          color: AppColors.statusAtRiskText,
                          tooltip: 'Opt out',
                          compact: compact,
                          onTap: onDecline,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class ResponseButton extends StatelessWidget {
  const ResponseButton({
    super.key,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.compact,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 20.0 : 24.0;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: size * .66, color: Colors.white),
        ),
      ),
    );
  }
}
