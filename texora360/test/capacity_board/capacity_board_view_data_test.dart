import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/capacity_board/capacity_board_model.dart';
import 'package:texora360/pages/dev/capacity_board/capacity_board_view_data.dart';
import 'package:texora360/services/fetchapi.dart';

/// The fixtures are real GET /capacity-board responses from backend2 for
/// the dataset in Capacity_Board_Calculation_Test_Guide.docx, so these
/// expectations are the guide's numbers as the UI shows them.
CapacityBoard _load(String name) => CapacityBoard.fromJson(
  jsonDecode(File('test/fixtures/$name').readAsStringSync())
      as Map<String, dynamic>,
);

void main() {
  late CapacityBoard board;
  setUp(() => board = _load('capacity_board_fy2026.json'));

  group('formatting', () {
    test('numbers', () {
      expect(formatInt(1320000), '1,320,000');
      expect(formatInt(-3080.4), '-3,080');
      expect(formatPct(26.923076923), '26.92%');
      expect(formatPct(5), '5%');
      expect(formatPctRounded(23.0769), '23%');
      expect(formatPctRounded(14.5454), '15%');
      expect(formatPctRounded(-0.3), '0%');
      expect(formatPp(17.1212), '+17.12 pp');
      expect(formatPp(-3.0769), '-3.08 pp');
      expect(formatPp(0), '0 pp');
      expect(formatCompact(1320000), '1.32 M');
      expect(formatCompact(698000), '698 K');
      expect(formatCompact(67666.67), '67.67 K');
      expect(fiscalYearLabel(2026), 'FY 2026-27');
    });
  });

  group('response parsing', () {
    test('fiscal year Apr 2026 → Mar 2027', () {
      expect(board.filters.year, 2026);
      expect(board.months, hasLength(12));
      expect(board.months.first.period.month, 4);
      expect(board.months.last.period.year, 2027);
      expect(board.quarters, hasLength(4));
    });
  });

  group('KPI cards (guide 4.1)', () {
    test('minutes', () {
      final cards = statCards(board.kpis, CapacityUnit.minutes);
      final byLabel = {for (final c in cards) c.label: c};
      expect(byLabel['Total Available Capacity']!.value, '1.32 M');
      expect(byLabel['Confirmed Booked']!.value, '580 K');
      expect(byLabel['Projection Booked']!.value, '42 K');
      expect(byLabel['Open Capacity']!.value, '698 K');
      expect(byLabel['Utilization']!.value, '47.12%');
      expect(byLabel['Utilization']!.trend, '+17.12 pp');
      expect(byLabel['Line Efficiency']!.value, '57.5%');
      expect(byLabel['Line Efficiency']!.trend, '+17.5 pp');
    });

    test('QTY toggle', () {
      final cards = statCards(board.kpis, CapacityUnit.qty);
      expect(cards[0].value, '67.67 K');
      expect(cards[0].unit, 'Qty');
      expect(cards[3].value, '37.67 K');
    });
  });

  group('Capacity Summary (Monthly) (guide 4.2)', () {
    test('September row, minutes', () {
      final sep = summaryRows(board, 'Minutes')[5];
      expect(sep.month, 'Sep 26 (25 day)');
      expect(sep.capacity, '780,000');
      expect(sep.confirmed, '180,000');
      expect(sep.projection, '30,000');
      expect(sep.open, '570,000');
      expect(sep.confirmedPct, '23%');
      expect(sep.projectionPct, '4%');
      expect(sep.openPct, '73%');
      expect(sep.totalPct, '100%');
      expect(sep.vsLastYear, '-3.08 pp');
      expect(sep.vsLastYearPositive, isFalse);
    });

    test('over-booked October clamps Open to 0', () {
      final oct = summaryRows(board, 'Minutes')[6];
      expect(oct.open, '0');
      expect(oct.confirmedPct, '133%');
    });

    test('QTY / FOB / CM units', () {
      expect(summaryRows(board, 'QTY')[5].capacity, '32,667');
      expect(summaryRows(board, 'QTY')[5].open, '23,667');
      expect(summaryRows(board, 'FOB')[5].confirmed, '47,000');
      // Capacity FOB/CM = Σ (confirmed + projection qty) × style price.
      expect(summaryRows(board, 'FOB')[5].capacity, '55,000');
      expect(summaryRows(board, 'CM')[5].capacity, '14,900');
      // Open FOB/CM = Capacity − (Confirmed + Projection).
      expect(summaryRows(board, 'FOB')[5].open, '0');
      expect(summaryRows(board, 'CM')[5].open, '0');
      expect(summaryRows(board, 'CM')[6].confirmed, '60,000');
    });

    test('percentage column follows the selected unit', () {
      // QTY: 7,000 / 2,000 / 23,667 of 32,667 pcs.
      final qty = summaryRows(board, 'QTY')[5];
      expect(qty.confirmedPct, '21%');
      expect(qty.projectionPct, '6%');
      expect(qty.openPct, '72%');
      // FOB: 47,000 / 8,000 of 55,000; nothing open.
      final fob = summaryRows(board, 'FOB')[5];
      expect(fob.confirmedPct, '85%');
      expect(fob.projectionPct, '15%');
      expect(fob.openPct, '0%');
      // CM: 12,500 / 2,400 of 14,900.
      expect(summaryRows(board, 'CM')[5].confirmedPct, '84%');
      // Minutes unchanged.
      expect(summaryRows(board, 'Minutes')[5].confirmedPct, '23%');
    });
  });

  test('vs last FY follows the selected unit', () {
    // Sep 2026: minutes -3.08 pp; the fixture's per-unit last-year figures
    // give QTY +7.55 pp, FOB 0 pp, CM +100 pp.
    String vs(String unit) => summaryRows(board, unit)[5].vsLastYear;
    expect(vs('Minutes'), '-3.08 pp');
    expect(vs('QTY'), '+7.55 pp');
    expect(vs('FOB'), '0 pp');
    expect(vs('CM'), '+100 pp');
    expect(summaryRows(board, 'QTY')[5].vsLastYearPositive, isTrue);
    expect(summaryRows(board, 'FOB')[5].vsLastYearPositive, isNull);
  });

  test('monthly chart stacks confirmed + projection + open (guide 4.2)', () {
    final sep = chartData(board, CapacityUnit.minutes)[5];
    expect(sep.month, 'Sep');
    expect(sep.confirmed, 180000);
    expect(sep.projection, 30000);
    expect(sep.openCapacity, 570000);
    expect(sep.capacity, 780000);
  });

  test('quarter donuts (guide 4.3)', () {
    final q = quarterData(board);
    expect(q.map((e) => e.quarter), ['Q1', 'Q2', 'Q3', 'Q4']);
    expect(q[1].monthsRange, 'Jul-Sep 2026');
    expect(q[1].availableText, '780 K Available');
    expect(q[1].utilizationPercentage, 27);
    expect(q[1].comparisonValue, '-3.08 pp');
    expect(q[1].comparisonPositive, isFalse);
    expect(q[1].comparisonDetails, '72 K | 240 K');
    expect(q[3].monthsRange, 'Jan-Mar 2027');
    expect(q[0].comparisonPositive, isNull, reason: 'empty quarter: no change');
  });

  test('quarter donuts follow the QTY toggle', () {
    final json =
        jsonDecode(
              File(
                'test/fixtures/capacity_board_fy2026.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final q2 = (json['quarters'] as List)[1] as Map<String, dynamic>;
    q2.addAll({
      'capacityQty': 32667,
      'lastYearCapacityQty': 12000,
      'lastYearBookedQty': 3000,
      'qtyShare': {
        'confirmedPct': 21.4,
        'projectionPct': 6.1,
        'openPct': 72.5,
        'utilizationPct': 27.5,
        'vsLastYearPp': 7.55,
      },
    });
    final q = quarterData(CapacityBoard.fromJson(json), CapacityUnit.qty)[1];
    expect(q.availableText, '32.67 K Available');
    expect(q.confirmedPercentage, closeTo(0.214, 1e-9));
    expect(q.openPercentage, closeTo(0.725, 1e-9));
    expect(q.utilizationPercentage, 28);
    expect(q.comparisonValue, '+7.55 pp');
    expect(q.comparisonPositive, isTrue);
    expect(q.comparisonDetails, '3 K | 12 K');
  });

  test('heatmap (guide 4.4)', () {
    expect(heatmapMonths(board), ['Sep', 'Oct', 'Nov', 'Dec', 'Jan', 'Feb']);
    final rows = heatmapRows(board);
    expect(rows.map((r) => r.label), ['Factory A', 'Factory B']);
    expect(rows[0].monthlyValues['Sep'], 30);
    expect(rows[0].monthlyValues['Oct'], 133);
    expect(rows[1].monthlyValues['Sep'], 25);
  });

  test('performance overview (guide 4.5)', () {
    final m = {for (final p in performanceMetrics(board)) p.title: p};
    expect(m['Utilization %']!.value, '75%');
    expect(m['Utilization %']!.comparisonText, '+25%');
    expect(m['Utilization %']!.comparisonPositive, isTrue);
    expect(m['Working Hour']!.value, '10.5 Hr');
    expect(m['Sales']!.value, '\$2.2 M');
    expect(m['P&L']!.value, '\$0.3 M');
    expect(m['P&L']!.comparisonText, '+200%');
    // A rise in a cost is bad news.
    expect(m['COGS']!.comparisonPositive, isFalse);
  });

  group('buyer / category tables (guide 4.6-4.7)', () {
    test('fiscal month headers', () {
      expect(fiscalMonthLabels(board).first, 'Apr');
      expect(fiscalMonthLabels(board).last, 'Mar');
    });

    test('buyer rows per unit', () {
      final qty = breakdownRows(board, board.buyerWise, 'QTY');
      expect(qty.map((r) => r.label), ['Buyer Y', 'Buyer X']);
      expect(qty[0].monthValues[6], '20,000'); // Oct
      expect(qty[0].monthValues[0], '-'); // Apr: no bookings
      expect(qty[0].total, '23,000');
      expect(breakdownRows(board, board.buyerWise, 'FOB')[0].total, '211,000');
      expect(
        breakdownRows(board, board.buyerWise, 'MC Earning')[0].total,
        '31.67',
      );
      final grand = breakdownGrandTotal(board, board.buyerWise, 'MC Earning');
      expect(grand.isGrandTotal, isTrue);
      expect(grand.total, '33');
    });

    test('blank category shows as Uncategorized', () {
      expect(
        breakdownRows(board, board.categoryWise, 'QTY').map((r) => r.label),
        ['Jacket', 'Shirt', 'Pant', 'Uncategorized'],
      );
    });

    test('status toggle picks the All / Confirmed / Projection table', () {
      final json =
          jsonDecode(
                File(
                  'test/fixtures/capacity_board_fy2026.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      Map<String, dynamic> table(String label, num octQty) => {
        'rows': [
          {
            'label': label,
            'months': [
              for (int i = 0; i < 12; i++) {'qty': i == 6 ? octQty : 0},
            ],
            'total': {'qty': octQty},
          },
        ],
        'grandTotal': {
          'label': 'Grand Total',
          'months': const [],
          'total': {'qty': octQty},
        },
      };
      json['buyerWiseConfirmed'] = table('Buyer Y', 15000);
      json['buyerWiseProjection'] = table('Buyer Y', 5000);
      json['categoryWiseConfirmed'] = table('Shirt', 15000);
      json['categoryWiseProjection'] = table('Jacket', 5000);
      final b = CapacityBoard.fromJson(json);

      String octFor(CapacityBoardBreakdown t) =>
          breakdownRows(b, t, 'QTY').single.monthValues[6];
      expect(b.buyerWiseFor(CapacityBookingStatus.all), same(b.buyerWise));
      expect(octFor(b.buyerWiseFor(CapacityBookingStatus.confirmed)), '15,000');
      expect(octFor(b.buyerWiseFor(CapacityBookingStatus.projection)), '5,000');
      expect(
        breakdownRows(
          b,
          b.categoryWiseFor(CapacityBookingStatus.projection),
          'QTY',
        ).single.label,
        'Jacket',
      );
      expect(
        breakdownGrandTotal(
          b,
          b.categoryWiseFor(CapacityBookingStatus.confirmed),
          'QTY',
        ).total,
        '15,000',
      );
    });

    test('a payload without status tables shows them empty', () {
      expect(
        breakdownRows(
          board,
          board.buyerWiseFor(CapacityBookingStatus.confirmed),
          'QTY',
        ),
        isEmpty,
      );
    });
  });

  test('quarter filter: all months stay, only its months have data', () {
    final q2 = _load('capacity_board_fy2026_q2.json');
    expect(quarterData(q2), hasLength(4));
    expect(quarterData(q2).where((q) => q.isSelected).single.quarter, 'Q2');

    final rows = summaryRows(q2, 'Minutes');
    expect(rows, hasLength(12));
    expect(
      rows.where((r) => r.isSelected).map((r) => r.month.substring(0, 3)),
      ['Jul', 'Aug', 'Sep'],
    );
    expect(rows[5].capacity, '780,000'); // Sep, in Q2
    expect(rows[6].capacity, '-'); // Oct, outside Q2
    expect(rows[6].confirmedPct, '-');
    expect(rows[6].vsLastYear, '-');

    final chart = chartData(q2, CapacityUnit.minutes);
    expect(chart, hasLength(12));
    expect(chart[5].capacity, 780000);
    expect(chart[6].capacity, 0);
    expect(chart[6].confirmed, 0);

    expect(fiscalMonthLabels(q2), hasLength(12));
    expect(statCards(q2.kpis, CapacityUnit.minutes)[5].value, '65%');
  });

  group('period filter on buyer / category tables and heatmap', () {
    late CapacityBoardYear year;
    setUp(
      () => year = CapacityBoardYear.fromJson(
        jsonDecode(
              File(
                'test/fixtures/capacity_board_year_fy2026.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      ),
    );

    test('a quarter: every row and month stays, others show "-"', () {
      final q3 = year.boardFor(quarter: 3); // Oct–Dec
      final rows = breakdownRows(q3, q3.buyerWise, 'QTY');
      expect(rows.map((r) => r.label), ['Buyer Y', 'Buyer X']); // same order
      expect(rows[0].monthValues, hasLength(12));
      expect(rows[0].monthValues[6], '20,000'); // Oct
      expect(rows[0].monthValues[5], '-'); // Sep: outside Q3
      final buyerY = q3.buyerWise.rows.firstWhere((r) => r.label == 'Buyer Y');
      expect(rows[0].total, formatInt(buyerY.quarterTotals[2].qty));
      expect(rows[1].monthValues.every((v) => v == '-'), isTrue);
      expect(rows[1].total, '0'); // Buyer X: nothing in Q3
      expect(
        breakdownGrandTotal(q3, q3.buyerWise, 'QTY').total,
        formatInt(q3.buyerWise.grandTotal.quarterTotals[2].qty),
      );
    });

    test('a month: only that column, total is that month', () {
      final oct = year.boardFor(month: 10);
      final row = breakdownRows(oct, oct.buyerWise, 'QTY')[0];
      expect(row.label, 'Buyer Y');
      expect(row.monthValues[6], '20,000');
      expect(row.monthValues.where((v) => v != '-'), ['20,000']);
      expect(row.total, '20,000');
      final summary = summaryRows(oct, 'Minutes');
      expect(summary.where((r) => r.capacity != '-'), hasLength(1));
    });

    test('heatmap: months outside the period have no value ("-")', () {
      // Heatmap window: Sep 2026 … Feb 2027.
      final q3 = heatmapRows(year.boardFor(quarter: 3)); // Oct–Dec
      expect(q3[0].monthlyValues.keys, ['Oct', 'Nov', 'Dec']);
      expect(q3[0].monthlyValues['Oct'], 133);
      final sep = heatmapRows(year.boardFor(month: 9));
      expect(sep[0].monthlyValues, {'Sep': 30});
      final q1 = heatmapRows(year.boardFor(quarter: 1)); // Apr–Jun
      expect(q1[0].monthlyValues, isEmpty);
    });

    test('no period: every month has data, year totals', () {
      final all = year.boardFor();
      expect(heatmapRows(all)[0].monthlyValues, hasLength(6));
      expect(summaryRows(all, 'Minutes').where((r) => r.isSelected), isEmpty);
      expect(breakdownRows(all, all.buyerWise, 'QTY')[0].total, '23,000');
    });
  });

  group('multi-select period (filters.periodMonths)', () {
    /// The year fixture re-labelled as the backend answers a multi-select
    /// filter: [quarters]/[months] echoed, [period] as its periodMonths,
    /// and Buyer Y's period total set to [periodQty].
    CapacityBoard multi({
      List<int> quarters = const [],
      List<int> months = const [],
      required List<int> period,
      double periodQty = 0,
    }) {
      final json =
          jsonDecode(
                File(
                  'test/fixtures/capacity_board_fy2026.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      Map<String, int> ym(int m) => {'year': m < 4 ? 2027 : 2026, 'month': m};
      json['filters'] = {
        'factoryIds': [1, 2],
        'buyerIds': [2],
        'year': 2026,
        'quarters': quarters,
        'months': months,
        'periodMonths': [for (final m in period) ym(m)],
        'periodFrom': ym(period.first),
        'periodTo': ym(period.last),
      };
      final rows = (json['buyerWise'] as Map)['rows'] as List;
      for (final r in rows.cast<Map<String, dynamic>>()) {
        if (r['label'] == 'Buyer Y') r['periodTotal'] = {'qty': periodQty};
      }
      return CapacityBoard.fromJson(json);
    }

    test('parses the multi-select filters', () {
      final b = multi(quarters: [2, 3], period: [7, 8, 9, 10, 11, 12]);
      expect(b.filters.factoryIds, [1, 2]);
      expect(b.filters.buyerIds, [2]);
      expect(b.filters.quarters, [2, 3]);
      expect(b.filters.periodMonths, hasLength(6));
    });

    test('non-contiguous months: only those have data', () {
      final b = multi(months: [9, 11], period: [9, 11]);
      final summary = summaryRows(b, 'Minutes');
      expect(
        [
          for (final r in summary)
            if (r.capacity != '-') r.month.substring(0, 3),
        ],
        ['Sep', 'Nov'],
      );
      expect(summary.firstWhere((r) => r.capacity != '-').isSelected, isTrue);
      final chart = chartData(b, CapacityUnit.minutes);
      expect(chart[6].capacity, 0, reason: 'Oct sits between and is out');
      expect(heatmapRows(b)[0].monthlyValues.keys, ['Sep', 'Nov']);
    });

    test('breakdown totals are the backend period total', () {
      final b = multi(months: [9, 11], period: [9, 11], periodQty: 1234);
      final row = breakdownRows(
        b,
        b.buyerWise,
        'QTY',
      ).firstWhere((r) => r.label == 'Buyer Y');
      expect(row.total, '1,234');
    });

    test('every chosen quarter is highlighted, none when months win', () {
      final quarters = multi(quarters: [2, 3], period: [7, 8, 9, 10, 11, 12]);
      expect(
        [
          for (final q in quarterData(quarters))
            if (q.isSelected) q.quarter,
        ],
        ['Q2', 'Q3'],
      );
      final months = multi(quarters: [2], months: [9], period: [9]);
      expect(quarterData(months).where((q) => q.isSelected), isEmpty);
    });
  });

  group('FetchApi.fetchCapacityBoard', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    });

    test('sends the filters as query params and parses the board', () async {
      late Uri requested;
      final api = FetchApi(
        client: MockClient((req) async {
          requested = req.url;
          return http.Response(
            File('test/fixtures/capacity_board_fy2026.json').readAsStringSync(),
            200,
          );
        }),
      );
      final result = await api.fetchCapacityBoard(
        year: 2026,
        factoryIds: {3, 1},
        buyerIds: {7},
        quarters: {2},
        months: {11, 9},
      );
      expect(requested.path, endsWith('/capacity-board'));
      expect(requested.queryParameters, {
        'year': '2026',
        'factoryIds': '1,3',
        'buyerIds': '7',
        'quarters': '2',
        'months': '9,11',
      });
      expect(result.kpis.capacityMinutes, 1320000);
    });

    test('throws CapacityBoardApiException with the backend message', () {
      final api = FetchApi(
        client: MockClient(
          (_) async => http.Response(
            '{"error":{"code":"factory_not_found","message":"factory not found"}}',
            404,
          ),
        ),
      );
      expect(
        api.fetchCapacityBoard(factoryIds: {999}),
        throwsA(
          isA<CapacityBoardApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.message, 'message', 'factory not found'),
        ),
      );
    });
  });

  group('CapacityBoardYear.boardFor (GET /capacity-board/year)', () {
    late CapacityBoardYear year;
    setUp(
      () => year = CapacityBoardYear.fromJson(
        jsonDecode(
              File(
                'test/fixtures/capacity_board_year_fy2026.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      ),
    );

    test('no filter = the all-factories whole-year board', () {
      final b = year.boardFor();
      expect(b.filters.factoryId, isNull);
      expect(b.kpis.capacityMinutes, board.kpis.capacityMinutes);
      expect(b.months, hasLength(12));
      expect(b.heatmap.rows, hasLength(2));
      expect(summaryRows(b, 'Minutes').where((r) => r.isSelected), isEmpty);
    });

    test('quarter picks its KPIs and highlights its donut', () {
      final b = year.boardFor(quarter: 2);
      expect(statCards(b.kpis, CapacityUnit.minutes)[5].value, '65%');
      expect(quarterData(b).where((q) => q.isSelected).single.quarter, 'Q2');
      expect(b.filters.periodFrom.month, 7);
      expect(b.filters.periodTo.month, 9);
    });

    test('month wins over quarter; Jan-Mar are in the next calendar year', () {
      final b = year.boardFor(quarter: 2, month: 2);
      expect(b.filters.quarter, 0);
      expect(b.filters.month, 2);
      expect(b.filters.periodFrom.year, 2027);
      expect(b.filters.periodFrom.month, 2);
      expect(b.filters.periodTo.month, 2);
    });

    test('a factory gets its own scope and heatmap row', () {
      final b = year.boardFor(factoryId: 2);
      expect(b.filters.factoryId, 2);
      expect(b.kpis.capacityMinutes, 0);
      expect(b.heatmap.rows.single.factoryName, 'Factory B');
    });

    test('an unknown factory falls back to all factories', () {
      final b = year.boardFor(factoryId: 99);
      expect(b.filters.factoryId, isNull);
      expect(b.kpis.capacityMinutes, board.kpis.capacityMinutes);
    });

    test('same filters return the same board without re-selecting', () {
      expect(
        identical(year.boardFor(quarter: 3), year.boardFor(quarter: 3)),
        isTrue,
      );
    });
  });

  group('FetchApi.fetchCapacityBoardYear', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    });

    test('asks for the year and parses every scope', () async {
      late Uri requested;
      final api = FetchApi(
        client: MockClient((req) async {
          requested = req.url;
          return http.Response(
            File(
              'test/fixtures/capacity_board_year_fy2026.json',
            ).readAsStringSync(),
            200,
          );
        }),
      );
      final result = await api.fetchCapacityBoardYear(year: 2026);
      expect(requested.path, endsWith('/capacity-board/year'));
      expect(requested.queryParameters, {'year': '2026'});
      expect(result.scopes, hasLength(3));
      expect(result.factories.map((f) => f.name), ['TEST-A', 'TEST-B']);
    });
  });
}
