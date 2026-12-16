import 'package:flutter/material.dart';

import '../../../data/mock_materials_booking_detail.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/multi_select_popover_dropdown.dart';
import 'booking_workflow_widgets.dart';

/// Create Bulk Booking page opened from the Materials Booking top bar button.
class CreateBulkBookingPage extends StatefulWidget {
  const CreateBulkBookingPage({super.key});

  @override
  State<CreateBulkBookingPage> createState() => _CreateBulkBookingPageState();
}

class _CreateBulkBookingPageState extends State<CreateBulkBookingPage> {
  late final MaterialsBookingDetail _initial =
      MockMaterialsBookingDetailData.emptyBulk();

  String _supplier = '';
  List<String> _buyers = const [];
  List<String> _styles = const [];
  List<String> _csNumbers = const [];
  List<String> _usns = const [];
  List<String> _categories = const [];
  List<String> _itemNames = const [];
  String _paymentTerm = 'LC 90 days';
  String _deliveryLocation = 'GEAL';
  String _partialDelivery = 'Not allowed';
  String _deliveryDate = '';
  String _transportMode = '';
  late List<BookingBreakdownRow> _rows;

  @override
  void initState() {
    super.initState();
    _rows = _initial.breakdownRows.map((r) => r.copy()).toList();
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

  void _showDescriptionListDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Item Description List',
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SizedBox(
            width: double.maxFinite,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('Shell Fabric'),
                subtitle: Text('80% Polyester, 20% Cotton — 160 GSM'),
              ),
              Divider(height: 1),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('Cotton Blend'),
                subtitle: Text('90% Cotton, 10% Polyester — 180 GSM'),
              ),
              Divider(height: 1),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('Denim Fabric'),
                subtitle: Text('98% Cotton, 2% Elastane — 11.5 oz'),
              ),
            ],
          ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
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
                    title: 'Create Bulk Booking',
                    onGeneratePdf: () =>
                        _showMessage('Bulk Booking PDF generated'),
                    onSaveDraft: () => _showMessage('Bulk Booking draft saved'),
                    onSendToSupplier: () => _showMessage(
                      _supplier.isEmpty
                          ? 'Please select a supplier first'
                          : 'Bulk booking sent to $_supplier',
                    ),
                  ),
                  SizedBox(height: isMobile ? 12 : 16),
                  BookingWorkflowStepperCard(steps: _initial.steps),
                  SizedBox(height: isMobile ? 12 : 16),
                  _BulkBookingInformationCard(
                    supplier: _supplier,
                    buyers: _buyers,
                    styles: _styles,
                    csNumbers: _csNumbers,
                    usns: _usns,
                    categories: _categories,
                    itemNames: _itemNames,
                    paymentTerm: _paymentTerm,
                    deliveryLocation: _deliveryLocation,
                    partialDelivery: _partialDelivery,
                    deliveryDate: _deliveryDate,
                    transportMode: _transportMode,
                    onSupplierChanged: (v) => setState(() => _supplier = v),
                    onBuyersChanged: (v) => setState(() => _buyers = v),
                    onStylesChanged: (v) => setState(() => _styles = v),
                    onCsChanged: (v) => setState(() => _csNumbers = v),
                    onUsnsChanged: (v) => setState(() => _usns = v),
                    onCategoriesChanged: (v) => setState(() => _categories = v),
                    onItemNamesChanged: (v) => setState(() => _itemNames = v),
                    onSeeDescriptionList: _showDescriptionListDialog,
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
                    isBulk: true,
                    rows: _rows,
                    onAddRow: () => setState(() {
                      _rows.add(BookingBreakdownRow());
                    }),
                    onDuplicateRow: (index) => setState(() {
                      _rows.insert(index + 1, _rows[index].copy());
                    }),
                    onDeleteRow: (index) => setState(() {
                      if (_rows.length > 1) _rows.removeAt(index);
                    }),
                    onExport: () =>
                        _showMessage('Exporting bulk booking breakdown...'),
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

class _BulkBookingInformationCard extends StatelessWidget {
  final String supplier;
  final List<String> buyers;
  final List<String> styles;
  final List<String> csNumbers;
  final List<String> usns;
  final List<String> categories;
  final List<String> itemNames;
  final String paymentTerm;
  final String deliveryLocation;
  final String partialDelivery;
  final String deliveryDate;
  final String transportMode;
  final ValueChanged<String> onSupplierChanged;
  final ValueChanged<List<String>> onBuyersChanged;
  final ValueChanged<List<String>> onStylesChanged;
  final ValueChanged<List<String>> onCsChanged;
  final ValueChanged<List<String>> onUsnsChanged;
  final ValueChanged<List<String>> onCategoriesChanged;
  final ValueChanged<List<String>> onItemNamesChanged;
  final VoidCallback onSeeDescriptionList;
  final ValueChanged<String> onPaymentTermChanged;
  final ValueChanged<String> onDeliveryLocationChanged;
  final ValueChanged<String> onPartialDeliveryChanged;
  final VoidCallback onPickDeliveryDate;
  final ValueChanged<String> onTransportModeChanged;

  const _BulkBookingInformationCard({
    required this.supplier,
    required this.buyers,
    required this.styles,
    required this.csNumbers,
    required this.usns,
    required this.categories,
    required this.itemNames,
    required this.paymentTerm,
    required this.deliveryLocation,
    required this.partialDelivery,
    required this.deliveryDate,
    required this.transportMode,
    required this.onSupplierChanged,
    required this.onBuyersChanged,
    required this.onStylesChanged,
    required this.onCsChanged,
    required this.onUsnsChanged,
    required this.onCategoriesChanged,
    required this.onItemNamesChanged,
    required this.onSeeDescriptionList,
    required this.onPaymentTermChanged,
    required this.onDeliveryLocationChanged,
    required this.onPartialDeliveryChanged,
    required this.onPickDeliveryDate,
    required this.onTransportModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);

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

              // 13 cells in one list: first 7 = row 1, next 6 = row 2
              // (7th slot of row 2 stays empty, exactly like Figma).
              return BookingFormGrid(
                columns: cols,
                children: [
                  // ---- Row 1 ----
                  BookingLabeledDropdown(
                    label: 'Supplier:',
                    value: supplier,
                    placeholder: 'Select supplier',
                    options: MockMaterialsBookingDetailData.suppliers,
                    onSelected: onSupplierChanged,
                  ),
                  MultiSelectPopoverDropdown(
                    label: 'Buyer:',
                    iconSize: 22,
                    placeholder: 'Select a buyer',
                    options: MockMaterialsBookingDetailData.buyers,
                    selectedValues: buyers,
                    onApply: onBuyersChanged,
                  ),
                  MultiSelectPopoverDropdown(
                    label: 'Style No:',
                    iconSize: 22,
                    placeholder: 'Select styles',
                    options: MockMaterialsBookingDetailData.styles,
                    selectedValues: styles,
                    onApply: onStylesChanged,
                  ),
                  MultiSelectPopoverDropdown(
                    label: 'CS Number:',
                    iconSize: 22,
                    placeholder: 'Select CS number',
                    options: MockMaterialsBookingDetailData.csNumbers,
                    selectedValues: csNumbers,
                    onApply: onCsChanged,
                  ),
                  MultiSelectPopoverDropdown(
                    label: 'USN:',
                    iconSize: 22,
                    placeholder: 'Select USN',
                    options: MockMaterialsBookingDetailData.usns,
                    selectedValues: usns,
                    onApply: onUsnsChanged,
                  ),
                  MultiSelectPopoverDropdown(
                    label: 'Category:',
                    iconSize: 22,
                    placeholder: 'Select Category',
                    options: MockMaterialsBookingDetailData.categories,
                    selectedValues: categories,
                    onApply: onCategoriesChanged,
                  ),
                  MultiSelectPopoverDropdown(
                    label: 'Item Name:',
                    iconSize: 22,
                    placeholder: 'Select Item Name',
                    options: MockMaterialsBookingDetailData.itemNames,
                    selectedValues: itemNames,
                    onApply: onItemNamesChanged,
                  ),

                  // ---- Row 2 ----
                  _DescriptionListCell(onPressed: onSeeDescriptionList),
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
              );
            },
          ),
        ],
      ),
    );
  }
}

/// "Item Description:" label + light-blue "See Description List" button.
/// Same label style, 6px gap and 36px height as the dropdown cells so the
/// baseline lines up with Payment Term, Delivery Location, etc.
class _DescriptionListCell extends StatelessWidget {
  final VoidCallback onPressed;
  const _DescriptionListCell({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const BookingFieldLabel(label: 'Item Description:'),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              backgroundColor: const Color(0xFFEFF6FF),
              foregroundColor: AppColors.primary,
              side: BorderSide(
                color: AppColors.primary.withValues(alpha: 0.35),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: Text(
              'See Description List',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.tableData.copyWith(
                fontSize: 13,
                color: AppColors.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
