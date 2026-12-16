import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:texora360/utility/responsive.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'calendar_widget.dart';
import 'filter_dropdown_widget.dart';
import 'selecting_and_copying_text.dart';

const double _fieldHeight = 50;

/// Shared "Label" text above a form field box, e.g. "Style Number".
/// Wrap a page in this to make the labels of its Labeled* fields selectable
/// and copyable (drawn with [SelectableOverflowText]). Pages without it keep
/// the plain labels.
class SelectableFieldLabels extends InheritedWidget {
  const SelectableFieldLabels({super.key, required super.child});

  static bool _isInside(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SelectableFieldLabels>() != null;

  @override
  bool updateShouldNotify(SelectableFieldLabels oldWidget) => false;
}

class _FieldLabel extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final bool isRequired;

  /// Space between the label and the field box. Defaults to the original 8;
  /// laptop screens pass a smaller value.
  final double gap;

  const _FieldLabel(
    this.text, {
    this.style,
    this.isRequired = false,
    this.gap = 8,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? AppTextStyles.fieldLabel;

    // Inside a SelectableFieldLabels page: selectable and copyable in full.
    if (SelectableFieldLabels._isInside(context)) {
      return Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: Row(
          children: [
            Flexible(child: SelectableOverflowText(text, style: baseStyle)),
            if (isRequired)
              Text(' *', style: baseStyle.copyWith(color: Colors.red)),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      // The label stays on one line: if the column is too narrow, the whole
      // label (including the red "*") scales down instead of wrapping.
      child: SizedBox(
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              style: baseStyle,
              children: [
                TextSpan(text: text),
                if (isRequired)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: Colors.red),
                  ),
              ],
            ),
            maxLines: 1,
            softWrap: false,
          ),
        ),
      ),
    );
  }
}

BoxDecoration _fieldChrome({
  Color? color,
  Color? borderColor,
  double borderRadius = 6,
}) => BoxDecoration(
  color: color ?? AppColors.tableHeaderBg,
  borderRadius: BorderRadius.circular(borderRadius),
  border: Border.all(color: borderColor ?? AppColors.border),
);

/// Compact, unlabeled, borderless text input for a table cell, e.g. "Enter
/// smv" in a row of [AddTableRowsDialog] — the surrounding table cell
/// already carries its own divider, so this doesn't draw a second one.
class TableTextField extends StatelessWidget {
  final String hintText;
  final TextEditingController? controller;

  /// Optional; set when something else (an autocomplete) watches focus.
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final bool numericOnly;
  final String? hintIconAsset;
  final double? fontSize;
  final TextStyle? hintStyle;

  /// Centres the hint and the typed text in the cell.
  final bool centered;

  const TableTextField({
    super.key,
    required this.hintText,
    this.controller,
    this.focusNode,
    this.keyboardType,
    this.numericOnly = false,
    this.hintIconAsset,
    this.fontSize,
    this.hintStyle,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // ── Laptop-aware sizes ───────────────────────────────────────
    final fieldHeight = isLaptop ? 32.0 : 40.0;
    final iconSize = isLaptop ? 14.0 : 18.0;
    final iconGap = isLaptop ? 4.0 : 6.0;
    final horizontalPad = isLaptop ? 8.0 : 12.0;
    const verticalPad = 2.0;

    final baseStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: fontSize ?? (isLaptop ? 12 : 14),
    );
    final valueStyle = baseStyle.copyWith(color: AppColors.textPrimary);
    final resolvedHintStyle =
        hintStyle ?? baseStyle.copyWith(color: AppColors.textSecondary);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: fieldHeight),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType:
            keyboardType ??
            (numericOnly
                ? const TextInputType.numberWithOptions(decimal: true)
                : null),
        inputFormatters: numericOnly ? decimalInputFormatters : null,
        style: valueStyle,
        textAlign: centered ? TextAlign.center : TextAlign.start,
        cursorColor: AppColors.primary,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          isDense: true,
          hint: SizedBox(
            width: double.infinity,
            child: Row(
              mainAxisAlignment: centered
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                if (hintIconAsset != null) ...[
                  Image.asset(
                    hintIconAsset!,
                    width: iconSize,
                    height: iconSize,
                    fit: BoxFit.contain,
                  ),
                  SizedBox(width: iconGap),
                ],
                Flexible(
                  child: Text(
                    hintText,
                    style: resolvedHintStyle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            horizontal: horizontalPad,
            vertical: verticalPad,
          ),
        ),
      ),
    );
  }
}

/// Bordered text input with a label above it, e.g. "Style Number", "SMV".
/// Pass [suffix] (e.g. [CurrencySuffix]) for a trailing control like a
/// currency picker, matching the "FOB"/"CM" fields.
/// [LabeledTextField.inputFormatters] for a plain decimal amount — the order
/// forms' FOB/SMV/CM fields. Only digits and a single decimal point get
/// through, so what's typed always parses with `double.tryParse` instead of
/// falling back to 0 on submit; letters, signs and a second '.' are dropped
/// as they're typed.
final List<TextInputFormatter> decimalInputFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
  TextInputFormatter.withFunction((oldValue, newValue) {
    final number = RegExp(r'^\d*\.?\d*$');
    if (number.hasMatch(newValue.text)) return newValue;
    // A value that is already bad (e.g. a saved "141.56.5") can still be
    // deleted from; otherwise Backspace would do nothing on it.
    final deleting =
        !number.hasMatch(oldValue.text) &&
        newValue.text.length < oldValue.text.length;
    return deleting ? newValue : oldValue;
  }),
];

