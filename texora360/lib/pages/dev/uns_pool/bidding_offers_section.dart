import 'package:flutter/material.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/universal_table_widget.dart';
import '../items_groups/add_item_popups.dart' show money;
import 'usn_link.dart';

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

const _saving = Color(0xFF22BB33);
const _overBudget = Color(0xFFFF383C);

/// The supplier offers on Launch Bidding, under its USNs: one table, ranked
/// cheapest first (Rank, Supplier, Offer, Negotiated, Total Value, P&L,
/// Comments). With several USNs it also shows which USN (and item) each offer
/// is for. When [canChange], the pencil in the Comments column opens [onEdit]
/// and an offer can be deleted ([onDelete]); the prices themselves are plain
/// text.
class BiddingOffersSection extends StatelessWidget {
  final List<BiddingOffer> offers;
  final List<UnsLine> lines;
  final bool canChange;
  final ValueChanged<BiddingOffer> onEdit;
  final ValueChanged<BiddingOffer> onDelete;

  const BiddingOffersSection({
    super.key,
    required this.offers,
    required this.lines,
    required this.canChange,
    required this.onEdit,
    required this.onDelete,
  });

  static TextStyle get _cell => AppTextStyles.tableData.copyWith(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF2F2F2F),
  );
  static TextStyle get _header => _cell.copyWith(fontWeight: FontWeight.w400);

  /// A unit price with exactly 6 digits after the decimal point:
  /// "$0.060000", "$0.056789", "$1,250.500000".
  static String priceLabel(double v) {
    final fixed = v.toStringAsFixed(6);
    final dot = fixed.indexOf('.');
    final whole = fixed
        .substring(0, dot)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '\$$whole.${fixed.substring(dot + 1)}';
  }

  /// "+$38,566.35": the API's P&L value with its sign.
  static String pnlLabel(double v) => v < 0
      ? '-${money(-v)}'
      : v > 0
      ? '+${money(v)}'
      : money(0);

  @override
  Widget build(BuildContext context) {
    if (offers.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: _ranked(),
    );
  }

  /// A selectable, copyable text with the I-beam over its letters too (the
  /// table's cell cursor only covers the cell around them).
  static Widget _plainText(
    String text, {
    required TextStyle style,
    TextAlign textAlign = TextAlign.left,
  }) => DefaultSelectionStyle.merge(
    mouseCursor: SystemMouseCursors.text,
    child: SelectableOverflowText(
      text,
      style: style,
      textAlign: textAlign,
      tooltip: true,
    ),
  );

  // A price is plain text, selectable and copyable: it is not a link. Editing
  // an offer is the pencil in the Comments column's job.
  Widget _price(BiddingOffer o, double value) =>
      _plainText(value <= 0 ? '-' : priceLabel(value), style: _cell);

  Widget _commentIcon(BiddingOffer o) => Tooltip(
    message: o.comment.isEmpty ? 'No comment' : o.comment,
    child: Badge(
      isLabelVisible: o.comment.isNotEmpty,
      smallSize: 7,
      backgroundColor: _overBudget,
      child: Icon(
        Icons.chat_outlined,
        size: 20,
        color: o.comment.isEmpty ? const Color(0xFFB0B0B0) : null,
      ),
    ),
  );

  // ── One USN: ranked table ──────────────────────────────────────────────
  Widget _ranked() {
    UniversalListColumn<BiddingOffer> column(
      String label,
      int flex,
      String Function(BiddingOffer o) value, {
      Widget Function(BuildContext context, BiddingOffer o)? cell,
      TextAlign align = TextAlign.left,
      bool textCursor = true,
      MouseCursor? cellCursor,
    }) => UniversalListColumn<BiddingOffer>(
      label: label,
      flex: flex,
      textAlign: align,
      cellCursor: cellCursor,
      // The I-beam over the whole cell (not only the letters); false for a
      // cell that is a link, which keeps its hand cursor.
      textCursor: textCursor,
      headerStyle: _header,
      valueOf: value,
      cellBuilder:
          cell ??
          (context, o) => _plainText(value(o), style: _cell, textAlign: align),
    );

    return UniversalTableWidget<BiddingOffer>(
      pageKey: 'uns_launch_bidding_offers',
      rows: offers,
      rowHeight: 46,
      headerHeight: 44,
      columns: [
        column(
          'Rank',
          5,
          (o) => o.rank.toString().padLeft(2, '0'),
          align: TextAlign.center,
        ),
        column('Supplier Name', 19, (o) => o.supplierName),
        // Which USN each offer is for, when the bid has more than one.
        if (lines.length > 1) ...[
          column(
            'USN',
            12,
            (o) => o.itemId == null ? 'All USNs' : o.usn,
            // An offer for one USN: click it for the USN popup.
            cell: (context, o) => o.itemId == null
                ? _plainText('All USNs', style: _cell)
                : UsnLink(
                    itemId: o.itemId!,
                    usn: o.usn,
                    child: _plainText(
                      o.usn,
                      style: _cell.copyWith(
                        color: AppColors.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: AppColors.primary,
                      ),
                    ),
                  ),
          ),
          column(
            'Item Name',
            16,
            (o) => o.itemId == null ? 'All items' : o.itemName,
          ),
        ],
        column(
          'Offer Price',
          15,
          (o) => priceLabel(o.offerPrice),
          cell: (context, o) => Align(
            alignment: Alignment.centerLeft,
            child: _price(o, o.offerPrice),
          ),
        ),
        column(
          'Negotiated price',
          15,
          (o) => priceLabel(o.negotiatedPrice),
          cell: (context, o) => Align(
            alignment: Alignment.centerLeft,
            child: _price(o, o.negotiatedPrice),
          ),
        ),
        column('Total Value', 15, (o) => money(o.totalValue)),
        column(
          'P&L',
          15,
          (o) => pnlLabel(o.pnl),
          cell: (context, o) => _plainText(
            pnlLabel(o.pnl),
            style: _cell.copyWith(color: _saving),
          ),
        ),
        column(
          'Comments',
          12,
          (o) => o.comment,
          align: TextAlign.center,
          textCursor: false,
          cell: (context, o) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _commentIcon(o),
              // An offer can be edited here: the pencil opens the same popup
              // the prices do. A supplier that is only invited (negative id,
              // no offer yet) gets it too: the popup then enters their first
              // offer.
              if (canChange) ...[
                const SizedBox(width: 12),
                Tooltip(
                  message: 'Edit offer',
                  child: InkWell(
                    onTap: () => onEdit(o),
                    child: Image.asset(
                      'assets/icons/edit.png',
                      width: 20,
                      height: 20,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ],
              if (canChange) ...[
                const SizedBox(width: 12),
                InkWell(
                  onTap: () => onDelete(o),
                  child: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: _overBudget,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
