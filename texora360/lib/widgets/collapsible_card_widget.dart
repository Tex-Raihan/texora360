import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart'; // ← add
import 'selecting_and_copying_text.dart';

class CollapsibleCard extends StatefulWidget {
  final String title;
  final Widget child;
  final bool initiallyExpanded;
  final Widget? leading;
  final Widget? subtitle;
  final Widget? extraAction;

  const CollapsibleCard({
    super.key,
    required this.title,
    required this.child,
    this.initiallyExpanded = true,
    this.leading,
    this.subtitle,
    this.extraAction,
  });

  @override
  State<CollapsibleCard> createState() => _CollapsibleCardState();
}

class _CollapsibleCardState extends State<CollapsibleCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // ── Laptop-aware sizes ────────────────────────────────────────
    final verticalPad = isLaptop ? 12.0 : 16.0;
    final horizontalPad = isLaptop ? 12.0 : 16.0;
    final titleFont = isLaptop ? 13.0 : 16.0;
    final leadingGap = isLaptop ? 8.0 : 10.0; // leading ↔ title
    final subtitleGap = isLaptop ? 8.0 : 12.0; // title ↔ subtitle
    final extraActionGap = isLaptop ? 12.0 : 16.0; // extraAction ↔ arrow
    final childGap = isLaptop ? 12.0 : 16.0; // header ↔ child
    final arrowSize = isLaptop ? 10.0 : 12.0;
    final bottomPad = _expanded ? 0.0 : verticalPad;
    return Container(
      
      padding: EdgeInsets.only(top: verticalPad, bottom: bottomPad),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPad),
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    SizedBox(width: leadingGap),
                  ],
                  SelectableOverflowText(
                    widget.title,
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: titleFont,
                    ),
                  ),
                  if (widget.subtitle != null) ...[
                    SizedBox(width: subtitleGap),
                    Expanded(
                      child: SelectionContainer.disabled(
                        child: widget.subtitle!,
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (widget.extraAction != null) ...[
                    widget.extraAction!,
                    SizedBox(width: extraActionGap),
                  ],
                  RotatedBox(
                    quarterTurns: _expanded ? 2 : 0,
                    child: Image.asset(
                      'assets/icons/arrow.png',
                      width: arrowSize,
                      height: arrowSize,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[SizedBox(height: childGap), widget.child],
        ],
      ),
    );
  }
}
