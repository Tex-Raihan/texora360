import 'package:flutter/material.dart';

import '../../../model/supplier/supplier_insights_model.dart';
import '../../../models/price_trend_series_model.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/multi_series_price_trend.dart';

/// Price Trend, Engagement & Conversion and Active Engagement cards on the
/// supplier details page.
///
/// Values come from the supplier's persisted bidding invitations, offers and
/// approved quotation awards.
///
/// Keeps the cards visible together on larger layouts without introducing a
/// horizontal page scroll.
class SupplierOverviewCards extends StatelessWidget {
  final SupplierInsights insights;

  const SupplierOverviewCards({super.key, required this.insights});

  static const _naturalWidth = 1588.0;
  static const _naturalHeight = 375.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Phone and tablet layouts keep the cards at their readable natural
      // size and allow horizontal scrolling. On larger layouts, size this
      // row from the available content area instead of the overall viewport:
      // that area changes whenever the navigation rail opens or closes.
      if (Responsive.isMobile(context) || Responsive.isTablet(context)) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: _naturalWidth,
            height: _naturalHeight,
            child: Row(
              children: [
                _SupplierPriceTrendCard(insights),
                const SizedBox(width: 16),
                _SupplierEngagementCard(insights.engagement),
                const SizedBox(width: 16),
                _ActiveEngagementListCard(insights.activeEngagements),
              ],
            ),
          ),
        );
      }

      if (constraints.maxWidth >= _naturalWidth) {
        return SizedBox(
          height: _naturalHeight,
          width: double.infinity,
          child: Row(
            children: [
              Expanded(flex: 434, child: _SupplierPriceTrendCard(insights)),
              const SizedBox(width: 16),
              Expanded(
                flex: 464,
                child: _SupplierEngagementCard(insights.engagement),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 658,
                child: _ActiveEngagementListCard(insights.activeEngagements),
              ),
            ],
          ),
        );
      }

      final scale = constraints.maxWidth < _naturalWidth
          ? constraints.maxWidth / _naturalWidth
          : 1.0;

      return SizedBox(
        height: _naturalHeight * scale,
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: _naturalWidth,
            height: _naturalHeight,
            child: Row(
              children: [
                _SupplierPriceTrendCard(insights),
                const SizedBox(width: 16),
                _SupplierEngagementCard(insights.engagement),
                const SizedBox(width: 16),
                _ActiveEngagementListCard(insights.activeEngagements),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _SupplierPriceTrendCard extends StatelessWidget {
  final SupplierInsights insights;

  const _SupplierPriceTrendCard(this.insights);

  @override
  Widget build(BuildContext context) => Container(
    width: 434,
    height: 375,
    padding: const EdgeInsets.all(16),
    clipBehavior: Responsive.isLaptop(context) ? Clip.hardEdge : Clip.none,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 4,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Column(
      children: [
        _PriceTrendHeader(insights.averageApprovedPrice),
        const SizedBox(height: 16),
        Expanded(child: _PriceTrendGraph(insights.priceTrend)),
        const SizedBox(height: 8),
        _PriceTrendLegend(insights.priceTrend),
      ],
    ),
  );
}

class _PriceTrendHeader extends StatelessWidget {
  final double average;

  const _PriceTrendHeader(this.average);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      const Text(
        'Price Trend/Items',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w500,
          height: 1.2,
          color: Color(0xFF2F2F2F),
        ),
      ),
      Container(
        width: 204,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x1A2084FF),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'Avg. Approved Price ${average.toStringAsFixed(2)}',
          style: TextStyle(
            color: Color(0xFF2084FF),
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1.2,
          ),
        ),
      ),
    ],
  );
}

class _PriceTrendGraph extends StatelessWidget {
  final List<SupplierPriceTrendSeries> data;

  const _PriceTrendGraph(this.data);

