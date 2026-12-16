import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora_supplier/portal/widgets/bid_clock_widget.dart';
import 'package:texora_supplier/portal/widgets/bid_countdown_widget.dart';

void main() {
  for (final clock in [true, false]) {
    Widget countdown({
      required DateTime deadline,
      bool paused = false,
      int? seconds,
      DateTime? pausedAt,
    }) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 500,
          child: clock
              ? BidClockWidget(
                  deadline: deadline,
                  paused: paused,
                  remainingSeconds: seconds,
                  pausedAt: pausedAt,
                )
              : BidCountdownWidget(
                  deadline: deadline,
                  paused: paused,
                  remainingSeconds: seconds,
                  pausedAt: pausedAt,
                ),
        ),
      ),
    );
    List<String> numbers(WidgetTester tester) => tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? '')
        .where((text) => RegExp(r'^\d+$').hasMatch(text))
        .toList();

    testWidgets(
      'paused ${clock ? "clock" : "list"} freezes actual time when seconds are missing',
      (tester) async {
        final deadline = DateTime.now().add(const Duration(days: 2, hours: 3));
        await tester.pumpWidget(countdown(deadline: deadline));
        final running = numbers(tester);
        expect(running.first, '02');
        await tester.pumpWidget(countdown(deadline: deadline, paused: true));
        expect(numbers(tester), running);
        await tester.pump(const Duration(seconds: 15));
        expect(numbers(tester), running);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'paused ${clock ? "clock" : "list"} uses timestamp after original deadline passes',
      (tester) async {
        final pausedAt = DateTime.now().subtract(const Duration(days: 5));
        final deadline = pausedAt.add(
          const Duration(days: 1, hours: 13, minutes: 33, seconds: 19),
        );
        await tester.pumpWidget(
          countdown(
            deadline: deadline,
            paused: true,
            seconds: 0,
            pausedAt: pausedAt,
          ),
        );
        expect(numbers(tester), ['01', '13', '33', '19']);
        await tester.pump(const Duration(seconds: 15));
        expect(numbers(tester), ['01', '13', '33', '19']);
        await tester.pumpWidget(
          countdown(deadline: DateTime.now().add(const Duration(hours: 2))),
        );
        await tester.pumpAndSettle();
        expect(numbers(tester).first, '00');
        expect(numbers(tester)[1], isNot('13'));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'expired ${clock ? "clock" : "list"} still shows genuine zero',
      (tester) async {
        await tester.pumpWidget(
          countdown(deadline: DateTime.now(), paused: true, seconds: 0),
        );
        expect(numbers(tester), ['00', '00', '00', '00']);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
