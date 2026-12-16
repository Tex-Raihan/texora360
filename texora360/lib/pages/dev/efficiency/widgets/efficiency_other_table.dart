import 'package:flutter/material.dart';
import '../../../../model/efficiency/efficiency_other.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';

class EfficiencyOtherTable extends StatelessWidget {
  final EfficiencyOther efficiencyOther;
  final VoidCallback onEdit;

  const EfficiencyOtherTable({
    super.key,
    required this.efficiencyOther,
    required this.onEdit,
  });

  static const double _headerHeight = 40;
  static const double _rowHeight = 44;
  static const double _colWidth = 160;
  static const double _actionColWidth = 80;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  Widget build(BuildContext context) {
    final values = [
      _fmt(efficiencyOther.dollarRate),
      _fmt(efficiencyOther.prodCostMachinePerMonth),
      _fmt(efficiencyOther.workDayMonth),
      _fmt(efficiencyOther.workHrsDay),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Row(
              children: [
                _headerCell('Dollar Rate', _colWidth, hasLeftBorder: false),
                _headerCell('Cost Month', _colWidth),
                _headerCell('Workday Month', _colWidth),
                _headerCell('Workhour Day', _colWidth),
                _headerCell('Action', _actionColWidth),
              ],
            ),
            SizedBox(
              height: _rowHeight,
              child: Row(
                children: [
                  for (var i = 0; i < values.length; i++)
                    _dataCell(values[i], _colWidth, hasLeftBorder: i != 0),
                  Container(
                    width: _actionColWidth,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      border: Border(left: BorderSide(color: AppColors.border)),
                    ),
                    child: IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      onPressed: onEdit,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerCell(String label, double width, {bool hasLeftBorder = true}) {
    return Container(
      width: width,
      height: _headerHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(
          left: hasLeftBorder
              ? const BorderSide(color: AppColors.border)
              : BorderSide.none,
          bottom: const BorderSide(color: AppColors.border),
        ),
      ),
      child: Text(
        label,
        style: AppTextStyles.tableHeader.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _dataCell(String value, double width, {bool hasLeftBorder = true}) {
    return Container(
      width: width,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          left: hasLeftBorder
              ? const BorderSide(color: AppColors.border)
              : BorderSide.none,
        ),
      ),
      child: Text(
        value,
        style: AppTextStyles.tableData.copyWith(
          fontSize: 13,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}
