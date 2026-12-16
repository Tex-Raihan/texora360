import 'package:flutter/material.dart';

import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora_supplier/portal/models/supplier_bidding_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'bid_clock_widget.dart';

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

String _formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, ${d.year}';

String _formatQty(BidDetail d) {
  final value = d.bid.quantity.toDouble().toStringAsFixed(2);
  final parts = value.split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$whole.${parts.last} ${d.bid.unit}';
}

/// Width of one cell when a row of [maxWidth] is split into [columns] cells.
double _cellWidth(double maxWidth, int columns, double gap) =>
    ((maxWidth - gap * (columns - 1)) / columns).floorToDouble();

const _cardDecoration = BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.all(Radius.circular(8)),
  boxShadow: [
    BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 20),
  ],
);

/// Top-left card: company logo, name, address and 4 small info items.
class ActiveBidCompanyCard extends StatelessWidget {
  const ActiveBidCompanyCard({
    super.key,
    required this.company,
    required this.detail,
    this.onChat,
  });

  final ActiveBidCompany company;
  final BidDetail detail;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    final infos = <Widget>[
      _IconInfo(Icons.attach_money, 'Target Price', detail.targetPrice),
      _IconInfo(Icons.payments_outlined, 'Payment Terms', detail.paymentTerms),
      _IconInfo(
        Icons.event_available_outlined,
        'Bid Posted on',
        _formatDate(company.postedOn),
      ),
      _IconInfo(
        Icons.gavel,
        'Bid Deadline',
        _formatDate(detail.bid.deadline),
        valueColor: AppColors.statusAtRiskText, // red, as in the design
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Replace with the company logo (Image.network) later.
              const CircleAvatar(
                radius: 24,
                backgroundColor: Color(0xFFF4F4F4),
                child: Icon(Icons.apartment, color: Color(0xFF707070)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      company.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.tableData.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      company.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.tableData.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              // Chat icon with a small red dot.
              InkWell(
                onTap: onChat,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.chat_bubble_outline,
                        size: 20,
                        color: Color(0xFF2F2F2F),
                      ),
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final columns = c.maxWidth >= 520 ? 4 : 2;
              final w = _cellWidth(c.maxWidth, columns, 12);
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [for (final i in infos) SizedBox(width: w, child: i)],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Top-right card: "TIME REMAINING" and the flip clock.
class ActiveBidTimeCard extends StatelessWidget {
  const ActiveBidTimeCard({
    super.key,
    required this.deadline,
    this.paused = false,
    this.remainingSeconds,
    this.pausedAt,
  });

  final DateTime deadline;
  final bool paused;
  final int? remainingSeconds;
  final DateTime? pausedAt;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      decoration: _cardDecoration,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            paused ? 'Bidding paused by buyer' : 'TIME REMAINING',
            style: AppTextStyles.tableData.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 14),
          BidClockWidget(
            deadline: deadline,
            paused: paused,
            remainingSeconds: remainingSeconds,
            pausedAt: pausedAt,
          ),
        ],
      ),
    );
  }
}

/// "Item Information" card: the specification as a grid (7 across on a wide
/// screen, fewer on a smaller one).
class ActiveBidItemGrid extends StatelessWidget {
  const ActiveBidItemGrid({super.key, required this.detail});

  final BidDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;

    final items = <Widget>[
      _IconInfo(Icons.person_outline, 'Buyer', d.bid.buyer),
      _IconInfo(Icons.category_outlined, 'Category', d.bid.category),
      _IconInfo(Icons.category_outlined, 'Item Description', d.itemDescription),
      _IconInfo(Icons.inventory_2_outlined, 'Quantity', _formatQty(d)),
      _IconInfo(Icons.texture, 'Compositions', d.composition),
      _IconInfo(Icons.grid_on, 'Count Warp', d.countWarp),
      _IconInfo(Icons.grid_view, 'Count Weft', d.countWeft),
      _IconInfo(
        Icons.hub_outlined,
        'Fabric Construction',
        d.fabricConstruction,
      ),
      _IconInfo(Icons.scale_outlined, 'GSM', d.gsm),
      _IconInfo(Icons.straighten, 'Cuttable Width (Inch)', d.cuttableWidth),
      _IconInfo(Icons.water_drop_outlined, 'Dye Type', d.dyeType),
      _IconInfo(Icons.auto_fix_high, 'Finish Type', d.finishType),
      _IconInfo(Icons.compress, 'Shrinkage', d.shrinkage),
      _IconInfo(Icons.linear_scale, 'Yarn Count', d.yarnCount),
      _IconInfo(Icons.square_foot, 'UM', d.um),
      _IconInfo(
        Icons.science_outlined,
        'Test Requirement',
        null,
        chips: d.testRequirements,
      ),
      _IconInfo(
        Icons.verified_outlined,
        'Certificate Requirement',
        null,
        chips: d.certificates,
      ),
      _IconInfo(Icons.payments_outlined, 'Payment Terms', d.paymentTerms),
      _IconInfo(
        Icons.event,
        'Delivery Date',
        d.deliveryDate == null ? '-' : _formatDate(d.deliveryDate!),
      ),
      _IconInfo(Icons.sticky_note_2_outlined, 'Note', d.note),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Item Information',
            style: AppTextStyles.sectionTitle.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final columns = c.maxWidth >= 1000
                  ? 7
                  : c.maxWidth >= 760
                  ? 4
                  : c.maxWidth >= 480
                  ? 2
                  : 1;
              final w = _cellWidth(c.maxWidth, columns, 12);
              return Wrap(
                spacing: 12,
                runSpacing: 20,
                children: [for (final i in items) SizedBox(width: w, child: i)],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Icon box + small grey label + (value text OR small tag chips).
class _IconInfo extends StatelessWidget {
  const _IconInfo(
    this.icon,
    this.label,
    this.value, {
    this.chips,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String? value;
  final List<String>? chips;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.dropdownBg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(icon, size: 16, color: AppColors.textMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.subText.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 3),
              if (chips != null)
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [for (final c in chips!) _Tag(c)],
                )
              else
                Text(
                  value ?? '-',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: valueColor ?? AppColors.textLabel,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.sizeHeaderBg,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        text,
        style: AppTextStyles.subText.copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w500,
          color: AppColors.textLabel,
        ),
      ),
    );
  }
}
