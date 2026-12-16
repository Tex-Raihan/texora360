import 'package:flutter/material.dart';

import '../../../../model/efficiency/efficiency_req_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/input_form_fields.dart';

Future<EfficiencyReqModel?> showAddEfficiencyDialog(
  BuildContext context, {
  EfficiencyReqModel? efficiency,
}) {
  return showDialog<EfficiencyReqModel>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.22),
    builder: (_) => _AddEfficiencyDialog(efficiency: efficiency),
  );
}

const List<String> _dayLabels = [
  'First Day',
  'Second Day',
  'Third Day',
  'Fourth Day',
  'Fifth Day',
  'Sixth Day',
  'Seventh Day',
  'Eighth Day',
  'Ninth Day',
  'Tenth Day',
];

class _AddEfficiencyDialog extends StatefulWidget {
  final EfficiencyReqModel? efficiency;

  const _AddEfficiencyDialog({this.efficiency});

  @override
  State<_AddEfficiencyDialog> createState() => _AddEfficiencyDialogState();
}

class _AddEfficiencyDialogState extends State<_AddEfficiencyDialog> {
  late final TextEditingController _minSmvController;
  late final TextEditingController _maxSmvController;
  late final List<TextEditingController> _dayControllers;
  String? _error;

  bool get _isNew => widget.efficiency?.id == null;

  @override
  void initState() {
    super.initState();
    final e = widget.efficiency;
    String text(num? v) => e?.id == null ? '' : v.toString();
    _minSmvController = TextEditingController(text: text(e?.minSMV));
    _maxSmvController = TextEditingController(text: text(e?.maxSMV));
    _dayControllers = [
      for (var i = 0; i < 10; i++)
        TextEditingController(text: text(e?.dailyValues[i])),
    ];
  }

  @override
  void dispose() {
    _minSmvController.dispose();
    _maxSmvController.dispose();
    for (final c in _dayControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final minSmv = double.tryParse(_minSmvController.text.trim());
    final maxSmv = double.tryParse(_maxSmvController.text.trim());
    if (minSmv == null || maxSmv == null) {
      setState(() => _error = 'Enter a valid minSMV and maxSMV.');
      return;
    }
    if (minSmv > maxSmv) {
      setState(() => _error = 'minSMV must not be greater than maxSMV.');
      return;
    }

    final days = [
      for (final c in _dayControllers) int.tryParse(c.text.trim()) ?? 0,
    ];

    Navigator.of(context).pop(
      EfficiencyReqModel(
        id: widget.efficiency?.id,
        minSMV: minSmv,
        maxSMV: maxSmv,
        firstDay: days[0],
        secondDay: days[1],
        thirdDay: days[2],
        fourthDay: days[3],
        fifthDay: days[4],
        sixthDay: days[5],
        seventhDay: days[6],
        eightthDay: days[7],
        ninethDay: days[8],
        tenthDay: days[9],
      ),
    );
  }

  Widget _numberField(String label, TextEditingController controller,
      {bool decimal = false, bool isRequired = false}) {
    return LabeledTextField(
      label: label,
      hintText: decimal ? '0.00' : '0',
      controller: controller,
      isRequired: isRequired,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      backgroundColor: AppColors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isNew ? 'Add Efficiency Data' : 'Edit Efficiency Data',
                style: AppTextStyles.pageTitle,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _numberField('minSMV', _minSmvController,
                        decimal: true, isRequired: true),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _numberField('maxSMV', _maxSmvController,
                        decimal: true, isRequired: true),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < 10; i += 2) ...[
                Row(
                  children: [
                    Expanded(
                      child: _numberField('${_dayLabels[i]} (%)', _dayControllers[i]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _numberField(
                          '${_dayLabels[i + 1]} (%)', _dayControllers[i + 1]),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              if (_error != null) ...[
                Text(
                  _error!,
                  style: AppTextStyles.tableData.copyWith(color: Colors.red),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 8),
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
                    label: _isNew ? 'Add' : 'Update',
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
