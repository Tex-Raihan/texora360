import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart'; 

enum _CalendarView { days, months, years }

/// Reusable PO calendar with day, month, and year selection views.
///
/// Laptop (1024-1440) → smaller: 340×280 outer, tighter padding,
///    28px header, 24px nav, 12px title, 9/10px cells.
/// Other breakpoints → original 406×330 with 14px title, 12px cells.
class CalendarWidget extends StatefulWidget {
  final DateTime initialDate;
  final ValueChanged<DateTime> onDateChanged;
  final double width;
  final double height;
  final bool modernStyle;

  /// With [modernStyle]: the header is just "‹  Aug 2026  ›" (month name and
  /// year as one title between two small arrow buttons) instead of separate
  /// month and year pickers.
  final bool simpleHeader;

  /// Earliest selectable day (inclusive). Days, months and years before it are
  /// greyed out and unselectable — used by date fields that must not go before
  /// another field's date.
  final DateTime? minDate;

  /// Latest selectable day (inclusive). Days, months and years after it are
  /// greyed out and unselectable — used by date fields that must not go past
  /// another field's date (e.g. the PO's PCD date vs its ship date).
  final DateTime? maxDate;

  const CalendarWidget({
    super.key,
    required this.initialDate,
    required this.onDateChanged,
    this.width = 406,
    this.height = 330,
    this.modernStyle = false,
    this.simpleHeader = false,
    this.minDate,
    this.maxDate,
  });

  @override
  State<CalendarWidget> createState() => _CalendarWidgetState();
}