class LabeledTextField extends StatelessWidget {
  final String label;
  final String hintText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;

  /// Restricts what can be typed into the field — the costing fields
  /// (FOB/SMV/CM) pass [decimalInputFormatters] so letters and symbols are
  /// rejected as they're typed instead of silently parsing to 0 on submit.
  final List<TextInputFormatter>? inputFormatters;
  final Widget? prefix;
  final Widget? suffix;
  final EdgeInsetsGeometry? suffixPadding;
  final EdgeInsetsGeometry? contentPadding;
  final bool obscureText;
  final bool readOnly;
  final int maxLines;
  final int? minLines;
  final TextAlignVertical? textAlignVertical;
  final TextStyle? labelStyle;
  final double labelGap;
  final TextStyle? hintStyle;
  final TextStyle? textStyle;
  final double height;
  final double? width;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool isRequired;
  final String? errorText;
  final double borderRadius;

  const LabeledTextField({
    super.key,
    required this.label,
    required this.hintText,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.inputFormatters,
    this.prefix,
    this.suffix,
    this.suffixPadding,
    this.contentPadding,
    this.obscureText = false,
    this.readOnly = false,
    this.maxLines = 1,
    this.minLines,
    this.textAlignVertical,
    this.labelStyle,
    this.labelGap = 8,
    this.hintStyle,
    this.textStyle,
    this.height = _fieldHeight,
    this.width,
    this.backgroundColor,
    this.borderColor,
    this.isRequired = false,
    this.errorText,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    // Respect the height passed from the parent.
    // New Order passes 38 on laptop and 50 on desktop.
    final double effectiveHeight = height;

    // Respect the label gap passed from the parent.
    final double effectiveLabelGap = labelGap;

    // Laptop label: 12 / w500
    final TextStyle? effectiveLabelStyle = isLaptop
        ? (labelStyle ?? AppTextStyles.fieldLabel).copyWith(
            fontSize: 12.0,
            fontWeight: FontWeight.w500,
          )
        : labelStyle;

    // Laptop value: 11 / w400
    final TextStyle effectiveTextStyle = isLaptop
        ? (textStyle ?? AppTextStyles.dropdownLabel).copyWith(
            fontSize: 11.0,
            fontWeight: FontWeight.w400,
            color: readOnly ? AppColors.textSecondary : null,
          )
        : (textStyle ??
              AppTextStyles.dropdownLabel.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: readOnly ? AppColors.textSecondary : null,
              ));

    // Laptop hint: 10 / w400
    final TextStyle effectiveHintStyle = isLaptop
        ? (hintStyle ?? AppTextStyles.dropdownLabel).copyWith(
            fontSize: 10.0,
            fontWeight: FontWeight.w400,
          )
        : (hintStyle ??
              AppTextStyles.dropdownLabel.copyWith(
                color: AppColors.textSecondary,
              ));

    // Parent padding has priority.
    final EdgeInsetsGeometry effectiveContentPadding =
        contentPadding ??
        (isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 13));

    // Parent suffix padding has priority.
    final EdgeInsetsGeometry effectiveSuffixPadding =
        suffixPadding ?? EdgeInsets.only(right: isLaptop ? 8 : 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FieldLabel(
          label,
          style: effectiveLabelStyle,
          isRequired: isRequired,
          gap: effectiveLabelGap,
        ),

        Container(
          height: effectiveHeight,
          width: width,
          decoration: _fieldChrome(
            color: backgroundColor,
            borderColor: errorText != null ? Colors.red : borderColor,
            borderRadius: borderRadius,
          ),
          child: Row(
            crossAxisAlignment: maxLines == 1
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (prefix case final Widget prefix) prefix,

              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  obscureText: obscureText,
                  readOnly: readOnly,
                  maxLines: maxLines,
                  minLines: minLines,
                  style: effectiveTextStyle,
                  cursorColor: AppColors.primary,
                  textAlignVertical:
                      textAlignVertical ?? TextAlignVertical.center,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: hintText,
                    hintStyle: effectiveHintStyle,
                    border: InputBorder.none,
                    contentPadding: effectiveContentPadding,
                  ),
                ),
              ),

              if (suffix != null)
                Padding(
                  padding: effectiveSuffixPadding,
                  child: Center(child: suffix!),
                ),
            ],
          ),
        ),

        if (errorText != null) ...[
          SizedBox(height: isLaptop ? 3 : 4),
          Text(
            errorText!,
            style: TextStyle(color: Colors.red, fontSize: isLaptop ? 10 : 11),
          ),
        ],
      ],
    );
  }
}

/// Country selector used as the leading segment of telephone number fields.
class PhoneCountryCodeField extends StatelessWidget {
  final String value;
  final ValueChanged<String>? onChanged;
  final Color backgroundColor;
  final double horizontalPadding;
  final bool showRightBorder;

  const PhoneCountryCodeField({
    super.key,
    required this.value,
    this.onChanged,
    this.backgroundColor = const Color(0xFFE9E9E9),
    this.horizontalPadding = 10,
    this.showRightBorder = true,
  });

  static const _countries = <String, (String flag, String code)>{
    'BD': ('🇧🇩', '+880'),
    'US': ('🇺🇸', '+1'),
    'CA': ('🇨🇦', '+1'),
    'GB': ('🇬🇧', '+44'),
    'DE': ('🇩🇪', '+49'),
    'FR': ('🇫🇷', '+33'),
    'IN': ('🇮🇳', '+91'),
    'CN': ('🇨🇳', '+86'),
    'AU': ('🇦🇺', '+61'),
    'AE': ('🇦🇪', '+971'),
  };

