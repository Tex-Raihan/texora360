import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/materials_booking/awaiting_pi_model.dart';
import 'package:texora360/model/materials_booking/materials_booking_model.dart';
import 'package:texora360/pages/dev/merchandiser/booking_workflow_widgets.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';

/// Enters a PI a supplier sent outside its portal, by email or from its own
/// ERP (backend2 POST /supplier-pis). Its items are approved lines, each with
/// the booking it is for or without any. With [piId] it corrects one that was
/// returned (PUT /supplier-pis/:id).
class AddPiPage extends StatefulWidget {
  /// The [AwaitingPi.key]s to start with.
  final List<String> lines;
  final int? piId;
  final FetchApi? api;

  const AddPiPage({super.key, this.lines = const [], this.piId, this.api});

  @override
  State<AddPiPage> createState() => _AddPiPageState();
}

class _Line {
  final AwaitingPi item;
  final name = TextEditingController();
  final qty = TextEditingController();
  final value = TextEditingController();

  _Line(this.item);

  double get piQty => double.tryParse(qty.text) ?? 0;
  double get piValue => double.tryParse(value.text) ?? 0;

  /// How far the PI goes over the qty awaited, and over the approved price.
  double get qtyVariance => piQty - item.qty;
  double get valueVariance => piValue - piQty * item.approvedPrice;
  bool get isOver => qtyVariance > 0.0001 || valueVariance > 0.005;

  void dispose() {
    name.dispose();
    qty.dispose();
    value.dispose();
  }
}

class _Charge {
  final name = TextEditingController();
  final amount = TextEditingController();

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

class _AddPiPageState extends State<AddPiPage> {
  static const _sources = {
    'Email': 'email',
    "Supplier's own ERP": 'supplier_erp',
    'Other': 'other',
  };

  late final FetchApi _api = widget.api ?? FetchApi();
  List<AwaitingPi>? _awaiting;
  Object? _error;

  int? _supplierId;
  final _piNumber = TextEditingController();
  final _terms = TextEditingController();
  final _remarks = TextEditingController();
  String _source = '';
  String _paymentTerm = '';
  DateTime? _piDate;
  DateTime? _receivedDate = DateUtils.dateOnly(DateTime.now());
  DateTime? _validUntil;
  DateTime? _deliveryDate;
  final List<_Line> _lines = [];
  final List<_Charge> _charges = [];
  final List<({String name, String url})> _documents = [];
  bool _uploading = false;
  bool _sending = false;

  /// Why the PI being corrected was returned.
  String _returnReason = '';

  /// Why the PI can't be corrected here.
  String? _unavailable;

