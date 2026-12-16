import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Reusable multi-select form dropdown with a popover panel matching the
/// `Select all - Clear`, `Total, N`, rounded `search by value`, checkbox list,
/// and `Clear` / `Apply` footer design.
///
/// Any module can use this widget directly by passing [options],
/// [selectedValues], and [onApply].
class MultiSelectPopoverDropdown extends StatefulWidget {
  final String? label;
  final String placeholder;
  final List<String> options;
  final List<String> selectedValues;
  final ValueChanged<List<String>> onApply;
  final String searchHint;
  final double height;
  final double? width;
  final double borderRadius;
  final Color backgroundColor;
  final Color borderColor;
  final TextStyle? labelStyle;
  final TextStyle? fieldTextStyle;
  final double iconSize;

  const MultiSelectPopoverDropdown({
    super.key,
    this.label,
    this.placeholder = 'Select options',
    required this.options,
    required this.selectedValues,
    required this.onApply,
    this.searchHint = 'search by value',
    this.height = 36,
    this.width,
    this.borderRadius = 4,
    this.backgroundColor = const Color(0xFFF3F4F6),
    this.borderColor = AppColors.border,
    this.labelStyle,
    this.fieldTextStyle,
    this.iconSize = 18,
  });

  @override
  State<MultiSelectPopoverDropdown> createState() =>
      _MultiSelectPopoverDropdownState();
}

class _MultiSelectPopoverDropdownState
    extends State<MultiSelectPopoverDropdown> {
  Future<void> _openPopup() async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;

    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    final popupWidth = box.size.width.clamp(240.0, 300.0);
    final maxLeft = (overlay.size.width - popupWidth - 12).clamp(
      8.0,
      double.infinity,
    );
    final left = origin.dx.clamp(8.0, maxLeft);

    final below = overlay.size.height - origin.dy - box.size.height - 12;
    final above = origin.dy - 12;
    final openBelow = below >= 260 || below >= above;
    const desiredHeight = 380.0;
    final popupHeight = (openBelow ? below : above).clamp(180.0, desiredHeight);
    final top = openBelow
        ? (origin.dy + box.size.height + 4)
            .clamp(8.0, overlay.size.height - popupHeight - 8)
        : (origin.dy - popupHeight - 4).clamp(8.0, overlay.size.height);

    final result = await showGeneralDialog<List<String>>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      transitionBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (_, _, _) => Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: popupWidth,
            height: popupHeight,
            child: _MultiSelectPopoverPanel(
              options: widget.options,
              initialSelected: widget.selectedValues,
              searchHint: widget.searchHint,
            ),
          ),
        ],
      ),
    );

    if (result != null) {
      widget.onApply(result);
    }
  }

  String get _displayText {
    if (widget.selectedValues.isEmpty) return widget.placeholder;
    if (widget.selectedValues.length == 1) return widget.selectedValues.first;
    return 'Total Select: ${widget.selectedValues.length}';
  }

  @override
  Widget build(BuildContext context) {
    final isEmpty = widget.selectedValues.isEmpty;
    final isMultiSelected = widget.selectedValues.length > 1;
    final field = InkWell(
      onTap: _openPopup,
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: Container(
        width: widget.width,
        height: widget.height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: widget.backgroundColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(color: widget.borderColor),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                _displayText,
                style: (widget.fieldTextStyle ?? AppTextStyles.tableData).copyWith(
                  fontSize: 12,
                  color: isEmpty
                      ? AppColors.textSecondary
                      : isMultiSelected
                          ? AppColors.primary
                          : AppColors.textPrimary,
                  fontWeight:
                      isMultiSelected ? FontWeight.w500 : FontWeight.w400,
                  decoration:
                      isMultiSelected ? TextDecoration.underline : null,
                  decorationColor: AppColors.primary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: widget.iconSize,
              color: AppColors.textPrimary,
            ),
          ],
        ),
      ),
    );

    if (widget.label == null || widget.label!.isEmpty) return field;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label!,
          style: widget.labelStyle ??
              AppTextStyles.subText.copyWith(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
        ),
        const SizedBox(height: 6),
        field,
      ],
    );
  }
}

class _MultiSelectPopoverPanel extends StatefulWidget {
  final List<String> options;
  final List<String> initialSelected;
  final String searchHint;

  const _MultiSelectPopoverPanel({
    required this.options,
    required this.initialSelected,
    required this.searchHint,
  });

  @override
  State<_MultiSelectPopoverPanel> createState() =>
      _MultiSelectPopoverPanelState();
}

class _MultiSelectPopoverPanelState extends State<_MultiSelectPopoverPanel> {
  final TextEditingController _searchController = TextEditingController();
  late final Set<String> _picked = Set<String>.from(widget.initialSelected);
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> get _filtered {
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) return widget.options;
    return widget.options
        .where((o) => o.toLowerCase().contains(needle))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filtered;
    final linkStyle = AppTextStyles.subText.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppColors.primary,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    );

    return Material(
      color: AppColors.surface,
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                InkWell(
                  onTap: () => setState(() => _picked.addAll(visible)),
                  child: Text('Select all', style: linkStyle),
                ),
                Text(
                  '  -  ',
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 12,
                    color: AppColors.primary,
                  ),
                ),
                InkWell(
                  onTap: () => setState(_picked.clear),
                  child: Text('Clear', style: linkStyle),
                ),
                const Spacer(),
                Text(
                  'Total, ${visible.length}',
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: TextField(
                controller: _searchController,
                autofocus: true,
                style: AppTextStyles.tableData.copyWith(fontSize: 12),
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  hintStyle: AppTextStyles.subText.copyWith(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 17,
                    color: AppColors.textSecondary,
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 34),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: AppColors.primary),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(
                        'No matches',
                        style: AppTextStyles.subText.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : Scrollbar(
                      thumbVisibility: true,
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final option = visible[index];
                          final checked = _picked.contains(option);
                          return InkWell(
                            onTap: () => setState(() {
                              if (!checked) {
                                _picked.add(option);
                              } else {
                                _picked.remove(option);
                              }
                            }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 2,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: checked
                                          ? AppColors.primary
                                          : const Color(0xFFD1D5DB),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: checked
                                        ? const Icon(
                                            Icons.check,
                                            size: 14,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      option,
                                      style: AppTextStyles.tableData.copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: OutlinedButton(
                      onPressed: () => setState(_picked.clear),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: const Text(
                        'Clear',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: ElevatedButton(
                      onPressed: () =>
                          Navigator.of(context).pop(_picked.toList()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
