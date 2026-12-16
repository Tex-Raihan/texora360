import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/mock_materials_booking_detail.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/universal_table_widget.dart';

const List<String> _bookingMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatBookingNumber(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

String formatBookingDecimal(double value, int decimals) {
  final fixed = value.toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return parts.length > 1 ? '$whole.${parts[1]}' : whole;
}

String formatBookingDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_bookingMonths[d.month - 1]}, ${d.year}';

/// Shared top bar for Create Booking, Create Bulk Booking, and Booking Details.
class BookingTopBar extends StatelessWidget {
  final String title;
  final String? statusBadge;
  final String breadcrumbLabel;
  final bool showDraftActions;
  final VoidCallback onGeneratePdf;
  final VoidCallback? onSaveDraft;
  final VoidCallback? onSendToSupplier;

  const BookingTopBar({
    super.key,
    required this.title,
    this.statusBadge,
    this.breadcrumbLabel = 'Create Booking',
    this.showDraftActions = true,
    required this.onGeneratePdf,
    this.onSaveDraft,
    this.onSendToSupplier,
  });

  static const Color _badgeTeal = Color(0xFF0F9D8A);

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isDesktop = Responsive.isDesktop(context);
    final btnHeight = !isDesktop ? 36.0 : 42.0;
    final btnFontSize = !isDesktop ? 12.0 : 13.0;
    final radius = !isDesktop ? 4.0 : 6.0;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            HeaderTitle(title: title, selectable: true),
            if (statusBadge != null && statusBadge!.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _badgeTeal,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  statusBadge!,
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
        Breadcrumb(
          crumbs: ['Dashboard', 'Materials Booking', breadcrumbLabel],
          routes: const ['/dev/dashboard', '/dev/materials-booking'],
        ),
      ],
    );

    final actions = Wrap(
      alignment: isMobile ? WrapAlignment.start : WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: isMobile ? 8 : 10,
      runSpacing: 8,
      children: [
        _LightActionButton(
          label: 'Generate Booking PDF',
          icon: Icons.vertical_align_bottom_rounded,
          height: btnHeight,
          fontSize: btnFontSize,
          borderRadius: radius,
          onPressed: onGeneratePdf,
        ),
        if (showDraftActions) ...[
          _LightActionButton(
            label: 'Save Draft',
            icon: Icons.save_outlined,
            height: btnHeight,
            fontSize: btnFontSize,
            borderRadius: radius,
            onPressed: onSaveDraft ?? () {},
          ),
          PrimaryButton(
            label: 'Send to supplier',
            icon: Icons.send_outlined,
            iconLeading: true,
            backgroundColor: AppColors.textPrimary,
            height: btnHeight,
            borderRadius: radius,
            padding: EdgeInsets.symmetric(horizontal: !isDesktop ? 12 : 16),
            fontSize: btnFontSize,
            fontWeight: FontWeight.w500,
            iconSize: 14,
            expandForText: true,
            onPressed: onSendToSupplier ?? () {},
          ),
        ],
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 960) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [header, const SizedBox(height: 12), actions],
          );
        }
        return Row(
          children: [
            header,
            const SizedBox(width: 16),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: actions),
            ),
          ],
        );
      },
    );
  }
}

