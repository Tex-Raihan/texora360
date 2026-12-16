import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Shows the application's standard yes/no confirmation popup.
///
/// Returns `true` when the user presses YES, `false` for NO, and `null` when
/// the dialog is dismissed by the barrier or system back button.
Future<bool?> showConfirmationPopup(
  BuildContext context, {
  String message = 'Are you sure you want to close this window?',
}) {
  return showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.22),
    builder: (_) => ConfirmationPopup(message: message),
  );
}

class ConfirmationPopup extends StatelessWidget {
  final String message;

  const ConfirmationPopup({
    super.key,
    this.message = 'Are you sure you want to close this window?',
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      backgroundColor: AppColors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 384),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _ConfirmationButton(
                    label: 'YES',
                    backgroundColor: const Color(0xFF039487),
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                  const SizedBox(width: 24),
                  _ConfirmationButton(
                    label: 'NO',
                    backgroundColor: const Color(0xFFFF3333),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmationButton extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final VoidCallback onPressed;

  const _ConfirmationButton({
    required this.label,
    required this.backgroundColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 77,
      height: 28,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
        ),
        child: Text(
          label,
          style: AppTextStyles.buttonPrimary.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// Shows the application's standard single-button message popup — the same
/// look as the validation alerts elsewhere ("Invalid Field" / "Required
/// Fields"), for telling the user something they only have to acknowledge.
Future<void> showMessagePopup(
  BuildContext context, {
  required String message,
  String title = 'Invalid Field',
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 16,
          color: Color(0xFF3E3E3E),
        ),
      ),
      content: Text(
        message,
        style: const TextStyle(fontSize: 14, color: Color(0xFF707070)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'OK',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    ),
  );
}
