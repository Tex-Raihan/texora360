import 'package:flutter/material.dart';

import '../../../../model/consumption_control/fabric_review_details_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/input_form_fields.dart';

/// "Final Consumption": the approved consumption, wastage, shrinkage and a
/// comment. Holds what is typed; nothing is saved yet.
class FinalConsumptionCard extends StatefulWidget {
  final BoxDecoration decoration;

  /// The submit page's view: the submitted values, read-only.
  final bool submitted;
  final FabricFinalConsumption value;

  const FinalConsumptionCard({
    super.key,
    required this.decoration,
    this.submitted = false,
    this.value = const FabricFinalConsumption(),
  });

  @override
  FinalConsumptionCardState createState() => FinalConsumptionCardState();
}

class FinalConsumptionCardState extends State<FinalConsumptionCard> {
  static const _units = ['YRD', 'MTR', 'KG'];

  final _consumption = TextEditingController();
  final _wastage = TextEditingController();
  final _shrinkLength = TextEditingController();
  final _shrinkWidth = TextEditingController();
  final _comments = TextEditingController();
  late String _unit;

  @override
  void initState() {
    super.initState();
    if (widget.submitted) {
      _consumption.text = _numberText(widget.value.approvedConsumption);
      _wastage.text = _numberText(widget.value.wastage);
      _shrinkLength.text = _numberText(widget.value.shrinkageLength);
      _shrinkWidth.text = _numberText(widget.value.shrinkageWidth);
      _comments.text = widget.value.comments;
    }
    _unit = widget.submitted && _units.contains(widget.value.unit)
        ? widget.value.unit
        : _units.first;
  }

  String _numberText(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : value.toString();

  Map<String, dynamic> get submissionValues {
    double readNumber(String label, TextEditingController controller) {
      final parsed = double.tryParse(controller.text.trim());
      if (parsed == null || !parsed.isFinite) {
        throw FormatException('$label must be a valid number.');
      }
      return parsed;
    }

    final approved = readNumber('Approved Consumption', _consumption);
    final wastage = readNumber('Wastage %', _wastage);
    final length = readNumber('Shrinkage Length %', _shrinkLength);
    final width = readNumber('Shrinkage Width %', _shrinkWidth);
    if (approved < 0) {
      throw const FormatException('Approved Consumption cannot be negative.');
    }
    for (final entry in {
      'Wastage %': wastage,
      'Shrinkage Length %': length,
      'Shrinkage Width %': width,
    }.entries) {
      if (entry.value < 0 || entry.value > 100) {
        throw FormatException('${entry.key} must be between 0 and 100.');
      }
    }
    if (_comments.text.runes.length > 2000) {
      throw const FormatException('Comments must be at most 2000 characters.');
    }
    return {
      'approvedConsumption': approved,
      'unit': _unit,
      'wastage': wastage,
      'shrinkageLength': length,
      'shrinkageWidth': width,
      'comments': _comments.text.trim(),
    };
  }

  @override
  void dispose() {
    _consumption.dispose();
    _wastage.dispose();
    _shrinkLength.dispose();
    _shrinkWidth.dispose();
    _comments.dispose();
    super.dispose();
  }

  /// A labelled box. Drawn here rather than with LabeledTextField, which
  /// forces its hint to 10px on laptops.
  Widget _field(
    String label,
    TextEditingController controller, {
    String hint = 'Enter here...',
    Widget? suffix,
    bool multiline = false,
    // Takes the height left in the card instead of a fixed one.
    bool fill = false,
  }) {
    final laptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final box = Container(
      height: fill ? null : (multiline ? 110 : 40),
      decoration: BoxDecoration(
        color: AppColors.dropdownBg,
        borderRadius: BorderRadius.circular(6),
        border: widget.submitted
            ? null
            : Border.all(color: AppColors.inputFieldBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              readOnly: widget.submitted,
              // The number fields take digits and one decimal point.
              inputFormatters: multiline ? null : decimalInputFormatters,
              keyboardType: multiline
                  ? TextInputType.multiline
                  : const TextInputType.numberWithOptions(decimal: true),
              maxLines: multiline ? null : 1,
              expands: multiline,
              textAlignVertical: multiline
                  ? TextAlignVertical.top
                  : TextAlignVertical.center,
              cursorColor: AppColors.primary,
              style: AppTextStyles.selectionCardTitle.copyWith(
                fontSize: laptop ? 11 : 14,
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                hintText: hint,
                hintStyle: AppTextStyles.selectionCardSubtitle,
              ),
            ),
          ),
          if (suffix != null)
            Padding(padding: const EdgeInsets.only(right: 4), child: suffix),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.selectionCardTitle.copyWith(
            fontSize: laptop ? 12 : 14,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        if (fill) Expanded(child: box) else box,
      ],
    );
  }

  Widget _pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 12),
      Expanded(child: right),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: widget.decoration,
      padding: const EdgeInsets.all(16),
      // Side by side the card has a set height, and the comments box takes
      // what is left, ending 16 above the bottom. Stacked, it is 110 high.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fill = constraints.hasBoundedHeight;
          final comments = _field(
            'Comments (visible to merchant, procurement and audit)',
            _comments,
            hint: 'Your Text Here...',
            multiline: true,
            fill: fill,
          );
          return Column(
            mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Final Consumption',
                style: AppTextStyles.statCardValueMedium.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              _pair(
                _field(
                  'Approved Consumption',
                  _consumption,
                  // A 59 x 26 white pill with a soft shadow.
                  // Submitted: the unit as plain text, it can no longer change.
                  suffix: widget.submitted
                      ? Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(_unit, style: AppTextStyles.tableData),
                        )
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: const [
                              BoxShadow(
                                color: AppColors.timelineIconShadow,
                                offset: Offset(0, 1),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: FilterDropdownWidget(
                            label: _unit,
                            options: _units,
                            onSelected: (unit) => setState(() => _unit = unit),
                            width: 59,
                            height: 26,
                            menuWidth: 90,
                            // 7 + the dropdown's 1px (clear) border = 8. The 26
                            // height leaves the 6 above and below the content.
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            trailingGap: 4,
                            trailingIconWidth: 12,
                            trailingIconHeight: 12,
                            backgroundColor: AppColors.surface,
                            borderColor: Colors.transparent,
                            borderRadius: 999,
                            labelStyle: AppTextStyles.tableData,
                          ),
                        ),
                ),
                _field('Wastage %', _wastage),
              ),
              const SizedBox(height: 12),
              _pair(
                _field('Shrinkage Length %', _shrinkLength),
                _field('Shrinkage Width %', _shrinkWidth),
              ),
              const SizedBox(height: 12),
              if (fill) Expanded(child: comments) else comments,
            ],
          );
        },
      ),
    );
  }
}
