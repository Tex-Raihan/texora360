import 'package:flutter/material.dart';

import '../../../../model/efficiency/efficiency_other.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/input_form_fields.dart';

Future<EfficiencyOther?> showAddEfficiencyOtherDialog(
  BuildContext context, {
  required EfficiencyOther efficiencyOther,
}) {
  return showDialog<EfficiencyOther>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.22),
    builder: (_) => _AddEfficiencyOtherDialog(efficiencyOther: efficiencyOther),
  );
}

class _AddEfficiencyOtherDialog extends StatefulWidget {
  final EfficiencyOther efficiencyOther;

  const _AddEfficiencyOtherDialog({required this.efficiencyOther});

  @override
  State<_AddEfficiencyOtherDialog> createState() =>
      _AddEfficiencyOtherDialogState();
}

class _AddEfficiencyOtherDialogState extends State<_AddEfficiencyOtherDialog> {
  late final TextEditingController _dollarController;
  late final TextEditingController _costMonthController;
  late final TextEditingController _workDayMonthController;
  late final TextEditingController _workHrController;

  @override
  void initState() {
    super.initState();
    final c = widget.efficiencyOther;
    String text(double v) => c.isEmpty ? '' : v.toString();
    _dollarController = TextEditingController(text: text(c.dollarRate));
    _costMonthController = TextEditingController(
      text: text(c.prodCostMachinePerMonth),
    );
    _workDayMonthController = TextEditingController(text: text(c.workDayMonth));
    _workHrController = TextEditingController(text: text(c.workHrsDay));
  }

  @override
  void dispose() {
    _dollarController.dispose();
    _costMonthController.dispose();
    _workDayMonthController.dispose();
    _workHrController.dispose();
    super.dispose();
  }

  void _submit() {
    double parse(TextEditingController c) =>
        double.tryParse(c.text.trim()) ?? 0.0;
    Navigator.of(context).pop(
      widget.efficiencyOther.copyWith(
        dollarRate: parse(_dollarController),
        prodCostMachinePerMonth: parse(_costMonthController),
        workDayMonth: parse(_workDayMonthController),
        workHrsDay: parse(_workHrController),
      ),
    );
  }

  Widget _numberField(String label, TextEditingController controller) {
    return LabeledTextField(
      label: label,
      hintText: '0',
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                widget.efficiencyOther.isEmpty
                    ? 'Add Other Data'
                    : 'Edit Other Data',
                style: AppTextStyles.pageTitle,
              ),
              const SizedBox(height: 20),
              _numberField('Dollar Rate', _dollarController),
              const SizedBox(height: 16),
              _numberField('Production Cost monthly', _costMonthController),
              const SizedBox(height: 16),
              _numberField('Workday monthly', _workDayMonthController),
              const SizedBox(height: 16),
              _numberField('Workhour daily', _workHrController),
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
                  PrimaryButton(label: 'Save', onPressed: _submit),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
