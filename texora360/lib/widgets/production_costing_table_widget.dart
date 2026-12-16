import 'package:flutter/material.dart';
import '../utility/responsive.dart';
import '../models/production_costing_model.dart';
import '../theme/app_colors.dart';
import 'selecting_and_copying_text.dart';

class ProductionCostingTableWidget extends StatelessWidget {
  final List<ProductionCostingRow> rows;
  final bool compact;

  const ProductionCostingTableWidget({
    super.key,
    required this.rows,
    this.compact = false,
  });

  static const double _headerHeight = 50;
  static const double _rowHeight = 36;

  static const int _slFlex = 4;
  static const int _paramFlex = 22;
  static const int _unitFlex = 8;
  static const int _valueFlex = 15;

  @override
  Widget build(BuildContext context) {
    final minWidth = Responsive.isLaptop(context) ? 720.0 : 900.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = constraints.maxWidth > minWidth
            ? constraints.maxWidth
            : minWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: IntrinsicHeight(
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeaderRow(),
                        for (final row in rows) _buildDataRow(row),
                      ],
                    ),
                    // Continuous vertical lines spanning header through last row —
                    // positioned at the cumulative flex-fraction boundary of each
                    // column, matching the Row's own flex-based widths below.
                    _buildVerticalLines(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVerticalLines() {
    final totalFlex = _slFlex + _paramFlex + _unitFlex + _valueFlex * 3;
    final boundaries = <int>[
      _slFlex,
      _slFlex + _paramFlex,
      _slFlex + _paramFlex + _unitFlex,
      _slFlex + _paramFlex + _unitFlex + _valueFlex,
      _slFlex + _paramFlex + _unitFlex + _valueFlex * 2,
    ];

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Table content area excludes the 16px horizontal padding on
          // each side that every row applies.
          final horizontalPadding = compact ? 8.0 : 32.0;
          final contentWidth = constraints.maxWidth - horizontalPadding;
          return Stack(
            children: [
              for (final boundary in boundaries)
                Positioned(
                  left:
                      horizontalPadding / 2 +
                      contentWidth * boundary / totalFlex,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 1, color: AppColors.border),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeaderRow() {
    return Container(
      height: compact ? 34 : _headerHeight,
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 16),
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _headerCell('SL No', _slFlex, TextAlign.center),
          _headerCell(
            'Production & Costing Parameters',
            _paramFlex,
            TextAlign.left,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 4 : 16,
              vertical: 10,
            ),
          ),
          _headerCell('Unit', _unitFlex, TextAlign.center),
          _headerCell('Accountings/Budgeted', _valueFlex, TextAlign.center),
          _headerCell('Target', _valueFlex, TextAlign.center),
          _headerCell('Actual', _valueFlex, TextAlign.center),
        ],
      ),
    );
  }

  Widget _headerCell(
    String label,
    int flex,
    TextAlign align, {
    EdgeInsets padding = const EdgeInsets.only(right: 8),
  }) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: padding,
        child: SelectableOverflowText(
          label,
          textAlign: align,
          tooltip: true,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: compact ? 10 : 14,
            height: 1.2,
            letterSpacing: 0,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildDataRow(ProductionCostingRow row) {
    final isAlert = row.emphasis == RowEmphasis.alert;
    final isWarning = row.emphasis == RowEmphasis.warning;

    const alertColor = Color(0xFFE80000);
    const warningColor = Color(0xFFF59E0B);

    final labelColor = isAlert ? alertColor : AppColors.textPrimary;
    final valueColor = isAlert
        ? alertColor
        : (isWarning ? warningColor : AppColors.textPrimary);

    return Container(
      height: compact ? 34 : _rowHeight,
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _dataCell(
            '${row.slNo}',
            _slFlex,
            TextAlign.center,
            AppColors.textPrimary,
          ),
          _dataCell(
            row.parameter,
            _paramFlex,
            TextAlign.left,
            labelColor,
            bold: isAlert,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 4 : 16,
              vertical: 10,
            ),
          ),
          _dataCell(
            row.unit,
            _unitFlex,
            TextAlign.center,
            AppColors.textPrimary,
          ),
          _dataCell(
            row.budgeted,
            _valueFlex,
            TextAlign.center,
            valueColor,
            bold: isAlert,
          ),
          _dataCell(
            row.target,
            _valueFlex,
            TextAlign.center,
            valueColor,
            bold: isAlert,
          ),
          _dataCell(
            row.actual,
            _valueFlex,
            TextAlign.center,
            valueColor,
            bold: isAlert,
          ),
        ],
      ),
    );
  }

  Widget _dataCell(
    String value,
    int flex,
    TextAlign align,
    Color color, {
    bool bold = false,
    EdgeInsets padding = const EdgeInsets.only(right: 8),
  }) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: padding,
        child: SelectableOverflowText(
          value,
          textAlign: align,
          // The full text on hover when the column cuts it short.
          tooltip: true,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            // Alert rows remain visually prominent without changing the
            // compact table rhythm used by the other cells.
            fontSize: compact ? (bold ? 11 : 10) : 14,
            height: 1.2,
            letterSpacing: 0,
            color: color,
          ),
        ),
      ),
    );
  }
}
