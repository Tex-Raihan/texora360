import 'package:flutter/material.dart';
import '../utility/responsive.dart';

class ClearFiltersButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;
  final double? fontSize;

  /// When set, the button (and its hover background) is this tall, to match
  /// the buttons beside it. Unset keeps the text-sized button.
  final double? height;

  const ClearFiltersButton({
    super.key,
    required this.onPressed,
    this.label = 'Clear filters',
    this.fontSize,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: height,
        // 🆕 laptop → no horizontal padding so the gap to the next icon
        //    (Bell) is tighter.
        padding: EdgeInsets.symmetric(
          horizontal: isLaptop ? 0 : 8,
          vertical: 4,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: height == null ? 1 : null,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600,
              fontSize: fontSize ?? (isLaptop ? 12 : 14),
              height: 1.2,
              letterSpacing: 0,
              color: const Color(0xFF2084FF),
            ),
          ),
        ),
      ),
    );
  }
}
