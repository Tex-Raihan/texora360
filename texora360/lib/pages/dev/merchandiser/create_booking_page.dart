import 'package:flutter/material.dart';

import '../../../model/materials_booking/materials_booking_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../commercial/supplier_pi_dialog.dart';
import 'booking_workflow_widgets.dart';

/// Books one Materials Booking line with one of its approved suppliers, and
/// shows the bookings already made against it. With no balance left it only
/// shows them.
class CreateBookingPage extends StatefulWidget {
  final int itemId;
  final FetchApi? api;

  const CreateBookingPage({super.key, required this.itemId, this.api});

  @override
  State<CreateBookingPage> createState() => _CreateBookingPageState();
}

class _CreateBookingPageState extends State<CreateBookingPage> {
  late final FetchApi _api = widget.api ?? FetchApi();

  MaterialsBookingItem? _item;
  Object? _error;
  List<String> _locations = const [];
  MaterialsBookingTerms _terms = const MaterialsBookingTerms();
  BookingLine? _line;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    fetchBookingLocations(_api).then((names) {
      if (mounted) setState(() => _locations = names);
    });
  }

  @override
  void didUpdateWidget(covariant CreateBookingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      _item = null;
      _line = null;
      _terms = const MaterialsBookingTerms();
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.itemId;
    setState(() => _error = null);
    try {
      final item = await _api.fetchMaterialsBookingItem(id);
      if (mounted && id == widget.itemId) setState(() => _show(item));
    } catch (e) {
      if (mounted && id == widget.itemId) setState(() => _error = e);
    }
  }

  /// Adopts [item]; a line with a single approved supplier starts with it.
  void _show(MaterialsBookingItem item) {
    _item = item;
    _line = item.canBook && item.suppliers.length == 1
        ? BookingLine(item: item, supplier: item.suppliers.first)
        : null;
  }

  void _message(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _send() async {
    final line = _line;
    if (line == null) return _message('Please select a supplier first');
    final problem = line.problem;
    if (problem != null) return _message(problem);
    if (!await confirmBooking(
      context,
      supplier: line.supplier.name,
      lines: [line],
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _sending = true);
    try {
      final item = await _api.createMaterialsBooking(
        itemId: line.item.itemId,
        supplierId: line.supplier.supplierId,
        qty: line.qty,
        terms: _terms,
      );
      if (!mounted) return;
      setState(() => _show(item));
      final no = item.bookings.isEmpty ? '' : ' ${item.bookings.last.bookingNo}';
      _message('Booking$no saved for ${line.supplier.name}');
    } catch (e) {
      if (mounted) _message(bookingErrorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final canBook = item?.canBook ?? false;
    final title = item == null || canBook ? 'Create Booking' : 'Booking Details';
    final gap = SizedBox(height: Responsive.isMobile(context) ? 12 : 16);

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BookingTopBar(
                  title: title,
                  breadcrumbLabel: title,
                  statusBadge: item?.status,
                  sending: _sending,
                  onSendToSupplier: canBook ? _send : null,
                ),
                gap,
                if (item == null)
                  BookingLoadState(error: _error, onRetry: _load)
                else ...[
                  BookingWorkflowStepperCard(steps: bookingSteps(item)),
                  gap,
                  _informationCard(item),
                  if (canBook) ...[
                    gap,
                    BookingCard(
                      title: 'Booking Breakdown',
                      child: _line == null
                          ? const Text('Select a supplier to enter the quantity.')
                          : BookingBreakdownTable(
                              isBulk: false,
                              lines: [_line!],
                              enabled: !_sending,
                              onChanged: () => setState(() {}),
                            ),
                    ),
                  ],
                  if (item.bookings.isNotEmpty) ...[
                    gap,
                    BookingCard(
                      title: 'Bookings (${item.bookings.length})',
                      child: BookingEntriesTable(item: item),
                    ),
                  ],
                  if (item.directPis.isNotEmpty) ...[
                    gap,
                    BookingCard(
                      title: 'PIs without booking (${item.directPis.length})',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final pi in item.directPis)
                            TextButton(
                              onPressed: () async {
                                if (await showSupplierPiDialog(
                                      context,
                                      _api,
                                      pi.id,
                                    ) &&
                                    mounted) {
                                  _load();
                                }
                              },
                              child: Text(
                                '${pi.piNumber} · ${pi.supplierName} · '
                                '${formatBookingQty(pi.qty)} ${item.unit} · '
                                '${formatBookingMoney(pi.value, item.currency)} · '
                                '${pi.status}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _informationCard(MaterialsBookingItem item) {
    final supplierLabels = bookingSupplierLabels({
      for (final s in item.suppliers) s.supplierId: s.name,
    });
    return BookingCard(
      title: 'Booking Information',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => BookingFormGrid(
              columns: BookingFormGrid.columnsForWidth(constraints.maxWidth),
              children: [
                _ReadOnlyInfoCell(label: 'Buyer:', value: item.buyer),
                _ReadOnlyInfoCell(label: 'Style No:', value: item.style),
                _ReadOnlyInfoCell(label: 'CS Number:', value: item.csNumber),
                _ReadOnlyInfoCell(label: 'USN:', value: item.usn),
                _ReadOnlyInfoCell(label: 'Category:', value: item.category),
                _ReadOnlyInfoCell(label: 'Item Name:', value: item.itemName),
                _ReadOnlyInfoCell(
                  label: 'Required / Balance:',
                  value:
                      '${formatBookingQty(item.requiredQty)} / '
                      '${formatBookingQty(item.balanceQty)} ${item.unit}',
                ),
              ],
            ),
          ),
          if (item.canBook) ...[
            const SizedBox(height: 16),
            BookingTermsFields(
              terms: _terms,
              locations: _locations,
              onChanged: (terms) => setState(() => _terms = terms),
              leading: [
                BookingLabeledDropdown(
                  label: 'Supplier',
                  labelSuffix: '(${item.suppliers.length})',
                  value: supplierLabels[_line?.supplier.supplierId] ?? '',
                  placeholder: 'Select supplier',
                  options: supplierLabels.values.toList(),
                  onSelected: (label) => setState(() {
                    final supplier = item.suppliers.firstWhere(
                      (s) => supplierLabels[s.supplierId] == label,
                    );
                    _line = BookingLine(item: item, supplier: supplier);
                  }),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadOnlyInfoCell extends StatelessWidget {
  final String label;
  final String value;

  const _ReadOnlyInfoCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        BookingFieldLabel(label: label),
        const SizedBox(height: 6),
        Text(
          value.trim().isEmpty ? '-' : value,
          style: AppTextStyles.tableData.copyWith(
            fontSize: 14,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