  /// The dial code of [country] ("BD" → "+880"), as the picker shows it.
  static String dialCodeFor(String country) =>
      (_countries[country] ?? _countries['US']!).$2;

  @override
  Widget build(BuildContext context) {
    final country = _countries[value] ?? _countries['US']!;
    return PopupMenuButton<String>(
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final entry in _countries.entries)
          PopupMenuItem(
            value: entry.key,
            child: Text('${entry.value.$1} ${entry.key} (${entry.value.$2})'),
          ),
      ],
      child: Container(
        height: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        decoration: BoxDecoration(
          color: backgroundColor,
          border: showRightBorder
              ? const Border(right: BorderSide(color: AppColors.border))
              : null,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            bottomLeft: Radius.circular(6),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(country.$1, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191919),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 18,
              height: 18,
              child: Center(
                child: Image.asset(
                  'assets/icons/arrow.png',
                  width: 12,
                  height: 6,
                  color: const Color(0xFF191919),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Currency code -> symbol, in dropdown order.
const Map<String, String> kCurrencySymbols = {
  'AED': 'د.إ',
  'AUD': r'A$',
  'BDT': '৳',
  'BHD': '.د.ب',
  'BRL': r'R$',
  'CAD': r'C$',
  'CHF': 'Fr',
  'CNY': '¥',
  'DKK': 'kr',
  'EUR': '€',
  'GBP': '£',
  'HKD': r'HK$',
  'IDR': 'Rp',
  'INR': '₹',
  'JPY': '¥',
  'KRW': '₩',
  'KWD': 'د.ك',
  'LKR': 'Rs',
  'MXN': r'$',
  'MYR': 'RM',
  'NOK': 'kr',
  'NZD': r'NZ$',
  'OMR': 'ر.ع.',
  'PKR': '₨',
  'QAR': '﷼',
  'RUB': '₽',
  'SAR': '﷼',
  'SEK': 'kr',
  'SGD': r'S$',
  'THB': '฿',
  'TRY': '₺',
  'USD': r'$',
  'VND': '₫',
  'ZAR': 'R',
};

const List<String> kCurrencyOptions = [
  'AED',
  'AUD',
  'BDT',
  'BHD',
  'BRL',
  'CAD',
  'CHF',
  'CNY',
  'DKK',
  'EUR',
  'GBP',
  'HKD',
  'IDR',
  'INR',
  'JPY',
  'KRW',
  'KWD',
  'LKR',
  'MXN',
  'MYR',
  'NOK',
  'NZD',
  'OMR',
  'PKR',
  'QAR',
  'RUB',
  'SAR',
  'SEK',
  'SGD',
  'THB',
  'TRY',
  'USD',
  'VND',
  'ZAR',
];

/// "🇺🇸 USD ⌄" pill for a [LabeledTextField]'s [LabeledTextField.suffix],
/// e.g. the currency picker on the "FOB"/"CM" fields — built on the shared
/// [FilterDropdownWidget], with a circular country-flag leading icon.
class CurrencySuffix extends StatelessWidget {
  final String currency;
  final List<String> options;
  final ValueChanged<String>? onChanged;

  /// Flag and code with no grey pill behind them, for fields that already
  /// have their own background (e.g. the Price Quotation target price).
  final bool plain;

  const CurrencySuffix({
    super.key,
    required this.currency,
    this.options = kCurrencyOptions,
    this.onChanged,
    this.plain = false,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);

    return FilterDropdownWidget(
      label: currency,
      options: options,
      onSelected: onChanged,
      searchable: true,
      width: plain ? 71 : 70,
      height: plain ? 24 : 20,
      optionHeight: isLaptop ? 28 : 40, // ← row height
      optionStyle: TextStyle(
        fontSize: isLaptop ? 11 : 14, // ← text size
        fontWeight: FontWeight.w500,
        color: AppColors.textPrimary,
      ),

      trailingIconWidth: plain ? 8 : (isLaptop ? 8 : 12),
      trailingIconHeight: plain ? 5 : 6,
      trailingIconColor: plain ? const Color(0xFF191919) : null,
      borderRadius: 999,
      backgroundColor: plain ? AppColors.tableHeaderBg : AppColors.flagBg,
      borderColor: plain ? const Color(0x1A000000) : AppColors.dropdownBorder,
      padding: EdgeInsets.symmetric(
        horizontal: plain ? 4 : 6,
        vertical: plain ? 0 : 2,
      ),
      labelStyle: TextStyle(
        fontSize: plain ? 12 : 10,
        fontWeight: plain ? FontWeight.w500 : FontWeight.w900,
        color: AppColors.textPrimary,
      ),
      leading: CircularFlag(currency: currency, size: plain ? 16 : 10),
    );
  }
}

class PlannedLineStepper extends StatelessWidget {
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const PlannedLineStepper({
    super.key,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);

    final double arrowWidth = isLaptop ? 8 : 10;
    final double arrowHeight = isLaptop ? 4 : 6;

    return SizedBox(
      width: isLaptop ? 8 : 10,
      height: isLaptop ? 14 : 16,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _arrowButton(
            up: true,
            onTap: onIncrement,
            width: arrowWidth,
            height: arrowHeight,
          ),
          _arrowButton(
            up: false,
            onTap: onDecrement,
            width: arrowWidth,
            height: arrowHeight,
          ),
        ],
      ),
    );
  }

  Widget _arrowButton({
    required bool up,
    required VoidCallback onTap,
    required double width,
    required double height,
  }) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: Center(
          child: CustomPaint(
            size: Size(width, height),
            painter: _SolidArrowPainter(up: up),
          ),
        ),
      ),
    );
  }
}

