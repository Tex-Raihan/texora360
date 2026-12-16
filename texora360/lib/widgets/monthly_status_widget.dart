import 'package:flutter/material.dart';
import '../models/monthly_status_model.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';

class MonthlyStatusWidget extends StatefulWidget {
  final String title;
  final String labelColumnTitle;
  final List<MonthlyStatusData> rows;
  final MonthlyStatusData grandTotal;
  final List<String> statusFilters;
  final List<MonthlyStatusData> Function(String unit, String status)? rowsFor;
  final MonthlyStatusData Function(String unit, String status)? grandTotalFor;
  final List<String> monthLabels;

  const MonthlyStatusWidget({
    super.key,
    required this.title,
    required this.labelColumnTitle,
    required this.rows,
    required this.grandTotal,
    this.statusFilters = const [],
    this.rowsFor,
    this.grandTotalFor,
    this.monthLabels = _MonthlyStatusWidgetState._calendarMonths,
  });

  @override
  State<MonthlyStatusWidget> createState() => _MonthlyStatusWidgetState();
}

class _MonthlyStatusWidgetState extends State<MonthlyStatusWidget> {
  String _selectedUnit = 'QTY';
  late String _selectedStatus =
      widget.statusFilters.isEmpty ? '' : widget.statusFilters.first;

  final ScrollController _scrollController = ScrollController();

 static const int _labelFlex = 187;
static const int _monthFlex = 100;

static const double _headerHeight = 44;
static const double _rowHeight = 44;

static const double _labelColWidth = 200;
static const double _monthColWidth = 107;

