import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../model/materials_booking/materials_booking_model.dart';
import '../../../services/fetchapi.dart';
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

/// [value] with thousands separators and up to [decimals] decimals, without
/// trailing zeros ("1,250.5").
String formatBookingQty(double value, {int decimals = 2}) {
  final parts = value.toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final fraction = parts.length > 1
      ? parts[1].replaceFirst(RegExp(r'0+$'), '')
      : '';
  return fraction.isEmpty ? whole : '$whole.$fraction';
}

/// [value] in [currency] ("$ 1,250.5"; the code for anything but USD).
String formatBookingMoney(double value, String currency, {int decimals = 2}) {
  final sign = currency.isEmpty || currency == 'USD' ? r'$' : currency;
  return '$sign ${formatBookingQty(value, decimals: decimals)}';
}

/// What to tell the user when a booking call failed.
String bookingErrorText(Object error) => error is BuyerApiException
    ? error.message
    : 'Could not reach the server. Please try again.';

/// A backend2 date or timestamp as the pages show it, '' when not given.
String formatBookingApiDate(String raw) {
  final d = DateTime.tryParse(raw);
  return d == null ? '' : formatBookingDate(d.toLocal());
}

String formatBookingDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_bookingMonths[d.month - 1]}, ${d.year}';

/// Shared top bar for Create Booking, Create Bulk Booking, and Booking Details.
class BookingTopBar extends StatelessWidget {
  final String title;
  final String? statusBadge;
  final String breadcrumbLabel;

  /// Null hides the Send button (nothing left to book).
  final VoidCallback? onSendToSupplier;
  final bool sending;