class _SolidArrowPainter extends CustomPainter {
  final bool up;

  const _SolidArrowPainter({required this.up});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();

    if (up) {
      path
        ..moveTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height);
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height);
    }

    path.close();

    canvas.drawPath(path, Paint()..color = AppColors.textPrimary);
  }

  @override
  bool shouldRepaint(covariant _SolidArrowPainter oldDelegate) {
    return oldDelegate.up != up;
  }
}

/// Circular currency flag painted edge-to-edge so every currency has the
/// same size and crisp circular crop on platforms with different emoji fonts.
class CircularFlag extends StatelessWidget {
  final String currency;
  final double size;

  const CircularFlag({required this.currency, this.size = 20});

  @override
  Widget build(BuildContext context) {
    final symbol = kCurrencySymbols[currency];
    if (symbol != null && !_CurrencyFlagPainter.hasFlag(currency)) {
      // No painted flag for this currency: show its symbol in a circle.
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFFE2E8F0),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              symbol,
              style: TextStyle(
                fontSize: size * 0.6,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                height: 1,
              ),
            ),
          ),
        ),
      );
    }
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          size: Size(size, size),
          painter: _CurrencyFlagPainter(currency),
        ),
      ),
    );
  }
}

class _CurrencyFlagPainter extends CustomPainter {
  final String currency;

  const _CurrencyFlagPainter(this.currency);

  static bool hasFlag(String currency) =>
      const {'USD', 'EUR', 'GBP', 'BDT'}.contains(currency);

  static const _red = Color(0xFFB22234);
  static const _blue = Color(0xFF3C3B6E);

  @override
  void paint(Canvas canvas, Size size) {
    switch (currency) {
      case 'USD':
        _paintUsd(canvas, size);
      case 'EUR':
        _paintEur(canvas, size);
      case 'GBP':
        _paintGbp(canvas, size);
      case 'BDT':
        _paintBdt(canvas, size);
      default:
        canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    }
  }

  void _paintUsd(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);

    const stripeCount = 13;
    final stripeHeight = size.height / stripeCount;
    final redPaint = Paint()..color = _red;
    for (var i = 0; i < stripeCount; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * stripeHeight, size.width, stripeHeight),
        redPaint,
      );
    }

    final canton = Rect.fromLTWH(0, 0, size.width * 0.52, stripeHeight * 7);
    canvas.drawRect(canton, Paint()..color = _blue);

    final starPaint = Paint()..color = Colors.white;
    const rows = 4;
    const cols = 5;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final dx = canton.left + (c + 0.5) * canton.width / cols;
        final dy = canton.top + (r + 0.5) * canton.height / rows;
        canvas.drawCircle(Offset(dx, dy), size.width * 0.045, starPaint);
      }
    }
  }

  void _paintEur(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF003399),
    );
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.31;
    final starPaint = Paint()..color = const Color(0xFFFFCC00);
    for (var i = 0; i < 12; i++) {
      final angle = -math.pi / 2 + (math.pi * 2 * i / 12);
      canvas.drawCircle(
        Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        ),
        size.shortestSide * 0.045,
        starPaint,
      );
    }
  }

  void _paintGbp(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF012169),
    );

    final whiteDiagonal = Paint()
      ..color = Colors.white
      ..strokeWidth = size.shortestSide * 0.23;
    final redDiagonal = Paint()
      ..color = const Color(0xFFC8102E)
      ..strokeWidth = size.shortestSide * 0.09;
    for (final paint in [whiteDiagonal, redDiagonal]) {
      canvas.drawLine(Offset.zero, Offset(size.width, size.height), paint);
      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), paint);
    }

    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.34, size.width, size.height * 0.32),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.34, 0, size.width * 0.32, size.height),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.41, size.width, size.height * 0.18),
      Paint()..color = const Color(0xFFC8102E),
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.41, 0, size.width * 0.18, size.height),
      Paint()..color = const Color(0xFFC8102E),
    );
  }

  void _paintBdt(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF006A4E),
    );
    canvas.drawCircle(
      Offset(size.width * 0.45, size.height * 0.5),
      size.shortestSide * 0.27,
      Paint()..color = const Color(0xFFF42A41),
    );
  }

  @override
  bool shouldRepaint(covariant _CurrencyFlagPainter oldDelegate) =>
      oldDelegate.currency != currency;
}

/// Paints a dashed rounded-rectangle border — Flutter's [BoxDecoration] has
/// no dashed-border support, so [StyleImageUploadField]'s upload box draws
/// this as a [CustomPaint] foreground instead of a plain [Border].
class _DashedRRectBorder extends CustomPainter {
  static const double _radius = 6;
  static const double _strokeWidth = 1;
  static const double _dashWidth = 5;
  static const double _dashGap = 4;

  final Color color;

  const _DashedRRectBorder({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _strokeWidth
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        _strokeWidth / 2,
        _strokeWidth / 2,
        size.width - _strokeWidth,
        size.height - _strokeWidth,
      ),
      const Radius.circular(_radius),
    );
    final source = Path()..addRRect(rrect);

    final dashed = Path();
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + _dashWidth;
        dashed.addPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          Offset.zero,
        );
        distance = next + _dashGap;
      }
    }
    canvas.drawPath(dashed, paint);
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorder oldDelegate) =>
      color != oldDelegate.color;
}

