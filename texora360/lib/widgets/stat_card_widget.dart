import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart'; // 🆕 ADDED

class StatCardWidget extends StatelessWidget {
  final String label;
  final String value;
  final bool compactValue;
  final String? unit;
  final String? trendPercent;
  final bool trendPositive;
  final String trendLabel;
  final bool showFullTrendLabel;
  final Color? labelColor;
  final Color? valueColor;
  final List<BoxShadow>? boxShadow;
  final double? cardHeight;
  final EdgeInsetsGeometry? contentPadding;

  const StatCardWidget({
    super.key,
    required this.label,
    required this.value,
    this.compactValue = false,
    this.unit,
    this.trendPercent,
    this.trendPositive = true,
    this.trendLabel = 'vs Last Year',
    this.showFullTrendLabel = false,
    this.labelColor,
    this.valueColor,
    this.boxShadow,
    this.cardHeight,
    this.contentPadding,
  });

  // ⚠️ Note: these are the "desktop" defaults. Laptop overrides are applied
  //    inside `build()` via Responsive.getDeviceType(context).

  static final TextStyle _labelStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 1.2,
    color: const Color(0xFF2F2F2F),
  );

  static final TextStyle _valueLargeStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w700,
    fontSize: 20,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  static final TextStyle _valueSuffixStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w600,
    fontSize: 16,
    height: 1.2,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  static final RegExp _valueSuffixPattern = RegExp(r'^(.*?)(\s*\(.+\))$');

  static final TextStyle _valueMediumStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w700,
    fontSize: 20,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  static final TextStyle _unitStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w600,
    fontSize: 18,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  static final TextStyle _trendPercentStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
  );

  static final TextStyle _trendLabelStyle = GoogleFonts.inter(
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
    color: const Color(0xFF2F2F2F),
  );

  static const Color _positiveColor = Color(0xFF22BB33);
  static const Color _negativeColor = Color(0xFFDC2626);

  /// How long the pointer rests on a card before the full text appears.
  static const Duration _tooltipDelay = Duration(milliseconds: 400);

  List<TextSpan> _valueSpans({
    required TextStyle largeStyle,
    required TextStyle suffixStyle,
  }) {
    final large = largeStyle.copyWith(color: valueColor);
    final suffix = suffixStyle.copyWith(color: valueColor);

    final match = _valueSuffixPattern.firstMatch(value);

    if (match == null) {
      return [TextSpan(text: value, style: large)];
    }

    return [
      TextSpan(text: match.group(1), style: large),
      TextSpan(text: match.group(2), style: suffix),
    ];
  }

  Widget _trendContent(
    Color trendColor, {
    required TextStyle percentStyle,
    required TextStyle labelStyle,
    required double iconSize,
  }) {
    if (showFullTrendLabel) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            trendPositive ? Icons.arrow_drop_up : Icons.arrow_drop_down,
            size: iconSize,
            color: trendColor,
          ),
          Text(
            trendPercent!,
            style: percentStyle.copyWith(color: trendColor),
            maxLines: 1,
            softWrap: false,
          ),
          const SizedBox(width: 3),
          Text(
            trendLabel,
            style: labelStyle,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
          ),
        ],
      );
    }

    return Flexible(
      fit: FlexFit.loose,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            trendPositive ? Icons.arrow_drop_up : Icons.arrow_drop_down,
            size: iconSize,
            color: trendColor,
          ),
          Text(
            trendPercent!,
            style: percentStyle.copyWith(color: trendColor),
            maxLines: 1,
            softWrap: false,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              trendLabel,
              style: labelStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 🆕 CHANGED: laptop (1024-1440) → smaller card + smaller text.
    //    Other breakpoints keep the original desktop sizes.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Card chrome
    final cardHeight = isLaptop ? 76.0 : 99.0;
    final cardPadH = isLaptop ? 10.0 : 14.0;
    final cardPadV = isLaptop ? 8.0 : 12.0;
    final cardRadius = isLaptop ? 6.0 : 8.0;
    final labelGap = isLaptop ? 4.0 : 6.0;

    // Text styles
    final labelStyle = _labelStyle.copyWith(
      fontSize: isLaptop ? 12 : null,
      fontWeight: isLaptop ? FontWeight.w500 : null,
    );
    final valueLargeStyle = _valueLargeStyle.copyWith(
      fontSize: isLaptop ? 16 : null,
      fontWeight: isLaptop ? FontWeight.w700 : null,
    );
    final valueSuffixStyle = _valueSuffixStyle.copyWith(
      fontSize: isLaptop ? 12 : null,
    );
    final valueMediumStyle = _valueMediumStyle.copyWith(
      fontSize: isLaptop ? 16 : null,
    );
    final unitStyle = _unitStyle.copyWith(fontSize: isLaptop ? 14 : null);
    final trendPercentStyle = _trendPercentStyle.copyWith(
      fontSize: isLaptop ? 10 : null,
    );
    final trendLabelStyle = _trendLabelStyle.copyWith(
      fontSize: isLaptop ? 10 : null,
    );
    final trendIconSize = isLaptop ? 16.0 : 20.0;

    final trendColor = trendPositive ? _positiveColor : _negativeColor;

    // The whole value, shown on hover when the card has to cut it short.
    final fullValue = (unit == null || unit!.isEmpty) ? value : '$value  $unit';

    return Container(
      height: this.cardHeight ?? cardHeight,
      width: double.infinity,
      padding:
          contentPadding ??
          EdgeInsets.symmetric(horizontal: cardPadH, vertical: cardPadV),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(cardRadius),
        boxShadow:
            boxShadow ??
            const [
              BoxShadow(
                color: Color(0x14000000),
                offset: Offset(0, 1),
                blurRadius: 4,
              ),
            ],
      ),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: label,
              waitDuration: _tooltipDelay,
              child: Text(
                label,
                style: labelStyle.copyWith(
                  color: labelColor ?? const Color(0xFF2F2F2F),
                ),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(height: labelGap),
            if (compactValue)
              Tooltip(
                message: fullValue,
                waitDuration: _tooltipDelay,
                child: Text(
                  value,
                  style: valueMediumStyle.copyWith(color: valueColor),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis, // was visible
                ),
              )
            else
              Tooltip(
                message: fullValue,
                waitDuration: _tooltipDelay,
                child: Row(
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (trendPercent == null)
                      // Flexible lets a long value shrink and end in "…"
                      // instead of running past the card.
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              ..._valueSpans(
                                largeStyle: valueLargeStyle,
                                suffixStyle: valueSuffixStyle,
                              ),
                              if (unit != null) ...[
                                const TextSpan(text: '  '),
                                TextSpan(
                                  text: unit,
                                  style: unitStyle.copyWith(color: valueColor),
                                ),
                              ],
                            ],
                          ),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis, // was visible
                        ),
                      )
                    else
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              ..._valueSpans(
                                largeStyle: valueLargeStyle,
                                suffixStyle: valueSuffixStyle,
                              ),
                              if (unit != null) ...[
                                const TextSpan(text: '  '),
                                TextSpan(
                                  text: unit,
                                  style: unitStyle.copyWith(color: valueColor),
                                ),
                              ],
                            ],
                          ),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis, // was visible
                        ),
                      ),
                    if (trendPercent != null) ...[
                      const SizedBox(width: 4),
                      _trendContent(
                        trendColor,
                        percentStyle: trendPercentStyle,
                        labelStyle: trendLabelStyle,
                        iconSize: trendIconSize,
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ProductImageCard extends StatelessWidget {
  final String? imageAsset;

  /// A hosted image (e.g. an order's style image); takes precedence over
  /// [imageAsset].
  final String? imageUrl;

  const ProductImageCard({super.key, this.imageAsset, this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 99),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x00000014),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Center(
        child: imageUrl != null
            ? Image.network(
                imageUrl!,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => _placeholder(),
              )
            : imageAsset == null
            ? _placeholder()
            : Image.asset(
                imageAsset!,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => _placeholder(),
              ),
      ),
    );
  }

  Widget _placeholder() {
    return const Icon(
      Icons.checkroom_outlined,
      size: 40,
      color: AppColors.textSecondary,
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  static const double _cell = 10;
  static const Color _light = Color(0xFFF2F2F2);
  static const Color _dark = Color(0xFFE3E3E3);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _light);

    final darkPaint = Paint()..color = _dark;

    final cols = (size.width / _cell).ceil();
    final rows = (size.height / _cell).ceil();

    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        if ((row + col).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(col * _cell, row * _cell, _cell, _cell),
            darkPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) {
    return false;
  }
}

class TrimCardTile extends StatelessWidget {
  final String usn;
  final String fabricName;
  final VoidCallback? onTap;
  final bool expandedText;
  final String usnLabel;
  final String nameLabel;

  const TrimCardTile({
    super.key,
    required this.usn,
    required this.fabricName,
    this.onTap,
    this.expandedText = false,
    this.usnLabel = 'Fabric USN: ',
    this.nameLabel = 'Fabric Name: ',
  });

  static final TextStyle _labelStyle = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: const Color(0xFF666666),
  );

  static final TextStyle _usnStyle = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.primary,
  );

  static final TextStyle _nameStyle = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: const Color(0xFF666666),
  );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 199,
                width: double.infinity,
                child: CustomPaint(painter: _CheckerboardPainter()),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: usnLabel, style: _labelStyle),
                          TextSpan(text: usn, style: _usnStyle),
                        ],
                      ),
                      maxLines: expandedText ? 2 : 1,
                      overflow: expandedText
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: nameLabel, style: _labelStyle),
                          TextSpan(text: fabricName, style: _nameStyle),
                        ],
                      ),
                      maxLines: expandedText ? 3 : 1,
                      overflow: expandedText
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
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