  const BookingTopBar({
    super.key,
    required this.title,
    this.statusBadge,
    this.breadcrumbLabel = 'Create Booking',
    this.onSendToSupplier,
    this.sending = false,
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
        if (onSendToSupplier != null)
          PrimaryButton(
            label: sending ? 'Sending...' : 'Send to supplier',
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
            onPressed: sending ? null : onSendToSupplier,
          ),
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

class BookingWorkflowStep {
  final String title;
  final String actorName;
  final String timestamp;
  final bool isDone;

  const BookingWorkflowStep({
    required this.title,
    this.actorName = '',
    this.timestamp = '',
    this.isDone = false,
  });
}

/// The booking's stages. [item]'s latest booking marks "Submitted to
/// Supplier", the PI its supplier sent for it "PI Received", and Audit's and
/// the CEO's approval of that "PI Approval".
List<BookingWorkflowStep> bookingSteps([MaterialsBookingItem? item]) {
  final last = item == null || item.bookings.isEmpty
      ? null
      : item.bookings.last;
  // Without a booking, a PI may still have been entered for the line.
  final direct = last != null || item == null || item.directPis.isEmpty
      ? null
      : item.directPis.last;
  final piSubmittedAt = last?.piSubmittedAt ?? direct?.submittedAt ?? '';
  final piStatus = last?.piStatus ?? direct?.status ?? '';
  return [
    const BookingWorkflowStep(title: 'Draft', isDone: true),
    BookingWorkflowStep(
      title: 'Submitted to Supplier',
      actorName: last?.createdByName ?? '',
      timestamp: last == null ? '' : formatBookingApiDate(last.createdAt),
      isDone: last != null,
    ),
    BookingWorkflowStep(
      title: 'PI Received',
      actorName: last?.piNumber ?? direct?.piNumber ?? '',
      timestamp: piSubmittedAt.isEmpty
          ? ''
          : formatBookingApiDate(piSubmittedAt),
      isDone: piSubmittedAt.isNotEmpty,
    ),
    BookingWorkflowStep(
      title: 'PI Approval',
      actorName: piStatus,
      isDone: piStatus == 'Approved',
    ),
  ];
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
                            color: steps[i].isDone
                                ? _activeTeal
                                : AppColors.border,
                          ),
                        ),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: steps[i].isDone
                                ? _activeTeal
                                : _inactiveBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _iconForIndex(i),
                            size: 17,
                            color: steps[i].isDone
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
  const BookingFieldLabel({super.key, required this.label, this.suffix});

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
const Color _kTotalBg = Color(0xFFEAEAEA);
const double _kRowHeight = 44;

Color bookingStatusColor(String status) => switch (status) {
  MaterialsBookingStatus.waitingForBooking => const Color(0xFFD97706),
  MaterialsBookingStatus.waitingSupplier => const Color(0xFF6B7280),
  MaterialsBookingStatus.supplierRejected => const Color(0xFFDC2626),
  _ => const Color(0xFF0F766E),
};

/// A status with its dot, and its date (or reject reason) underneath.
class BookingStatusCell extends StatelessWidget {
  final String status;
  final String date;

  const BookingStatusCell({super.key, required this.status, this.date = ''});

  @override
  Widget build(BuildContext context) {
    final style = Responsive.tableRowText(context, AppTextStyles.tableData);
    final color = bookingStatusColor(status);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                status,
                style: style.copyWith(
                  color: color,
                  fontWeight: FontWeight.w500,
                  height: 1.15,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (date.isNotEmpty)
          Text(
            date,
            style: style.copyWith(
              fontSize: (style.fontSize ?? 12) - 1,
              color: AppColors.textSecondary,
              height: 1.15,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}

/// The white card every booking section sits in.
class BookingCard extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;

  const BookingCard({
    super.key,
    required this.title,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(Responsive.isMobile(context) ? 12 : 16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              title,
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: 16,
                height: 1.2,
                fontWeight: FontWeight.w500,
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

/// Payment term, delivery and transport fields, shared by the single and
/// the bulk booking page.
class BookingTermsFields extends StatelessWidget {
  final MaterialsBookingTerms terms;
  final List<String> locations;
  final ValueChanged<MaterialsBookingTerms> onChanged;

  /// Cells placed before these, in the same grid (the supplier dropdown).
  final List<Widget> leading;

  const BookingTermsFields({
    super.key,
    required this.terms,
    required this.locations,
    required this.onChanged,
    this.leading = const [],
  });

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: terms.deliveryDate ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 5),
    );
    if (picked != null && context.mounted) {
      onChanged(terms.copyWith(deliveryDate: picked));
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => BookingFormGrid(
      columns: BookingFormGrid.columnsForWidth(constraints.maxWidth),
      children: [
        ...leading,
        BookingLabeledDropdown(
          label: 'Payment Term:',
          value: terms.paymentTerm,
          placeholder: 'Select payment term',
          options: MaterialsBookingTerms.paymentTerms,
          onSelected: (v) => onChanged(terms.copyWith(paymentTerm: v)),
        ),
        BookingLabeledDropdown(
          label: 'Delivery Location:',
          value: terms.deliveryLocation,
          placeholder: 'Select location',
          options: locations,
          onSelected: (v) => onChanged(terms.copyWith(deliveryLocation: v)),
        ),
        BookingLabeledDropdown(
          label: 'Partial Delivery:',
          value: terms.partialDelivery,
          placeholder: 'Select option',
          options: MaterialsBookingTerms.partialDeliveries,
          onSelected: (v) => onChanged(terms.copyWith(partialDelivery: v)),
        ),
        BookingLabeledDateField(
          label: 'Delivery date:',
          value: terms.deliveryDate == null
              ? ''
              : formatBookingDate(terms.deliveryDate!),
          onTap: () => _pickDate(context),
        ),
        BookingLabeledDropdown(
          label: 'Transport Mode:',
          value: terms.transportMode,
          placeholder: 'Select transport mode',
          options: MaterialsBookingTerms.transportModes,
          onSelected: (v) => onChanged(terms.copyWith(transportMode: v)),
        ),
      ],
    ),
  );
}

/// The company short names deliveries go to. A booking can be made without
/// one, so a failed load only leaves the dropdown empty.
Future<List<String>> fetchBookingLocations(FetchApi api) async {
  try {
    final names = {
      for (final f in await api.fetchFactories())
        f.shortName.trim().isEmpty ? f.fullName.trim() : f.shortName.trim(),
    }..remove('');
    return names.toList()..sort();
  } catch (_) {
    return const [];
  }
}

/// One line being booked: how much of [item] goes to [supplier].
class BookingLine {
  final MaterialsBookingItem item;
  final MaterialsBookingSupplier supplier;
  double qty;

  /// Bulk booking: only ticked lines are sent.
  bool selected = false;

  BookingLine({required this.item, required this.supplier})
    : qty = item.suggestedQty(supplier);

  double get balanceAfter {
    final left = item.balanceQty - qty;
    return left.abs() < 1e-4 ? 0 : left;
  }

  double get value => qty * supplier.approvedPrice;

  /// Why this line can't be sent, or null.
  String? get problem {
    if (qty <= 0) return 'Booking Qty must be more than 0';
    if (qty > item.balanceQty + 1e-6) {
      return 'Booking Qty is more than the balance '
          '(${formatBookingQty(item.balanceQty, decimals: 4)} ${item.unit})';
    }
    return null;
  }
}

/// Asks before booking: a booking can't be cancelled or edited afterwards.
Future<bool> confirmBooking(
  BuildContext context, {
  required String supplier,
  required List<BookingLine> lines,
}) async {
  final currencies = {for (final l in lines) l.item.currency};
  final value = lines.fold<double>(0, (s, l) => s + l.value);
  final total = currencies.length == 1
      ? ', total ${formatBookingMoney(value, currencies.first)}'
      : '';
  final what = lines.length == 1
      ? '${formatBookingQty(lines.first.qty, decimals: 4)} '
            '${lines.first.item.unit} of ${lines.first.item.itemName}'
      : '${lines.length} items';
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm booking'),
          content: Text(
            'Book $what with $supplier$total? '
            'A booking cannot be changed afterwards.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Book'),
            ),
          ],
        ),
      ) ??
      false;
}

/// Scrolls [child] sideways when the card is narrower than [minWidth].
class _WideTable extends StatefulWidget {
  final double minWidth;
  final Widget child;

  const _WideTable({required this.minWidth, required this.child});

  @override
  State<_WideTable> createState() => _WideTableState();
}

class _WideTableState extends State<_WideTable> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _kBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: LayoutBuilder(
      builder: (context, constraints) => Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: constraints.maxWidth > widget.minWidth
                ? constraints.maxWidth
                : widget.minWidth,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

/// The lines being booked, with an editable Booking Qty. Bulk adds a tick
/// box and the columns that tell one line from another.
class BookingBreakdownTable extends StatelessWidget {
  final bool isBulk;
  final List<BookingLine> lines;
  final VoidCallback onChanged;
  final bool enabled;

  const BookingBreakdownTable({
    super.key,
    required this.isBulk,
    required this.lines,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final style = Responsive.tableRowText(context, AppTextStyles.tableData);

    UniversalListColumn<BookingLine> text(
      String label,
      int flex,
      String Function(BookingLine l) value,
    ) => UniversalListColumn<BookingLine>(
      label: label,
      flex: flex,
      valueOf: value,
      cellBuilder: (context, line) => Text(
        value(line),
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    String qty(double v, BookingLine l) =>
        '${formatBookingQty(v)} ${l.item.unit}'.trim();

    return _WideTable(
      minWidth: isBulk ? 1640 : 1080,
      child: UniversalTableWidget<BookingLine>(
        pageKey: isBulk ? 'bulk_booking_breakdown' : 'create_booking_breakdown',
        rows: lines,
        rowHeight: _kRowHeight,
        headerHeight: _kRowHeight,
        emptyText: 'No items to book',
        columns: [
          UniversalListColumn<BookingLine>.serial(flex: 48),
          if (isBulk) ...[
            UniversalListColumn<BookingLine>(
              label: 'Book',
              flex: 60,
              valueOf: (l) => l.selected ? 'Yes' : 'No',
              cellBuilder: (context, line) => Checkbox(
                key: ValueKey('book-${line.item.itemId}'),
                value: line.selected,
                onChanged: enabled
                    ? (v) {
                        line.selected = v ?? false;
                        onChanged();
                      }
                    : null,
              ),
            ),
            text('Buyer', 120, (l) => l.item.buyer),
            text('Style', 110, (l) => l.item.style),
            text('CS Number', 110, (l) => l.item.csNumber),
            text('USN Number', 120, (l) => l.item.usn),
            text('Item Name', 160, (l) => l.item.itemName),
          ],
          text('Order Qty', 100, (l) => formatBookingQty(l.item.orderQty)),
          text(
            'Consumption',
            110,
            (l) => formatBookingQty(l.item.cadConsumption, decimals: 4),
          ),
          text(
            'Wastage %',
            100,
            (l) => '${formatBookingQty(l.item.cadWastage)} %',
          ),
          text('Required Qty', 120, (l) => qty(l.item.requiredQty, l)),
          text('Booked Qty', 110, (l) => qty(l.item.bookingQty, l)),
          UniversalListColumn<BookingLine>(
            label: 'Booking Qty',
            flex: 150,
            valueOf: (l) => '${l.qty}',
            cellBuilder: (context, line) => _BookingQtyBox(
              key: ValueKey(
                'qty-${line.item.itemId}-${line.supplier.supplierId}',
              ),
              line: line,
              enabled: enabled,
              style: style,
              onChanged: onChanged,
            ),
          ),
          text('Balance Qty', 110, (l) => qty(l.balanceAfter, l)),
          text(
            'Unit Price',
            100,
            (l) => formatBookingMoney(
              l.supplier.approvedPrice,
              l.item.currency,
              decimals: 4,
            ),
          ),
          text(
            'Total Value',
            120,
            (l) => formatBookingMoney(l.value, l.item.currency),
          ),
        ],
      ),
    );
  }
}

class _BookingQtyBox extends StatefulWidget {
  final BookingLine line;
  final bool enabled;
  final TextStyle style;
  final VoidCallback onChanged;

  const _BookingQtyBox({
    super.key,
    required this.line,
    required this.enabled,
    required this.style,
    required this.onChanged,
  });

  @override
  State<_BookingQtyBox> createState() => _BookingQtyBoxState();
}

class _BookingQtyBoxState extends State<_BookingQtyBox> {
  late final _controller = TextEditingController(text: _text(widget.line.qty));

  static String _text(double v) =>
      formatBookingQty(v, decimals: 4).replaceAll(',', '');

  @override
  void didUpdateWidget(covariant _BookingQtyBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another line landed in this slot (a new balance, a filter): resync.
    if (!identical(oldWidget.line, widget.line)) {
      _controller.text = _text(widget.line.qty);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = widget.line.problem;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(
        color: problem == null ? AppColors.border : const Color(0xFFDC2626),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: problem ?? '',
            child: SizedBox(
              height: 30,
              child: TextField(
                controller: _controller,
                enabled: widget.enabled,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d*\.?\d{0,4}'),
                  ),
                ],
                style: widget.style.copyWith(fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  border: border,
                  enabledBorder: border,
                ),
                onChanged: (v) {
                  widget.line.qty = double.tryParse(v) ?? 0;
                  widget.onChanged();
                },
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(widget.line.item.unit, style: widget.style, maxLines: 1),
      ],
    );
  }
}

/// Every booking made against [item], with the total of those the supplier
/// has not rejected.
class BookingEntriesTable extends StatelessWidget {
  final MaterialsBookingItem item;

  const BookingEntriesTable({super.key, required this.item});

  static const _flex = [4, 8, 12, 8, 7, 8, 9, 8, 11];

  @override
  Widget build(BuildContext context) {
    final style = Responsive.tableRowText(context, AppTextStyles.tableData);
    final bold = style.copyWith(fontWeight: FontWeight.w600);
    final active = item.bookings.where((b) => !b.isRejected);
    final qty = active.fold<double>(0, (s, b) => s + b.qty);
    final value = active.fold<double>(0, (s, b) => s + b.value);

    UniversalListColumn<MaterialsBookingEntry> text(
      String label,
      int flex,
      String Function(MaterialsBookingEntry b) valueOf,
    ) => UniversalListColumn<MaterialsBookingEntry>(
      label: label,
      flex: flex,
      valueOf: valueOf,
      cellBuilder: (context, b) => Text(
        valueOf(b).isEmpty ? '-' : valueOf(b),
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    Widget total(int flex, String label) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(label, style: bold, maxLines: 1),
      ),
    );

    return _WideTable(
      minWidth: 940,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UniversalTableWidget<MaterialsBookingEntry>(
            pageKey: 'materials_booking_entries',
            rows: item.bookings,
            rowHeight: _kRowHeight,
            headerHeight: _kRowHeight,
            emptyText: 'No bookings yet',
            columns: [
              UniversalListColumn<MaterialsBookingEntry>.serial(flex: _flex[0]),
              text('Booking ID', _flex[1], (b) => b.bookingNo),
              text('Supplier Name', _flex[2], (b) => b.supplierName),
              text(
                'Booking QTY',
                _flex[3],
                (b) => '${formatBookingQty(b.qty)} ${b.unit}'.trim(),
              ),
              text(
                'Unit Price',
                _flex[4],
                (b) => formatBookingMoney(b.unitPrice, b.currency, decimals: 4),
              ),
              text(
                'Total Value',
                _flex[5],
                (b) => formatBookingMoney(b.value, b.currency),
              ),
              text(
                'Delivery Date',
                _flex[6],
                (b) => formatBookingApiDate(b.deliveryDate),
              ),
              text('Location', _flex[7], (b) => b.deliveryLocation),
              UniversalListColumn<MaterialsBookingEntry>(
                label: 'Status',
                flex: _flex[8],
                valueOf: (b) => b.statusLabel,
                cellBuilder: (context, b) => Tooltip(
                  message: b.rejectReason,
                  child: BookingStatusCell(
                    status: b.statusLabel,
                    date: b.rejectReason,
                  ),
                ),
              ),
            ],
          ),
          Container(
            height: _kRowHeight,
            color: _kTotalBg,
            child: Row(
              children: [
                total(_flex[0] + _flex[1] + _flex[2], 'Total'),
                total(_flex[3], '${formatBookingQty(qty)} ${item.unit}'.trim()),
                total(_flex[4], ''),
                total(_flex[5], formatBookingMoney(value, item.currency)),
                total(_flex[6] + _flex[7] + _flex[8], ''),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A page's content while it loads, or why it couldn't with a Retry.
class BookingLoadState extends StatelessWidget {
  final Object? error;
  final VoidCallback onRetry;

  const BookingLoadState({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(48),
    child: Center(
      child: error == null
          ? const CircularProgressIndicator()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(bookingErrorText(error!), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
    ),
  );
}

/// Supplier id → what the dropdown shows: the name, with the id added when
/// two suppliers share one.
Map<int, String> bookingSupplierLabels(Map<int, String> names) {
  final count = <String, int>{};
  for (final name in names.values) {
    count[name] = (count[name] ?? 0) + 1;
  }
  return {
    for (final e in names.entries)
      e.key: count[e.value]! > 1 ? '${e.value} (#${e.key})' : e.value,
  };
}
