import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/supplier_business_options.dart';
import '../model/cost_sheet/material_master_list.dart';
import '../model/supplier/supplier_model.dart';
import '../pages/dev/supplier_list/supplier_form_rows.dart';
import 'buttons.dart';
import 'filter_dropdown_widget.dart';

/// Opens the dialog to add a Business Configuration row, or change
/// [initial] — Item Category, Item Sub-category, Item Type, Monthly
/// Capacity QTY and its Unit, from the cost sheet's own lists. [onSubmit]
/// sends the row; it returns an error message to show, or null to close.
/// Returns true when it was sent.
Future<bool> showSupplierBusinessRowDialog(
  BuildContext context, {
  required String title,
  required String submitLabel,
  required Map<String, TrimMasterList> masters,
  required Map<String, List<String>> usedNames,
  required Future<String?> Function(SupplierBusinessConfig row) onSubmit,
  SupplierBusinessConfig? initial,
  String? note,
  List<SupplierBusinessTaken> taken = const [],
}) async {
  final sent = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SupplierBusinessRowDialog(
      title: title,
      submitLabel: submitLabel,
      masters: masters,
      usedNames: usedNames,
      onSubmit: onSubmit,
      initial: initial,
      note: note,
      taken: taken,
    ),
  );
  return sent == true;
}

class _SupplierBusinessRowDialog extends StatefulWidget {
  final String title;
  final String submitLabel;
  final Map<String, TrimMasterList> masters;
  final Map<String, List<String>> usedNames;
  final Future<String?> Function(SupplierBusinessConfig row) onSubmit;
  final SupplierBusinessConfig? initial;
  final String? note;

  /// The items the supplier's other rows already hold (#1795): left out of
  /// the dropdowns and refused on submit.
  final List<SupplierBusinessTaken> taken;

  const _SupplierBusinessRowDialog({
    required this.title,
    required this.submitLabel,
    required this.masters,
    required this.usedNames,
    required this.onSubmit,
    this.initial,
    this.note,
    this.taken = const [],
  });

  @override
  State<_SupplierBusinessRowDialog> createState() =>
      _SupplierBusinessRowDialogState();
}

class _SupplierBusinessRowDialogState extends State<_SupplierBusinessRowDialog> {
  late final SupplierBusinessRow _row;
  bool _sending = false;
  String? _error;

  static const _fieldBackground = Color(0xFFF8F9FB);
  static const _fieldBorder = Color(0xFFE5E7EB);
  static const _labelStyle = TextStyle(
    color: Color(0xFF2F2F2F),
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );
  static const _valueStyle = TextStyle(color: Color(0xFF2F2F2F), fontSize: 13);
  static const _hintStyle = TextStyle(color: Color(0xFF9CA3AF), fontSize: 13);

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _row = initial == null
        ? SupplierBusinessRow()
        : SupplierBusinessRow.fromConfig(
            initial,
            initial.monthlyCapacityQty > 0
                ? '${initial.monthlyCapacityQty}'
                : '',
          );
  }

  @override
  void dispose() {
    _row.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_row.category == null || (_row.subCategory ?? '').trim().isEmpty) {
      setState(() => _error = 'Pick an item category and sub-category.');
      return;
    }
    for (final t in widget.taken) {
      if (supplierBusinessItemsOverlap(_row.item, (
        code: t.code,
        sub: t.sub,
        type: t.type,
        name: t.name,
      ))) {
        setState(
          () => _error =
              '${t.label} is already added in row ${t.row} — pick another '
              'sub-category or type.',
        );
        return;
      }
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final qty = int.tryParse(_row.capacity.text.trim()) ?? 0;
    final error = await widget.onSubmit(_row.toConfig(qty));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _sending = false;
      _error = error;
    });
  }

  Widget _labeled(String label, Widget field, {bool required = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: label,
              style: _labelStyle,
              children: [
                if (required)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: Colors.red),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          field,
        ],
      );

  Widget _dropdown({
    required String hint,
    required String? value,
    required List<String> options,
    required ValueChanged<String> onSelected,
    bool allowTyped = false,
  }) => FilterDropdownWidget(
    label: value ?? hint,
    options: options,
    onSelected: (v) {
      onSelected(v);
      setState(() => _error = null);
    },
    searchable: true,
    allowTyped: allowTyped,
    width: double.infinity,
    height: 44,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    backgroundColor: _fieldBackground,
    borderColor: _fieldBorder,
    labelStyle: value == null ? _hintStyle : _valueStyle,
  );

  @override
  Widget build(BuildContext context) {
    final row = _row;
    final named = supplierSectionIsNamed(row.category);
    final choices = supplierBusinessRowChoices(
      row,
      widget.taken,
      widget.masters,
      widget.usedNames,
    );
    final subOptions = choices.subCategories;
    Widget withTooltip(String tooltip, Widget field) =>
        tooltip.isEmpty ? field : Tooltip(message: tooltip, child: field);

    final category = _dropdown(
      hint: 'Select item category',
      value: row.category == null
          ? null
          : supplierItemCategoryLabel(row.category),
      options: supplierItemCategoryLabels,
      onSelected: (label) {
        final code = supplierItemCategoryCode(label);
        if (code == row.category) return;
        row
          ..category = code
          ..subCategory = null
          ..itemType = null
          ..keepUnitValidFor(code)
          ..picked();
      },
    );
    final subCategory = withTooltip(
      choices.subCategoryTooltip,
      _dropdown(
        hint: row.category == null
            ? 'Select item category first'
            : named
            ? 'Select or type item name'
            : subOptions.isEmpty
            ? 'No sub-categories left'
            : 'Select item sub-category',
        value: row.subCategory,
        options: subOptions,
        allowTyped: named,
        onSelected: (value) {
          if (value == row.subCategory) return;
          row
            ..subCategory = value
            ..itemType = null
            ..picked();
        },
      ),
    );
    final itemType = withTooltip(
      choices.typeTooltip,
      _dropdown(
        hint: choices.typeHint,
        value: choices.typeValue,
        options: choices.types,
        onSelected: (value) {
          row
            ..itemType = value == supplierAnyItemType ? null : value
            ..picked();
        },
      ),
    );
    final capacity = SizedBox(
      height: 44,
      child: TextField(
        controller: row.capacity,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: _valueStyle,
        decoration: InputDecoration(
          hintText: 'Enter your capacity',
          hintStyle: _hintStyle,
          filled: true,
          fillColor: _fieldBackground,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _fieldBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _fieldBorder),
          ),
        ),
      ),
    );
    final unit = _dropdown(
      hint: 'Select unit',
      value: row.unit,
      options: supplierUnitOptions(row.category),
      onSelected: (value) => row.unit = value,
    );

    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 16),
        Expanded(child: b),
      ],
    );

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: Color(0xFF2F2F2F),
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _sending
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              if (widget.note != null) ...[
                const SizedBox(height: 4),
                Text(
                  widget.note!,
                  style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              pair(
                _labeled('Item Category', category, required: true),
                _labeled('Item sub-category', subCategory, required: true),
              ),
              const SizedBox(height: 16),
              pair(
                _labeled('Item Type', itemType),
                _labeled('Monthly Capacity QTY', capacity),
              ),
              const SizedBox(height: 16),
              pair(_labeled('Unit', unit), const SizedBox.shrink()),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SecondaryButton(
                    label: 'Cancel',
                    outlined: true,
                    onPressed: _sending
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 12),
                  PrimaryButton(
                    label: _sending ? 'Sending...' : widget.submitLabel,
                    onPressed: _sending ? null : _submit,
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
