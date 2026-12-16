import 'package:flutter/material.dart';

import '../../../model/cost_sheet/material_master_list.dart';
import '../../../model/sap/sap_models.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';

/// Add Stitching Trim's / Finishing & Packing Trim's / Value Addition's
/// "Request a new category": asks the SAP team to add a Category (with an
/// optional Type and Construction) to [section]'s part of the material
/// master list ("trim", "packing" or "mis"). The request lands on
/// Materials Master → Material Requests; the Category
/// appears in that popup once it is approved. Pops with the created
/// [MaterialRequest], or null when cancelled.
class RequestTrimCategoryDialog extends StatefulWidget {
  final FetchApi api;
  final String section;

  const RequestTrimCategoryDialog({
    super.key,
    required this.api,
    this.section = 'trim',
  });

  @override
  State<RequestTrimCategoryDialog> createState() =>
      _RequestTrimCategoryDialogState();
}

class _RequestTrimCategoryDialogState extends State<RequestTrimCategoryDialog> {
  final _form = GlobalKey<FormState>();
  final _category = TextEditingController();
  final _type = TextEditingController();
  final _construction = TextEditingController();
  final _note = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_category, _type, _construction, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final request = await widget.api.requestTrimCategory(
        category: _category.text.trim(),
        type: _type.text.trim(),
        construction: _construction.text.trim(),
        note: _note.text.trim(),
        section: widget.section,
      );
      if (mounted) Navigator.of(context).pop(request);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      validator: required
          ? (v) => (v ?? '').trim().isEmpty ? '$label is required' : null
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Request a new category', style: AppTextStyles.pageTitle),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'The SAP team adds it to the '
                '${materialSectionLabel(widget.section).toLowerCase()} '
                'master list. It shows in the Category list once they '
                'approve it.',
              ),
            ),
            _field(_category, 'Category', required: true),
            _field(_type, 'Type'),
            _field(_construction, 'Construction'),
            _field(_note, 'Note', maxLines: 3),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Color(0xFFDC2626))),
          ],
        ),
      ),
    ),
    actions: [
      SecondaryButton(
        label: 'Cancel',
        onPressed: _sending ? null : () => Navigator.of(context).pop(),
      ),
      PrimaryButton(
        label: _sending ? 'Sending…' : 'Send Request',
        onPressed: _sending ? null : _send,
      ),
    ],
  );
}
