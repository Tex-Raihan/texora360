import 'package:flutter/material.dart';

/// Compact calendar for selecting an inclusive start and end date.
class PriceApprovalDateRangePicker extends StatefulWidget {
  final DateTimeRange? initialRange;

  const PriceApprovalDateRangePicker({super.key, this.initialRange});

  @override
  State<PriceApprovalDateRangePicker> createState() =>
      _PriceApprovalDateRangePickerState();
}

class _PriceApprovalDateRangePickerState
    extends State<PriceApprovalDateRangePicker> {
  static const _blue = Color(0xFF2084FF);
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
  late DateTime _month;
  DateTime? _start;
  DateTime? _end;
  bool _singleDate = true;

  @override
  void initState() {
    super.initState();
    _start = widget.initialRange?.start;
    _end = widget.initialRange?.end;
    _singleDate = _start == null || DateUtils.isSameDay(_start, _end);
    final date = _start ?? DateTime.now();
    _month = DateTime(date.year, date.month);
  }

  void _select(DateTime date) {
    if (_singleDate) {
      Navigator.of(context).pop(DateTimeRange(start: date, end: date));
      return;
    }
    setState(() {
      if (_start == null || _end != null) {
        _start = date;
        _end = null;
      } else if (date.isBefore(_start!)) {
        _end = _start;
        _start = date;
      } else {
        _end = date;
      }
    });
    if (_end != null) {
      Navigator.of(context).pop(DateTimeRange(start: _start!, end: _end!));
    }
  }

  Widget _arrow(int direction) {
    final enabled = direction < 0
        ? _month.isAfter(DateTime(2020))
        : _month.isBefore(DateTime(2100, 12));
    return SizedBox(
      width: 30,
      height: 30,
      child: IconButton.outlined(
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          side: const BorderSide(color: Color(0xFFEEEEEE)),
        ),
        tooltip: direction < 0 ? 'Previous month' : 'Next month',
        onPressed: enabled
            ? () => setState(() {
                _month = DateTime(_month.year, _month.month + direction);
              })
            : null,
        icon: Icon(
          direction < 0 ? Icons.chevron_left : Icons.chevron_right,
          size: 18,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final leading = _month.weekday % 7;
    return SizedBox(
      width: 406,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Select Date')),
                ButtonSegment(value: false, label: Text('Date Range')),
              ],
              selected: {_singleDate},
              onSelectionChanged: (selection) => setState(() {
                _singleDate = selection.single;
                _start = null;
                _end = null;
              }),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _arrow(-1),
                Text(
                  '${_months[_month.month - 1]} ${_month.year}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF242424),
                  ),
                ),
                _arrow(1),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final day in [
                  'SUN',
                  'MON',
                  'TUE',
                  'WED',
                  'THU',
                  'FRI',
                  'SAT',
                ])
                  Expanded(
                    child: Center(
                      child: Text(day, style: const TextStyle(fontSize: 10)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (var week = 0; week < 6; week++)
              Row(
                children: [
                  for (var day = 0; day < 7; day++)
                    Expanded(
                      child: _day(
                        DateTime(
                          _month.year,
                          _month.month,
                          1 - leading + week * 7 + day,
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 6),
            Text(
              _singleDate
                  ? 'Select a date'
                  : _start != null && _end == null
                  ? 'Select end date (same date for one day)'
                  : 'Select start date, then end date',
              style: const TextStyle(fontSize: 11, color: Color(0xFF737373)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _day(DateTime date) {
    final endpoint =
        DateUtils.isSameDay(date, _start) || DateUtils.isSameDay(date, _end);
    final inside =
        _start != null &&
        _end != null &&
        date.isAfter(_start!) &&
        date.isBefore(_end!);
    final enabled =
        !date.isBefore(DateTime(2020)) && !date.isAfter(DateTime(2100, 12, 31));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        selected: endpoint || inside,
        child: InkWell(
          onTap: enabled ? () => _select(date) : null,
          borderRadius: BorderRadius.circular(2),
          child: Container(
            height: 35,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: endpoint
                  ? _blue
                  : inside
                  ? const Color(0xFFE5F1FF)
                  : null,
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              date.day.toString().padLeft(2, '0'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: endpoint ? FontWeight.w600 : FontWeight.w400,
                color: endpoint
                    ? Colors.white
                    : !enabled || date.month != _month.month
                    ? const Color(0xFFBDBDBD)
                    : const Color(0xFF424242),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
