import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Shared bordered form-section card used throughout the supplier forms.
class FormSectionCard extends StatelessWidget {
  final String title;
  final String iconAsset;
  final Widget? child;
  final double? height;
  final bool isRequired;
  final bool iconHasBackground;
  final EdgeInsetsGeometry contentPadding;

  const FormSectionCard({
    super.key,
    required this.title,
    required this.iconAsset,
    this.child,
    this.height,
    this.isRequired = false,
    this.iconHasBackground = false,
    this.contentPadding = const EdgeInsets.only(bottom: 16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: height,
      padding: contentPadding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x0D000000)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FormSectionCardHeader(
            title: title,
            iconAsset: iconAsset,
            isRequired: isRequired,
            iconHasBackground: iconHasBackground,
          ),
          if (child != null) Expanded(child: child!),
        ],
      ),
    );
  }
}

class _FormSectionCardHeader extends StatelessWidget {
  final String title;
  final String iconAsset;
  final bool isRequired;
  final bool iconHasBackground;

  const _FormSectionCardHeader({
    required this.title,
    required this.iconAsset,
    required this.isRequired,
    required this.iconHasBackground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          if (iconHasBackground)
            SizedBox(
              width: 25,
              height: 25,
              child: ClipOval(
                child: Transform.scale(
                  scale: 1.2,
                  child: Image.asset(iconAsset, fit: BoxFit.cover),
                ),
              ),
            )
          else
            Container(
              width: 25,
              height: 25,
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(
                color: Color(0x14191919),
                shape: BoxShape.circle,
              ),
              child: Image.asset(iconAsset, width: 14, height: 14),
            ),
          const SizedBox(width: 10),
          Text(
            title,
            style: AppTextStyles.sectionTitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
          ),
          if (isRequired) ...[
            const SizedBox(width: 4),
            const Text(
              '*',
              style: TextStyle(
                color: Color(0xFFE80000),
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