class _LightActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final double height;
  final double fontSize;
  final double borderRadius;
  final VoidCallback onPressed;

  const _LightActionButton({
    required this.label,
    required this.icon,
    required this.height,
    required this.fontSize,
    required this.borderRadius,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: const Color(0xFFF3F4F6),
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.border),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        ),
        icon: Icon(icon, size: 15, color: AppColors.textPrimary),
        label: Text(
          label,
          style: AppTextStyles.tableData.copyWith(
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class BookingWorkflowStepperCard extends StatelessWidget {
  final List<BookingWorkflowStep> steps;

  const BookingWorkflowStepperCard({super.key, required this.steps});

  static const Color _activeTeal = Color(0xFF0F9D8A);
  static const Color _inactiveBg = Color(0xFFE5E7EB);

  IconData _iconForIndex(int index) {
    switch (index) {
      case 0:
        return Icons.menu_book_outlined;
      case 1:
        return Icons.handshake_outlined;
      case 2:
        return Icons.description_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 20,
        vertical: isMobile ? 12 : 16,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minWidth = constraints.maxWidth < 720
              ? 720.0
              : constraints.maxWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: minWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: _activeTeal,
                          shape: BoxShape.circle,
                        ),
                      ),
                      for (int i = 0; i < steps.length; i++) ...[
                        Expanded(
                          child: Container(
                            height: 2,
                            color: (steps[i].isActive || steps[i].isCompleted)
                                ? _activeTeal
                                : AppColors.border,
                          ),
                        ),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: (steps[i].isActive || steps[i].isCompleted)
                                ? _activeTeal
                                : _inactiveBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _iconForIndex(i),
                            size: 17,
                            color: (steps[i].isActive || steps[i].isCompleted)
                                ? Colors.white
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                      Expanded(
                        child: Container(height: 2, color: AppColors.border),
                      ),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.border,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final step in steps)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  step.title,
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.tableData.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  step.actorName,
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.subText.copyWith(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  step.timestamp,
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.subText.copyWith(
                                    fontSize: 10,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
/// Equal-width column grid (Figma: 7 cols, 16 col gap, 16 row gap,
/// 2px side padding per cell, min row height 62).
/// Every row has exactly [columns] slots, so rows stay aligned.
class BookingFormGrid extends StatelessWidget {
  final List<Widget> children;
  final int columns;
  final double columnGap;
  final double rowGap;
  final double minRowHeight;

  const BookingFormGrid({
    super.key,
    required this.children,
    required this.columns,
    this.columnGap = 16,
    this.rowGap = 16,
    this.minRowHeight = 62,
  });

  /// One breakpoint ladder for every booking card.
  static int columnsForWidth(double width) {
    if (width >= 1200) return 7;
    if (width >= 800) return 4;
    if (width >= 520) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final end = i + columns > children.length ? children.length : i + columns;
      final slice = children.sublist(i, end);

      rows.add(
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minRowHeight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) SizedBox(width: columnGap),
                Expanded(
                  child: c < slice.length
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: slice[c],
                        )
                      : const SizedBox.shrink(), // empty slot keeps alignment
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) SizedBox(height: rowGap),
          rows[r],
        ],
      ],
    );
  }
}

const Color _kFieldBg = Color(0xFFF3F4F6);

/// 12px label; optional bold "(2)" style suffix, e.g. Supplier (2):
class BookingFieldLabel extends StatelessWidget {
  final String label;
  final String? suffix;
  const BookingFieldLabel({required this.label, this.suffix});

  @override
  Widget build(BuildContext context) {
    final base = AppTextStyles.subText.copyWith(
      fontSize: 12,
      height: 1.4,
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w400,
    );
    if (suffix == null) return Text(label, style: base);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: '$label '),
          TextSpan(
            text: suffix,
            style: base.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const TextSpan(text: ':'),
        ],
      ),
    );
  }
}

/// Labeled single-select dropdown (Figma: 36px, radius 4, padding 8, 1px border).
class BookingLabeledDropdown extends StatelessWidget {
  final String label;
  final String? labelSuffix; // pass label WITHOUT colon when using this
  final String value;
  final String placeholder;
  final List<String> options;
  final ValueChanged<String> onSelected;
  final bool highlighted; // kept for compatibility; Figma uses one fill

  const BookingLabeledDropdown({
    super.key,
    required this.label,
    this.labelSuffix,
    required this.value,
    required this.placeholder,
    required this.options,
    required this.onSelected,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final isEmpty = value.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        BookingFieldLabel(label: label, suffix: labelSuffix),
        const SizedBox(height: 6),
        FilterDropdownWidget(
          label: isEmpty ? placeholder : value,
          options: options,
          width: double.infinity,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: _kFieldBg,
          borderColor: AppColors.border,
          borderRadius: 4,
          labelStyle: AppTextStyles.tableData.copyWith(
            fontSize: 12,
            color: isEmpty ? AppColors.textSecondary : AppColors.textPrimary,
            fontWeight: FontWeight.w400,
          ),
          onSelected: onSelected,
        ),
      ],
    );
  }
}

