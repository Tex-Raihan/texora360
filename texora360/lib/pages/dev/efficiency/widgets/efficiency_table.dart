import 'package:flutter/material.dart';
import '../../../../model/efficiency/efficiency_req_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';

class EfficiencyTable extends StatefulWidget {
  final List<EfficiencyReqModel> efficiencyList;
  final Future<void> Function(EfficiencyReqModel) onEdit;

  const EfficiencyTable({
    super.key,
    required this.efficiencyList,
    required this.onEdit,
  });

  @override
  State<EfficiencyTable> createState() => _EfficiencyTableState();
}

class _EfficiencyTableState extends State<EfficiencyTable> {

  static const double _tierHeight = 40;
  static const double _rowHeight = 44;
  static const double _smvColWidth = 90;
  static const double _dayColWidth = 80;
  static const double _editColWidth = 56;

  static const List<String> _dayLabels = [
    '1st Day',
    '2nd Day',
    '3rd Day',
    '4th Day',
    '5th Day',
    '6th Day',
    '7th Day',
    '8th Day',
    '9th Day',
    '10th Day',
  ];

  static String _fmtSmv(double v) => v.toStringAsFixed(2);

  /// Id of the row whose edit/save is in flight, if any.
  int? _savingId;

  Future<void> _edit(EfficiencyReqModel e) async {
    if (_savingId != null) return;
    setState(() => _savingId = e.id);
    try {
      await widget.onEdit(e);
    } finally {
      if (mounted) setState(() => _savingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.efficiencyList.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Text('No data available', style: AppTextStyles.subText),
      );
    }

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
                _headerCell('Assemble Range', _smvColWidth * 2, hasLeftBorder: false),
                _headerCell('Day', _dayColWidth * 10),
                _headerCell('Edit', _editColWidth),
              ],
            ),
            Row(
              children: [
                _headerCell('minSmv', _smvColWidth, hasLeftBorder: false, small: true),
                _headerCell('maxSmv', _smvColWidth, small: true),
                for (final label in _dayLabels) _headerCell(label, _dayColWidth, small: true),
                _headerCell('', _editColWidth, small: true),
              ],
            ),
            for (final e in widget.efficiencyList) _dataRow(e),
          ],
        ),
      ),
    );
  }

  Widget _dataRow(EfficiencyReqModel e) {
    return Container(
      height: _rowHeight,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _dataCell(_fmtSmv(e.minSMV), _smvColWidth, hasLeftBorder: false),
          _dataCell(_fmtSmv(e.maxSMV), _smvColWidth),
          for (final pct in e.dailyValues) _dataCell('$pct%', _dayColWidth),
          Container(
            width: _editColWidth,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.border)),
            ),
            child: _savingId != null && _savingId == e.id
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : IconButton(
                    tooltip: 'Edit',
                    icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.primary),
                    onPressed: _savingId == null ? () => _edit(e) : null,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _headerCell(String label, double width,
      {bool hasLeftBorder = true, bool small = false}) {
    return Container(
      width: width,
      height: _tierHeight,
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
          fontSize: small ? 12 : 13,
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
