import 'package:flutter/material.dart';

import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';

/// Stand-in for a page that isn't built yet. Keeps the sidebar and a title,
/// so the menu item opens its own screen instead of the dashboard.
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return SupplierPortalLayout(
      title: title,
      content: Center(
        child: Text(
          'This page is under construction',
          style: AppTextStyles.sectionTitle.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
