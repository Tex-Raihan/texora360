import 'package:flutter/material.dart';
import '../utility/responsive.dart';

/// A period picked in [CustomDateSelectorPopup]: a year, optionally
/// narrowed to a quarter (1-4) or a calendar month (1-12). With a fiscal
/// [CustomDateSelectorPopup.fiscalYearStartMonth], [year] is the fiscal
/// year (named by the calendar year it starts in) and [quarter] the fiscal
/// quarter.
typedef PeriodSelection = ({int year, int? quarter, int? month});

/// A period picked in [CustomDateSelectorPopup]'s multi-select mode: a
/// year and any number of its quarters (1-4) and calendar months (1-12).
/// Empty sets = the whole year.
typedef MultiPeriodSelection = ({int year, Set<int> quarters, Set<int> months});

class CustomDateSelectorPopup extends StatefulWidget {
  final bool anchored;
  final double width;
  final String? initialSelectedQuarter;
  final ValueChanged<String?>? onQuarterChanged;
  final ValueChanged<String>? onSelected;
  final VoidCallback? onDismiss;

  /// Calendar month (1-12) that Q1 starts in. 1 = calendar quarters
  /// (Q1 Jan–Mar); 4 = April fiscal year (Q1 Apr–Jun … Q4 Jan–Mar).
  final int fiscalYearStartMonth;

  /// Year that starts expanded (defaults to the current year).
  final int? initialYear;

  /// Called whenever the period changes: expanding a year selects that
  /// whole year, tapping a quarter toggles it, tapping a month selects it.
  final ValueChanged<PeriodSelection>? onPeriodChanged;

  /// Multi-select mode: tapping a quarter or a month toggles it (any
  /// number of each, within the expanded year), and nothing is emitted
  /// until the footer's Apply calls [onMultiPeriodApplied]. Expanding
  /// another year clears the picks. The single-select callbacks above are
  /// not used in this mode.
  final bool multiSelect;
  final Set<int> initialQuarters;
  final Set<int> initialMonths;
  final ValueChanged<MultiPeriodSelection>? onMultiPeriodApplied;

  const CustomDateSelectorPopup({
    super.key,
    this.anchored = false,
    this.width = 375,
    this.initialSelectedQuarter = 'Q1',
    this.onQuarterChanged,
    this.onSelected,
    this.onDismiss,
    this.fiscalYearStartMonth = 1,
    this.initialYear,
    this.onPeriodChanged,
    this.multiSelect = false,
    this.initialQuarters = const {},
    this.initialMonths = const {},
    this.onMultiPeriodApplied,
  });

  @override
  State<CustomDateSelectorPopup> createState() =>
      _CustomDateSelectorPopupState();
}

class _CustomDateSelectorPopupState extends State<CustomDateSelectorPopup> {
  // Years before the current year shown in the picker.
  static const int _pastYears = 100;
  // Years after the current year shown in the picker. Set to 3 so the
  // list ends at currentYear + 3 (e.g., 2029 when currentYear is 2026),
  // trimming the extra "2030" row.
  static const int _futureYears = 3;

  late final int _currentYear;
  late final List<int> _years;
  final GlobalKey _currentYearKey = GlobalKey();

  int? _expandedYear;
  String? _selectedQuarter;

  // Multi-select mode's staged picks: quarters 1-4, calendar months 1-12.
  late final Set<int> _pickedQuarters = {...widget.initialQuarters};
  late final Set<int> _pickedMonths = {...widget.initialMonths};

  static const List<String> _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Q1…Q4 → their three month names, starting at fiscalYearStartMonth.
  late final Map<String, List<String>> _quarters = {
    for (int q = 0; q < 4; q++)
      'Q${q + 1}': [
        for (int i = 0; i < 3; i++)
          _monthNames[(widget.fiscalYearStartMonth - 1 + q * 3 + i) % 12],
      ],
  };

  void _emitPeriod({int? quarter, int? month}) {
    final year = _expandedYear;
    if (year == null) return;
    widget.onPeriodChanged?.call((year: year, quarter: quarter, month: month));
  }

  int? _quarterIndex(String? quarter) =>
      quarter == null ? null : int.tryParse(quarter.substring(1));

  /// "2026", or "FY 2026" (the fiscal year starting that year) when the
  /// year doesn't start in January.
  String _yearLabel(int year) =>
      widget.fiscalYearStartMonth == 1 ? '$year' : 'FY $year';

