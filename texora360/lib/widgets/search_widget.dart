import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';                    // 🆕 ADDED

/// Rounded search input with a leading magnifying-glass icon and a clear
/// button that appears once text is entered.
///
/// Two size modes:
/// - Laptop (1024–1440) → compact: 250×36, radius 4, font 13
/// - Other breakpoints  → default: 438×46, radius 8, font 15/16
///
/// The [compact] flag can still be passed explicitly by a caller to force
/// either mode, but by default it auto-detects from the current width so
/// every page picks up the right size automatically.
class SearchWidget extends StatefulWidget {
  final String hintText;
  final ValueChanged<String>? onChanged;
  final double? width;
  final TextEditingController? controller;

  /// When null (default), compact mode is auto-detected from the current
  /// screen width via [Responsive.getDeviceType] (laptop → compact).
  /// Pass `true` or `false` to force a specific mode.
  final bool? compact;

  /// Overrides the default corner radius (4 compact / 8 default) when set.
  final BorderRadius? borderRadius;

  /// Overrides the hint font size (13 compact / 16 default) when set.
  final double? hintFontSize;

  /// Overrides the height (36 compact / 46 default) when set.
  final double? height;

  /// Overrides the inner padding (horizontal 13) when set.
  final EdgeInsetsGeometry? padding;

  const SearchWidget({
    super.key,
    this.hintText = 'Search Now',
    this.onChanged,
    this.width,
    this.controller,
    this.compact,
    this.borderRadius,
    this.hintFontSize,
    this.height,
    this.padding,
  });

  @override
  State<SearchWidget> createState() => _SearchWidgetState();
}

class _SearchWidgetState extends State<SearchWidget> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _hasText = _controller.text.isNotEmpty;
    _controller.addListener(_handleTextChange);
  }

  void _handleTextChange() {
    final hasText = _controller.text.isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  void _clear() {
    _controller.clear();
    widget.onChanged?.call('');
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChange);
    if (widget.controller == null) _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 🆕 CHANGED: when caller didn't pass `compact`, auto-detect from the
    //    current breakpoint. Laptop (1024–1440) → compact, others → default.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final compact = widget.compact ?? isLaptop;

    final resolvedWidth = widget.width ?? (compact ? 250.0 : 438.0);
    final resolvedHeight = widget.height ?? (compact ? 36.0 : 46.0);
    final resolvedRadius = compact ? 4.0 : 8.0;

    final textStyle = TextStyle(
      fontWeight: FontWeight.w400,
      fontSize: compact ? 13 : 15,
      height: 1.0,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final hintStyle = TextStyle(
      fontWeight: FontWeight.w400,
      fontSize: widget.hintFontSize ?? (compact ? 13 : 16),
      height: 1.0,
      letterSpacing: 0,
      color: const Color(0xFF9F9F9F),
    );

    return Container(
      width: resolvedWidth,
      height: resolvedHeight,
      padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            widget.borderRadius ?? BorderRadius.circular(resolvedRadius),
        border: Border.all(color: const Color(0x26000000), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icon
          Transform.translate(
            offset: const Offset(0, 1),
            child: SizedBox(
              width: compact ? 18 : 25,
              height: compact ? 18 : 25,
              child: Center(
                child: Image.asset(
                  'assets/icons/search.png',
                  width: compact ? 14 : 20,
                  height: compact ? 14 : 20,
                  color: const Color(0xFF9F9F9F),
                  colorBlendMode: BlendMode.srcIn,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),

          // Text
          Expanded(
            child: SizedBox(
              height: compact ? 14 : 16,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.centerLeft,
                children: [
                  if (!_hasText)
                    IgnorePointer(
                      child: Text(widget.hintText, style: hintStyle),
                    ),

                  TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    onChanged: widget.onChanged,
                    style: textStyle,
                    cursorColor: const Color(0xFF2F2F2F),
                    cursorHeight: compact ? 14 : 16,
                    decoration: const InputDecoration(
                      isDense: true,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Clear button
          if (_hasText)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _clear,
              child: const SizedBox(
                width: 24,
                height: 24,
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}