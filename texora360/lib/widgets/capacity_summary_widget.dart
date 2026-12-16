import 'package:flutter/material.dart';
import '../models/capacity_summary_model.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';
import 'universal_table_widget.dart';

class CapacitySummaryWidget extends StatefulWidget {
  final List<CapacitySummaryData> data;
  final String? selectedUnit;

  /// Rows for a unit ('Minutes', 'QTY', 'FOB', 'CM'). When set, the unit
  /// toggle switches between these; otherwise [data] is shown for every
  /// unit.
  final List<CapacitySummaryData> Function(String unit)? rowsForUnit;

  /// Header of the last column, e.g. "vs last FY 25".
  final String vsLastYearLabel;

  const CapacitySummaryWidget({
    super.key,
    required this.data,
    this.selectedUnit,
    this.rowsForUnit,
    this.vsLastYearLabel = 'vs last FY 26',
  });

  @override
  State<CapacitySummaryWidget> createState() => _CapacitySummaryWidgetState();
}

class _CapacitySummaryWidgetState extends State<CapacitySummaryWidget> {
  // Desktop measurements.
  static const double _sectionHeaderHeight = 64;
  static const double _tableHeaderHeight = 53;
  static const double _defaultDataRowHeight = 40;

  // Laptop measurements. Tuned against the screenshot so the summary
  // table fits inside the parent card without bottom overflow.
  static const double _sectionHeaderHeightLaptop = 44;
  static const double _tableHeaderHeightLaptop = 34;
  static const double _defaultDataRowHeightLaptop = 30;

  static const double _rowDividerWidth = 1;

  String _selectedUnit = 'Minutes';

  @override
  void initState() {
    super.initState();
    _selectedUnit = widget.selectedUnit ?? _selectedUnit;
  }

