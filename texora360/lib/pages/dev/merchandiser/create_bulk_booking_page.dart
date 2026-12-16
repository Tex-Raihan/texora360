import 'package:flutter/material.dart';

import '../../../model/materials_booking/materials_booking_model.dart';
import '../../../services/fetchapi.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/multi_select_popover_dropdown.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import 'booking_workflow_widgets.dart';

/// Books many lines with one supplier: pick the supplier, tick the lines it
/// is approved for, and send. Each ticked line becomes its own booking.
class CreateBulkBookingPage extends StatefulWidget {
  final FetchApi? api;

  const CreateBulkBookingPage({super.key, this.api});

  @override
  State<CreateBulkBookingPage> createState() => _CreateBulkBookingPageState();
}

/// The line filters, in the order shown.
final _filters = <String, String Function(MaterialsBookingItem)>{
  'Buyer': (i) => i.buyer,
  'Style No': (i) => i.style,
  'CS Number': (i) => i.csNumber,
  'USN': (i) => i.usn,
  'Category': (i) => i.category,
  'Item Name': (i) => i.itemName,
};

class _CreateBulkBookingPageState extends State<CreateBulkBookingPage> {
  late final FetchApi _api = widget.api ?? FetchApi();

  /// The lines with something left to book; null while loading.
  List<MaterialsBookingItem>? _items;
  Object? _error;
  List<String> _locations = const [];
  MaterialsBookingTerms _terms = const MaterialsBookingTerms();
  int? _supplierId;
  List<BookingLine> _lines = const [];
  Map<String, List<String>> _picked = const {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    fetchBookingLocations(_api).then((names) {
      if (mounted) setState(() => _locations = names);
    });
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await _api.fetchAllMaterialsBookingItems();
      if (!mounted) return;
      setState(() => _items = items.where((i) => i.canBook).toList());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Map<int, String> get _suppliers => bookingSupplierLabels({
    for (final i in _items ?? const <MaterialsBookingItem>[])
      for (final s in i.suppliers) s.supplierId: s.name,
  });

  void _pickSupplier(int id) => setState(() {
    _supplierId = id;
    _picked = const {};
    _lines = [
      for (final item in _items!)
        if (item.supplier(id) case final supplier?)
          BookingLine(item: item, supplier: supplier),
    ];
  });

  bool _matches(BookingLine line, {String? except}) =>
      _picked.entries.every(
        (e) =>
            e.key == except ||
            e.value.isEmpty ||
            e.value.contains(_filters[e.key]!(line.item)),
      );

  List<BookingLine> get _visible => _lines.where(_matches).toList();

  /// A filter's values among the lines the other filters leave.
  List<String> _options(String filter) => {
    for (final l in _lines)
      if (_matches(l, except: filter)) _filters[filter]!(l.item),
  }.toList()..sort();

  void _message(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  /// Only lines on screen are sent: a ticked line a filter hides is not.
  List<BookingLine> get _selected =>
      _visible.where((l) => l.selected).toList();

  Future<void> _send() async {
    if (_supplierId == null) return _message('Please select a supplier first');
    final selected = _selected;
    if (selected.isEmpty) return _message('Tick the items to book first');
    for (final line in selected) {
      final problem = line.problem;
      if (problem != null) return _message('${line.item.usn}: $problem');
    }
    if (!await confirmBooking(
      context,
      supplier: selected.first.supplier.name,
      lines: selected,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _sending = true);

    // One request per line: backend2 books a line at a time. A refused line
    // stays ticked with its reason; the others are already booked.
    final failures = <String>[];
    for (final line in selected) {
      try {
        final updated = await _api.createMaterialsBooking(
          itemId: line.item.itemId,
          supplierId: line.supplier.supplierId,
          qty: line.qty,
          terms: _terms,
        );
        if (!mounted) return;
        setState(() => _adopt(line, updated));
      } catch (e) {
        failures.add(
          '${line.item.usn} (${line.item.itemName}): ${bookingErrorText(e)}',
        );
      }
      if (!mounted) return;
    }
    setState(() => _sending = false);

    final booked = selected.length - failures.length;
    if (failures.isEmpty) {
      return _message('$booked booking${booked == 1 ? '' : 's'} saved');
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$booked saved, ${failures.length} not saved'),
        content: SingleChildScrollView(child: Text(failures.join('\n\n'))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Puts a booked line's new balance in place, or drops it once covered.
  void _adopt(BookingLine line, MaterialsBookingItem updated) {
    _items = [
      for (final i in _items!)
        if (i.itemId != updated.itemId) i else if (updated.canBook) updated,
    ];
    _lines = [
      for (final l in _lines)
        if (!identical(l, line))
          l
        else if (updated.canBook)
          BookingLine(item: updated, supplier: line.supplier),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: Responsive.isMobile(context) ? 12 : 16);
    final items = _items;

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BookingTopBar(
                  title: 'Create Bulk Booking',
                  breadcrumbLabel: 'Create Bulk Booking',
                  sending: _sending,
                  onSendToSupplier: items == null || items.isEmpty
                      ? null
                      : _send,
                ),
                gap,
                if (items == null)
                  BookingLoadState(error: _error, onRetry: _load)
                else if (items.isEmpty)
                  const BookingCard(
                    title: 'Booking Information',
                    child: Text('No items are waiting to be booked.'),
                  )
                else ...[
                  BookingWorkflowStepperCard(steps: bookingSteps()),
                  gap,
                  _informationCard(),
                  gap,
                  _breakdownCard(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _informationCard() {
    final suppliers = _suppliers;
    return BookingCard(
      title: 'Booking Information',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BookingTermsFields(
            terms: _terms,
            locations: _locations,
            onChanged: (terms) => setState(() => _terms = terms),
            leading: [
              BookingLabeledDropdown(
                label: 'Supplier:',
                value: suppliers[_supplierId] ?? '',
                placeholder: 'Select supplier',
                options: suppliers.values.toList()..sort(),
                onSelected: (label) {
                  if (_sending) return;
                  _pickSupplier(
                    suppliers.entries.firstWhere((e) => e.value == label).key,
                  );
                },
              ),
            ],
          ),
          if (_supplierId != null) ...[
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) => BookingFormGrid(
                columns: BookingFormGrid.columnsForWidth(constraints.maxWidth),
                children: [
                  for (final name in _filters.keys)
                    MultiSelectPopoverDropdown(
                      label: '$name:',
                      iconSize: 22,
                      placeholder: 'All',
                      options: _options(name),
                      selectedValues: _picked[name] ?? const [],
                      onApply: (values) =>
                          setState(() => _picked = {..._picked, name: values}),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _breakdownCard() {
    final visible = _visible;
    final allTicked = visible.isNotEmpty && visible.every((l) => l.selected);
    return BookingCard(
      title: 'Booking Breakdown',
      trailing: _supplierId == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${_selected.length} of ${visible.length} selected'),
                TextButton(
                  onPressed: _sending || visible.isEmpty
                      ? null
                      : () => setState(() {
                          for (final l in visible) {
                            l.selected = !allTicked;
                          }
                        }),
                  child: Text(allTicked ? 'Clear all' : 'Select all'),
                ),
              ],
            ),
      child: _supplierId == null
          ? const Text('Select a supplier to see the items to book.')
          : BookingBreakdownTable(
              isBulk: true,
              lines: visible,
              enabled: !_sending,
              onChanged: () => setState(() {}),
            ),
    );
  }
}