/// Labeled date field (Figma: 36px, radius 4, padding 8, dark calendar icon).
class BookingLabeledDateField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const BookingLabeledDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isEmpty = value.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        BookingFieldLabel(label: label),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _kFieldBg,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isEmpty ? 'DD/MM/YY' : value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: 12,
                      color: isEmpty
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 14,
                  color: AppColors.textPrimary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


const Color _kBorder = Color(0x1A000000);
const Color _kHeaderBg = Color(0xFFF9FAFB);
const Color _kTotalBg = Color(0xFFEAEAEA);
const Color _kCardShadow = Color(0x14000000);
const Color _kDeleteRed = Color(0xFFDC2626);
const double _kRowHeight = 44;

/// One column: [width] is the Figma width. It is also used as the flex value,
/// so the table scales proportionally when the card is wider than the minimum.
class _Col {
  final String id;
  final int width;
  const _Col(this.id, this.width);
}

/// Single source of truth for the columns. Used by the table, the total row and
/// the minimum width. Bulk gets 4 extra leading columns so no data is lost.
List<_Col> _breakdownSpec({required bool isBulk}) => [
  const _Col('sl', 48),
  if (isBulk) ...const [
    _Col('style', 120),
    _Col('cs', 120),
    _Col('usn', 120),
    _Col('item', 120),
  ],
  const _Col('po', 130),
  const _Col('color', 100),
  const _Col('size', 80),
  const _Col('order', 110),
  const _Col('consumption', 134),
  const _Col('wastage', 120),
  const _Col('required', 132),
  const _Col('booking', 136),
  const _Col('balance', 130),
  const _Col('unit', 110),
  const _Col('value', 104),
  const _Col('date', 142),
  const _Col('action', 80),
];

class BookingBreakdownSection extends StatefulWidget {
  final bool isBulk;
  final List<BookingBreakdownRow> rows;
  final VoidCallback onAddRow;
  final ValueChanged<int> onDuplicateRow;
  final ValueChanged<int> onDeleteRow;
  final VoidCallback onExport;
  final VoidCallback onChanged;

  const BookingBreakdownSection({
    super.key,
    required this.isBulk,
    required this.rows,
    required this.onAddRow,
    required this.onDuplicateRow,
    required this.onDeleteRow,
    required this.onExport,
    required this.onChanged,
  });

  @override
  State<BookingBreakdownSection> createState() =>
      _BookingBreakdownSectionState();
}

class _BookingBreakdownSectionState extends State<BookingBreakdownSection> {
  final ScrollController _hScrollController = ScrollController();

  @override
  void dispose() {
    _hScrollController.dispose();
    super.dispose();
  }