/// Compact "Style Image" upload field for a form row, e.g. alongside "Buyer
/// Name"/"Brand"/... fields. A small bordered upload prompt (blue-tinted,
/// matching [ImageUploadDropzone] but sized to sit inline with the row's
/// text fields) followed by a thumbnail for each already-picked image, each
/// with a remove ("x") button in its corner.
class StyleImageUploadField extends StatelessWidget {
  final String label;
  final String title;
  final String subtitle;
  final String uploadAsset;
  final List<ImageProvider?> thumbnails;
  final List<String> fileNames; // NEW: names for non-image files (tooltip)
  final VoidCallback onUpload;
  final ValueChanged<int> onRemoveThumbnail;
  final TextStyle? labelStyle;
  final double labelGap;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final double uploadIconSize;
  final Color? uploadIconColor;
  final double boxSize;
  final bool isRequired;
  final String? errorText;

  const StyleImageUploadField({
    super.key,
    this.label = 'Style Image',
    this.title = 'Upload style image',
    this.subtitle = 'Accepted file type: JPEG, PNG',
    this.uploadAsset = 'assets/icons/upload.png',
    this.thumbnails = const [],
    this.fileNames = const [], // NEW
    required this.onUpload,
    required this.onRemoveThumbnail,
    this.labelStyle,
    this.labelGap = 8,
    this.titleStyle,
    this.subtitleStyle,
    this.uploadIconSize = 16,
    this.uploadIconColor,
    this.boxSize = 75,
    this.isRequired = false,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    final TextStyle? effectiveLabelStyle = isLaptop
        ? (labelStyle ?? AppTextStyles.fieldLabel).copyWith(
            fontSize: 12.0,
            fontWeight: FontWeight.w500,
          )
        : labelStyle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FieldLabel(
          label,
          style: effectiveLabelStyle,
          isRequired: isRequired,
          gap: labelGap,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _uploadBox(context)),
            for (var i = 0; i < thumbnails.length; i++) ...[
              const SizedBox(width: 8),
              _thumbnail(
                thumbnails[i],
                i,
                i < fileNames.length ? fileNames[i] : '',
              ),
            ],
          ],
        ),
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: const TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _uploadBox(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    final TextStyle effectiveTitleStyle = isLaptop
        ? (titleStyle ?? AppTextStyles.dropdownLabel).copyWith(
            fontSize: 11.0,
            fontWeight: FontWeight.w400,
          )
        : (titleStyle ??
              AppTextStyles.dropdownLabel.copyWith(
                fontWeight: FontWeight.w600,
              ));

    final TextStyle effectiveSubtitleStyle = isLaptop
        ? (subtitleStyle ?? AppTextStyles.subText).copyWith(
            fontSize: 10.0,
            fontWeight: FontWeight.w400,
            color: AppColors.textSecondary,
          )
        : (subtitleStyle ??
              AppTextStyles.subText.copyWith(
                fontSize: 10,
                color: AppColors.textSecondary,
              ));

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onUpload,
      child: CustomPaint(
        foregroundPainter: _DashedRRectBorder(
          color: errorText != null ? Colors.red : AppColors.uploadFieldBorder,
        ),
        child: Container(
          height: boxSize,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.uploadBorder,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    uploadAsset,
                    width: uploadIconSize,
                    height: uploadIconSize,
                    color: uploadIconColor,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: effectiveTitleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              // CHANGED: subtitle hidden when empty
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: effectiveSubtitleStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // CHANGED: takes fileName, shows a file icon when image is null
  Widget _thumbnail(ImageProvider? image, int index, String fileName) {
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.imagePlaceholder,
              borderRadius: BorderRadius.circular(6),
              image: image == null
                  ? null
                  : DecorationImage(image: image, fit: BoxFit.cover),
            ),
            child: image == null
                ? Tooltip(
                    message: fileName,
                    child: const Center(
                      child: Icon(
                        Icons.insert_drive_file_outlined,
                        size: 20,
                        color: Colors.black54,
                      ),
                    ),
                  )
                : null,
          ),
          Positioned(
            top: 6,
            right: 6,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onRemoveThumbnail(index),
              child: const SizedBox(
                width: 20,
                height: 20,
                child: Center(
                  child: Icon(Icons.close, size: 12, color: Colors.black),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bordered upload field with a label above it, e.g. "PO Sheet"/"Sales
/// Contract" on [AddPoSection]. Shows the blue-tinted upload prompt until
/// [fileName] is set, then swaps to a compact "already attached" row: a
/// file-type icon, the name as a link, its size, and a download icon.
class LabeledUploadField extends StatelessWidget {
  /// Null drops the label row, for use inside a table cell.
  final String? label;
  final String? fileName;
  final String? fileSizeLabel;
  final String acceptText;
  final String uploadAsset;
  final String fileIconAsset;
  final VoidCallback onTap;
  final VoidCallback? onDownload;

  /// When set, the attached file is view-only: an eye icon opens it with
  /// this callback (the in-app viewer) and no download icon is shown —
  /// e.g. the Order Book's PO Sheet / Sales Contract.
  final VoidCallback? onView;

  /// When set, the attached-file row gets a ✕ after the download icon. The
  /// caller decides what removing means (typically: confirm, then clear the
  /// file so the upload prompt comes back and a new file can be chosen).
  final VoidCallback? onRemove;
  final TextStyle? labelStyle;
  final bool isRequired;
  final String? errorText;

  /// Overrides for the attached-file look, e.g. the neutral grey tile used
  /// inside table cells. Null keeps the blue PO Sheet styling.
  final Color? fillColor;
  final Color? strokeColor;
  final Color? fileNameColor;
  final double? fileTextSize;
  final double? height;

  const LabeledUploadField({
    super.key,
    this.label,
    this.fileName,
    this.fileSizeLabel,
    this.acceptText = 'Accepted file type: PDF, DOCX, XLSX',
    this.uploadAsset = 'assets/icons/upload.png',
    this.fileIconAsset = 'assets/icons/xls.png',
    required this.onTap,
    this.onDownload,
    this.onView,
    this.onRemove,
    this.labelStyle,
    this.isRequired = false,
    this.errorText,
    this.fillColor,
    this.strokeColor,
    this.fileNameColor,
    this.fileTextSize,
    this.height,
  });

  String _extension(String? name) {
    var n = Uri.decodeFull(name ?? '').toLowerCase();
    n = n.split('?').first.split('#').first; // drop ?alt=media&token=...
    n = n.split('/').last; // drop uploads/ folder
    final dot = n.lastIndexOf('.');
    return dot < 0 ? '' : n.substring(dot + 1);
  }

  Widget _fileTypeIcon(bool isLaptop) {
    final size = isLaptop ? 12.0 : 16.0;

    if (fileName == 'Uploading...') {
      return SizedBox(
        width: size,
        height: size,
        child: const CircularProgressIndicator(strokeWidth: 2),
      );
    }

    switch (_extension(fileName)) {
      case 'xls':
      case 'xlsx':
      case 'xlsm':
      case 'csv':
        return Image.asset(fileIconAsset, width: size, height: size); // xls.png
      case 'pdf':
        return Image.asset('assets/icons/pdf.png', width: size, height: size);
      case 'doc':
      case 'docx':
        return Icon(
          Icons.description,
          size: size,
          color: const Color(0xFF2B579A),
        );
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'webp':
        return Icon(Icons.image_outlined, size: size, color: Colors.black54);
      case 'txt':return Icon(Icons.article_outlined, size: size, color: Colors.black54);  
      default:
        return Icon(
          Icons.insert_drive_file_outlined,
          size: size,
          color: Colors.black54,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    final bool attached = fileName != null;

    final Color borderColor = errorText != null
        ? Colors.red
        : AppColors.uploadFieldBorder;

    // Laptop: New Order label style = 12 / w500
    // Desktop: original behavior unchanged
    final TextStyle? effectiveLabelStyle = isLaptop
        ? (labelStyle ?? AppTextStyles.fieldLabel).copyWith(
            fontSize: 12.0,
            fontWeight: FontWeight.w500,
          )
        : labelStyle;

    final Widget box = Container(
      width: double.infinity,

      // Desktop = original _fieldHeight
      // Laptop = 34
      height: height ?? (isLaptop ? 34.0 : _fieldHeight),

      // Desktop = original 12
      // Laptop = 8
      padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8.0 : 12.0),

      decoration: BoxDecoration(
        color: fillColor ?? AppColors.uploadBorder,
        borderRadius: BorderRadius.circular(6),
        border: attached ? Border.all(color: strokeColor ?? borderColor) : null,
      ),

      child: attached ? _attachedRow(context) : _promptRow(context),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          _FieldLabel(
            label!,
            style: effectiveLabelStyle,
            isRequired: isRequired,

            // Desktop original gap = 8
            // Laptop gap = 6
            gap: isLaptop ? 6.0 : 8.0,
          ),

        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: attached ? null : onTap,
          child: attached
              ? box
              : CustomPaint(
                  foregroundPainter: _DashedRRectBorder(color: borderColor),
                  child: box,
                ),
        ),

        if (errorText != null) ...[
          SizedBox(height: isLaptop ? 3.0 : 4.0),
          Text(
            errorText!,
            style: TextStyle(
              color: Colors.red,
              fontSize: isLaptop ? 10.0 : 11.0,
            ),
          ),
        ],
      ],
    );
  }

  Widget _promptRow(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/icons/uploaded.png',

              // Desktop original = 16
              // Laptop = 12
              width: isLaptop ? 12.0 : 16.0,
              height: isLaptop ? 12.0 : 16.0,
            ),

            SizedBox(width: isLaptop ? 6.0 : 8.0),

            Flexible(
              child: Text(
                'Upload a file',
                textAlign: TextAlign.center,
                style: AppTextStyles.dropdownLabel.copyWith(
                  // Laptop: New Order value style = 11 / w400
                  // Desktop original = 14 / w500
                  fontSize: isLaptop ? 11.0 : 14.0,
                  fontWeight: isLaptop ? FontWeight.w400 : FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),

        SizedBox(
          // Desktop original = 2
          // Laptop = 1
          height: isLaptop ? 1.0 : 2.0,
        ),

        Text(
          acceptText,
          textAlign: TextAlign.center,
          style: AppTextStyles.subText.copyWith(
            // Laptop: New Order hint/secondary style = 10 / w400
            // Desktop original = 10
            fontSize: 10.0,
            fontWeight: FontWeight.w400,
            color: AppColors.textSecondary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _attachedRow(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    return Row(
      children: [
        _fileTypeIcon(isLaptop),
        SizedBox(width: isLaptop ? 6.0 : 8.0),
        // ...the rest of the Row stays exactly as it is

        SizedBox(
          // Desktop original = 8
          // Laptop = 6
          width: isLaptop ? 6.0 : 8.0,
        ),

        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: fileName,
                  style: AppTextStyles.dropdownLabel.copyWith(
                    // Laptop: New Order value style = 11 / w400
                    // Desktop original = 12 / w500
                    fontSize: fileTextSize ?? (isLaptop ? 11.0 : 12.0),
                    color: fileNameColor ?? AppColors.primary,
                    fontWeight: isLaptop ? FontWeight.w400 : FontWeight.w500,
                  ),
                ),

                if (fileSizeLabel != null)
                  TextSpan(
                    text: ' | $fileSizeLabel',
                    style: isLaptop
                        ? AppTextStyles.subText.copyWith(
                            // Laptop secondary text = 10 / w400
                            fontSize: 10.0,
                            fontWeight: FontWeight.w400,
                            color: AppColors.textSecondary,
                          )
                        : AppTextStyles.subText.copyWith(
                            fontSize: fileTextSize,
                            color: AppColors.textSecondary,
                          ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),

        if (onView != null)
          Tooltip(
            message: 'View',
            child: InkWell(
              onTap: onView,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: EdgeInsets.all(isLaptop ? 1.0 : 2.0),
                child: Icon(
                  Icons.visibility_outlined,
                  size: isLaptop ? 18.0 : 20.0,
                  color: AppColors.primary,
                ),
              ),
            ),
          )
        else
          InkWell(
            onTap: onDownload,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              // Desktop original = 2
              // Laptop = 1
              padding: EdgeInsets.all(isLaptop ? 1.0 : 2.0),
              child: Image.asset(
                'assets/icons/downloadi.png',

                // Desktop original = 20
                // Laptop = 18
                width: isLaptop ? 18.0 : 20.0,
                height: isLaptop ? 18.0 : 20.0,
              ),
            ),
          ),

        if (onRemove != null) ...[
          SizedBox(width: isLaptop ? 4.0 : 6.0),
          Tooltip(
            message: 'Remove file',
            child: InkWell(
              onTap: onRemove,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: EdgeInsets.all(isLaptop ? 1.0 : 2.0),
                child: Icon(
                  Icons.close,
                  size: isLaptop ? 16.0 : 18.0,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Bordered date field with a label above it and a trailing calendar icon;
/// tapping opens the platform date picker.
class LabeledDateField extends StatefulWidget {
  final String? label;

  /// Overrides the label style on desktop (laptop keeps its own size).
  final TextStyle? labelStyle;
  final String hintText;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String? imgAsset;
  final double calendarIconSize;
  final TextStyle? hintStyle;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool isRequired;
  final String? errorText;
  final double? height;

  /// Earliest selectable day; earlier days are greyed out in the calendar.
  final DateTime? minDate;

  /// Latest selectable day; later days are greyed out in the calendar.
  final DateTime? maxDate;

  /// When false the calendar does not open — used for a date that depends on
  /// another field being filled in first (see [onDisabledTap]).
  final bool enabled;

  /// Called instead of opening the calendar while [enabled] is false, so the
  /// caller can explain what has to be filled in first.
  final VoidCallback? onDisabledTap;

  /// Removes the label/chrome for use inside a bordered table cell while
  /// retaining the same shared calendar overlay and date-selection behavior.
  final bool compact;

  /// Uses the larger modern calendar presentation while retaining the shared
  /// [CalendarWidget] date-selection behavior.
  final bool modernCalendar;

  /// With [modernCalendar]: the calendar header is just "‹ Aug 2026 ›".
  final bool simpleCalendarHeader;

  /// With [modernCalendar]: the calendar opens under the field, starting at
  /// its left edge (default: it ends near the field's right edge).
  final bool calendarAlignStart;

  /// Shown instead of the built-in box, so a page keeps its own look and only
  /// borrows this field's calendar.
  final Widget? customChild;
  final Offset calendarOffset;
  final double calendarPopupWidth;
  final double calendarPopupHeight;

  const LabeledDateField({
    super.key,
    this.label,
    this.labelStyle,
    required this.hintText,
    required this.value,
    required this.onChanged,
    this.imgAsset,
    this.calendarIconSize = 24,
    this.hintStyle,
    this.backgroundColor,
    this.borderColor,
    this.isRequired = false,
    this.errorText,
    this.height,
    this.minDate,
    this.maxDate,
    this.enabled = true,
    this.onDisabledTap,
    this.compact = false,
    this.modernCalendar = false,
    this.simpleCalendarHeader = false,
    this.calendarAlignStart = false,
    this.customChild,
    this.calendarOffset = const Offset(-10, 52),
    this.calendarPopupWidth = 406,
    this.calendarPopupHeight = 330,
  });

  static String format(DateTime d) {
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

    return '${d.day} ${months[d.month - 1]}, ${d.year}';
  }

  @override
  State<LabeledDateField> createState() => _LabeledDateFieldState();
}

class _LabeledDateFieldState extends State<LabeledDateField> {
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _calendarAnchorKey = GlobalKey();

  OverlayEntry? _overlayEntry;

  void _openCalendar() {
    _closeCalendar();

    var popupOffset = widget.calendarOffset;
    if (widget.modernCalendar || widget.customChild != null) {
      final anchor = _calendarAnchorKey.currentContext?.findRenderObject();
      final overlay = Overlay.of(context).context.findRenderObject();
      if (anchor is RenderBox && overlay is RenderBox) {
        final origin = anchor.localToGlobal(Offset.zero, ancestor: overlay);
        final preferredLeft =
            (widget.calendarAlignStart || widget.customChild != null)
            ? origin.dx
            : origin.dx + anchor.size.width - 24;
        final preferredTop = origin.dy + anchor.size.height + 8;
        final maxLeft = overlay.size.width - widget.calendarPopupWidth - 12;
        final maxTop = overlay.size.height - widget.calendarPopupHeight - 12;
        final left = preferredLeft.clamp(12.0, maxLeft < 12 ? 12.0 : maxLeft);
        final top = preferredTop.clamp(12.0, maxTop < 12 ? 12.0 : maxTop);
        popupOffset = Offset(left - origin.dx, top - origin.dy);
      }
    }

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeCalendar,
              ),
            ),
            Positioned(
              width: widget.calendarPopupWidth,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                offset: popupOffset,
                child: Material(
                  elevation: widget.modernCalendar ? 0 : 8,
                  borderRadius: widget.modernCalendar
                      ? null
                      : BorderRadius.circular(8),
                  color: Colors.white,
                  shape: widget.modernCalendar
                      ? RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: Color(0x1A000000)),
                        )
                      : null,
                  child: CalendarWidget(
                    initialDate:
                        widget.value ??
                        widget.maxDate ??
                        widget.minDate ??
                        DateTime.now(),
                    minDate: widget.minDate,
                    maxDate: widget.maxDate,
                    width: widget.calendarPopupWidth,
                    height: widget.calendarPopupHeight,
                    modernStyle: widget.modernCalendar,
                    simpleHeader: widget.simpleCalendarHeader,
                    onDateChanged: (date) {
                      widget.onChanged(date);
                      _closeCalendar();
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _closeCalendar() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  void dispose() {
    _closeCalendar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop only values
    final double effectiveHeight =
        widget.height ?? (isLaptop ? 34.0 : _fieldHeight);

    final double effectiveIconSize = widget.compact
        ? widget.calendarIconSize
        : (isLaptop ? 14.0 : widget.calendarIconSize);

    // Laptop: 12 / w500
    // Desktop: original
    final TextStyle effectiveLabelStyle = isLaptop
        ? AppTextStyles.fieldLabel.copyWith(
            fontSize: 12.0,
            fontWeight: FontWeight.w500,
          )
        : AppTextStyles.fieldLabel;

    // Laptop: 10 / w400
    // Desktop: original
    final TextStyle effectiveHintStyle = widget.compact
        ? (widget.hintStyle ??
              AppTextStyles.dropdownLabel.copyWith(
                color: AppColors.textSecondary,
              ))
        : isLaptop
        ? (widget.hintStyle ?? AppTextStyles.dropdownLabel).copyWith(
            fontSize: 10.0,
            fontWeight: FontWeight.w400,
            color: AppColors.textSecondary,
          )
        : (widget.hintStyle ??
              AppTextStyles.dropdownLabel.copyWith(
                color: AppColors.textSecondary,
              ));

    // Laptop: 11 / w400
    // Desktop: original
    final TextStyle effectiveValueStyle = isLaptop
        ? AppTextStyles.dropdownLabel.copyWith(
            fontSize: 11.0,
            fontWeight: FontWeight.w400,
            color: AppColors.textPrimary,
          )
        : AppTextStyles.dropdownLabel.copyWith(color: AppColors.textPrimary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null)
          _FieldLabel(
            widget.label!,
            isRequired: widget.isRequired,

            // Laptop only
            style: isLaptop ? effectiveLabelStyle : widget.labelStyle,
            gap: isLaptop ? 5.0 : 8.0,
          ),

        CompositedTransformTarget(
          key: _calendarAnchorKey,
          link: _layerLink,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: widget.enabled ? _openCalendar : widget.onDisabledTap,
            child:
                widget.customChild ??
                Container(
                  width: widget.compact
                      ? double.infinity
                      : (widget.label == null ? 46 : null),

                  // Laptop: 34
                  // Desktop: original _fieldHeight
                  height: widget.compact
                      ? 38
                      : (widget.label == null ? 46 : effectiveHeight),

                  // Desktop remains original 16
                  padding: widget.compact
                      ? const EdgeInsets.symmetric(horizontal: 12)
                      : widget.label == null
                      ? const EdgeInsets.all(11)
                      : EdgeInsets.symmetric(horizontal: isLaptop ? 10 : 16),

                  decoration: BoxDecoration(
                    color: widget.enabled
                        ? (widget.compact
                              ? Colors.transparent
                              : (widget.backgroundColor ??
                                    AppColors.tableHeaderBg))
                        : const Color(0xFFF2F2F2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: widget.compact
                          ? Colors.transparent
                          : (widget.errorText != null
                                ? Colors.red
                                : (widget.borderColor ?? AppColors.border)),
                      width: 1,
                    ),
                  ),

                  child:
                      !widget.compact &&
                          widget.label == null &&
                          widget.imgAsset != null
                      ? Image.asset(
                          widget.imgAsset!,
                          width: 24,
                          height: 24,
                          fit: BoxFit.contain,
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.value == null
                                    ? widget.hintText
                                    : LabeledDateField.format(widget.value!),

                                style: widget.value == null
                                    ? effectiveHintStyle
                                    : effectiveValueStyle,

                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),

                            SizedBox(width: isLaptop ? 4 : 8),

                            Image.asset(
                              widget.imgAsset ?? 'assets/icons/calander.png',
                              width: effectiveIconSize,
                              height: effectiveIconSize,
                            ),
                          ],
                        ),
                ),
          ),
        ),

        if (widget.errorText != null) ...[
          SizedBox(height: isLaptop ? 3 : 4),
          Text(
            widget.errorText!,
            style: TextStyle(color: Colors.red, fontSize: isLaptop ? 10 : 11),
          ),
        ],
      ],
    );
  }
}
