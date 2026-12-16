import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'buttons.dart';
import 'input_form_fields.dart';

/// When a scheduled bid starts and ends.
typedef ScheduleWindow = ({DateTime start, DateTime end});

/// Opens the "Schedule This Bid Now" popup: start and end date and time, then
/// "Save Now". Answers the picked [ScheduleWindow], or null when closed
/// without saving. [initialStart] / [initialEnd] fill the fields with a window
/// already set (editing a scheduled bid), which can then be changed.
Future<ScheduleWindow?> showScheduleBidDialog(
  BuildContext context, {
  DateTime? initialStart,
  DateTime? initialEnd,
}) => showDialog<ScheduleWindow>(
  context: context,
  builder: (_) =>
      _ScheduleBidDialog(initialStart: initialStart, initialEnd: initialEnd),
);

const _labelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  height: 1.2,
  color: Color(0xFF2F2F2F),
);

const _hintStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w400,
  height: 1.2,
  color: Color(0xFF8D8D8D),
);

class _ScheduleBidDialog extends StatefulWidget {
  const _ScheduleBidDialog({this.initialStart, this.initialEnd});

  final DateTime? initialStart;
  final DateTime? initialEnd;

  @override
  State<_ScheduleBidDialog> createState() => _ScheduleBidDialogState();
}

class _ScheduleBidDialogState extends State<_ScheduleBidDialog> {
  late DateTime? _startDate = _dateOf(widget.initialStart);
  late DateTime? _endDate = _dateOf(widget.initialEnd);
  late TimeOfDay? _startTime = _timeOf(widget.initialStart);
  late TimeOfDay? _endTime = _timeOf(widget.initialEnd);

  static DateTime? _dateOf(DateTime? v) =>
      v == null ? null : DateUtils.dateOnly(v.toLocal());
  static TimeOfDay? _timeOf(DateTime? v) =>
      v == null ? null : TimeOfDay.fromDateTime(v.toLocal());