  Future<void> _pickRowDate(BookingBreakdownRow row) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      row.deliveryDate = formatBookingDate(picked);
      widget.onChanged();
    }
  }

  Widget _inlineDropdown({
    required String value,
    required String placeholder,
    required List<String> options,
    required ValueChanged<String> onSelected,
  }) {
    final isEmpty = value.trim().isEmpty;
    return FilterDropdownWidget(
      label: isEmpty ? placeholder : value,
      options: options,
      width: double.infinity,
      height: 30,
      padding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      borderRadius: 4,
      labelStyle: AppTextStyles.tableData.copyWith(
        fontSize: 12,
        color: isEmpty ? AppColors.textSecondary : AppColors.textPrimary,
        fontWeight: FontWeight.w400,
      ),
      onSelected: onSelected,
    );
  }

  List<UniversalListColumn<BookingBreakdownRow>> _columns(
    BuildContext context,
    List<_Col> spec,
  ) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    final f = {for (final c in spec) c.id: c.width};

    Widget plainText(String text) => Text(
      text,
      style: cellStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    UniversalListColumn<BookingBreakdownRow> dropdownCol({
      required String id,
      required String label,
      required String placeholder,
      required List<String> options,
      required String Function(BookingBreakdownRow r) get,
      required void Function(BookingBreakdownRow r, String v) set,
    }) {
      return UniversalListColumn<BookingBreakdownRow>(
        label: label,
        flex: f[id]!,
        hasFilter: true,
        valueOf: get,
        cellBuilder: (context, row) => _inlineDropdown(
          value: get(row),
          placeholder: placeholder,
          options: options,
          onSelected: (v) {
            set(row, v);
            widget.onChanged();
          },
        ),
      );
    }

    UniversalListColumn<BookingBreakdownRow> textCol({
      required String id,
      required String label,
      required String Function(BookingBreakdownRow r) valueOf,
      required String Function(BookingBreakdownRow r) display,
    }) {
      return UniversalListColumn<BookingBreakdownRow>(
        label: label,
        flex: f[id]!,
        hasFilter: true,
        valueOf: valueOf,
        cellBuilder: (context, row) => plainText(display(row)),
      );
    }

    String wastage(BookingBreakdownRow r) =>
        r.wastagePercent == r.wastagePercent.roundToDouble()
        ? r.wastagePercent.round().toString()
        : r.wastagePercent.toString();

    return [
      UniversalListColumn<BookingBreakdownRow>.serial(
        flex: f['sl']!,
        cell: (context, text) => Center(child: plainText(text)),
      ),
      if (widget.isBulk) ...[
        dropdownCol(
          id: 'style',
          label: 'Style',
          placeholder: 'Select Style',
          options: MockMaterialsBookingDetailData.styles,
          get: (r) => r.style,
          set: (r, v) => r.style = v,
        ),
        dropdownCol(
          id: 'cs',
          label: 'CS Number',
          placeholder: 'Select CS Number',
          options: MockMaterialsBookingDetailData.csNumbers,
          get: (r) => r.csNumber,
          set: (r, v) => r.csNumber = v,
        ),
        dropdownCol(
          id: 'usn',
          label: 'USN Number',
          placeholder: 'Select USN Number',
          options: MockMaterialsBookingDetailData.usns,
          get: (r) => r.usnNumber,
          set: (r, v) => r.usnNumber = v,
        ),
        dropdownCol(
          id: 'item',
          label: 'Item Name',
          placeholder: 'Select Item Name',
          options: MockMaterialsBookingDetailData.itemNames,
          get: (r) => r.itemName,
          set: (r, v) => r.itemName = v,
        ),
      ],
      dropdownCol(
        id: 'po',
        label: 'PO No.',
        placeholder: 'Select PO no.',
        options: MockMaterialsBookingDetailData.poNumbers,
        get: (r) => r.poNo,
        set: (r, v) => r.poNo = v,
      ),
      dropdownCol(
        id: 'color',
        label: 'Color',
        placeholder: 'All',
        options: MockMaterialsBookingDetailData.colors,
        get: (r) => r.color,
        set: (r, v) => r.color = v,
      ),
      dropdownCol(
        id: 'size',
        label: 'Size',
        placeholder: 'All',
        options: MockMaterialsBookingDetailData.sizes,
        get: (r) => r.size,
        set: (r, v) => r.size = v,
      ),
      textCol(
        id: 'order',
        label: 'Order Qty',
        valueOf: (r) => r.orderQty.toString(),
        display: (r) => '${formatBookingNumber(r.orderQty)} ${r.unit}',
      ),
      textCol(
        id: 'consumption',
        label: 'Consumption',
        valueOf: (r) =>
            r.consumption == 0 ? '0' : r.consumption.toStringAsFixed(4),
        display: (r) => r.consumption == 0
            ? '0 ${r.unit}'
            : '${formatBookingDecimal(r.consumption, 4)} ${r.unit}',
      ),
      textCol(
        id: 'wastage',
        label: 'Wastage %',
        valueOf: wastage,
        display: (r) => '${wastage(r)} %',
      ),
      textCol(
        id: 'required',
        label: 'Required Qty',
        valueOf: (r) => r.requiredQty.toString(),
        display: (r) => '${formatBookingNumber(r.requiredQty)} ${r.unit}',
      ),
      UniversalListColumn<BookingBreakdownRow>(
        label: 'Booking Qty',
        flex: f['booking']!,
        hasFilter: true,
        valueOf: (r) => r.bookingQty.toString(),
        cellBuilder: (context, row) => _BookingQtyBox(
          row: row,
          style: cellStyle,
          onChanged: widget.onChanged,
        ),
      ),
      textCol(
        id: 'balance',
        label: 'Balance QTY',
        valueOf: (r) => r.balanceQty.toString(),
        display: (r) => '${formatBookingNumber(r.balanceQty)} ${r.unit}',
      ),
      textCol(
        id: 'unit',
        label: 'Unit Price',
        valueOf: (r) => r.unitPrice == 0 ? '0' : r.unitPrice.toStringAsFixed(5),
        display: (r) =>
            r.unitPrice == 0 ? r'$ 0' : '\$ ${r.unitPrice.toStringAsFixed(5)}',
      ),
      textCol(
        id: 'value',
        label: 'Total Value',
        valueOf: (r) =>
            r.totalValue == 0 ? '0' : r.totalValue.toStringAsFixed(4),
        display: (r) => r.totalValue == 0
            ? r'$ 0'
            : '\$ ${formatBookingDecimal(r.totalValue, 4)}',
      ),
      UniversalListColumn<BookingBreakdownRow>(
        label: 'Delivery Date',
        flex: f['date']!,
        hasFilter: true,
        valueOf: (r) => r.deliveryDate,
        cellBuilder: (context, row) => _DeliveryDateBox(
          value: row.deliveryDate,
          style: cellStyle,
          onTap: () => _pickRowDate(row),
        ),
      ),
      UniversalListColumn<BookingBreakdownRow>(
        label: 'Action',
        flex: f['action']!,
        hasFilter: false,
        valueOf: (_) => '',
        cellBuilder: (context, row) {
          final index = widget.rows.indexOf(row);
          return _RowActions(
            onDuplicate: () => widget.onDuplicateRow(index),
            onDelete: () => widget.onDeleteRow(index),
          );
        },
      ),
    ];
  }


  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final spec = _breakdownSpec(isBulk: widget.isBulk);
    final minTableWidth = spec.fold<int>(0, (s, c) => s + c.width).toDouble();

    final rows = widget.rows;
    final totalOrderQty = rows.fold<int>(0, (s, r) => s + r.orderQty);
    final totalRequiredQty = rows.fold<int>(0, (s, r) => s + r.requiredQty);
    final totalBookingQty = rows.fold<int>(0, (s, r) => s + r.bookingQty);
    final totalBalanceQty = rows.fold<int>(0, (s, r) => s + r.balanceQty);
    final totalValue = rows.fold<double>(0, (s, r) => s + r.totalValue);

    return Container(
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(color: _kCardShadow, offset: Offset(0, 1), blurRadius: 4),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Booking Breakdown',
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: widget.onAddRow,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              _ExportButton(onPressed: widget.onExport),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: _kHeaderBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _kBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tableWidth = constraints.maxWidth > minTableWidth
                    ? constraints.maxWidth
                    : minTableWidth;
                return Scrollbar(
                  controller: _hScrollController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _hScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: tableWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UniversalTableWidget<BookingBreakdownRow>(
                            pageKey: widget.isBulk
                                ? 'bulk_booking_breakdown'
                                : 'create_booking_breakdown',
                            rows: rows,
                            allRows: rows,
                            rowHeight: _kRowHeight,
                            headerHeight: _kRowHeight,
                            columns: _columns(context, spec),
                          ),
                          _BreakdownTotalRow(
                            spec: spec,
                            totalOrderQty: totalOrderQty,
                            totalRequiredQty: totalRequiredQty,
                            totalBookingQty: totalBookingQty,
                            totalBalanceQty: totalBalanceQty,
                            totalValue: totalValue,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingQtyBox extends StatefulWidget {
  final BookingBreakdownRow row;
  final TextStyle style;
  final VoidCallback onChanged;

  const _BookingQtyBox({
    required this.row,
    required this.style,
    required this.onChanged,
  });

  @override
  State<_BookingQtyBox> createState() => _BookingQtyBoxState();
}

class _BookingQtyBoxState extends State<_BookingQtyBox> {
  late final TextEditingController _controller;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: formatBookingNumber(widget.row.bookingQty),
    );
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(covariant _BookingQtyBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A different row object landed in this slot (duplicate/delete): resync.
    if (!identical(oldWidget.row, widget.row)) {
      _controller.text = formatBookingNumber(widget.row.bookingQty);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  static const double _textDy = 0;

  @override
  Widget build(BuildContext context) {
    // Inter / 500 / 12px / line-height 120%
    final qtyStyle = widget.style.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 26,
            // Horizontal only. No `alignment` here: the TextField must receive
            // the full inner height so `expands` can fill it.
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: _focus.hasFocus ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Transform.translate(
              offset: const Offset(0, _textDy),
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                expands: true, // fill the whole box height ...
                maxLines: null, // ... required together with expands
                minLines: null,
                style: qtyStyle,
                cursorHeight: 14,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  isDense: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                ),
                onChanged: (val) {
                  widget.row.bookingQty =
                      int.tryParse(val.replaceAll(',', '')) ?? 0;
                  widget.onChanged();
                },
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              widget.row.unit,
              style: widget.style,
              maxLines: 1,
              overflow: TextOverflow.clip,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryDateBox extends StatelessWidget {
  final String value;
  final TextStyle style;
  final VoidCallback onTap;

  const _DeliveryDateBox({
    required this.value,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isEmpty = value.isEmpty;
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 110,
          height: 26,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  isEmpty ? 'dd/mm/yy' : value,
                  style: style.copyWith(
                    height: 1.0,
                    color: isEmpty
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.calendar_today_outlined,
                size: 12,
                color: AppColors.textPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowActions extends StatelessWidget {
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  const _RowActions({required this.onDuplicate, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          onTap: onDuplicate,
          borderRadius: BorderRadius.circular(4),
          child: const Icon(
            Icons.content_copy_outlined,
            size: 16,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          onTap: onDelete,
          borderRadius: BorderRadius.circular(4),
          child: const Icon(Icons.delete_outline, size: 17, color: _kDeleteRed),
        ),
      ],
    );
  }
}

class _ExportButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _ExportButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 33,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(88, 33),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9.5),
          backgroundColor: const Color(0xFFF3F4F6),
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        icon: const Icon(Icons.vertical_align_bottom_rounded, size: 14),
        label: Text(
          'Export',
          style: AppTextStyles.tableData.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _BreakdownTotalRow extends StatelessWidget {
  final List<_Col> spec;
  final int totalOrderQty;
  final int totalRequiredQty;
  final int totalBookingQty;
  final int totalBalanceQty;
  final double totalValue;

  const _BreakdownTotalRow({
    required this.spec,
    required this.totalOrderQty,
    required this.totalRequiredQty,
    required this.totalBookingQty,
    required this.totalBalanceQty,
    required this.totalValue,
  });

  @override
  Widget build(BuildContext context) {
    final style = Responsive.tableRowText(
      context,
      AppTextStyles.tableData,
    ).copyWith(fontWeight: FontWeight.w600);

    // "Total" label spans every column up to and including PO No.
    final poIndex = spec.indexWhere((c) => c.id == 'po');
    final labelFlex = spec
        .take(poIndex + 1)
        .fold<int>(0, (s, c) => s + c.width);
    final rest = spec.skip(poIndex + 1);

    String? valueFor(String id) {
      switch (id) {
        case 'order':
          return '${formatBookingNumber(totalOrderQty)} PCs';
        case 'required':
          return '${formatBookingNumber(totalRequiredQty)} PCs';
        case 'booking':
          return formatBookingNumber(totalBookingQty);
        case 'balance':
          return formatBookingNumber(totalBalanceQty);
        case 'value':
          return totalValue == 0
              ? r'$ 0'
              : '\$${formatBookingDecimal(totalValue, 4)}';
        default:
          return null;
      }
    }

    return Container(
      height: _kRowHeight,
      decoration: const BoxDecoration(color: _kTotalBg),
      child: Row(
        children: [
          Expanded(
            flex: labelFlex,
            child: Container(
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                border: Border(right: BorderSide(color: _kBorder)),
              ),
              child: Text('Total', style: style),
            ),
          ),
          for (final c in rest)
            Expanded(
              flex: c.width,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: valueFor(c.id) == null
                      ? const SizedBox.shrink()
                      : Text(
                          valueFor(c.id)!,
                          style: c.id == 'value'
                              ? style.copyWith(color: AppColors.primary)
                              : style,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
