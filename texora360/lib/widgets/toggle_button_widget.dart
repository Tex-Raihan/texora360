import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart'; // 🆕 ADDED

class UnitToggleButton extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  const UnitToggleButton({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF2084FF);

    // 🆕 laptop (1024-1440) → 37 height, 4 radius, 70/36 segments, 10px font.
    //    Desktop & others → 46 height, 6 radius, 86/44·38 segments, 12px font.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final segmentWidth = isLaptop ? 70.0 : 86.0;
    final segmentHeightSelected = isLaptop ? 33.0 : 44.0;
    final segmentHeightUnselected = isLaptop ? 29.0 : 38.0;
    final segmentRadius = isLaptop ? 3.0 : 4.0;
    final fontSize = isLaptop ? 10.0 : 12.0;
    final outerPad = isLaptop ? 1.5 : 2.0;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: blue,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: blue),
      ),
      padding: EdgeInsets.all(outerPad),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) SizedBox(width: isLaptop ? 3 : 4),
            _segment(
              options[i],
              segmentWidth: segmentWidth,
              heightSelected: segmentHeightSelected,
              heightUnselected: segmentHeightUnselected,
              radius: segmentRadius,
              fontSize: fontSize,
            ),
          ],
        ],
      ),
    );
  }

  Widget _segment(
    String option, {
    required double segmentWidth,
    required double heightSelected,
    required double heightUnselected,
    required double radius,
    required double fontSize,
  }) {
    final isSelected = option == selected;
    const blue = Color(0xFF2084FF);

    return Material(
      color: blue,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: isSelected ? null : () => onChanged(option),
        child: Container(
          width: segmentWidth,
          height: isSelected ? heightSelected : heightUnselected,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : blue,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: blue),
          ),
          child: Text(
            option,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: fontSize,
              color: isSelected ? AppColors.textPrimary : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
