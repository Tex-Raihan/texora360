import 'package:flutter/material.dart';

import '../../../data/mock_materials_booking_detail.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import 'booking_workflow_widgets.dart';

/// Create Booking page opened when clicking a row/CS Number on Materials Booking.
class CreateBookingPage extends StatefulWidget {
  final String csNumber;
  final String? usn;

  const CreateBookingPage({
    super.key,
    required this.csNumber,
    this.usn,
  });

  @override
  State<CreateBookingPage> createState() => _CreateBookingPageState();
}

class _CreateBookingPageState extends State<CreateBookingPage> {
  late MaterialsBookingDetail _detail;
  late String _supplier;
  late String _paymentTerm;
  late String _deliveryLocation;
  late String _partialDelivery;
  late String _deliveryDate;
  late String _transportMode;
  late List<BookingBreakdownRow> _rows;

  @override
  void initState() {
    super.initState();
    _initFromWidget();
  }

  @override
  void didUpdateWidget(covariant CreateBookingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.csNumber != widget.csNumber || oldWidget.usn != widget.usn) {
      _initFromWidget();
    }
  }

  void _initFromWidget() {
    _detail = MockMaterialsBookingDetailData.forCsNumber(
      widget.csNumber,
      usn: widget.usn,
    );
    _supplier = _detail.supplier;
    _paymentTerm = _detail.paymentTerm;
    _deliveryLocation = _detail.deliveryLocation;
    _partialDelivery = _detail.partialDelivery;
    _deliveryDate = _detail.deliveryDate;
    _transportMode = _detail.transportMode;
    _rows = _detail.breakdownRows.map((r) => r.copy()).toList();
  }

  Future<void> _pickHeaderDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2026, 12, 15),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() => _deliveryDate = formatBookingDate(picked));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: Responsive.pagePadding(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BookingTopBar(
                    title: _detail.isBooked
                        ? 'Booking Details'
                        : 'Create Booking',
                    statusBadge: _detail.isBooked ? 'Booked' : null,
                    breadcrumbLabel: _detail.isBooked
                        ? 'Booking Details'
                        : 'Create Booking',
                    showDraftActions: !_detail.isBooked,
                    onGeneratePdf: () => _showMessage(
                      'Booking PDF generated for ${_detail.csNumber}',
                    ),
                    onSaveDraft: () =>
                        _showMessage('Draft saved for ${_detail.csNumber}'),
                    onSendToSupplier: () =>
                        _showMessage('Booking sent to $_supplier'),
                  ),
                  SizedBox(height: isMobile ? 12 : 16),
                  BookingWorkflowStepperCard(steps: _detail.steps),
                  SizedBox(height: isMobile ? 12 : 16),
                  _SingleBookingInformationCard(
                    detail: _detail,
                    supplier: _supplier,
                    paymentTerm: _paymentTerm,
                    deliveryLocation: _deliveryLocation,
                    partialDelivery: _partialDelivery,
                    deliveryDate: _deliveryDate,
                    transportMode: _transportMode,
                    onSupplierChanged: (v) => setState(() => _supplier = v),
                    onPaymentTermChanged: (v) =>
                        setState(() => _paymentTerm = v),
                    onDeliveryLocationChanged: (v) =>
                        setState(() => _deliveryLocation = v),
                    onPartialDeliveryChanged: (v) =>
                        setState(() => _partialDelivery = v),
                    onPickDeliveryDate: _pickHeaderDate,
                    onTransportModeChanged: (v) =>
                        setState(() => _transportMode = v),
                  ),
                  SizedBox(height: isMobile ? 12 : 16),
                  BookingBreakdownSection(
                    isBulk: false,
                    rows: _rows,
                    onAddRow: () => setState(() {
                      _rows.add(
                        BookingBreakdownRow(
                          style: _detail.styleNo,
                          csNumber: _detail.csNumber,
                          usnNumber: _detail.usn,
                          itemName: _detail.itemName,
                        ),
                      );
                    }),
                    onDuplicateRow: (index) => setState(() {
                      _rows.insert(index + 1, _rows[index].copy());
                    }),
                    onDeleteRow: (index) => setState(() {
                      if (_rows.length > 1) _rows.removeAt(index);
                    }),
                    onExport: () => _showMessage('Exporting breakdown...'),
                    onChanged: () => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SingleBookingInformationCard extends StatelessWidget {
  final MaterialsBookingDetail detail;
  final String supplier;
  final String paymentTerm;
  final String deliveryLocation;
  final String partialDelivery;
  final String deliveryDate;
  final String transportMode;
  final ValueChanged<String> onSupplierChanged;
  final ValueChanged<String> onPaymentTermChanged;
  final ValueChanged<String> onDeliveryLocationChanged;
  final ValueChanged<String> onPartialDeliveryChanged;
  final VoidCallback onPickDeliveryDate;
  final ValueChanged<String> onTransportModeChanged;

  const _SingleBookingInformationCard({
    required this.detail,
    required this.supplier,
    required this.paymentTerm,
    required this.deliveryLocation,
    required this.partialDelivery,
    required this.deliveryDate,
    required this.transportMode,
    required this.onSupplierChanged,
    required this.onPaymentTermChanged,
    required this.onDeliveryLocationChanged,
    required this.onPartialDeliveryChanged,
    required this.onPickDeliveryDate,
    required this.onTransportModeChanged,
  });

    @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final showBookingId = detail.isBooked &&
        detail.bookingId != null &&
        detail.bookingId!.isNotEmpty &&
        detail.bookingId != '-';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showBookingId)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(
                  'Booking ID:',
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontSize: 16,
                    height: 1.2,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  detail.bookingId!,
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontSize: 16,
                    height: 1.2,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.primary,
                  ),
                ),
              ],
            )
          else
            Text(
              'Booking Information',
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: 16,
                height: 1.2,
                fontWeight: FontWeight.w500,
              ),
            ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = BookingFormGrid.columnsForWidth(constraints.maxWidth);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Row 1: read-only
                  BookingFormGrid(
                    columns: cols,
                    children: [
                      _ReadOnlyInfoCell(label: 'Buyer:', value: detail.buyer),
                      _ReadOnlyInfoCell(label: 'Style No:', value: detail.styleNo),
                      _ReadOnlyInfoCell(
                        label: 'CS Number:',
                        value: detail.csNumber,
                        isLink: true,
                      ),
                      _ReadOnlyInfoCell(
                        label: 'USN:',
                        value: detail.usn,
                        isLink: true,
                      ),
                      _ReadOnlyInfoCell(label: 'Category:', value: detail.category),
                      _ReadOnlyInfoCell(label: 'Item Name:', value: detail.itemName),
                      _ReadOnlyInfoCell(
                        label: 'Item Description:',
                        value: detail.itemDescription,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Row 2: editable (same column grid, 7th slot stays empty)
                  BookingFormGrid(
                    columns: cols,
                    children: [
                      BookingLabeledDropdown(
                        label: 'Supplier',
                        labelSuffix: '(2)',
                        value: supplier,
                        placeholder: 'Select supplier',
                        options: MockMaterialsBookingDetailData.suppliers,
                        onSelected: onSupplierChanged,
                      ),
                      BookingLabeledDropdown(
                        label: 'Payment Term:',
                        value: paymentTerm,
                        placeholder: 'Select payment term',
                        options: MockMaterialsBookingDetailData.paymentTerms,
                        onSelected: onPaymentTermChanged,
                      ),
                      BookingLabeledDropdown(
                        label: 'Delivery Location:',
                        value: deliveryLocation,
                        placeholder: 'Select location',
                        options: MockMaterialsBookingDetailData.deliveryLocations,
                        onSelected: onDeliveryLocationChanged,
                      ),
                      BookingLabeledDropdown(
                        label: 'Partial Delivery:',
                        value: partialDelivery,
                        placeholder: 'Select option',
                        options: MockMaterialsBookingDetailData.partialDeliveries,
                        onSelected: onPartialDeliveryChanged,
                      ),
                      BookingLabeledDateField(
                        label: 'Delivery date:',
                        value: deliveryDate,
                        onTap: onPickDeliveryDate,
                      ),
                      BookingLabeledDropdown(
                        label: 'Transport Mode:',
                        value: transportMode,
                        placeholder: 'Select transport mode',
                        options: MockMaterialsBookingDetailData.transportModes,
                        onSelected: onTransportModeChanged,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyInfoCell extends StatelessWidget {
  final String label;
  final String value;
  final bool isLink;

  const _ReadOnlyInfoCell({
    required this.label,
    required this.value,
    this.isLink = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTextStyles.subText.copyWith(
            fontSize: 12,
            height: 1.4,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value, // no maxLines: Item Description wraps to 2 lines like Figma
          style: AppTextStyles.tableData.copyWith(
            fontSize: 16,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: isLink ? AppColors.primary : AppColors.textPrimary,
            decoration: isLink ? TextDecoration.underline : null,
            decorationColor: AppColors.primary,
          ),
        ),
      ],
    );
  }
}