import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The clock popup used by the bid scheduling form.
class ScheduleTimePicker extends StatefulWidget {
  const ScheduleTimePicker({super.key, required this.initialTime});

  final TimeOfDay initialTime;

  @override
  State<ScheduleTimePicker> createState() => _ScheduleTimePickerState();
}

class _ScheduleTimePickerState extends State<ScheduleTimePicker> {
  static const _blue = Color(0xFF2084FF);
  late TimeOfDay _time = widget.initialTime;
  bool _minutes = false;

  int get _hour => _time.hourOfPeriod == 0 ? 12 : _time.hourOfPeriod;

  void _selectPeriod(bool pm) {
    setState(() {
      _time = TimeOfDay(
        hour: _time.hourOfPeriod + (pm ? 12 : 0),
        minute: _time.minute,
      );
    });
  }

  void _selectDial(Offset position) {
    final delta = position - const Offset(128, 128);
    if (delta.distance < 12) return;
    final angle =
        (math.atan2(delta.dy, delta.dx) + math.pi / 2 + 2 * math.pi) %
        (2 * math.pi);
    setState(() {
      if (_minutes) {
        _time = TimeOfDay(
          hour: _time.hour,
          minute: (angle / (2 * math.pi) * 60).round() % 60,
        );
      } else {
        final hour = (angle / (2 * math.pi) * 12).round() % 12;
        _time = TimeOfDay(
          hour: hour + (_time.period == DayPeriod.pm ? 12 : 0),
          minute: _time.minute,
        );
      }
    });
  }

  Widget _timeNumber(String text, bool minutes) {
    final active = _minutes == minutes;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _minutes = minutes),
      child: Container(
        width: 96,
        height: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: active
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    offset: Offset(0, 1),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Text(
          text,
          style: GoogleFonts.roboto(
            fontSize: 56,
            fontWeight: FontWeight.w500,
            height: 64 / 56,
            color: const Color(0xFF191919),
          ),
        ),
      ),
    );
  }

  Widget _periodButton(String text, bool pm) {
    final selected = (_time.period == DayPeriod.pm) == pm;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _selectPeriod(pm),
      child: Container(
        width: 52,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE5E5E5) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    offset: Offset(0, 1),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Text(
          text,
          style: GoogleFonts.roboto(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            height: 1.5,
            letterSpacing: 0.15,
            color: const Color(0xFF3E3E3E),
          ),
        ),
      ),
    );
  }

  Widget _action(String label, double width, Color color, VoidCallback onTap) {
    return SizedBox(
      width: width,
      height: 30,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            height: 1.2,
          ),
        ),
        onPressed: onTap,
        child: Text(label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0x1A000000)),
      ),
      child: SizedBox(
        width: 328,
        height: 497,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SizedBox(
                  height: 19,
                  width: 280,
                  child: Text(
                    'Select time',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: const Color(0xFF3E3E3E),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SizedBox(
                  height: 360,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _timeNumber(_hour.toString().padLeft(2, '0'), false),
                          SizedBox(
                            width: 24,
                            height: 80,
                            child: Center(
                              child: Text(
                                ':',
                                style: GoogleFonts.roboto(
                                  fontSize: 56,
                                  fontWeight: FontWeight.w500,
                                  height: 64 / 56,
                                  color: const Color(0xFF191919),
                                ),
                              ),
                            ),
                          ),
                          _timeNumber(
                            _time.minute.toString().padLeft(2, '0'),
                            true,
                          ),
                          const SizedBox(width: 12),
                          Column(
                            children: [
                              _periodButton('AM', false),
                              _periodButton('PM', true),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: 256,
                        height: 256,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x0F000000),
                              offset: Offset(0, 4),
                              blurRadius: 6,
                            ),
                            BoxShadow(
                              color: Color(0x0F000000),
                              offset: Offset(0, -1),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: GestureDetector(
                          onTapUp: (details) {
                            _selectDial(details.localPosition);
                            if (!_minutes) setState(() => _minutes = true);
                          },
                          onPanStart: (details) =>
                              _selectDial(details.localPosition),
                          onPanUpdate: (details) =>
                              _selectDial(details.localPosition),
                          onPanEnd: (_) {
                            if (!_minutes) setState(() => _minutes = true);
                          },
                          child: CustomPaint(
                            painter: _ScheduleClockPainter(
                              value: _minutes
                                  ? _time.minute
                                  : _time.hourOfPeriod,
                              minutes: _minutes,
                              textStyle: GoogleFonts.roboto(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _action(
                      'Cancel',
                      63,
                      const Color(0xFFFF383C),
                      () => Navigator.of(context).pop(),
                    ),
                    _action(
                      'OK',
                      58,
                      _blue,
                      () => Navigator.of(context).pop(_time),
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

class _ScheduleClockPainter extends CustomPainter {
  const _ScheduleClockPainter({
    required this.value,
    required this.minutes,
    required this.textStyle,
  });

  final int value;
  final bool minutes;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 24;
    final angle = value / (minutes ? 60 : 12) * math.pi * 2 - math.pi / 2;
    final selected = center + Offset(math.cos(angle), math.sin(angle)) * radius;
    final hand = Paint()
      ..color = const Color(0xFF191919)
      ..strokeWidth = 2;
    canvas.drawLine(center, selected, hand);
    canvas.drawCircle(center, 4, hand);
    canvas.drawCircle(selected, 24, Paint()..color = const Color(0xFF2084FF));
    for (var index = 0; index < 12; index++) {
      final tickAngle = index / 12 * math.pi * 2 - math.pi / 2;
      final position =
          center + Offset(math.cos(tickAngle), math.sin(tickAngle)) * radius;
      final tickValue = minutes ? index * 5 : index;
      final selectedTick = tickValue == value;
      final label = minutes
          ? tickValue.toString().padLeft(2, '0')
          : (index == 0 ? 12 : index).toString();
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: textStyle.copyWith(
            color: selectedTick ? Colors.white : const Color(0xFF191919),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, position - Offset(text.width / 2, text.height / 2));
    }
    if (minutes && value % 5 != 0) {
      canvas.drawCircle(selected, 3, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ScheduleClockPainter oldDelegate) =>
      value != oldDelegate.value ||
      minutes != oldDelegate.minutes ||
      textStyle != oldDelegate.textStyle;
}
