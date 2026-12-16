import 'package:flutter/material.dart';

/// A small "AI Created" badge marking a PO card whose PO was filled from a
/// PO sheet by Auto Extract.
class AiCreatedBadge extends StatelessWidget {
  final bool compact;

  const AiCreatedBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF6B4EFF);
    final fontSize = compact ? 10.0 : 12.0;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 2 : 3),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE7FF),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, size: fontSize + 2, color: color),
          const SizedBox(width: 4),
          Text(
            'AI Created',
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}
