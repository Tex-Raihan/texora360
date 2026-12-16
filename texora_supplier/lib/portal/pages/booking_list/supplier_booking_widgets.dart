import 'package:flutter/material.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora_supplier/portal/models/supplier_booking_model.dart';

// Supplier-portal copies of the merchandiser booking widgets.
// Same idea (stepper, form grid, label + value), sized to the supplier Figma.
// The shared booking_workflow_widgets.dart is not used or modified.

// ─── Stepper ───


class SupplierWorkflowStep {
  const SupplierWorkflowStep({
    required this.title,
    required this.subtitle,
    required this.iconAsset,
    this.reached = false,
  });

  final String title;
  final String subtitle; // date, "Due in 3 days", "-"
  final String iconAsset; // PNG path
  final bool reached; // teal circle + teal title + teal line
}

/// Figma: 1588 x 116, padding 16, radius 8, white.
/// Steps sit in equal columns, so every circle is centered under its label.
class SupplierWorkflowStepperCard extends StatelessWidget {
  const SupplierWorkflowStepperCard({super.key, required this.steps});

  final List<SupplierWorkflowStep> steps;

  static const Color _teal = Color(0xFF0F9D8A);
  static const Color _line = Color(0xFFE5E7EB);
  static const Color _ink = Color(0xFF191919);
  static const double _circle = 44;
  static const double _dotSize = 8;

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final firstReached = steps.isNotEmpty && steps.first.reached;
    final lastReached = steps.isNotEmpty && steps.last.reached;

    return Container(
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth < 760 ? 760.0 : constraints.maxWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Row 1: start dot, line + circles, end dot
                  SizedBox(
                    height: _circle,
                    child: Row(
                      children: [
                        _dot(firstReached ? _teal : _line),
                        Expanded(
                          child: Row(
                            children: [
                              for (final s in steps)
                                Expanded(child: _circleCell(s)),
                            ],
                          ),
                        ),
                        _dot(lastReached ? _teal : _line),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Row 2: labels (same side inset as the dots)
                  Row(
                    children: [
                      const SizedBox(width: _dotSize),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final s in steps)
                              Expanded(child: _label(s)),
                          ],
                        ),
                      ),
                      const SizedBox(width: _dotSize),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // One column: a line across the full column width with the circle on top.
  Widget _circleCell(SupplierWorkflowStep s) => Stack(
    alignment: Alignment.center,
    children: [
      Positioned(
        left: 0,
        right: 0,
        child: Container(height: 2, color: s.reached ? _teal : _line),
      ),
      Container(
        width: _circle,
        height: _circle,
        decoration: BoxDecoration(
          color: s.reached ? _teal : Colors.white,
          shape: BoxShape.circle,
          border: s.reached ? null : Border.all(color: _line),
          boxShadow: s.reached
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
        ),
        child: Center(
          child: Image.asset(
            s.iconAsset,
            width: 24,
            height: 24,
            fit: BoxFit.contain,
          ),
        ),
      ),
    ],
  );

  Widget _label(SupplierWorkflowStep s) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Column(
      children: [
        Text(
          s.title,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.tableData.copyWith(
            fontFamily: 'Inter',
            fontSize: 14,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: s.reached ? _teal : _ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          s.subtitle,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.subText.copyWith(
            fontFamily: 'Inter',
            fontSize: 13,
            height: 1.2,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );

  static Widget _dot(Color color) => Container(
    width: _dotSize,
    height: _dotSize,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
// ─── Form grid ───

/// Figma: cells 215 x 35 (2px side padding), 12px row gap, 7 columns at 1556.
class SupplierFormGrid extends StatelessWidget {
  const SupplierFormGrid({
    super.key,
    required this.children,
    required this.columns,
    this.columnGap = 8,
    this.rowGap = 12,
    this.minRowHeight = 35,
  });

  final List<Widget> children;
  final int columns;
  final double columnGap;
  final double rowGap;
  final double minRowHeight;

  static int columnsForWidth(double width) {
    if (width >= 1200) return 7;
    if (width >= 800) return 4;
    if (width >= 520) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final end = i + columns > children.length ? children.length : i + columns;
      final slice = children.sublist(i, end);

      rows.add(
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minRowHeight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) SizedBox(width: columnGap),
                Expanded(
                  child: c < slice.length
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: slice[c],
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) SizedBox(height: rowGap),
          rows[r],
        ],
      ],
    );
  }
}

// ─── Label + value ───

/// Figma: label Inter 500 / 12 / 120%, value Inter 500 / 14 / 120%, 4px gap.
/// Screenshot: left-aligned, label ends with ":", value can be a link.
class SupplierInfoField extends StatelessWidget {
  const SupplierInfoField({
    super.key,
    required this.label,
    required this.value,
    this.isLink = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool isLink;
  final VoidCallback? onTap;

  static const Color _linkColor = Color(0xFF1A73E8);

  @override
  Widget build(BuildContext context) {
    final text = value.isEmpty ? '—' : value;

    final valueStyle = AppTextStyles.dashboardTableData.copyWith(
      fontFamily: 'Inter',
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w500,
      color: isLink ? _linkColor : null,
      decoration: isLink ? TextDecoration.underline : null,
      decorationColor: isLink ? _linkColor : null,
    );

    final valueWidget = Text(
      text,
      textAlign: TextAlign.left,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: valueStyle,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label:',
          textAlign: TextAlign.left,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.subText.copyWith(
            fontFamily: 'Inter',
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        if (isLink && onTap != null)
          InkWell(onTap: onTap, child: valueWidget)
        else
          valueWidget,
      ],
    );
  }
}

// ─── Booking status ───

Color supplierBookingStatusColor(String status) => switch (status) {
  SupplierBooking.confirmed => const Color(0xFF0F766E),
  SupplierBooking.rejected => const Color(0xFFDC2626),
  _ => const Color(0xFFD97706),
};