  static const double _headerHeightLaptop = 34;
  static const double _rowHeightLaptop = 30;
static const Color _lineColor = Color(0x1A000000);
static const Color _totalColumnBg = Color(0xFFF5F5F5);
static const Color _grandTotalBg = Color(0xFFEAEAEA);
  static const TextStyle _rowTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: Color(0xFF000000),
  );

  static const TextStyle _headerTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.2,
    color: Color(0xFF000000),
  );

  static const TextStyle _filterTextStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: Color(0xFF000000),
  );

  static const List<String> _filterUnits = ['QTY', 'FOB', 'CM', 'MC Earning'];

  static const List<String> _calendarMonths = [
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

  List<MonthlyStatusData> get _rows =>
      widget.rowsFor?.call(_selectedUnit, _selectedStatus) ?? widget.rows;

  MonthlyStatusData get _grandTotal =>
      widget.grandTotalFor?.call(_selectedUnit, _selectedStatus) ??
      widget.grandTotal;

@override
void didUpdateWidget(covariant MonthlyStatusWidget oldWidget) {
  super.didUpdateWidget(oldWidget);
  if (!widget.statusFilters.contains(_selectedStatus)) {
    _selectedStatus =
        widget.statusFilters.isEmpty ? '' : widget.statusFilters.first;
  }
}

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _selectUnit(String unit) {
    if (_selectedUnit == unit) return;
    setState(() {
      _selectedUnit = unit;
    });
  }

  void _selectStatus(String status) {
    if (_selectedStatus == status) return;
    setState(() {
      _selectedStatus = status;
    });
  }

  Widget _buildFilterButton(
    String label, {
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final double buttonHeight = isLaptop ? 26 : 32;
    final double buttonWidth =
        label.length > 3 ? (isLaptop ? 78 : 94) : (isLaptop ? 50 : 62);
    final EdgeInsets buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5);
    final double buttonFontSize = isLaptop ? 10 : 12;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          height: buttonHeight,
          width: buttonWidth,
          padding: buttonPadding,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? const Color(0x4D000000) : AppColors.surface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: _filterTextStyle.copyWith(fontSize: buttonFontSize),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterGroup(
    List<String> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final double gap = isLaptop ? 4 : 6;

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final option in options)
          _buildFilterButton(
            option,
            isSelected: selected == option,
            onTap: () => onSelect(option),
          ),
      ],
    );
  }

  Widget _buildFilterButtons({required WrapAlignment alignment}) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final double groupGap = isLaptop ? 12 : 16;

    return Wrap(
      alignment: alignment,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: groupGap,
      runSpacing: isLaptop ? 4 : 6,
      children: [
        if (widget.statusFilters.isNotEmpty)
          _buildFilterGroup(
            widget.statusFilters,
            _selectedStatus,
            _selectStatus,
          ),
        _buildFilterGroup(_filterUnits, _selectedUnit, _selectUnit),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;
    final isDesktop = deviceType == DeviceType.desktop;
    final double titleFontSize = isLaptop ? 14 : 18;
    final EdgeInsets headerPadding = isLaptop
        ? const EdgeInsets.only(top: 10, left: 14, right: 14)
        : const EdgeInsets.only(top: 16, left: 20, right: 20);
    final double gapBelowTitle = isLaptop ? 10 : 16;
    final bool stackHeader = !isDesktop && !isLaptop;
    final bool useFlexTable = isDesktop || isLaptop;

    final titleText = Text(
      widget.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: titleFontSize,
        height: 1.2,
        color: const Color(0xFF2F2F2F),
      ),
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 2),
            blurRadius: 6,
            spreadRadius: 0,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: headerPadding,
            child: stackHeader
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      titleText,
                      const SizedBox(height: 12),
                      _buildFilterButtons(alignment: WrapAlignment.start),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(child: titleText),
                      SizedBox(width: isLaptop ? 8 : 12),
                      Flexible(
                        flex: 3,
                        child: _buildFilterButtons(
                          alignment: WrapAlignment.end,
                        ),
                      ),
                    ],
                  ),
          ),
          SizedBox(height: gapBelowTitle),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
              child: useFlexTable ? _buildFlexTable() : _buildScrollableTable(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlexTable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderRowFlex(),
        for (final row in _rows) _buildDataRowFlex(row, isLast: false),
        _buildDataRowFlex(_grandTotal, isLast: true),
      ],
    );
  }

 Widget _buildHeaderRowFlex() {
  final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
  final TextStyle headerStyle = isLaptop
      ? _headerTextStyle.copyWith(fontSize: 11, fontWeight: FontWeight.w600)
      : _headerTextStyle;
  final double rowHeight = isLaptop ? _headerHeightLaptop : _headerHeight;

  return Container(
    height: rowHeight,
    // padding removed
    decoration: const BoxDecoration(
      color: AppColors.tableHeaderBg,
      border: Border(bottom: BorderSide(color: _lineColor)),
    ),
    child: Row(
      children: [
        _flexCell(
          flex: _labelFlex,
          child: Text(widget.labelColumnTitle, style: headerStyle),
        ),
        for (final month in widget.monthLabels)
          _flexCell(
            flex: _monthFlex,
            child: Text(month, style: headerStyle),
          ),
        _flexCell(
          flex: _monthFlex,
          isLast: true,
          child: Text('Total', style: headerStyle),
        ),
      ],
    ),
  );
}

 Widget _buildDataRowFlex(MonthlyStatusData row, {required bool isLast}) {
  final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
  final TextStyle rowStyle = isLaptop
      ? _rowTextStyle.copyWith(fontSize: 11, fontWeight: FontWeight.w600)
      : _rowTextStyle;
  final double rowHeight = isLaptop ? _rowHeightLaptop : _rowHeight;

  return Container(
    height: rowHeight,
    // padding removed
    decoration: BoxDecoration(
      color: row.isGrandTotal ? _grandTotalBg : null,
      border: Border(
        bottom: isLast
            ? BorderSide.none
            : const BorderSide(color: _lineColor),
      ),
    ),
    child: Row(
      children: [
        _flexCell(
          flex: _labelFlex,
          child: Text(row.label,
              overflow: TextOverflow.ellipsis, style: rowStyle),
        ),
        for (final value in row.monthValues)
          _flexCell(
            flex: _monthFlex,
            child: Text(value,
                overflow: TextOverflow.ellipsis, style: rowStyle),
          ),
        _flexCell(
          flex: _monthFlex,
          isLast: true,
          tintTotal: !row.isGrandTotal,
          child: Text(row.total,
              overflow: TextOverflow.ellipsis, style: rowStyle),
        ),
      ],
    ),
  );
}
  Widget _flexCell({
  required int flex,
  required Widget child,
  bool isLast = false,
  bool tintTotal = false,
}) {
  return Expanded(
    flex: flex,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: tintTotal ? _totalColumnBg : null,
        border: isLast
            ? null
            : const Border(right: BorderSide(color: _lineColor)),
      ),
      alignment: Alignment.centerLeft,
      child: child,
    ),
  );
}

  Widget _buildScrollableTable() {
    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      trackVisibility: true,
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: _labelColWidth + (_monthColWidth * 13) + 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderRowFixed(),
              for (final row in _rows) _buildDataRowFixed(row, isLast: false),
              _buildDataRowFixed(_grandTotal, isLast: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderRowFixed() {
    return Container(
      height: _headerHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _fixedCell(
            width: _labelColWidth,
            child: Text(
              widget.labelColumnTitle,
              textAlign: TextAlign.center,
              style: _headerTextStyle,
            ),
          ),
          for (final month in widget.monthLabels)
            _fixedCell(
              width: _monthColWidth,
              child: Text(
                month,
                textAlign: TextAlign.center,
                style: _headerTextStyle,
              ),
            ),
          _fixedCell(
            width: _monthColWidth,
            isLast: true,
            child: const Text(
              'Total',
              textAlign: TextAlign.center,
              style: _headerTextStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataRowFixed(MonthlyStatusData row, {required bool isLast}) {
    final values = row.monthValues;

    return Container(
      height: _rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: row.isGrandTotal ? AppColors.tableHeaderBg : null,
        border: Border(
          bottom: isLast
              ? BorderSide.none
              : const BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        children: [
          _fixedCell(
            width: _labelColWidth,
            child: Text(
              row.label,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: _rowTextStyle,
            ),
          ),
          for (final value in values)
            _fixedCell(
              width: _monthColWidth,
              child: Text(
                value,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: _rowTextStyle,
              ),
            ),
          _fixedCell(
            width: _monthColWidth,
            isLast: true,
            tintTotal: !row.isGrandTotal,
            child: Text(
              row.total,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: _rowTextStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _fixedCell({
    required double width,
    required Widget child,
    bool isLast = false,
    bool tintTotal = false,
  }) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: tintTotal ? const Color(0xFFF5F5F5) : null,
          border: isLast
              ? null
              : const Border(right: BorderSide(color: AppColors.border)),
        ),
        alignment: Alignment.centerLeft,
        child: child,
      ),
    );
  }
}