  String get _title => widget.piId == null ? 'Add PI' : 'Correct PI';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _piNumber.dispose();
    _terms.dispose();
    _remarks.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    for (final c in _charges) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final awaiting = await _api.fetchAwaitingPis(piId: widget.piId);
      final pi = widget.piId == null
          ? null
          : await _api.fetchSupplierPi(widget.piId!);
      if (!mounted) return;
      setState(() {
        _awaiting = awaiting;
        if (pi != null) return _fill(pi);
        final picked = awaiting.where((a) => widget.lines.contains(a.key));
        if (picked.isNotEmpty) {
          _supplierId = picked.first.supplierId;
          _add(picked.where((a) => a.supplierId == _supplierId));
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Starts from the returned [pi].
  void _fill(Map<String, dynamic> pi) {
    if (pi['canCorrect'] != true) {
      _unavailable = 'Only a returned PI that staff entered can be corrected.';
      return;
    }
    String text(Map<String, dynamic> json, String key) => '${json[key] ?? ''}';
    String number(Object? v) {
      final s = ((v as num?) ?? 0).toStringAsFixed(4);
      return s.replaceFirst(RegExp(r'\.?0+$'), '');
    }

    List<Map<String, dynamic>> maps(String key) =>
        (pi[key] as List? ?? const []).cast<Map<String, dynamic>>();

    _supplierId = (pi['supplierId'] as num).toInt();
    _returnReason = text(pi, 'returnReason');
    _piNumber.text = text(pi, 'piNumber');
    _terms.text = text(pi, 'terms');
    _remarks.text = text(pi, 'remarks');
    _source = text(pi, 'receivedVia');
    _paymentTerm = text(pi, 'paymentTerm');
    _piDate = DateTime.tryParse(text(pi, 'piDate'));
    _receivedDate = DateTime.tryParse(text(pi, 'receivedDate'));
    _validUntil = DateTime.tryParse(text(pi, 'validUntil'));
    _deliveryDate = DateTime.tryParse(text(pi, 'deliveryDate'));
    for (final c in maps('charges')) {
      _charges.add(
        _Charge()
          ..name.text = text(c, 'name')
          ..amount.text = number(c['amount']),
      );
    }
    for (final d in maps('documents')) {
      _documents.add((name: text(d, 'name'), url: text(d, 'url')));
    }
    for (final l in maps('lines')) {
      final key = '$_supplierId-${l['itemId']}-${l['bookingId']}';
      final item = _awaiting!.where((a) => a.key == key).firstOrNull;
      if (item == null) {
        // Its approval was taken back, or the caller doesn't see its sheet.
        _unavailable = '${l['itemName']} can no longer be on a PI.';
        return;
      }
      _lines.add(
        _Line(item)
          ..name.text = text(l, 'piItemName')
          ..qty.text = number(l['qty'])
          ..value.text = number(l['value']),
      );
    }
  }

  void _add(Iterable<AwaitingPi> items) {
    for (final item in items) {
      _lines.add(_Line(item));
      if (_paymentTerm.isEmpty) _paymentTerm = item.paymentTerm;
    }
  }

  void _message(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  String get _currency => _lines.isEmpty ? '' : _lines.first.item.currency;
  double get _linesTotal => _lines.fold(0, (sum, l) => sum + l.piValue);
  double get _chargesTotal =>
      _charges.fold(0, (sum, c) => sum + (double.tryParse(c.amount.text) ?? 0));

  Future<void> _pickDate(DateTime? value, ValueChanged<DateTime> set) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5),
    );
    if (picked != null && mounted) setState(() => set(picked));
  }

  Future<void> _upload() async {
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final url = await _api.uploadFile(await picked.readAsBytes(), picked.name);
      if (url.isEmpty) throw StateError('no file URL');
      if (mounted) {
        setState(() => _documents.add((name: picked.name, url: url)));
      }
    } on BuyerApiException catch (e) {
      if (mounted) _message('${picked.name} was not uploaded: ${e.message}');
    } catch (_) {
      if (mounted) _message('${picked.name} was not uploaded');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickItems() async {
    final used = _lines.map((l) => l.item.key).toSet();
    final choices = _awaiting!
        .where((a) => a.supplierId == _supplierId && !used.contains(a.key))
        .toList();
    final picked = await showDialog<List<AwaitingPi>>(
      context: context,
      builder: (_) => _PickItemsDialog(choices: choices),
    );
    if (picked != null && mounted) setState(() => _add(picked));
  }

  String? get _problem {
    if (_supplierId == null) return 'Select a supplier';
    if (_piNumber.text.trim().isEmpty) return 'Enter the PI number';
    if (_source.isEmpty) return 'Select how the PI was received';
    if (_piDate == null) return 'Select the PI date';
    if (_paymentTerm.isEmpty) return 'Select the payment term';
    if (_lines.isEmpty) return 'Add at least one item';
    for (final l in _lines) {
      if (l.piQty <= 0 || l.piValue <= 0) {
        return 'Enter the PI qty and value of ${l.item.itemName}';
      }
    }
    return null;
  }

  Future<void> _submit() async {
    final problem = _problem;
    if (problem != null) return _message(problem);
    final number = _piNumber.text.trim();
    final over = _lines.where((l) => l.isOver).map((l) => l.item.itemName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit PI'),
        content: Text(
          [
            'Submit $number, total '
                '${formatBookingMoney(_linesTotal + _chargesTotal, _currency)}? '
                'It goes to Audit, then to the CEO, and can only be changed '
                'if one of them returns it.',
            if (over.isNotEmpty)
              'Over the approved price or the qty awaited: ${over.join(', ')}.',
            if (_documents.isEmpty) 'No PI file is attached.',
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    String date(DateTime? d) =>
        d == null ? '' : d.toIso8601String().substring(0, 10);
    setState(() => _sending = true);
    try {
      final body = {
        'supplierId': _supplierId,
        'piNumber': number,
        'receivedVia': _source,
        'receivedDate': date(_receivedDate),
        'piDate': date(_piDate),
        'validUntil': date(_validUntil),
        'deliveryDate': date(_deliveryDate),
        'paymentTerm': _paymentTerm,
        'terms': _terms.text,
        'remarks': _remarks.text,
        'charges': [
          for (final c in _charges)
            {'name': c.name.text, 'amount': double.tryParse(c.amount.text) ?? 0},
        ],
        'documents': [
          for (final d in _documents) {'name': d.name, 'url': d.url},
        ],
        'lines': [
          for (final l in _lines)
            {
              'itemId': l.item.itemId,
              'bookingId': l.item.bookingId,
              'piItemName': l.name.text,
              'qty': l.piQty,
              'value': l.piValue,
            },
        ],
      };
      widget.piId == null
          ? await _api.createSupplierPi(body)
          : await _api.updateSupplierPi(widget.piId!, body);
      if (!mounted) return;
      _message('$number submitted');
      context.go('/dev/pi-management');
    } catch (e) {
      if (mounted) {
        _message(
          e is BuyerApiException ? e.message : 'The PI could not be submitted',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageLayout(
    content: SafeArea(
      child: SingleChildScrollView(
        padding: Responsive.pagePadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _topBar(),
            const SizedBox(height: 12),
            if (_awaiting == null)
              BookingLoadState(error: _error, onRetry: _load)
            else if (_unavailable != null)
              Text(_unavailable!)
            else ...[
              if (_returnReason.isNotEmpty) ...[
                BookingCard(
                  title: 'Returned',
                  child: Text(
                    _returnReason,
                    style: AppTextStyles.tableData.copyWith(
                      color: const Color(0xFFB42318),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _detailsCard(),
              const SizedBox(height: 12),
              _itemsCard(),
              const SizedBox(height: 12),
              _chargesCard(),
              const SizedBox(height: 12),
              _documentsCard(),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _topBar() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 10,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          HeaderTitle(title: _title),
          Breadcrumb(crumbs: ['Dashboard', 'PI Management', _title]),
        ],
      ),
      Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PrimaryButton(
            label: _sending ? 'Submitting...' : 'Submit PI',
            onPressed:
                _sending ||
                    _uploading ||
                    _awaiting == null ||
                    _unavailable != null
                ? null
                : _submit,
            height: 36,
            borderRadius: 5,
            backgroundColor: const Color(0xFF171717),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            fontSize: 12,
          ),
          const NotificationIconButton(),
          const ChatIconButton(),
        ],
      ),
    ],
  );

  Widget _detailsCard() {
    final suppliers = bookingSupplierLabels({
      for (final a in _awaiting!) a.supplierId: a.supplierName,
    });
    Widget date(
      String label,
      DateTime? value,
      ValueChanged<DateTime> set,
    ) => BookingLabeledDateField(
      label: label,
      value: value == null ? '' : formatBookingDate(value),
      onTap: () => _pickDate(value, set),
    );
    return BookingCard(
      title: 'PI Details',
      child: LayoutBuilder(
        builder: (context, constraints) => BookingFormGrid(
          columns: BookingFormGrid.columnsForWidth(constraints.maxWidth),
          children: [
            BookingLabeledDropdown(
              label: 'Supplier:',
              value: suppliers[_supplierId] ?? '',
              placeholder: 'Select supplier',
              // A correction stays with its supplier.
              options: widget.piId != null
                  ? [?suppliers[_supplierId]]
                  : suppliers.values.toList(),
              onSelected: (label) {
                final id = suppliers.entries
                    .firstWhere((e) => e.value == label)
                    .key;
                if (id == _supplierId) return;
                setState(() {
                  _supplierId = id;
                  // The items are the old supplier's.
                  for (final l in _lines) {
                    l.dispose();
                  }
                  _lines.clear();
                });
              },
            ),
            _labeled('PI Number:', _input(_piNumber, 'Enter PI number')),
            BookingLabeledDropdown(
              label: 'Received Via:',
              value: _sources.entries
                  .where((e) => e.value == _source)
                  .map((e) => e.key)
                  .join(),
              placeholder: 'Select source',
              options: _sources.keys.toList(),
              onSelected: (v) => setState(() => _source = _sources[v]!),
            ),
            date('PI Date:', _piDate, (d) => _piDate = d),
            date(
              'PI Receive Date:',
              _receivedDate,
              (d) => _receivedDate = d,
            ),
            BookingLabeledDropdown(
              label: 'Payment Term:',
              value: _paymentTerm,
              placeholder: 'Select payment term',
              options: {
                ...MaterialsBookingTerms.paymentTerms,
                if (_paymentTerm.isNotEmpty) _paymentTerm,
              }.toList(),
              onSelected: (v) => setState(() => _paymentTerm = v),
            ),
            date(
              'Valid Until (optional):',
              _validUntil,
              (d) => _validUntil = d,
            ),
            date(
              'Delivery Date (optional):',
              _deliveryDate,
              (d) => _deliveryDate = d,
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsCard() => BookingCard(
    title: 'Items (${_lines.length})',
    trailing: TextButton.icon(
      onPressed: _supplierId == null ? null : _pickItems,
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Add item'),
    ),
    child: _lines.isEmpty
        ? Text(
            _supplierId == null
                ? 'Select a supplier first.'
                : 'Add the items that are on this PI.',
          )
        : LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: constraints.maxWidth < 1180 ? 1180 : constraints.maxWidth,
                child: _itemsTable(),
              ),
            ),
          ),
  );

  Widget _itemsTable() {
    final style = AppTextStyles.tableData;
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: child,
    );
    Widget text(String value, {Color? color}) =>
        cell(Text(value.isEmpty ? '-' : value, style: style.copyWith(color: color)));
    Widget variance(double v, int decimals) => text(
      '${v > 0 ? '+' : ''}${formatBookingQty(v, decimals: decimals)}',
      color: v > 0.0001 ? const Color(0xFFD92D20) : null,
    );

    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder.all(color: AppColors.border),
      columnWidths: const {
        0: FlexColumnWidth(9),
        1: FlexColumnWidth(8),
        2: FlexColumnWidth(13),
        3: FlexColumnWidth(12),
        4: FlexColumnWidth(8),
        5: FlexColumnWidth(9),
        6: FlexColumnWidth(10),
        7: FlexColumnWidth(10),
        8: FlexColumnWidth(7),
        9: FlexColumnWidth(8),
        10: FlexColumnWidth(8),
        11: FixedColumnWidth(48),
      },
      children: [
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFF8F9FA)),
          children: [
            for (final label in const [
              'Booking ID',
              'CS / Style',
              'Item Name',
              'Item Name as per PI',
              'Approved Price',
              'Awaited Qty',
              'PI Qty',
              'PI Value',
              'PI Price',
              'Qty Variance',
              'Value Variance',
              '',
            ])
              cell(Text(label, style: AppTextStyles.tableHeader)),
          ],
        ),
        for (final l in _lines)
          TableRow(
            key: ObjectKey(l),
            children: [
              text(l.item.bookingLabel),
              text('${l.item.csNumber}\n${l.item.style}'),
              text('${l.item.itemName}\n${l.item.usn}'),
              cell(_input(l.name, 'Optional')),
              text(formatBookingMoney(l.item.approvedPrice, l.item.currency, decimals: 4)),
              text('${formatBookingQty(l.item.qty)} ${l.item.unit}'.trim()),
              cell(
                _input(
                  l.qty,
                  'PI qty',
                  key: ValueKey('qty-${l.item.key}'),
                  number: true,
                ),
              ),
              cell(
                _input(
                  l.value,
                  'PI value',
                  key: ValueKey('value-${l.item.key}'),
                  number: true,
                ),
              ),
              text(
                l.piQty > 0 && l.piValue > 0
                    ? formatBookingQty(l.piValue / l.piQty, decimals: 4)
                    : '-',
              ),
              if (l.piQty > 0) variance(l.qtyVariance, 2) else text('-'),
              if (l.piQty > 0 && l.piValue > 0)
                variance(l.valueVariance, 2)
              else
                text('-'),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () => setState(() {
                  _lines.remove(l);
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => l.dispose(),
                  );
                }),
              ),
            ],
          ),
      ],
    );
  }

  Widget _chargesCard() => BookingCard(
    title: 'Additional Charges (optional)',
    trailing: TextButton.icon(
      onPressed: () => setState(() => _charges.add(_Charge())),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Add charge'),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in _charges)
          Padding(
            key: ObjectKey(c),
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(flex: 3, child: _input(c.name, 'Charge name')),
                const SizedBox(width: 8),
                Expanded(child: _input(c.amount, 'Value', number: true)),
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () => setState(() {
                    _charges.remove(c);
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => c.dispose(),
                    );
                  }),
                ),
              ],
            ),
          ),
        Text(
          'Items ${formatBookingMoney(_linesTotal, _currency)}   '
          'Charges ${formatBookingMoney(_chargesTotal, _currency)}   '
          'Total PI value ${formatBookingMoney(_linesTotal + _chargesTotal, _currency)}',
          style: AppTextStyles.tableData.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  Widget _documentsCard() => BookingCard(
    title: 'PI File and Notes',
    trailing: TextButton.icon(
      onPressed: _uploading ? null : _upload,
      icon: const Icon(Icons.upload_file_outlined, size: 18),
      label: Text(_uploading ? 'Uploading...' : 'Upload file'),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_documents.isEmpty)
          const Text("Upload the supplier's PI (PDF, image, Word, Excel)."),
        Wrap(
          spacing: 8,
          children: [
            for (final d in _documents)
              Chip(
                label: Text(d.name),
                onDeleted: () => setState(() => _documents.remove(d)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _labeled(
          'Supplier Term & Condition (optional):',
          _input(_terms, 'As written on the PI', lines: 3),
        ),
        const SizedBox(height: 12),
        _labeled(
          'Remarks (optional):',
          _input(_remarks, 'Only staff see this', lines: 2),
        ),
      ],
    ),
  );

  Widget _labeled(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      BookingFieldLabel(label: label),
      const SizedBox(height: 6),
      child,
    ],
  );

  Widget _input(
    TextEditingController controller,
    String hint, {
    Key? key,
    bool number = false,
    int lines = 1,
  }) => TextField(
    key: key,
    controller: controller,
    enabled: !_sending,
    maxLines: lines,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    inputFormatters: number
        ? [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}'))]
        : null,
    // Refresh the prices, variances and totals.
    onChanged: number ? (_) => setState(() {}) : null,
    style: AppTextStyles.tableData,
    decoration: InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF3F4F6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

/// Ticks the items to put on the PI.
class _PickItemsDialog extends StatefulWidget {
  final List<AwaitingPi> choices;

  const _PickItemsDialog({required this.choices});

  @override
  State<_PickItemsDialog> createState() => _PickItemsDialogState();
}

class _PickItemsDialogState extends State<_PickItemsDialog> {
  final Set<String> _picked = {};

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.surface,
    title: const Text('Add item'),
    content: SizedBox(
      width: 640,
      child: widget.choices.isEmpty
          ? const Text('Nothing more is awaited from this supplier.')
          : ListView(
              shrinkWrap: true,
              children: [
                for (final a in widget.choices)
                  CheckboxListTile(
                    value: _picked.contains(a.key),
                    onChanged: (_) => setState(() {
                      if (!_picked.remove(a.key)) _picked.add(a.key);
                    }),
                    title: Text('${a.itemName} (${a.usn})'),
                    subtitle: Text(
                      '${a.bookingLabel} · ${a.csNumber} · ${a.style} · '
                      '${formatBookingQty(a.qty)} ${a.unit}',
                    ),
                  ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _picked.isEmpty
            ? null
            : () => Navigator.of(context).pop([
                for (final a in widget.choices)
                  if (_picked.contains(a.key)) a,
              ]),
        child: const Text('Add'),
      ),
    ],
  );
}
