import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/input_form_fields.dart';

/// Shows the "Add year to create factory configuration" popup — just a
/// Year field. No factory is picked and nothing is written to the backend
/// here; the Add Factory Configuration page (opened with this year) makes
/// the user explicitly pick a factory from its dropdown before anything is
/// saved. Resolves to the entered year, or null if cancelled/dismissed.
Future<int?> showAddFactoryConfigurationYearDialog(BuildContext context) {
  return showDialog<int>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.22),
    builder: (_) => const _AddYearDialog(),
  );
}

class _AddYearDialog extends StatefulWidget {
  const _AddYearDialog();

  @override
  State<_AddYearDialog> createState() => _AddYearDialogState();
}

class _AddYearDialogState extends State<_AddYearDialog> {
  final _yearController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _yearController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _yearController.text.trim();
    final year = int.tryParse(text);
    if (year == null || text.length != 4) {
      setState(() => _error = 'Enter a valid 4-digit year.');
      return;
    }
    if (year < 2000 || year > 2100) {
      setState(() => _error = 'Please enter a year between 2000 and 2100.');
      return;
    }
    Navigator.of(context).pop(year);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      backgroundColor: AppColors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add year to create factory configuration',
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(4),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              LabeledTextField(
                label: 'Year',
                hintText: 'Enter a year',
                controller: _yearController,
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _submit(),
                errorText: _error,
              ),
              const SizedBox(height: 24),
              Center(
                child: Material(
                  color: AppColors.buttonBg,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _submit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.save_outlined,
                            size: 18,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text('Save', style: AppTextStyles.buttonPrimary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