  /// Opens the hour / minute / AM-PM list popup under the time box. Each tap
  /// sets that part of the time at once; a click outside closes it.
  Future<void> _pickTime(
    BuildContext fieldContext,
    TimeOfDay? current,
    ValueChanged<TimeOfDay> onPicked,
    bool Function(TimeOfDay time)? isAllowed,
  ) async {
    final field = fieldContext.findRenderObject() as RenderBox;
    final overlay =
        Navigator.of(
              context,
              rootNavigator: true,
            ).overlay!.context.findRenderObject()
            as RenderBox;
    final origin = field.localToGlobal(Offset.zero, ancestor: overlay);
    final anchor = Offset(origin.dx, origin.dy + field.size.height + 6);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss time picker',
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (pickerContext, animation, secondaryAnimation) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final left = anchor.dx.clamp(
              12.0,
              (constraints.maxWidth - _TimeListPicker.width - 12).clamp(
                12.0,
                double.infinity,
              ),
            );
            final top = anchor.dy.clamp(
              12.0,
              (constraints.maxHeight - _TimeListPicker.height - 12).clamp(
                12.0,
                double.infinity,
              ),
            );
            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  child: _TimeListPicker(
                    // Opens on the earliest allowed time (now + 1 minute).
                    initialTime: current ?? _firstAllowed(isAllowed),
                    isAllowed: isAllowed,
                    onChanged: (t) {
                      if (mounted) setState(() => onPicked(t));
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// "--:--" box with a clock; a click opens the time picker.
  Widget _timeField(
    TimeOfDay? value,
    ValueChanged<TimeOfDay> onPicked, {
    bool Function(TimeOfDay time)? isAllowed,
  }) {
    return Builder(
      builder: (fieldContext) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _pickTime(fieldContext, value, onPicked, isAllowed),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0x33000000)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value?.format(context) ?? '--:--',
                  style: value == null
                      ? _hintStyle.copyWith(fontSize: 14)
                      : _labelStyle.copyWith(fontSize: 14),
                ),
              ),
              const Icon(
                Icons.access_time,
                size: 22,
                color: AppColors.textPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "DD/MM/YY" box with a calendar; a click opens the calendar.
  ///
  /// Without a label LabeledDateField draws only a small calendar-icon
  /// button, so the compact (full-width) mode is used inside a box drawn here
  /// with the same border as the time box.
  Widget _dateField(DateTime? value, ValueChanged<DateTime> onChanged) =>
      Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0x33000000)),
        ),
        child: LabeledDateField(
          compact: true,
          imgAsset: 'assets/icons/calendar_2.png',
          hintText: 'DD/MM/YY',
          hintStyle: _hintStyle.copyWith(fontSize: 14),
          value: value,
          // Past days cannot be picked.
          minDate: DateUtils.dateOnly(DateTime.now()),
          // The project's standard calendar (SUN–SAT, flat days). The modern
          // style stays available in LabeledDateField (modernCalendar).
          calendarOffset: const Offset(0, 52),
          onChanged: (d) => setState(() => onChanged(d)),
        ),
      );

  static DateTime _at(DateTime date, TimeOfDay time) =>
      DateTime(date.year, date.month, date.day, time.hour, time.minute);

  /// The earliest a bid may start: the current minute plus one (3:45:20 →
  /// 3:46). Whole minutes, so it does not slip away second by second while
  /// the dialog is open.
  /// The time a picker opens on when nothing is chosen yet: the first minute
  /// from [_earliest] on that [isAllowed] accepts — so the end picker opens on
  /// the start plus one minute, the start picker on now plus one.
  static TimeOfDay _firstAllowed(bool Function(TimeOfDay time)? isAllowed) {
    final from = _earliest;
    if (isAllowed == null) return TimeOfDay.fromDateTime(from);
    for (var m = 0; m < 24 * 60; m++) {
      final t = TimeOfDay.fromDateTime(from.add(Duration(minutes: m)));
      if (isAllowed(t)) return t;
    }
    return TimeOfDay.fromDateTime(from);
  }

  static DateTime get _earliest {
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(const Duration(minutes: 1));
  }

  @override
  Widget build(BuildContext context) {
    final complete =
        _startDate != null &&
        _endDate != null &&
        _startTime != null &&
        _endTime != null;
    final start = complete ? _at(_startDate!, _startTime!) : null;
    final end = complete ? _at(_endDate!, _endTime!) : null;
    // A bid can only be scheduled to start from the next minute on.
    final past = start != null && start.isBefore(_earliest);
    final valid = start != null && end != null && end.isAfter(start) && !past;
    final narrow = MediaQuery.sizeOf(context).width < 600;

    final titleStyle = _labelStyle.copyWith(
      fontSize: narrow ? 14 : 16,
      fontWeight: FontWeight.w400,
    );

    // "SET START DATE &TIME" label, then the date and the time boxes. On a
    // phone the label sits above and the two boxes stack.
    Widget row(
      String label,
      DateTime? date,
      ValueChanged<DateTime> onDate,
      TimeOfDay? time,
      ValueChanged<TimeOfDay> onTime, {
      bool Function(TimeOfDay time)? timeAllowed,
    }) {
      final labelText = Text(
        label,
        style: _labelStyle.copyWith(fontWeight: FontWeight.w500),
      );
      if (narrow) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            labelText,
            const SizedBox(height: 8),
            _dateField(date, onDate),
            const SizedBox(height: 12),
            _timeField(time, onTime, isAllowed: timeAllowed),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: 160, child: labelText),
          Expanded(child: _dateField(date, onDate)),
          const SizedBox(width: 16),
          Expanded(child: _timeField(time, onTime, isAllowed: timeAllowed)),
        ],
      );
    }

    Widget card({required Widget child, EdgeInsets? padding}) => Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: child,
    );

    return Dialog(
      backgroundColor: AppColors.pageBackground,
      insetPadding: EdgeInsets.all(narrow ? 8 : 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 690),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'For this scheduled bidding, set the bidding duration.',
                        style: titleStyle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(
                        Icons.close,
                        size: 22,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              card(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Select a suitable date and time.', style: titleStyle),
                    const SizedBox(height: 20),
                    row(
                      'SET START DATE &TIME',
                      _startDate,
                      (d) => _startDate = d,
                      _startTime,
                      (t) => _startTime = t,
                      // A start now or already gone cannot be picked: those
                      // times are greyed out in the list.
                      timeAllowed: (t) =>
                          _startDate == null ||
                          !_at(_startDate!, t).isBefore(_earliest),
                    ),
                    const SizedBox(height: 16),
                    row(
                      'SET END DATE &TIME',
                      _endDate,
                      (d) => _endDate = d,
                      _endTime,
                      (t) => _endTime = t,
                      // An end at or before the start (or the current time)
                      // cannot be picked: those times are greyed out.
                      timeAllowed: (t) {
                        if (_endDate == null) return true;
                        final candidate = _at(_endDate!, t);
                        if (candidate.isBefore(_earliest)) return false;
                        if (_startDate != null && _startTime != null) {
                          return candidate.isAfter(
                            _at(_startDate!, _startTime!),
                          );
                        }
                        return true;
                      },
                    ),
                    if (complete && !valid) ...[
                      const SizedBox(height: 8),
                      Text(
                        past
                            ? 'The start must be later than the current time.'
                            : 'The end must be after the start.',
                        style: _hintStyle.copyWith(
                          color: const Color(0xFFFF383C),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Center(
                      child: PrimaryButton(
                        label: 'Save',
                        icon: Icons.save_outlined,
                        iconLeading: true,
                        width: 104,
                        height: 40,
                        borderRadius: 6,
                        onPressed: valid
                            ? () => Navigator.of(
                                context,
                              ).pop<ScheduleWindow>((start: start, end: end))
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The time popup: an hour list, a minute list and AM / PM, each cell a white
/// pill and the picked one blue. Every tap reports the new time at once.
class _TimeListPicker extends StatefulWidget {
  const _TimeListPicker({
    required this.initialTime,
    required this.onChanged,
    this.isAllowed,
  });

  static const width = 196.0;
  static const height = 226.0;

  final TimeOfDay initialTime;
  final ValueChanged<TimeOfDay> onChanged;

  /// Whether a time may be picked at all; the cells that would only lead to
  /// a time it refuses are greyed out and cannot be tapped. Null allows
  /// everything.
  final bool Function(TimeOfDay time)? isAllowed;

  @override
  State<_TimeListPicker> createState() => _TimeListPickerState();
}

class _TimeListPickerState extends State<_TimeListPicker> {
  static const _blue = Color(0xFF2084FF);
  static const _cellHeight = 38.0;
  static const _visibleCells = 5;

  late TimeOfDay _time = widget.initialTime;
  late final ScrollController _hours = ScrollController(
    initialScrollOffset: _scrollFor(_hour - 1, 12),
  );
  late final ScrollController _minutes = ScrollController(
    initialScrollOffset: _scrollFor(_time.minute, 60),
  );

  int get _hour => _time.hourOfPeriod == 0 ? 12 : _time.hourOfPeriod;

  /// Where a list starts so the picked cell is at its top (as far as the
  /// list allows).
  static double _scrollFor(int index, int count) {
    final max = (count - _visibleCells) * _cellHeight;
    return (index * _cellHeight).clamp(0.0, max);
  }

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  bool _allowed(TimeOfDay time) => widget.isAllowed?.call(time) ?? true;

  void _set(TimeOfDay time) {
    // A tap on an hour or AM / PM keeps the old minute, which can leave a
    // time that is no longer allowed (3:10 PM at 3:45 PM): move to the first
    // minute of that hour that is.
    if (!_allowed(time)) {
      for (var m = 0; m < 60; m++) {
        final candidate = TimeOfDay(hour: time.hour, minute: m);
        if (_allowed(candidate)) {
          time = candidate;
          break;
        }
      }
    }
    setState(() => _time = time);
    widget.onChanged(time);
  }

  /// Whether anything in hour [hour12] (with the current AM / PM) is allowed:
  /// its last minute is the latest time in it.
  bool _hourEnabled(int hour12) => _allowed(
    TimeOfDay(
      hour: hour12 % 12 + (_time.period == DayPeriod.pm ? 12 : 0),
      minute: 59,
    ),
  );

  bool _minuteEnabled(int minute) =>
      _allowed(TimeOfDay(hour: _time.hour, minute: minute));

  /// AM is over once its last minute (11:59) is no longer allowed.
  bool _periodEnabled(bool pm) =>
      _allowed(TimeOfDay(hour: pm ? 23 : 11, minute: 59));

  void _pickHour(int hour12) => _set(
    TimeOfDay(
      hour: hour12 % 12 + (_time.period == DayPeriod.pm ? 12 : 0),
      minute: _time.minute,
    ),
  );

  void _pickMinute(int minute) =>
      _set(TimeOfDay(hour: _time.hour, minute: minute));

  void _pickPeriod(bool pm) => _set(
    TimeOfDay(hour: _time.hourOfPeriod + (pm ? 12 : 0), minute: _time.minute),
  );

  Widget _cell(
    String text,
    bool selected,
    VoidCallback onTap, {
    bool enabled = true,
  }) => MouseRegion(
    cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        width: 46,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? _blue
              : enabled
              ? Colors.white
              : const Color(0xFFF3F3F3),
          borderRadius: BorderRadius.circular(4),
          boxShadow: selected || !enabled
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x14000000),
                    offset: Offset(0, 1),
                    blurRadius: 3,
                  ),
                ],
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: selected
                ? Colors.white
                : enabled
                ? const Color(0xFF2F2F2F)
                : const Color(0xFFBDBDBD),
          ),
        ),
      ),
    ),
  );

  Widget _list(
    ScrollController controller,
    int count,
    String Function(int index) label,
    bool Function(int index) selected,
    ValueChanged<int> onTap,
    bool Function(int index) enabled,
  ) => SizedBox(
    width: 46,
    height: _cellHeight * _visibleCells,
    child: ListView.builder(
      controller: controller,
      itemExtent: _cellHeight,
      itemCount: count,
      padding: EdgeInsets.zero,
      itemBuilder: (context, i) => Center(
        child: _cell(
          label(i),
          selected(i),
          () => onTap(i),
          enabled: enabled(i),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pm = _time.period == DayPeriod.pm;
    return Material(
      color: Colors.white,
      elevation: 4,
      shadowColor: const Color(0x33000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0x1A000000)),
      ),
      child: SizedBox(
        width: _TimeListPicker.width,
        height: _TimeListPicker.height,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _list(
                _hours,
                12,
                (i) => (i + 1).toString().padLeft(2, '0'),
                (i) => i + 1 == _hour,
                (i) => _pickHour(i + 1),
                (i) => _hourEnabled(i + 1),
              ),
              _list(
                _minutes,
                60,
                (i) => i.toString().padLeft(2, '0'),
                (i) => i == _time.minute,
                _pickMinute,
                _minuteEnabled,
              ),
              Column(
                children: [
                  _cell(
                    'AM',
                    !pm,
                    () => _pickPeriod(false),
                    enabled: _periodEnabled(false),
                  ),
                  const SizedBox(height: 8),
                  _cell(
                    'PM',
                    pm,
                    () => _pickPeriod(true),
                    enabled: _periodEnabled(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
