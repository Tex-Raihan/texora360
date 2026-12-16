import 'dart:async';

import 'package:flutter/material.dart';

import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';

/// Live countdown to a bid's [deadline]: 08 DAYS • 22 HRS • 30 MIN • 59 SEC.
///
/// Counts against the real clock (not by subtracting a second per tick), the
/// same way the Active Bid page does, so it stays right if a tick is late.
class BidCountdownWidget extends StatefulWidget {
  const BidCountdownWidget({
    super.key,
    required this.deadline,
    this.paused = false,
    this.remainingSeconds,
    this.pausedAt,
  });

  final DateTime deadline;
  final bool paused;
  final int? remainingSeconds;
  final DateTime? pausedAt;

  @override
  State<BidCountdownWidget> createState() => _BidCountdownWidgetState();
}

class _BidCountdownWidgetState extends State<BidCountdownWidget> {
  static const _labels = ['DAYS', 'HRS', 'MIN', 'SEC'];

  Duration _remaining = Duration.zero;
  Duration? _frozenRemaining;
  late final Timer _timer;

  Duration _timeLeft() {
    if (widget.paused) {
      // The timestamp remains authoritative across refreshes, even when the
      // original deadline passes during a long pause.
      if (widget.pausedAt != null) {
        final left = widget.deadline.difference(widget.pausedAt!);
        return left.isNegative
            ? Duration.zero
            : Duration(seconds: (left.inMicroseconds / 1000000).ceil());
      }
      final seconds = widget.remainingSeconds;
      if (seconds != null) return Duration(seconds: seconds < 0 ? 0 : seconds);
      // Older/partial responses omit remainingSeconds. Freeze the displayed
      // time instead of treating the missing value as an expired bid.
      return _frozenRemaining ??= _remaining > Duration.zero
          ? _remaining
          : _runningTimeLeft();
    }
    _frozenRemaining = null;
    return _runningTimeLeft();
  }

  Duration _runningTimeLeft() {
    final left = widget.deadline.difference(DateTime.now());
    return left.isNegative
        ? Duration.zero
        : Duration(seconds: (left.inMicroseconds / 1000000).ceil());
  }

  @override
  void initState() {
    super.initState();
    _remaining = _timeLeft();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _remaining = _timeLeft());
    });
  }

  @override
  void didUpdateWidget(BidCountdownWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline ||
        oldWidget.paused != widget.paused ||
        oldWidget.remainingSeconds != widget.remainingSeconds ||
        oldWidget.pausedAt != widget.pausedAt) {
      _remaining = _timeLeft();
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isLaptop(context);
    final parts = [
      _remaining.inDays,
      _remaining.inHours % 24,
      _remaining.inMinutes % 60,
      _remaining.inSeconds % 60,
    ];

    final numberStyle = AppTextStyles.dashboardTableData.copyWith(
      fontSize: compact ? 11 : 14,
      fontWeight: FontWeight.w600,
    );
    final labelStyle = AppTextStyles.subText.copyWith(
      fontSize: compact ? 7 : 9,
      color: AppColors.textSecondary,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.paused)
          const Text('Paused', style: TextStyle(color: Colors.grey)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < parts.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Text('•', style: numberStyle),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      parts[i].toString().padLeft(2, '0'),
                      style: numberStyle.copyWith(
                        // Days stand out in the brand blue, as in the design.
                        color: i == 0 ? AppColors.primary : null,
                      ),
                    ),
                    Text(_labels[i], style: labelStyle),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
