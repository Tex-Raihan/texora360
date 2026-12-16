import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/models/price_trend_series_model.dart';
import 'package:texora360/widgets/multi_series_price_trend.dart';

// #1493: the Active Bids price trend marks a point only when a supplier's
// price changes, at the time it changed, on an axis with a date at each
// midnight.

void main() {
  group('BidTrend.fromJson', () {
    test('reads the per-rebid points and the span', () {
      final trend = BidTrend.fromJson({
        'labels': ['2026-11-15', '2026-11-16'],
        'start': '2026-11-15T09:00:00Z',
        'end': '2026-11-16T12:00:00Z',
        'series': [
          {
            'supplierId': 1,
            'supplierName': 'Montrims',
            'values': [1.4, 1.2],
            'points': [
              {'at': '2026-11-15T09:10:00Z', 'price': 1.4},
              {'at': '2026-11-16T08:30:00Z', 'price': 1.3},
              {'at': '2026-11-16T10:45:00Z', 'price': 1.2},
            ],
          },
          {
            'supplierId': 2,
            'supplierName': 'Test Supplier',
            'values': [1.41, 1.41],
            'points': [
              {'at': '2026-11-15T11:00:00Z', 'price': 1.41},
            ],
          },
        ],
      });
      expect(trend.hasPoints, isTrue);
      expect(trend.start, DateTime.utc(2026, 11, 15, 9).toLocal());
      expect(trend.end, DateTime.utc(2026, 11, 16, 12).toLocal());
      expect(trend.series.first.points, hasLength(3));
      expect(trend.series.first.latest, 1.2);
      expect(trend.averageLatest, closeTo((1.2 + 1.41) / 2, 1e-9));
      // To the minute: the newest point across every supplier.
      expect(trend.lastUpdated, DateTime.utc(2026, 11, 16, 10, 45).toLocal());
    });

    test('an API without points falls back to the per-day values', () {
      final trend = BidTrend.fromJson({
        'labels': ['2026-11-15', '2026-11-16'],
        'start': '0001-01-01T00:00:00Z',
        'series': [
          {
            'supplierId': 1,
            'supplierName': 'Montrims',
            'values': [1.4, null],
          },
        ],
      });
      expect(trend.hasPoints, isFalse);
      expect(trend.start, isNull, reason: "Go's zero time is no time");
      expect(trend.series.first.latest, 1.4);
      expect(trend.lastUpdated, DateTime(2026, 11, 15));
    });
  });

  group('time axis', () {
    test('a tick at every midnight around the span', () {
      expect(
        trendDayTicks(DateTime(2026, 11, 15, 9), DateTime(2026, 11, 16, 12)),
        [
          DateTime(2026, 11, 15),
          DateTime(2026, 11, 16),
          DateTime(2026, 11, 17),
        ],
      );
      // Within a single day there are still two ticks, 24 hours apart.
      expect(
        trendDayTicks(DateTime(2026, 11, 15, 9), DateTime(2026, 11, 15, 9)),
        [DateTime(2026, 11, 15), DateTime(2026, 11, 16)],
      );
      // An end exactly at midnight closes the axis there.
      expect(trendDayTicks(DateTime(2026, 11, 15, 9), DateTime(2026, 11, 16)), [
        DateTime(2026, 11, 15),
        DateTime(2026, 11, 16),
      ]);
    });

    test('labels thin out when the days are narrow', () {
      expect(trendLabelEvery(3, 1200), 1);
      expect(trendLabelEvery(121, 1200), 6, reason: '10px a day, 56px a label');
      expect(trendLabelEvery(1, 1200), 1);
    });
  });

  testWidgets('tapping a point shows its price and time', (tester) async {
    final start = DateTime(2026, 11, 15, 9);
    final end = DateTime(2026, 11, 16, 12);
    final rebid = DateTime(2026, 11, 16, 8, 30);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 400,
            child: MultiSeriesPriceTrendChart(
              series: [
                PriceTrendSeries(
                  label: 'Montrims',
                  color: Colors.purple,
                  points: [
                    PriceTrendPoint(
                      at: start,
                      value: 1.4,
                      tooltip: 'Montrims · 1.40',
                    ),
                    PriceTrendPoint(
                      at: rebid,
                      value: 1.2,
                      tooltip: 'Montrims · 1.20 · 16 Nov 08:30 AM',
                    ),
                  ],
                ),
              ],
              timelineStart: start,
              timelineEnd: end,
              tailEnd: end,
              minValue: 1.0,
              maxValue: 1.5,
              targetValue: 0,
            ),
          ),
        ),
      ),
    );
    expect(find.text('15 Nov'), findsOneWidget);
    expect(find.text('16 Nov'), findsOneWidget);
    expect(find.text('17 Nov'), findsOneWidget);
    expect(find.textContaining('1.20 ·'), findsNothing);

    // Where the rebid sits: its share of the two-day axis, at its price.
    final plot = tester.getRect(find.byType(MultiSeriesPriceTrendPlot));
    final ticks = trendDayTicks(start, end);
    final share =
        rebid.difference(ticks.first).inMilliseconds /
        ticks.last.difference(ticks.first).inMilliseconds;
    final at = Offset(
      plot.left + plot.width * share,
      plot.top + plot.height * (1 - (1.2 - 1.0) / 0.5),
    );
    await tester.tapAt(at);
    await tester.pump();
    expect(find.text('Montrims · 1.20 · 16 Nov 08:30 AM'), findsOneWidget);

    // Away from every point, it hides again.
    await tester.tapAt(plot.topLeft + const Offset(5, 5));
    await tester.pump();
    expect(find.textContaining('1.20 ·'), findsNothing);
  });
}
