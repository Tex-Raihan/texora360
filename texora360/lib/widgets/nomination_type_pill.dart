import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'buyer_form_table_widget.dart';

/// Whether a buyer nominates one supplier for an item and brand ("Single")
/// or several ("Multiple (n)"), from [supplierCount]; a dash when the row
/// nominates no one (no supplier yet, expired, or the supplier isn't on the
/// approved list).
class NominationTypePill extends StatelessWidget {
  final int supplierCount;

  const NominationTypePill({super.key, required this.supplierCount});

  @override
  Widget build(BuildContext context) {
    if (supplierCount <= 0) {
      return const Center(
        child: Text(
          '-',
          style: TextStyle(
            color: AppColors.statusInDiscussionText,
            fontSize: 12,
          ),
        ),
      );
    }
    final single = supplierCount == 1;
    return Tooltip(
      message: single
          ? 'The buyer nominates only this supplier for the item: it is '
                'picked on the cost sheet.'
          : 'The buyer nominates $supplierCount suppliers for the item: '
                'the merchandiser picks one of them.',
      child: TableStatusPillCell(
        label: single ? 'Single' : 'Multiple ($supplierCount)',
        background: single
            ? AppColors.statusApprovedBg
            : AppColors.statusUpcomingBg,
        textColor: single
            ? AppColors.statusApprovedText
            : AppColors.statusUpcomingText,
      ),
    );
  }
}
