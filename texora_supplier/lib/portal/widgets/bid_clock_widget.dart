import 'dart:async';

import 'package:flutter/material.dart';

import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

/// Big flip-style countdown: 06 : 12 : 35 : 17 (days, hours, minutes, seconds).
/// Display only - no ON/OFF switch. It counts down to [deadline] using the
/// real clock, so it stays correct even if one timer tick arrives late.
class BidClockWidget extends StatefulWidget {
  const BidClockWidget({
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
  State<BidClockWidget> createState() => _BidClockWidgetState();
}

class _BidClockWidgetState extends State<BidClockWidget> {
  static const _barColor = Color(0xFF2D3F50);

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
  void didUpdateWidget(BidClockWidget oldWidget) {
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

  Widget _colon(double height) => SizedBox(
    width: 8,
    height: height,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 2; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: _barColor,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final parts = [
      _remaining.inDays,
      _remaining.inHours % 24,
      _remaining.inMinutes % 60,
      _remaining.inSeconds % 60,
    ];
    const units = ['Days', 'Hours', 'Minutes', 'Seconds'];

    return ColorFiltered(
      colorFilter: widget.paused
          ? const ColorFilter.mode(Colors.grey, BlendMode.saturation)
          : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
      child: Semantics(
        label:
            '${parts[0]} days ${parts[1]} hours ${parts[2]} minutes ${parts[3]} seconds left',
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The row is as wide as the card (but never narrower than 300).
            final width = constraints.maxWidth < 300
                ? 300.0
                : constraints.maxWidth;
            // Tiles grow with the card, but stop growing at 76 px wide.
            final tileW = (width * 0.15).clamp(50.0, 76.0).toDouble();
            final tileH = tileW * 0.92;

            return FittedBox(
              // scaleDown = shrink if too wide, but NEVER make it bigger.
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: width,
                height: tileH,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < parts.length; i++) ...[
                      if (i > 0) _colon(tileH),
                      BidFlipTile(
                        value: parts[i],
                        unit: units[i],
                        width: tileW,
                        height: tileH,
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One blue tile showing a two-digit number, with the "split" line and side
/// nubs of a flip clock. The number slides when it changes.
class BidFlipTile extends StatelessWidget {
  const BidFlipTile({
    super.key,
    required this.value,
    required this.unit,
    required this.width,
    required this.height,
  });

  final int value;
  final String unit;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final text = value.toString().padLeft(2, '0');

    return Tooltip(
      message: unit,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      offset: Offset(0, 4),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    transitionBuilder: (child, animation) => SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, -0.4),
                        end: Offset.zero,
                      ).animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Center(
                      key: ValueKey(text),
                      child: Text(
                        text,
                        style: AppTextStyles.buttonPrimary.copyWith(
                          fontSize: height * 0.65, // number grows with the tile
                          fontWeight: FontWeight.w600,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // The thin split line across the middle.
            Positioned(
              left: 0,
              right: 0,
              top: height / 2 - 1,
              height: 2,
              child: const ColoredBox(color: Color(0x33000000)),
            ),
            // The two dark nubs on the left and right edges.
            for (final isLeft in const [true, false])
              Positioned(
                left: isLeft ? -2 : null,
                right: isLeft ? null : -2,
                top: height / 2 - 6,
                width: 5,
                height: 12,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFF2D3F50),
                    borderRadius: BorderRadius.all(Radius.circular(2)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