  static const _colors = [
    Color(0xFF8B7CFF),
    Color(0xFFFF8484),
    Color(0xFF4FD7F8),
  ];

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const Center(
        child: Text(
          'No approved price history',
          style: TextStyle(fontSize: 12, color: Color(0xB2000000)),
        ),
      );
    }
    final months = <String>{
      for (final series in data)
        for (final point in series.points) point.month,
    }.toList()..sort();
    final visibleMonths = months.length > 6
        ? months.sublist(months.length - 6)
        : months;
    final chartSeries = <PriceTrendSeries>[
      for (var i = 0; i < data.length; i++)
        PriceTrendSeries(
          label: data[i].itemName,
          color: _colors[i % _colors.length],
          values: [
            for (final month in visibleMonths)
              _monthValue(data[i].points, month),
          ],
        ),
    ];
    final values = chartSeries.expand((s) => s.values).whereType<double>();
    final maxValue = values.isEmpty
        ? 1.0
        : values.reduce((a, b) => a > b ? a : b);
    final axisMax = maxValue <= 0 ? 1.0 : maxValue * 1.15;
    final isLaptop = Responsive.isLaptop(context);
    final graph = SizedBox(
      // The desktop composition has 4px of spare vertical space. On a scaled
      // laptop layout text metrics can exceed that margin, so keep an
      // additional laptop-only buffer.
      height: isLaptop ? 237 : 253,
      child: Row(
        children: [
          SizedBox(
            width: 29,
            height: 232,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 5; i >= 0; i--)
                    _ChartLabel((axisMax * i / 5).toStringAsFixed(2)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: MultiSeriesPriceTrendPlot(
                      series: chartSeries,
                      maxValue: axisMax,
                    ),
                  ),
                ),
                SizedBox(
                  height: isLaptop ? 27 : 23,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        for (final month in visibleMonths)
                          _ChartLabel(_monthLabel(month)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return isLaptop ? ClipRect(child: graph) : graph;
  }

  double? _monthValue(List<SupplierPriceTrendPoint> points, String month) {
    final matches = points.where((point) => point.month == month).toList();
    if (matches.isEmpty) return null;
    return matches.map((e) => e.value).reduce((a, b) => a + b) / matches.length;
  }

  String _monthLabel(String value) {
    final date = DateTime.tryParse('$value-01');
    if (date == null) return value;
    const names = [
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
    return '${names[date.month - 1]} ${date.year % 100}';
  }
}

class _ChartLabel extends StatelessWidget {
  final String value;
  const _ChartLabel(this.value);
  @override
  Widget build(BuildContext context) => Text(
    value,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 12, height: 1, color: Color(0xB2000000)),
  );
}

class _PriceTrendLegend extends StatelessWidget {
  final List<SupplierPriceTrendSeries> series;

  const _PriceTrendLegend(this.series);

  static const _colors = [
    Color(0xFF8B7CFF),
    Color(0xFFFF8484),
    Color(0xFF4FD7F8),
  ];

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 402,
    height: 24,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < series.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          _LegendItem(series[i].itemName, _colors[i % _colors.length]),
        ],
      ],
    ),
  );
}

class _LegendItem extends StatelessWidget {
  final String label;
  final Color color;
  const _LegendItem(this.label, this.color);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 12,
        height: 12,
        child: CustomPaint(painter: _LegendPainter(color)),
      ),
      const SizedBox(width: 4),
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          height: 1,
          color: Color(0xB2000000),
        ),
      ),
    ],
  );
}

class _LegendPainter extends CustomPainter {
  final Color color;
  const _LegendPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      line,
    );
    final point = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(point, 2.3, Paint()..color = Colors.white);
    canvas.drawCircle(point, 2.3, line..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _LegendPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SupplierEngagementCard extends StatelessWidget {
  final SupplierEngagement engagement;

  const _SupplierEngagementCard(this.engagement);

  @override
  Widget build(BuildContext context) => Container(
    width: 464,
    height: 375,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 4,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Supplier Engagement & Conversion',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            height: 1.2,
            color: Color(0xFF2F2F2F),
          ),
        ),
        const SizedBox(height: 20),
        Expanded(child: _EngagementChart(engagement)),
      ],
    ),
  );
}

class _EngagementChart extends StatelessWidget {
  final SupplierEngagement engagement;

  const _EngagementChart(this.engagement);

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(
        width: 72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(height: 18),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _EngagementLabel('Events\nAttended'),
                  _EngagementLabel('Quotations\nSubmitted'),
                  _EngagementLabel('Leads\nwon'),
                  _EngagementLabel('Live\nBids'),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Expanded(child: _EngagementBars(engagement)),
    ],
  );
}