class _CalendarWidgetState extends State<CalendarWidget> {
  static const _months = [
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
  static const _weekdays = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'];
  static const _modernWeekdays = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  static const _fullMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  late DateTime _displayedMonth;
  late DateTime _selectedDate;
  late int _yearPageStart;
  _CalendarView _view = _CalendarView.days;

  @override
  void initState() {
    super.initState();
    // Never open on a month the caller has ruled out: inside the bounds
    // [initialDate] is used as-is, otherwise we start at the bound it crosses.
    var start = widget.initialDate;
    if (widget.minDate != null && start.isBefore(widget.minDate!)) {
      start = widget.minDate!;
    }
    if (widget.maxDate != null && start.isAfter(widget.maxDate!)) {
      start = widget.maxDate!;
    }
    _selectedDate = start;
    _displayedMonth = DateTime(start.year, start.month);
    _yearPageStart = start.year - 3;
  }

  /// [widget.minDate] reduced to a day, for date-only comparisons.
  DateTime? get _minDay =>
      widget.minDate == null ? null : DateUtils.dateOnly(widget.minDate!);

  /// [widget.maxDate] reduced to a day, for date-only comparisons.
  DateTime? get _maxDay =>
      widget.maxDate == null ? null : DateUtils.dateOnly(widget.maxDate!);

  bool _isDayDisabled(DateTime date) {
    final day = DateUtils.dateOnly(date);
    final min = _minDay;
    final max = _maxDay;
    return (min != null && day.isBefore(min)) ||
        (max != null && day.isAfter(max));
  }

  /// A month is selectable while any of its days still is.
  bool _isMonthDisabled(int year, int month) {
    final min = _minDay;
    final max = _maxDay;
    final lastDayOfMonth = DateTime(year, month + 1, 0);
    return (min != null && lastDayOfMonth.isBefore(min)) ||
        (max != null && DateTime(year, month).isAfter(max));
  }

  bool _isYearDisabled(int year) {
    final min = _minDay;
    final max = _maxDay;
    return (min != null && year < min.year) || (max != null && year > max.year);
  }

  String get _title {
    switch (_view) {
      case _CalendarView.days:
        return '${_months[_displayedMonth.month - 1]} ${_displayedMonth.year}';
      case _CalendarView.months:
        return '${_displayedMonth.year}';
      case _CalendarView.years:
        return '$_yearPageStart–${_yearPageStart + 11}';
    }
  }

  void _movePage(int direction) {
    setState(() {
      if (widget.modernStyle) _view = _CalendarView.days;
      switch (_view) {
        case _CalendarView.days:
          _displayedMonth = DateTime(
            _displayedMonth.year,
            _displayedMonth.month + direction,
          );
        case _CalendarView.months:
          _displayedMonth = DateTime(
            _displayedMonth.year + direction,
            _displayedMonth.month,
          );
        case _CalendarView.years:
          _yearPageStart += direction * 12;
      }
    });
  }

  void _openBroaderView() {
    setState(() {
      switch (_view) {
        case _CalendarView.days:
          _view = _CalendarView.months;
        case _CalendarView.months:
          _yearPageStart = _displayedMonth.year - 3;
          _view = _CalendarView.years;
        case _CalendarView.years:
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // 🆕 Laptop → 340×280 outer, 24px nav, 12px title, 10px cells.
    //    Other breakpoints → original 406×330, 28px nav, 14px title, 12px cells.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final resolvedWidth = widget.modernStyle
        ? widget.width
        : isLaptop
        ? 340.0
        : widget.width;
    final resolvedHeight = widget.modernStyle
        ? widget.height
        : isLaptop
        ? 280.0
        : widget.height;
    final resolvedPadding = widget.modernStyle
        ? const EdgeInsets.all(24)
        : isLaptop
        ? const EdgeInsets.fromLTRB(12, 10, 12, 10)
        : const EdgeInsets.fromLTRB(16, 12, 16, 12);
    final headerGap = widget.modernStyle ? 16.0 : (isLaptop ? 6.0 : 8.0);

    return SizedBox(
      width: resolvedWidth,
      height: resolvedHeight,
      child: Padding(
        padding: resolvedPadding,
        child: Column(
          children: [
            _header(isLaptop),
            SizedBox(height: headerGap),
            Expanded(
              child: switch (_view) {
                _CalendarView.days => _daysView(isLaptop),
                _CalendarView.months =>
                  widget.modernStyle
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            _daysView(isLaptop),
                            _modernDropdownBox(_monthsView(isLaptop), false),
                          ],
                        )
                      : _monthsView(isLaptop),
                _CalendarView.years =>
                  widget.modernStyle
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            _daysView(isLaptop),
                            _modernDropdownBox(_yearsView(isLaptop), true),
                          ],
                        )
                      : _yearsView(isLaptop),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(bool isLaptop) {
    if (widget.modernStyle && widget.simpleHeader) return _simpleHeader();
    if (widget.modernStyle) return _modernHeader();

    final headerHeight = isLaptop ? 28.0 : 32.0;
    final titleFontSize = isLaptop ? 12.0 : 14.0;
    final titlePad = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
        : const EdgeInsets.symmetric(horizontal: 10, vertical: 6);

    return SizedBox(
      height: headerHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _navigationButton(Icons.chevron_left, () => _movePage(-1), isLaptop),
          InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: _openBroaderView,
            child: Padding(
              padding: titlePad,
              child: Text(
                _title,
                style: AppTextStyles.tableHeader.copyWith(
                  fontSize: titleFontSize,
                  fontWeight: FontWeight.w600,
                  color: _view == _CalendarView.years
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
              ),
            ),
          ),
          _navigationButton(Icons.chevron_right, () => _movePage(1), isLaptop),
        ],
      ),
    );
  }

  /// "‹  Aug 2026  ›": small round arrow buttons either side of one centred
  /// month-and-year title.
  Widget _simpleHeader() {
    Widget arrow(IconData icon, VoidCallback onTap) => Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000E33),
            offset: Offset(0, 1),
            blurRadius: 3,
          ),
        ],
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Icon(icon, size: 20, color: AppColors.textPrimary),
          ),
        ),
      ),
    );

    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          arrow(Icons.chevron_left, () => _movePage(-1)),
          Text(
            '${_months[_displayedMonth.month - 1]} ${_displayedMonth.year}',
            style: const TextStyle(            
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.2,
              letterSpacing: 0,
              color: Color(0xFF191919),
            ),
          ),
          arrow(Icons.chevron_right, () => _movePage(1)),
        ],
      ),
    );
  }

  TextStyle get _modernSelectorStyle => GoogleFonts.lexend(
    color: const Color(0xFF191919),
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1,
    letterSpacing: -0.24,
  );

  double _modernSelectorWidth(String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _modernSelectorStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // Horizontal padding, text/icon gap, icon width, and rounding allowance.
    final width = painter.width.ceilToDouble() + 24 + 2 + 8 + 2;
    painter.dispose();
    return width < 92 ? 92 : width;
  }

  Widget _modernDropdownBox(Widget child, bool isYear) {
    final monthWidth = _modernSelectorWidth(
      _fullMonths[_displayedMonth.month - 1],
    );
    final yearWidth = _modernSelectorWidth('${_displayedMonth.year}');
    return LayoutBuilder(
      builder: (context, constraints) {
        final groupLeft =
            (constraints.maxWidth - monthWidth - 12 - yearWidth) / 2;
        return Stack(
          children: [
            Positioned(
              left: groupLeft + (isYear ? monthWidth + 12 : 0),
              top: 0,
              bottom: 0,
              width: isYear ? yearWidth : monthWidth,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0x1A000000)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000E33),
                      offset: Offset(0, 2),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _modernHeader() {
    Widget selector(String label, VoidCallback onTap) {
      final selectorWidth = _modernSelectorWidth(label);

      return InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          width: selectorWidth,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000E33),
                offset: Offset(0, 1),
                blurRadius: 1,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: _modernSelectorStyle,
                ),
              ),
              const SizedBox(width: 2),
              SizedBox(
                width: 8,
                height: 24,
                child: Stack(
                  children: [
                    Positioned(
                      top: 13,
                      left: 0,
                      child: Image.asset(
                        'assets/images/Vector 111.png',
                        width: 8,
                        height: 8,
                        fit: BoxFit.fill,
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

    return SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _navigationButton(Icons.chevron_left, () => _movePage(-1), false),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              selector(_fullMonths[_displayedMonth.month - 1], () {
                setState(() => _view = _CalendarView.months);
              }),
              const SizedBox(width: 12),
              selector('${_displayedMonth.year}', () {
                setState(() {
                  _yearPageStart = _displayedMonth.year - 3;
                  _view = _CalendarView.years;
                });
              }),
            ],
          ),
          _navigationButton(Icons.chevron_right, () => _movePage(1), false),
        ],
      ),
    );
  }

  Widget _navigationButton(IconData icon, VoidCallback onTap, bool isLaptop) {
    final size = widget.modernStyle ? 44.0 : (isLaptop ? 24.0 : 28.0);
    final iconSize = widget.modernStyle ? 30.0 : (isLaptop ? 14.0 : 18.0);

    if (widget.modernStyle) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(80),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000E33),
              offset: Offset(0, 1),
              blurRadius: 1,
              spreadRadius: 0,
            ),
          ],
        ),
        child: Semantics(
          button: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Center(
                child: Icon(icon, size: iconSize, color: AppColors.textPrimary),
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 1,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: iconSize, color: AppColors.textPrimary),
        ),
      ),
    );
  }

  Widget _daysView(bool isLaptop) {
    final firstDay = DateTime(_displayedMonth.year, _displayedMonth.month);
    final gridStart = firstDay.subtract(
      Duration(
        days: widget.modernStyle
            ? firstDay.weekday - DateTime.monday
            : firstDay.weekday % DateTime.daysPerWeek,
      ),
    );

    final weekdayFontSize = widget.modernStyle ? 18.0 : (isLaptop ? 9.0 : 10.0);
    final weekdayHeight = widget.modernStyle ? 29.0 : (isLaptop ? 20.0 : 24.0);
    final gap = widget.modernStyle ? 4.0 : (isLaptop ? 3.0 : 4.0);
    final weekdays = widget.modernStyle ? _modernWeekdays : _weekdays;
    final daysInMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + 1,
      0,
    ).day;
    final leadingDays = widget.modernStyle
        ? firstDay.weekday - DateTime.monday
        : firstDay.weekday % DateTime.daysPerWeek;
    final modernItemCount = leadingDays + daysInMonth > 35 ? 42 : 35;
    final aspectRatio = widget.modernStyle
        ? (modernItemCount == 42 ? 1.30 : 1.08)
        : (isLaptop ? 1.5 : 1.42);

    return Column(
      children: [
        SizedBox(
          height: weekdayHeight,
          child: Row(
            children: [
              for (final weekday in weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      weekday,
                      style: AppTextStyles.tableHeader.copyWith(
                        fontSize: weekdayFontSize,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: gap),
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: gap,
              mainAxisSpacing: gap,
              childAspectRatio: aspectRatio,
            ),
            itemCount: widget.modernStyle ? modernItemCount : 42,
            itemBuilder: (context, index) {
              return _dayTile(gridStart.add(Duration(days: index)), isLaptop);
            },
          ),
        ),
      ],
    );
  }

  Widget _dayTile(DateTime date, bool isLaptop) {
    final isCurrentMonth = date.month == _displayedMonth.month;
    final isSelected = DateUtils.isSameDay(date, _selectedDate);
    final isDisabled = _isDayDisabled(date);
    final fontSize = widget.modernStyle ? 18.0 : (isLaptop ? 10.0 : 12.0);

    return InkWell(
      borderRadius: BorderRadius.circular(widget.modernStyle ? 6 : 2),
      onTap: isDisabled
          ? null
          : () {
              setState(() => _selectedDate = date);
              widget.onDateChanged(date);
            },
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : widget.modernStyle
              ? Colors.white
              : null,
          borderRadius: BorderRadius.circular(widget.modernStyle ? 6 : 2),
          boxShadow: widget.modernStyle && isCurrentMonth
              ? const [
                  BoxShadow(
                    color: Color(0x0D000E33),
                    offset: Offset(0, 1),
                    blurRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Text(
          widget.modernStyle
              ? date.day.toString()
              : date.day.toString().padLeft(2, '0'),
          style: AppTextStyles.dropdownLabel.copyWith(
            fontSize: fontSize,
            fontWeight: widget.modernStyle ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? Colors.white
                : isDisabled
                ? const Color(0xFFCFCFCF)
                : isCurrentMonth
                ? AppColors.textPrimary
                : const Color(0xFF9F9F9F),
          ),
        ),
      ),
    );
  }

  Widget _monthsView(bool isLaptop) {
    return _selectionGrid(
      itemCount: 12,
      labelFor: (index) =>
          widget.modernStyle ? _fullMonths[index] : _months[index],
      selectedIndex: _displayedMonth.month - 1,
      isLaptop: isLaptop,
      isDisabled: (index) => _isMonthDisabled(_displayedMonth.year, index + 1),
      onTap: (index) {
        setState(() {
          _displayedMonth = DateTime(_displayedMonth.year, index + 1);
          _view = _CalendarView.days;
        });
      },
    );
  }

  Widget _yearsView(bool isLaptop) {
    if (widget.modernStyle) {
      const firstYear = 1990;
      final currentYear = DateTime.now().year;
      final futureYear = currentYear + 100;
      var lastYear = _displayedMonth.year > futureYear
          ? _displayedMonth.year
          : futureYear;
      if (widget.maxDate != null && widget.maxDate!.year > lastYear) {
        lastYear = widget.maxDate!.year;
      }
      return _selectionGrid(
        itemCount: lastYear - firstYear + 1,
        labelFor: (index) => '${firstYear + index}',
        selectedIndex: _displayedMonth.year - firstYear,
        isLaptop: isLaptop,
        isDisabled: (index) => _isYearDisabled(firstYear + index),
        onTap: (index) {
          setState(() {
            _displayedMonth = DateTime(
              firstYear + index,
              _displayedMonth.month,
            );
            _view = _CalendarView.days;
          });
        },
      );
    }
    final selectedIndex = _displayedMonth.year - _yearPageStart;
    return _selectionGrid(
      itemCount: 12,
      labelFor: (index) => '${_yearPageStart + index}',
      selectedIndex: selectedIndex >= 0 && selectedIndex < 12
          ? selectedIndex
          : null,
      isLaptop: isLaptop,
      isDisabled: (index) => _isYearDisabled(_yearPageStart + index),
      onTap: (index) {
        setState(() {
          _displayedMonth = DateTime(
            _yearPageStart + index,
            _displayedMonth.month,
          );
          _view = _CalendarView.months;
        });
      },
    );
  }

  Widget _selectionGrid({
    required int itemCount,
    required String Function(int index) labelFor,
    required int? selectedIndex,
    required ValueChanged<int> onTap,
    required bool isLaptop,
    bool Function(int index)? isDisabled,
  }) {
    final gap = isLaptop ? 3.0 : 4.0;
    final aspectRatio = isLaptop ? 2.6 : 2.25;
    final fontSize = isLaptop ? 10.0 : 12.0;

    if (widget.modernStyle) {
      return ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: itemCount,
        separatorBuilder: (context, index) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final isSelected = index == selectedIndex;
          final disabled = isDisabled?.call(index) ?? false;
          return Material(
            color: isSelected ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: disabled ? null : () => onTap(index),
              child: Container(
                height: 44,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  labelFor(index),
                  style: AppTextStyles.dropdownLabel.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? Colors.white
                        : disabled
                        ? const Color(0xFFCFCFCF)
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          );
        },
      );
    }

    return GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: gap,
        mainAxisSpacing: gap,
        childAspectRatio: aspectRatio,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        final isSelected = index == selectedIndex;
        final disabled = isDisabled?.call(index) ?? false;
        return InkWell(
          borderRadius: BorderRadius.circular(2),
          onTap: disabled ? null : () => onTap(index),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? AppColors.primary : Colors.white,
              borderRadius: BorderRadius.circular(2),
              border: isSelected ? null : Border.all(color: AppColors.border),
            ),
            child: Text(
              labelFor(index),
              style: AppTextStyles.dropdownLabel.copyWith(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : disabled
                    ? const Color(0xFFCFCFCF)
                    : AppColors.textPrimary,
              ),
            ),
          ),
        );
      },
    );
  }
}
