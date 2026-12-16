import 'package:flutter/material.dart';
import '../utility/responsive.dart';
import '../models/learning_efficiency_model.dart';
import '../models/assemble_efficiency_model.dart';
import 'target_efficiency_hover.dart';
import '../theme/app_colors.dart';
import 'selecting_and_copying_text.dart';

/// The Learning Efficiency Curve table: day-by-day ramp-up figures plus a
/// bold "Total" summary row at the bottom.
class LearningEfficiencyTableWidget extends StatelessWidget {
  final List<LearningEfficiencyRow> rows;
  final LearningEfficiencyRow totalRow;
  final List<AssembleEfficiencyRow>? assembleEfficiencyRows;
  final bool compact;

  const LearningEfficiencyTableWidget({
    super.key,
    required this.rows,
    required this.totalRow,
    this.assembleEfficiencyRows,
    this.compact = false,
  });

  static const double _headerHeight = 50;
  static const double _rowHeight = 36;

  static const int _hashFlex = 5;
  static const int _colFlex = 15;

  static String _fmt(double v) => v.toStringAsFixed(2);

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderRow(),

                  for (final row in rows) _buildDataRow(row),

                  _buildDataRow(totalRow),
                ],
              ),
            ),
          ),
        );
      },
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
          _headerCell('#', _hashFlex, hasLeftBorder: false),

          _headerCell('Days', _colFlex),

          // Target Eff%
          Expanded(
            flex: _colFlex,
            child: Container(
              height: _headerHeight,
              padding: const EdgeInsets.only(
                top: 10,
                right: 4,
                bottom: 10,
                left: 4,
              ),
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (assembleEfficiencyRows != null)
                    TargetEfficiencyHover(
                      rows: assembleEfficiencyRows!,
                      compact: compact,
                    )
                  else
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Target Eff%'),
                        SizedBox(width: 4),
                        Icon(
                          Icons.info_outline,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),

          _headerCell('Production/Day', _colFlex),

          _headerCell('Set-up Loss Hour', _colFlex),

          _headerCell('Utilized Hour', _colFlex),
        ],
      ),
    );
  }

  Widget _headerCell(String label, int flex, {bool hasLeftBorder = true}) {
    return Expanded(
      flex: flex,
      child: Container(
        height: _headerHeight,
        padding: const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 4),
        decoration: BoxDecoration(
          border: hasLeftBorder
              ? const Border(left: BorderSide(color: AppColors.border))
              : null,
        ),
        alignment: Alignment.center,
        child: SelectableOverflowText(
          label,
          textAlign: TextAlign.center,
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

  Widget _buildDataRow(LearningEfficiencyRow row) {
    final label = row.isTotal ? 'Total' : '${row.day}';

    final weight = row.isTotal ? FontWeight.w600 : FontWeight.w400;

    return Container(
      height: compact ? 34 : _rowHeight,
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _dataCell(label, _hashFlex, weight, hasLeftBorder: false),

          _dataCell(_fmt(row.days), _colFlex, weight),

          _dataCell(_fmt(row.targetEffPercent), _colFlex, weight),

          _dataCell(_fmt(row.productionPerDay), _colFlex, weight),

          _dataCell(_fmt(row.setUpLossHour), _colFlex, weight),

          _dataCell(_fmt(row.utilizedHour), _colFlex, weight),
        ],
      ),
    );
  }

  Widget _dataCell(
    String value,
    int flex,
    FontWeight weight, {
    bool hasLeftBorder = true,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        height: _rowHeight,
        padding: const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 4),
        decoration: BoxDecoration(
          border: hasLeftBorder
              ? const Border(left: BorderSide(color: AppColors.border))
              : null,
        ),
        alignment: Alignment.center,
        child: SelectableOverflowText(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: weight,
            fontSize: compact ? 10 : 14,
            height: 1.2,
            letterSpacing: 0,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
