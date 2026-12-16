import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

import 'package:texora_supplier/portal/models/supplier_bidding_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/widgets/search_widget.dart';

/// 1 -> 1st, 2 -> 2nd, 3 -> 3rd, 4 -> 4th ... 11 -> 11th, 21 -> 21st
String _ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  switch (n % 10) {
    case 1:
      return '${n}st';
    case 2:
      return '${n}nd';
    case 3:
      return '${n}rd';
    default:
      return '${n}th';
  }
}

/// 3500 -> $3,500.00
String _money(double v, [int decimals = 2]) {
  final parts = v.toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return parts.length > 1 ? '\$$whole.${parts[1]}' : '\$$whole';
}

/// "Suppliers Biddings for This Item": title, search box and the table.
class SupplierBiddingsTable extends StatefulWidget {
  const SupplierBiddingsTable({
    super.key,
    required this.rows,
    this.onRevise,
    this.onWithdraw,
    this.height = 620,
    this.decimals = 2,
  });

  final List<SupplierBidding> rows;

  /// Decimal places of the Bid Price and Total Value columns.
  final int decimals;
  final ValueChanged<SupplierBidding>? onRevise;
  final ValueChanged<SupplierBidding>? onWithdraw;

  /// Height of the table area. The table scrolls inside it.
  final double height;

  @override
  State<SupplierBiddingsTable> createState() => _SupplierBiddingsTableState();
}

class _SupplierBiddingsTableState extends State<SupplierBiddingsTable> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<SupplierBidding> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return widget.rows;
    return widget.rows
        .where(
          (r) =>
              r.supplierName.toLowerCase().contains(q) ||
              r.country.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(8)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 20,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Suppliers Biddings for This Item',
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                SearchWidget(
                  hintText: 'Search now',
                  controller: _search,
                  width: 300,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          SizedBox(height: widget.height, child: _buildTable()),
        ],
      ),
    );
  }

  Widget _buildTable() {
    // An empty result keeps the table (header and filters) and says why.
    final rows = _filtered;

    final cellStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);
    final linkStyle = cellStyle.copyWith(
      color: AppColors.primary,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    );

    UniversalListColumn<SupplierBidding> column(
      String label,
      int flex,
      String Function(SupplierBidding row) value, {
      bool filterable = true,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext context, SupplierBidding row)? cell,
    }) => UniversalListColumn<SupplierBidding>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: align,
      hasFilter: filterable,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder:
          cell ??
          (context, row) => Text(
            value(row),
            style: cellStyle,
            textAlign: align,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<SupplierBidding>(
        pageKey: 'supplier_biddings',
        rows: rows,
        allRows: rows,
        pageFiltered: _search.text.trim().isNotEmpty,
        unfilteredCount: widget.rows.length,
        onClearAllFilters: () => setState(_search.clear),
        emptyText: 'No suppliers found',
        pinHeader: true,
        onRowTap: (row) {}, // nothing happens on row click for now
        columns: [
          // The table numbers the rows, from 01 for a filtered result.
          UniversalListColumn<SupplierBidding>.serial(
            flex: 4,
            headerStyle: headerStyle,
            headerAlign: TextAlign.center,
            cell: (context, text) => Text(
              text,
              style: cellStyle,
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ),
          column(
            'Supplier Name',
            24,
            (row) => row.supplierName,
            cell: (context, row) => _supplierCell(row, cellStyle),
          ),
          column('Country', 11, (row) => row.country),
          column(
            'Rank',
            7,
            (row) => _ordinal(row.rank),
            cell: (context, row) => Text(
              _ordinal(row.rank),
              // The top 3 are bigger and bolder, as in the design.
              style: row.rank <= 3
                  ? cellStyle.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    )
                  : cellStyle,
            ),
          ),
          column(
            'Bid Price',
            9,
            (row) =>
                row.isMine ? _money(row.bidPrice, widget.decimals) : 'Hidden',
            filterable: false,
            cell: (context, row) => _privateMoneyCell(
              row: row,
              value: row.bidPrice,
              visibleStyle: linkStyle,
              hiddenStyle: cellStyle,
            ),
          ),
          column(
            'Total Value',
            10,
            (row) =>
                row.isMine ? _money(row.totalValue, widget.decimals) : 'Hidden',
            filterable: false,
            cell: (context, row) => _privateMoneyCell(
              row: row,
              value: row.totalValue,
              visibleStyle: cellStyle,
              hiddenStyle: cellStyle,
            ),
          ),
          column(
            'Action',
            16,
            (row) => row.isMine ? 'Revised Bid / Withdraw Bid' : '-',
            filterable: false,
            align: TextAlign.center,
            cell: (context, row) => _actionCell(row, cellStyle),
          ),
        ],
      ),
    );
  }

  /// Monetary values belong only to the logged-in supplier. Other suppliers'
  /// values remain visually present as blurred content without exposing the
  /// actual text to accessibility or the table's filter values.
  Widget _privateMoneyCell({
    required SupplierBidding row,
    required double value,
    required TextStyle visibleStyle,
    required TextStyle hiddenStyle,
  }) {
    if (row.isMine) {
      return Text(_money(value, widget.decimals), style: visibleStyle);
    }

    return ExcludeSemantics(
      child: ClipRect(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: Text(
            // Use a fixed mask instead of the real amount so inspecting the
            // widget/semantics tree cannot reveal another supplier's bid.
            r'$00,000.00',
            style: hiddenStyle.copyWith(color: const Color(0xFF777777)),
            maxLines: 1,
          ),
        ),
      ),
    );
  }

  /// Photo + name + (green "Lowest Bid" or grey "Your Bid") badge.
  Widget _supplierCell(SupplierBidding row, TextStyle cellStyle) {
    final badge = row.isLowest
        ? const _Badge('Lowest Bid', Color(0xFF22A745))
        : row.isMine
        ? const _Badge('Your Bid', Color(0xFF6B6B6B))
        : null;

    return Row(
      children: [
        // Replace with the supplier's photo (Image.network) later.
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: const Color(0xFFD9D9D9),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Icon(Icons.person, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            row.supplierName,
            style: cellStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (badge != null) ...[const SizedBox(width: 8), badge],
      ],
    );
  }

  /// Your own row: two buttons. Every other row: a dash.
  Widget _actionCell(SupplierBidding row, TextStyle cellStyle) {
    if (!row.isMine) {
      return Center(child: Text('-', style: cellStyle));
    }

    Widget button(String label, Color color, VoidCallback? onTap) => SizedBox(
      height: 24,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 10)),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          'Revised Bid',
          AppColors.buttonBg,
          widget.onRevise == null ? null : () => widget.onRevise!(row),
        ),
        const SizedBox(width: 6),
        button(
          'Withdraw Bid',
          const Color(0xFFF59E0B),
          widget.onWithdraw == null ? null : () => widget.onWithdraw!(row),
        ),
      ],
    );
  }
}

/// Small coloured label next to a supplier name.
class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, color: Colors.white),
      ),
    );
  }
}