class _EngagementLabel extends StatelessWidget {
  final String value;
  const _EngagementLabel(this.value);
  @override
  Widget build(BuildContext context) => Text(
    value,
    textAlign: TextAlign.right,
    style: const TextStyle(
      fontSize: 12,
      height: 1.05,
      color: Color(0xB2000000),
    ),
  );
}

class _EngagementBars extends StatelessWidget {
  final SupplierEngagement engagement;

  const _EngagementBars(this.engagement);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final values = [
        engagement.eventsAttended,
        engagement.quotationsSubmitted,
        engagement.leadsWon,
        engagement.liveBids,
      ];
      final largest = values.fold<int>(0, (a, b) => a > b ? a : b);
      final scaleMax = largest <= 5 ? 5 : ((largest + 4) ~/ 5) * 5;
      const colors = [
        Color(0xFF2084FF),
        Color(0xFF22BB33),
        Color(0xFFFEA30A),
        Color(0xFF8979FF),
      ];
      return Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _EngagementGridPainter()),
          ),
          Column(
            children: [
              SizedBox(
                height: 18,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i <= 5; i++)
                      _ScaleLabel('${scaleMax * i ~/ 5}'),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < values.length; i++)
                      _EngagementBar(
                        value: values[i],
                        scaleMax: scaleMax,
                        color: colors[i],
                        maxWidth: constraints.maxWidth,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _ScaleLabel extends StatelessWidget {
  final String value;
  const _ScaleLabel(this.value);
  @override
  Widget build(BuildContext context) => Text(
    value,
    style: const TextStyle(fontSize: 12, height: 1, color: Color(0xB2000000)),
  );
}

class _EngagementBar extends StatelessWidget {
  final int value;
  final int scaleMax;
  final Color color;
  final double maxWidth;
  const _EngagementBar({
    required this.value,
    required this.scaleMax,
    required this.color,
    required this.maxWidth,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 20,
    child: Stack(
      children: [
        Container(
          height: 20,
          decoration: BoxDecoration(
            color: const Color(0xFFF0F2F8),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        Container(
          width: maxWidth * value / scaleMax,
          height: 20,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.8),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(999),
            ),
          ),
          child: Text(
            '$value',
            style: const TextStyle(
              fontSize: 10,
              height: 1,
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _EngagementGridPainter extends CustomPainter {
  const _EngagementGridPainter();

  void _drawDottedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    final distance = (end - start).distance;
    final direction = (end - start) / distance;
    const dotLength = 2.0;
    const gapLength = 2.0;

    for (
      var position = 0.0;
      position < distance;
      position += dotLength + gapLength
    ) {
      final dotEnd = (position + dotLength).clamp(0.0, distance).toDouble();
      canvas.drawLine(
        start + direction * position,
        start + direction * dotEnd,
        paint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x1F000000)
      ..strokeWidth = 1;
    const top = 18.0;
    for (var i = 0; i <= 5; i++) {
      final x = size.width * i / 5;
      if (i != 0) {
        _drawDottedLine(canvas, Offset(x, top), Offset(x, size.height), paint);
      }
    }
    for (var i = 0; i <= 4; i++) {
      final y = top + (size.height - top) * i / 4;
      _drawDottedLine(canvas, Offset(0, y), Offset(size.width, y), paint);
    }
    final axis = Paint()
      ..color = const Color(0x4D00001A)
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(0, top), Offset(0, size.height), axis);
  }

  @override
  bool shouldRepaint(covariant _EngagementGridPainter oldDelegate) => false;
}

class _ActiveEngagementListCard extends StatelessWidget {
  final List<SupplierActiveEngagement> engagements;

  const _ActiveEngagementListCard(this.engagements);

  @override
  Widget build(BuildContext context) => Container(
    width: 658,
    height: 375,
    padding: const EdgeInsets.only(top: 16),
    clipBehavior: Responsive.isLaptop(context) ? Clip.hardEdge : Clip.none,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 4,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Active Engagement List',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              height: 1.2,
              color: Color(0xFF2F2F2F),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isLaptop = Responsive.isLaptop(context);
              // Table's five internal vertical borders consume layout width in
              // addition to the fixed columns. Reserve that width on laptops
              // so the scaled desktop table remains entirely inside its card.
              final availableTableWidth = isLaptop
                  ? (constraints.maxWidth - 5)
                        .clamp(0.0, double.infinity)
                        .toDouble()
                  : constraints.maxWidth;
              final unit = availableTableWidth / 7.15;
              final Map<int, TableColumnWidth> columnWidths = isLaptop
                  ? {
                      0: FixedColumnWidth(unit * 1.15),
                      1: FixedColumnWidth(unit * .85),
                      2: FixedColumnWidth(unit * 1.75),
                      3: FixedColumnWidth(unit * 1.1),
                      4: FixedColumnWidth(unit * 1.1),
                      5: FixedColumnWidth(unit * 1.2),
                    }
                  : const {
                      0: FlexColumnWidth(1.15),
                      1: FlexColumnWidth(.85),
                      2: FlexColumnWidth(1.75),
                      3: FlexColumnWidth(1.1),
                      4: FlexColumnWidth(1.1),
                      5: FlexColumnWidth(1.2),
                    };

              final table = Table(
                border: const TableBorder(
                  top: BorderSide(color: Color(0x0D000000)),
                  horizontalInside: BorderSide(color: Color(0x0D000000)),
                  verticalInside: BorderSide(color: Color(0x0D000000)),
                ),
                columnWidths: columnWidths,
                children: [
                  const TableRow(
                    decoration: BoxDecoration(color: Color(0xFFF8F9FB)),
                    children: [
                      _EngagementTableHeader('Ref No'),
                      _EngagementTableHeader('Type'),
                      _EngagementTableHeader('Item'),
                      _EngagementTableHeader('Stage'),
                      _EngagementTableHeader('Next Action'),
                      _EngagementTableHeader('Status'),
                    ],
                  ),
                  if (engagements.isEmpty)
                    const TableRow(
                      children: [
                        _EngagementTableCell('-'),
                        _EngagementTableCell('-'),
                        _EngagementTableCell('No active engagements'),
                        _EngagementTableCell('-'),
                        _EngagementTableCell('-'),
                        _EngagementTableCell('-'),
                      ],
                    ),
                  for (final row in engagements)
                    TableRow(
                      children: [
                        _EngagementTableCell(row.id),
                        _EngagementTableCell(row.type),
                        _EngagementTableCell(row.itemName),
                        _EngagementTableCell(row.stage),
                        _EngagementTableCell(_formatEngagementDate(row.date)),
                        _EngagementStatusCell(row.status),
                      ],
                    ),
                ],
              );
              if (!isLaptop) return table;

              // A Table may honour its cells' minimum intrinsic widths. Scale
              // down only when that happens, keeping the complete table in
              // the fixed-width desktop card rather than producing a right
              // overflow warning.
              return FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: SizedBox(width: availableTableWidth, child: table),
              );
            },
          ),
        ),
      ],
    ),
  );

  String _formatEngagementDate(DateTime? date) {
    if (date == null) return '-';
    const months = [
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
    return '${date.day.toString().padLeft(2, '0')} '
        '${months[date.month - 1]}, ${date.year}';
  }
}

class _EngagementTableHeader extends StatelessWidget {
  final String value;
  const _EngagementTableHeader(this.value);
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 42,
    child: Center(
      child: Text(
        value,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Color(0xFF2F2F2F),
        ),
      ),
    ),
  );
}

class _EngagementTableCell extends StatelessWidget {
  final String value;
  const _EngagementTableCell(this.value);
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 55,
    child: Center(
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: Color(0xFF3E3E3E)),
      ),
    ),
  );
}

class _EngagementStatusCell extends StatelessWidget {
  final String value;
  const _EngagementStatusCell(this.value);
  @override
  Widget build(BuildContext context) {
    final colors = switch (value) {
      'Bidding' => const [Color(0xFFE3F0FF), Color(0xFF2084FF)],
      'Pending' => const [Color(0xFFFFF0D8), Color(0xFFFEA30A)],
      'LC Open' => const [Color(0xFFE0F8E4), Color(0xFF22BB33)],
      'Awaiting' => const [Color(0xFFF0E9FF), Color(0xFF8979FF)],
      _ => const [Color(0xFFEEEEEE), Color(0xFF3E3E3E)],
    };
    return SizedBox(
      height: 55,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: colors[0],
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            value,
            style: TextStyle(fontSize: 10, height: 1, color: colors[1]),
          ),
        ),
      ),
    );
  }
}