  /// The year cell's label — scales down rather than overflow the narrow
  /// column when the fiscal label is longer than a plain year.
  Widget _yearText(int year, TextStyle style) => Flexible(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(_yearLabel(year), style: style),
    ),
  );

  final Color _borderColor = const Color(0xFFE5E5E5);

  @override
  void initState() {
    super.initState();
    _currentYear = DateTime.now().year;
    _expandedYear = widget.initialYear ?? _currentYear;
    _years = List.generate(
      _pastYears + _futureYears + 1,
      (index) => _currentYear - _pastYears + index,
      growable: false,
    );
    _selectedQuarter = widget.initialSelectedQuarter;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final currentYearContext = _currentYearKey.currentContext;
      if (currentYearContext != null) {
        Scrollable.ensureVisible(currentYearContext, alignment: 0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop uses a smaller font and tighter padding so the panel stays
    // compact. Desktop, tablet and mobile keep the original sizes.
    final textStyle = TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: isLaptop ? 11 : 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF333333),
    );
    final maxPanelHeight = isLaptop ? 260.0 : 329.0;
    final cellVerticalPadding = isLaptop ? 8.0 : 12.0;
    final yearHorizontalPadding = isLaptop ? 10.0 : 16.0;
    final monthHorizontalPadding = isLaptop ? 8.0 : 12.0;
    final iconSize = isLaptop ? 16.0 : 20.0;

    final panel = Container(
      width: widget.width,
      constraints: BoxConstraints(maxHeight: maxPanelHeight),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(
              textStyle: textStyle,
              cellVerticalPadding: cellVerticalPadding,
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: _years
                      .map(
                        (year) => _buildYearRow(
                          year,
                          textStyle: textStyle,
                          cellVerticalPadding: cellVerticalPadding,
                          yearHorizontalPadding: yearHorizontalPadding,
                          monthHorizontalPadding: monthHorizontalPadding,
                          iconSize: iconSize,
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
            if (widget.multiSelect) _buildMultiFooter(textStyle: textStyle),
          ],
        ),
      ),
    );

    if (widget.anchored) {
      return Material(color: Colors.transparent, child: panel);
    }

    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        onTap: _dismiss,
        child: Center(
          child: GestureDetector(onTap: () {}, child: panel),
        ),
      ),
    );
  }

  void _dismiss() {
    if (widget.onDismiss != null) {
      widget.onDismiss!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  /// Multi-select footer: what's picked, Clear, and Apply.
  Widget _buildMultiFooter({required TextStyle textStyle}) {
    final year = _expandedYear;
    final String summary;
    if (year == null) {
      summary = 'Pick a year';
    } else if (_pickedMonths.isNotEmpty) {
      summary = _pickedQuarters.isEmpty
          ? '${_pickedMonths.length} month${_pickedMonths.length == 1 ? '' : 's'}'
          : '${_pickedMonths.length} month${_pickedMonths.length == 1 ? '' : 's'} (months override quarters)';
    } else if (_pickedQuarters.isNotEmpty) {
      summary = (_pickedQuarters.toList()..sort()).map((q) => 'Q$q').join(', ');
    } else {
      summary = 'Whole ${_yearLabel(year)}';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: _borderColor)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              summary,
              style: textStyle.copyWith(
                fontWeight: FontWeight.w400,
                color: const Color(0xFF6B7280),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              _pickedQuarters.clear();
              _pickedMonths.clear();
            }),
            child: Text('Clear', style: textStyle),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2084FF),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: year == null
                ? null
                : () => widget.onMultiPeriodApplied?.call((
                    year: year,
                    quarters: {..._pickedQuarters},
                    months: {..._pickedMonths},
                  )),
            child: Text(
              'Apply',
              style: textStyle.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleIn(Set<int> set, int value) =>
      setState(() => set.remove(value) || set.add(value));

  void _selectMonth(String quarter, String month) {
    if (widget.multiSelect) {
      _toggleIn(_pickedMonths, _monthNames.indexOf(month) + 1);
      return;
    }
    setState(() => _selectedQuarter = quarter);
    widget.onQuarterChanged?.call(quarter);
    _emitPeriod(
      quarter: _quarterIndex(quarter),
      month: _monthNames.indexOf(month) + 1,
    );
    final period = '$month ${_expandedYear ?? ''}'.trim();
    if (widget.onSelected != null) {
      widget.onSelected!(period);
    } else {
      Navigator.of(context).pop(period);
    }
  }

  void _toggleQuarter(String quarter) {
    if (widget.multiSelect) {
      _toggleIn(_pickedQuarters, _quarterIndex(quarter)!);
      return;
    }
    final selection = _selectedQuarter == quarter ? null : quarter;
    setState(() => _selectedQuarter = selection);
    widget.onQuarterChanged?.call(selection);
    _emitPeriod(quarter: _quarterIndex(selection));
  }

  Widget _buildHeader({
    required TextStyle textStyle,
    required double cellVerticalPadding,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _borderColor)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCell(
              'Year',
              flex: 3,
              hasRightBorder: true,
              isHeader: true,
              textStyle: textStyle,
              verticalPadding: cellVerticalPadding,
            ),
            _buildCell(
              'Quarter',
              flex: 3,
              hasRightBorder: true,
              isHeader: true,
              textStyle: textStyle,
              verticalPadding: cellVerticalPadding,
            ),
            _buildCell(
              'Month',
              flex: 5,
              hasRightBorder: false,
              isHeader: true,
              textStyle: textStyle,
              verticalPadding: cellVerticalPadding,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCell(
    String text, {
    required int flex,
    required bool hasRightBorder,
    required TextStyle textStyle,
    required double verticalPadding,
    bool isHeader = false,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: verticalPadding),
        decoration: BoxDecoration(
          border: hasRightBorder
              ? Border(right: BorderSide(color: _borderColor))
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          text,
          style: textStyle.copyWith(
            color: isHeader ? const Color(0xFF555555) : textStyle.color,
          ),
        ),
      ),
    );
  }

  Widget _buildYearRow(
    int year, {
    required TextStyle textStyle,
    required double cellVerticalPadding,
    required double yearHorizontalPadding,
    required double monthHorizontalPadding,
    required double iconSize,
  }) {
    final isExpanded = _expandedYear == year;

    if (!isExpanded) {
      // Collapsed State
      return InkWell(
        key: year == _currentYear ? _currentYearKey : null,
        onTap: () {
          setState(() {
            if (widget.multiSelect && _expandedYear != year) {
              _pickedQuarters.clear();
              _pickedMonths.clear();
            }
            _expandedYear = year;
            _selectedQuarter = null;
          });
          if (widget.multiSelect) return;
          widget.onQuarterChanged?.call(null);
          _emitPeriod();
        },
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: _borderColor)),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 3,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: yearHorizontalPadding,
                      vertical: cellVerticalPadding,
                    ),
                    decoration: BoxDecoration(
                      border: Border(right: BorderSide(color: _borderColor)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _yearText(year, textStyle),
                        Icon(Icons.arrow_drop_down, size: iconSize),
                      ],
                    ),
                  ),
                ),
                const Expanded(
                  flex: 8,
                  child: SizedBox(), // Empty space matching Q and Month columns
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Expanded State
    return IntrinsicHeight(
      key: year == _currentYear ? _currentYearKey : null,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: _borderColor)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left Column: Year
            Expanded(
              flex: 3,
              child: InkWell(
                onTap: () => setState(() => _expandedYear = null),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: yearHorizontalPadding,
                    vertical: yearHorizontalPadding,
                  ),
                  decoration: BoxDecoration(
                    border: Border(right: BorderSide(color: _borderColor)),
                  ),
                  alignment: Alignment.topLeft, // Align to top when expanded
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _yearText(year, textStyle),
                      Icon(Icons.arrow_drop_up, size: iconSize),
                    ],
                  ),
                ),
              ),
            ),
            // Right Column: Quarters and Months
            Expanded(
              flex: 8,
              child: Column(
                children: _quarters.entries.map((entry) {
                  final isLast = entry.key == _quarters.keys.last;
                  return _buildQuarterRow(
                    entry.key,
                    entry.value,
                    isLast,
                    textStyle: textStyle,
                    cellVerticalPadding: cellVerticalPadding,
                    monthHorizontalPadding: monthHorizontalPadding,
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuarterRow(
    String quarter,
    List<String> months,
    bool isLast, {
    required TextStyle textStyle,
    required double cellVerticalPadding,
    required double monthHorizontalPadding,
  }) {
    final isSelected = widget.multiSelect
        ? _pickedQuarters.contains(_quarterIndex(quarter))
        : quarter == _selectedQuarter;

    return Container(
      decoration: BoxDecoration(
        color: isSelected ? const Color(0x1A2084FF) : Colors.white,
        border: isLast ? null : Border(bottom: BorderSide(color: _borderColor)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Quarter Cell
            Expanded(
              flex: 3,
              child: InkWell(
                onTap: () => _toggleQuarter(quarter),
                child: Container(
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(vertical: cellVerticalPadding),
                  decoration: BoxDecoration(
                    border: Border(right: BorderSide(color: _borderColor)),
                  ),
                  child: Text(quarter, style: textStyle),
                ),
              ),
            ),
            // Months Cell
            Expanded(
              flex: 5,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: monthHorizontalPadding,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: months.map((month) {
                    final picked =
                        widget.multiSelect &&
                        _pickedMonths.contains(_monthNames.indexOf(month) + 1);
                    return InkWell(
                      onTap: () => _selectMonth(quarter, month),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: widget.multiSelect
                            ? const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              )
                            : null,
                        decoration: picked
                            ? BoxDecoration(
                                color: const Color(0xFF2084FF),
                                borderRadius: BorderRadius.circular(4),
                              )
                            : null,
                        child: Text(
                          month,
                          style: picked
                              ? textStyle.copyWith(color: Colors.white)
                              : textStyle,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}