  @override
  void didUpdateWidget(covariant CapacitySummaryWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedUnit != null &&
        widget.selectedUnit != oldWidget.selectedUnit) {
      _selectedUnit = widget.selectedUnit!;
    }
  }

  bool _isCurrentMonth(CapacitySummaryData item) {
    const monthNames = [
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
    final now = DateTime.now();
    final currentMonth = monthNames[now.month - 1];
    final currentYear = (now.year % 100).toString().padLeft(2, '0');

    return item.month.startsWith('$currentMonth $currentYear');
  }

  String _formatUnitLabel(String label) {
    if (_selectedUnit == 'Minutes') {
      return '$label (Min)';
    }

    final displayUnit = _selectedUnit == 'QTY' ? 'Qty' : _selectedUnit;
    return '$label ($displayUnit)';
  }

  // Laptop minWidths are measured against the actual text rendered in each
  // cell (e.g. "1,050,000", "Sep 26 (25 day)", "62%, 35%, 10% | 100%").
  // Desktop keeps the original widths untouched.
  List<ForecastTableColumn> _columns({required bool isLaptop}) => [
    ForecastTableColumn(
      label: 'Month',
      flex: 20,
      minWidth: isLaptop ? 76 : 120,
    ),
    ForecastTableColumn(
      label: _formatUnitLabel('Capacity'),
      flex: 18,
      minWidth: isLaptop ? 76 : 110,
    ),
    ForecastTableColumn(
      label: _formatUnitLabel('Confirmed'),
      flex: 20,
      minWidth: isLaptop ? 80 : 120,
    ),
    ForecastTableColumn(
      label: _formatUnitLabel('Projection'),
      flex: 20,
      minWidth: isLaptop ? 80 : 120,
    ),
    ForecastTableColumn(
      label: _formatUnitLabel('Open'),
      flex: 16,
      minWidth: isLaptop ? 68 : 100,
    ),
    ForecastTableColumn(
      // OLD (design header is "Percentage %"):
      // label: 'C, P, O | Total',
      label: 'Percentage %',
      flex: 26,
      minWidth: isLaptop ? 108 : 160,
    ),
    ForecastTableColumn(
      label: widget.vsLastYearLabel,
      flex: 16,
      minWidth: isLaptop ? 76 : 100,
    ),
  ];

  List<CapacitySummaryData> get _rows =>
      widget.rowsForUnit?.call(_selectedUnit) ?? widget.data;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final resolvedPadding = isLaptop ? 12.0 : 16.0;
    final titleFontSize = isLaptop ? 14.0 : 18.0;
    final headerGap = isLaptop ? 12.0 : 20.0;

    final headerHeight = isLaptop
        ? _sectionHeaderHeightLaptop
        : _sectionHeaderHeight;
    final tableHeaderHeight = isLaptop
        ? _tableHeaderHeightLaptop
        : _tableHeaderHeight;
    final defaultRowHeight = isLaptop
        ? _defaultDataRowHeightLaptop
        : _defaultDataRowHeight;

    final chipFontSize = isLaptop ? 10.0 : 12.0;
    final chipPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 6);
    final chipGap = isLaptop ? 4.0 : 6.0;
    final titleChipGap = isLaptop ? 10.0 : 20.0;

    final rows = _rows;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dataRowHeight = constraints.hasBoundedHeight && rows.isNotEmpty
              ? ((constraints.maxHeight - headerHeight - tableHeaderHeight) /
                            rows.length -
                        _rowDividerWidth)
                    .clamp(defaultRowHeight, double.infinity)
              : defaultRowHeight;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: headerHeight,
                padding: EdgeInsets.only(
                  left: resolvedPadding,
                  right: resolvedPadding,
                  top: resolvedPadding,
                  bottom: headerGap,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        'Capacity Summary (Monthly)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: titleFontSize,
                          height: 1.2,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(width: titleChipGap),
                    Wrap(
                      runSpacing: chipGap,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: ['Minutes', 'QTY', 'FOB', 'CM'].map((unit) {
                        final isSelected = _selectedUnit == unit;

                        return Padding(
                          padding: EdgeInsets.only(left: chipGap),
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedUnit = unit;
                              });
                            },
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              padding: chipPadding,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0x4D000000)
                                    : AppColors.surface,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                unit,
                                style: TextStyle(
                                  fontSize: chipFontSize,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF191919),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              ForecastTableWidget(
                columns: _columns(isLaptop: isLaptop),
                rows: rows.map(_buildRowCells).toList(),
                rowBackgrounds: rows
                    .map(
                      (item) => _isCurrentMonth(item)
                          ? const Color(0xFFEBF5FF)
                          : null,
                    )
                    .toList(),
                showLeftBorder: false,
                showRightBorder: false,
                showTopBorder: false,
                showBottomBorder: false,
                borderRadius: 0,
                continuousColumnDividers: true,
                borderColor: const Color(0x0D000000),
                rowDividerWidth: _rowDividerWidth,
                rowDividerColor: const Color(0x0D000000),
                dataRowHeight: dataRowHeight,
              ),
            ],
          );
        },
      ),
    );
  }

  static Color _trendColor(bool? positive) => switch (positive) {
    true => const Color(0xFF22BB33),
    false => const Color(0xFFE50000),
    null => const Color(0xFF707070),
  };

  List<Widget> _buildRowCells(CapacitySummaryData item) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final isCurrentMonth = _isCurrentMonth(item);

    // Measured against the screenshot: at 11px the "100%" total needs
    // 34px, the divider 16px, and 3px inner gaps keep the three
    // percentages readable without ellipsis. Desktop keeps the original.
    final rowFontSize = isLaptop ? 11.0 : 14.0;
    final arrowIconSize = isLaptop ? 14.0 : 18.0;
    final percentDividerHeight = isLaptop ? 16.0 : 24.0;
    final percentTotalWidth = isLaptop ? 34.0 : 40.0;
    final percentInnerGap = isLaptop ? 3.0 : 6.0;

    final baseStyle = TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: rowFontSize,
      height: 1.2,
      color: const Color(0xFF3E3E3E),
    );
    final selectedStyle = baseStyle.copyWith(color: const Color(0xFF2084FF));

    return [
      Center(
        child: Text(
          item.month,
          textAlign: TextAlign.center,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: isCurrentMonth ? selectedStyle : baseStyle,
        ),
      ),

      Center(
        child: Text(
          item.capacity,
          textAlign: TextAlign.center,
          style: isCurrentMonth ? selectedStyle : baseStyle,
        ),
      ),

      Center(
        child: Text(
          item.confirmed,
          textAlign: TextAlign.center,
          style: baseStyle.copyWith(color: const Color(0xFF22BB33)),
        ),
      ),

      Center(
        child: Text(
          item.projection,
          textAlign: TextAlign.center,
          style: isCurrentMonth ? selectedStyle : baseStyle,
        ),
      ),

      Center(
        child: Text(
          item.open,
          textAlign: TextAlign.center,
          style: isCurrentMonth ? selectedStyle : baseStyle,
        ),
      ),

      SizedBox(
        width: double.infinity,
        child: Row(
          children: [
            Expanded(
              child: RichText(
                textAlign: TextAlign.end,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  style: baseStyle,
                  children: [
                    TextSpan(text: '${item.confirmedPct}, ', style: baseStyle),
                    TextSpan(text: '${item.projectionPct}, ', style: baseStyle),
                    TextSpan(
                      text: item.openPct,
                      style: baseStyle.copyWith(color: const Color(0xFFFF0000)),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: percentInnerGap),
            Container(
              width: 1,
              height: percentDividerHeight,
              color: const Color(0xFF3E3E3E),
            ),
            SizedBox(width: percentInnerGap),
            SizedBox(
              width: percentTotalWidth,
              child: Text(
                item.totalPct,
                style: isCurrentMonth ? selectedStyle : baseStyle,
              ),
            ),
          ],
        ),
      ),

      // Scales down rather than overflow the narrow laptop column when the
      // change is long (e.g. "+133.33 pp").
      Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.vsLastYearPositive != null)
                Icon(
                  item.vsLastYearPositive!
                      ? Icons.arrow_drop_up
                      : Icons.arrow_drop_down,
                  size: arrowIconSize,
                  color: _trendColor(item.vsLastYearPositive),
                ),
              Text(
                item.vsLastYear,
                style: baseStyle.copyWith(
                  color: _trendColor(item.vsLastYearPositive),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}