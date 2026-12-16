import 'package:flutter/material.dart';

/// Single-line text that ends in "..." when it does not fit. Only then, hovering
/// it with the mouse shows the full text in a tooltip; text that fits shows no
/// tooltip.
class OverflowTooltipText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  const OverflowTooltipText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.left,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: effectiveStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        final label = Text(
          text,
          style: style,
          textAlign: textAlign,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
        if (!overflows) return label;

        return Tooltip(
          message: text,
          waitDuration: const Duration(milliseconds: 300),
          constraints: const BoxConstraints(maxWidth: 360),
          child: label,
        );
      },
    );
  }
}