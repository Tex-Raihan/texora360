import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/input_form_fields.dart';

/// Result returned by [showAddCompanyDialog] when the user submits the form.
class AddCompanyResult {
  final String companyName;
  final String shortName;
  final String address;

  const AddCompanyResult({
    required this.companyName,
    required this.shortName,
    required this.address,
  });
}

/// Shows the "Add Company" popup — the company's full name, short name and
/// (optional) address. Pass
/// [initial] to reuse this dialog for editing an existing company.
Future<AddCompanyResult?> showAddCompanyDialog(
  BuildContext context, {
  AddCompanyResult? initial,
}) {
  return showDialog<AddCompanyResult>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.22),
    builder: (_) => _AddCompanyDialog(initial: initial),
  );
}

class _AddCompanyDialog extends StatefulWidget {
  final AddCompanyResult? initial;

  const _AddCompanyDialog({this.initial});

  @override
  State<_AddCompanyDialog> createState() => _AddCompanyDialogState();
}

class _AddCompanyDialogState extends State<_AddCompanyDialog> {
  late final _companyNameController = TextEditingController(
    text: widget.initial?.companyName,
  );
  late final _shortNameController = TextEditingController(
    text: widget.initial?.shortName,
  );
  late final _addressController = TextEditingController(
    text: widget.initial?.address,
  );
  String? _error;

  @override
  void dispose() {
    _companyNameController.dispose();
    _shortNameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _submit() {
    final companyName = _companyNameController.text.trim();
    final shortName = _shortNameController.text.trim();
    if (companyName.isEmpty || shortName.isEmpty) {
      setState(() => _error = 'Full name and short name are required.');
      return;
    }
    Navigator.of(context).pop(
      AddCompanyResult(
        companyName: companyName,
        shortName: shortName,
        address: _addressController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      backgroundColor: AppColors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.initial == null ? 'Add Company' : 'Edit Company',
                style: AppTextStyles.pageTitle,
              ),
              const SizedBox(height: 20),
              LabeledTextField(
                label: 'Company Full Name',
                hintText: 'Enter company full name',
                controller: _companyNameController,
              ),
              const SizedBox(height: 16),
              LabeledTextField(
                label: 'Company Short Name',
                hintText: 'Enter company short name',
                controller: _shortNameController,
              ),
              const SizedBox(height: 16),
              LabeledTextField(
                label: 'Company Address',
                hintText: 'Enter company address',
                controller: _addressController,
                height: 88,
                maxLines: 3,
                keyboardType: TextInputType.multiline,
                inputFormatters: [LengthLimitingTextInputFormatter(500)],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: AppTextStyles.tableData.copyWith(color: Colors.red),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SecondaryButton(
                    label: 'Cancel',
                    outlined: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 10),
                  PrimaryButton(
                    label: widget.initial == null ? 'Add' : 'Save',
                    onPressed: _submit,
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
