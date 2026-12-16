import 'package:flutter/material.dart';
import '../models/capacity_heatmap_model.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';

class CapacityHeatmapWidget extends StatelessWidget {
  final List<String> months;
  final List<CapacityHeatmapRow> rows;

  const CapacityHeatmapWidget({
    super.key,
    required this.months,
    required this.rows,
  });

  static const double _labelWidth = 78;
  static const double _minMonthColumnWidth = 84;
  static const double _blockHeight = 86;

  // Laptop measurements, tuned so the heatmap fits the summary card
  // without overflow. Desktop and other breakpoints keep the originals.
  static const double _labelWidthLaptop = 64;
  static const double _blockHeightLaptop = 64;

  /// Maps utilization values to the supplied discrete heatmap color bands.
  Color _getHeatmapColor(int percentage) {
    if (percentage >= 90) return const Color(0xFFADD48D);
    if (percentage >= 80) return const Color(0xFFD1E48B);
    if (percentage >= 74) return const Color(0xFFF6F18D);
    if (percentage >= 70) return const Color(0xFFFEC67E);
    if (percentage >= 65) return const Color(0xFFFED17D);
    if (percentage >= 60) return const Color(0xFFFDAC80);
    return const Color(0xFFFD8983);
  }

  Widget _monthSlot(bool fitsWidth, Widget child) {
    return fitsWidth
        ? Expanded(child: child)
        : SizedBox(width: _minMonthColumnWidth, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final resolvedPadding = isLaptop ? 12.0 : 16.0;
    final titleFontSize = isLaptop ? 14.0 : 18.0;
    final headerGap = isLaptop ? 12.0 : 20.0;

    final labelWidth = isLaptop ? _labelWidthLaptop : _labelWidth;
    final blockHeight = isLaptop ? _blockHeightLaptop : _blockHeight;
    final labelFontSize = isLaptop ? 12.0 : 14.0;
    final valueFontSize = isLaptop ? 12.0 : 14.0;
    final legendFontSize = isLaptop ? 12.0 : 14.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(resolvedPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, cardConstraints) {
          // Beside the monthly summary the card has a fixed height taken
          // from that table, so the grid — whose blocks keep their own
          // height whatever the row count — is centred in the space
          // between the title and the legend rather than sitting at the
          // top with the slack left under it. Stacked (mobile/tablet) the
          // card grows with its content, so there is no slack to centre in.
          final fillHeight = cardConstraints.hasBoundedHeight;

           Widget heatmapRow(
            CapacityHeatmapRow row,
            bool fitsWidth,
            double cellHeight,
          ){
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: labelWidth,
                  child: Align(
                    // Laptop: left-align so the labels sit flush with the
                    // header and legend. Other breakpoints keep the
                    // original centered alignment.
                    alignment: isLaptop
                        ? Alignment.centerLeft
                        : Alignment.center,
                    child: Text(
                      row.label,
                      textAlign: isLaptop ? TextAlign.left : TextAlign.center,
                      style: TextStyle(
                        fontSize: labelFontSize,
                        fontWeight: FontWeight.w500,
                        color: const Color.fromARGB(255, 0, 0, 0),
                      ),
                    ),
                  ),
                ),
                for (final month in months)
                  _monthSlot(
                    fitsWidth,
                    Container(
                      // OLD: height: blockHeight,
                      height: cellHeight,
                      decoration: BoxDecoration(
                        // No value (e.g. outside the page's period
                        // filter): a plain cell showing "-".
                        color: row.monthlyValues.containsKey(month)
                            ? _getHeatmapColor(row.monthlyValues[month]!)
                            : AppColors.tableHeaderBg,
                        border: Border.all(color: Colors.white, width: 1),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        row.monthlyValues.containsKey(month)
                            ? '${row.monthlyValues[month]}%'
                            : '-',
                        style: TextStyle(
                          fontSize: valueFontSize,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF3E3E3E),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }

          // Heatmap grid — shrinks columns down to a minimum readable
          // width, then falls back to horizontal scroll instead of
          // squeezing blocks and their text illegibly thin.
                    final gridArea = LayoutBuilder(
            builder: (context, constraints) {
              final fitsWidth = isLaptop
                  ? true
                  : (months.isEmpty ||
                        (constraints.maxWidth - labelWidth) / months.length >=
                            _minMonthColumnWidth);

              // NEW: how much height each factory row may use.
              const monthHeaderHeight = 20.0; // the "Nov Dec Jan ..." line
              const gridGap = 16.0; // gap under that line
              const minCellHeight = 36.0; // smallest row we allow
              final availableForRows = constraints.hasBoundedHeight
                  ? constraints.maxHeight - monthHeaderHeight - gridGap
                  : double.infinity;
              final double cellHeight = rows.isEmpty
                  ? blockHeight
                  : (availableForRows / rows.length).clamp(
                      minCellHeight,
                      blockHeight,
                    );
              // Still too many factories at the smallest size? Scroll.
              final needsScroll =
                  constraints.hasBoundedHeight &&
                  rows.length * cellHeight + monthHeaderHeight + gridGap >
                      constraints.maxHeight + 0.5;

              final grid = Column(
                mainAxisSize: (fillHeight && !needsScroll)
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                mainAxisAlignment: fillHeight
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(width: labelWidth),
                      for (final month in months)
                        _monthSlot(
                          fitsWidth,
                          Text(
                            month,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: labelFontSize,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: gridGap),

                  // Rows of Heatmap Grid
                  for (final row in rows)
                    heatmapRow(row, fitsWidth, cellHeight),
                ],
              );

              Widget content = grid;
              if (!fitsWidth) {
                content = SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: _labelWidth + _minMonthColumnWidth * months.length,
                    child: grid,
                  ),
                );
              }
              if (needsScroll) {
                content = SingleChildScrollView(child: content);
              }
              return content;
            },
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              // 1. Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'Capacity Summary (Next 6 Months)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: titleFontSize,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Utilization %',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: isLaptop ? 10.0 : 12.0,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              SizedBox(height: headerGap),

              // 2. Heatmap Grid
              if (fillHeight) Expanded(child: gridArea) else gridArea,
              SizedBox(height: fillHeight ? headerGap : 48),

              // 3. Bottom Color Bar Legend
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        height: 24,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              _getHeatmapColor(55),
                              _getHeatmapColor(65),
                              _getHeatmapColor(75),
                              _getHeatmapColor(85),
                              _getHeatmapColor(95),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Not const: font size depends on isLaptop at runtime.
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '<60%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: legendFontSize,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textLabel,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '60% - 70%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: legendFontSize,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textLabel,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '70% - 80%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: legendFontSize,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textLabel,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '80% - 90%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: legendFontSize,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textLabel,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '>90%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: legendFontSize,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textLabel,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
