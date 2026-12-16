import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';        // ← add

class DetailsCard extends StatelessWidget {
  final String title;
  final Map<String, List<String>> details;
  final Widget Function(String key, List<String> values)? rowValueBuilder;

  const DetailsCard({
    super.key,
    required this.title,
    required this.details,
    this.rowValueBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // ── Laptop shrinks heights & fonts ──────────────────────────────
    final cardHeight = isLaptop ? 200.0 : 237.0;
    final headerHeight = isLaptop ? 36.0 : 44.0;
    final rowHeight = isLaptop ? 32.0 : 38.0;
    final headerFont = isLaptop ? 13.0 : 16.0;
    final dataFont = isLaptop ? 10.0 : 14.0;
    final headerPadding = isLaptop ? 12.0 : 16.0;
    final rowLeftPad = isLaptop ? 12.0 : 16.0;
    final rowRightPad = isLaptop ? 6.0 : 8.0;
    final valueLeftPad = isLaptop ? 8.0 : 12.0;
    final valueRightPad = isLaptop ? 12.0 : 16.0;

    final entries = details.entries.toList();

    return SizedBox(
      height: cardHeight,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x0D000000), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              offset: Offset(0, 1),
              blurRadius: 4,
              spreadRadius: 0,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            SizedBox(
              height: headerHeight,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: headerPadding),
                alignment: Alignment.centerLeft,
                color: AppColors.tableHeaderBg,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.pageTitle.copyWith(fontSize: headerFont),
                ),
              ),
            ),

            // Header divider
            Container(
              height: 1,
              width: double.infinity,
              color: AppColors.border,
            ),

            // Data rows
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < entries.length; i++)
                    SizedBox(
                      height: rowHeight,
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          border: i < entries.length - 1
                              ? const Border(
                                  bottom: BorderSide(
                                    color: AppColors.border,
                                    width: 1,
                                  ),
                                )
                              : null,
                        ),
                        child: Row(
                          children: [
                            // Left column — label
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left: rowLeftPad,
                                  right: rowRightPad,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    entries[i].key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.tableData.copyWith(
                                      fontSize: dataFont,
                                      fontWeight: FontWeight.w400,
                                      color: const Color(0xFF505050),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Vertical separator
                            Container(
                              width: 1,
                              height: double.infinity,
                              color: AppColors.border,
                            ),

                            // Right column — value
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left: valueLeftPad,
                                  right: valueRightPad,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child:
                                      rowValueBuilder?.call(
                                        entries[i].key,
                                        entries[i].value,
                                      ) ??
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (
                                            var v = 0;
                                            v < entries[i].value.length;
                                            v++
                                          ) ...[
                                            if (v > 0) ...[
                                              Container(
                                                width: 1,
                                                height: 14,
                                                color: AppColors.border,
                                              ),
                                              const SizedBox(width: 8),
                                            ],
                                            Flexible(
                                              child: Text(
                                                entries[i].value[v],
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTextStyles.tableData
                                                    .copyWith(
                                                      fontSize: dataFont,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: const Color(
                                                        0xFF3E3E3E,
                                                      ),
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
