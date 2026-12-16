import 'package:flutter/material.dart';

import '../models/assemble_efficiency_model.dart';
import 'assemble_efficiency_popup_widget.dart';

/// The Target Eff% header trigger and its assemble-efficiency popup.
class TargetEfficiencyHover extends StatelessWidget {
  final List<AssembleEfficiencyRow> rows;
  final bool compact;

  const TargetEfficiencyHover({
    super.key,
    required this.rows,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return AssembleEfficiencyHoverIcon(
      rows: rows,
      child: SizedBox(
        width: compact ? 110 : 150,
        height: compact ? 34 : 50,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Target Eff%',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: compact ? 10 : 14,
                height: 1.2,
                color: Color(0xff202124),
              ),
            ),
            SizedBox(width: compact ? 3 : 4),
            Icon(
              Icons.info_outline,
              size: compact ? 10 : 14,
              color: const Color(0xff6b7280),
            ),
          ],
        ),
      ),
    );
  }
}
