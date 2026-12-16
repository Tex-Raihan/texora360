import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../model/status/statusmap.dart';
import '../../../model/supplier/supplier_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/input_form_fields.dart';
import '../items_groups/launch_bidding_form.dart' show formatBiddingDate;
import '../../../widgets/universal_table_widget.dart' show TableSelectField;
import '../../../widgets/selecting_and_copying_text.dart';

/// Opens Launch Bidding's "Select Supplier" popup over the event's [lines]:
/// one row per supplier offer — supplier, offer date, offer and negotiated
/// price, capacity, delivery date and three papers — and, when there are
/// several USNs, the USN each offer is for. "Add Now" hands the rows to
/// [onSubmit] (backend2 POST /bidding-events/:id/offers); the popup closes
/// once it succeeds. With [editing], the popup edits that one offer and
/// "Save" hands back a single row. Answers whether anything was saved.
Future<bool> showAddSupplierPopup(
  BuildContext context, {
  required FetchApi api,
  required List<UnsLine> lines,
  double targetPrice = 0,
  Set<int> excludedSupplierIds = const {},
  BiddingOffer? editing,
  required Future<void> Function(List<BiddingOfferInput> rows) onSubmit,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AddSupplierPopup(
        api: api,
        lines: lines,
        targetPrice: targetPrice,
        excludedSupplierIds: excludedSupplierIds,
        editing: editing,
        onSubmit: onSubmit,
      ),
    ) ==
    true;

/// One row of the popup.
class _OfferRow {
  int? supplierId;
  int? itemId;
  DateTime? offerDate;
  DateTime? deliveryDate;
  final offerPrice = TextEditingController();
  final negotiatedPrice = TextEditingController();
  final capacity = TextEditingController();
  String comment = '';

  /// The three papers: hosted URL and the picked file's name, by slot.
  final urls = <_Paper, String>{};
  final names = <_Paper, String>{};
  final uploading = <_Paper>{};

  _OfferRow();

  factory _OfferRow.of(BiddingOffer o) {
    String fileName(String url) =>
        url.isEmpty ? '' : Uri.tryParse(url)?.pathSegments.lastOrNull ?? url;
    final row = _OfferRow()
      ..supplierId = o.supplierId
      ..itemId = o.itemId
      ..offerDate = o.offerDate
      ..deliveryDate = o.deliveryDate
      ..comment = o.comment;
    row.offerPrice.text = _plain(o.offerPrice);
    row.negotiatedPrice.text = o.negotiatedPrice > 0
        ? _plain(o.negotiatedPrice)
        : '';
    row.capacity.text = o.capacity;
    for (final (paper, url) in [
      (_Paper.material, o.materialFileUrl),
      (_Paper.dataSheet, o.dataSheetUrl),
      (_Paper.quotation, o.quotationProofUrl),
    ]) {
      if (url.isEmpty) continue;
      row.urls[paper] = url;
      row.names[paper] = Uri.decodeComponent(fileName(url));
    }
    return row;
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  static double? _price(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim());

  /// Nothing typed or picked yet.
  bool get isBlank =>
      supplierId == null &&
      offerDate == null &&
      deliveryDate == null &&
      offerPrice.text.trim().isEmpty &&
      negotiatedPrice.text.trim().isEmpty &&
      capacity.text.trim().isEmpty &&
      urls.isEmpty &&
      comment.isEmpty;

  /// What is missing or wrong, or null when the row can be saved.
  String? problem({required bool needsUsn, double targetPrice = 0}) {
    if (offerDate != null &&
        DateUtils.dateOnly(
          offerDate!,
        ).isAfter(DateUtils.dateOnly(DateTime.now()))) {
      return 'the offer date can not be in the future';
    }
    if (supplierId == null) return 'pick a supplier';
    if (needsUsn && itemId == null) return 'pick a USN';
    final offer = _price(offerPrice);
    if (offer == null || offer <= 0) return 'enter an offer price above 0';
    final negotiated = negotiatedPrice.text.trim().isEmpty
        ? 0
        : _price(negotiatedPrice);
    if (negotiated == null || negotiated < 0) {
      return 'the negotiated price must be a number';
    }
    if (targetPrice > 0 && (offer > targetPrice || negotiated > targetPrice)) {
      return 'offer and negotiated price must be less than or equal to the '
          'target price ($targetPrice)';
    }
    if (uploading.isNotEmpty) return 'wait for the upload to finish';
    return null;
  }

  BiddingOfferInput toInput(int? fallbackItemId) => BiddingOfferInput(
    itemId: itemId ?? fallbackItemId,
    supplierId: supplierId!,
    offerDate: offerDate,
    offerPrice: _price(offerPrice)!,
    negotiatedPrice: _price(negotiatedPrice) ?? 0,
    capacity: capacity.text.trim(),
    deliveryDate: deliveryDate,
    materialFileUrl: urls[_Paper.material] ?? '',
    dataSheetUrl: urls[_Paper.dataSheet] ?? '',
    quotationProofUrl: urls[_Paper.quotation] ?? '',
    comment: comment,
  );

  void dispose() {
    offerPrice.dispose();
    negotiatedPrice.dispose();
    capacity.dispose();
  }
}

enum _Paper { material, dataSheet, quotation }

class _AddSupplierPopup extends StatefulWidget {
  final FetchApi api;
  final List<UnsLine> lines;
  final double targetPrice;
  final Set<int> excludedSupplierIds;
  final BiddingOffer? editing;
  final Future<void> Function(List<BiddingOfferInput> rows) onSubmit;

  const _AddSupplierPopup({
    required this.api,
    required this.lines,
    required this.targetPrice,
    required this.excludedSupplierIds,
    required this.editing,
    required this.onSubmit,
  });

  @override
  State<_AddSupplierPopup> createState() => _AddSupplierPopupState();
}

class _AddSupplierPopupState extends State<_AddSupplierPopup> {
  // The table's sideways scroller, shared with its Scrollbar so the thumb can
  // be dragged.
  final _hScroll = ScrollController();

  late final List<_OfferRow> _rows = [
    widget.editing == null ? _newRow() : _OfferRow.of(widget.editing!),
  ];

  /// A blank row: the user picks the USN, as for several USNs. With a single
  /// USN, leaving it empty still sends the offer for that USN.
  _OfferRow _newRow() => _OfferRow();

  List<SupplierSummary> _suppliers = const [];
  bool _loadingSuppliers = true;
  String? _error;
  bool _saving = false;

  /// Several USNs: each row picks the one its offer is for. With one, every
  /// offer is for it.
  bool get _multi => widget.lines.length > 1;

  int? get _onlyItemId =>
      widget.lines.length == 1 ? widget.lines.first.itemId : null;

  /// Each row must name its USN — except when editing an offer made for
  /// all of the event's USNs.
  bool get _needsUsn =>
      _multi && widget.editing != null && widget.editing!.itemId != null;

  bool get _editing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    _hScroll.dispose();
    super.dispose();
  }

  Future<void> _loadSuppliers() async {
    try {
      // Staff key in offers only for approved (CEO-approved) internal
      // suppliers that deal in the Item Category of one of the lines.
      // External suppliers place their own bid from the supplier portal and
      // never appear in this picker.
      final all = await widget.api.fetchSupplierSummaries(
        supplierType: 'internal',
        status: supplierActiveStatus,
        itemIds: [for (final l in widget.lines) l.itemId],
      );
      final usable = all
          .where(
            (s) =>
                s.status == supplierActiveStatus &&
                !widget.excludedSupplierIds.contains(s.id),
          )
          .toList();
      // An offer being edited keeps its supplier on the list even if it no
      // longer qualifies, so the field still shows who it is.
      final editing = widget.editing;
      if (editing != null && !usable.any((s) => s.id == editing.supplierId)) {
        usable.add(
          SupplierSummary(
            id: editing.supplierId,
            supplierName: editing.supplierName,
          ),
        );
      }
      usable.sort(
        (a, b) => a.supplierName.toLowerCase().compareTo(
          b.supplierName.toLowerCase(),
        ),
      );
      if (mounted) setState(() => _suppliers = usable);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load suppliers: $e');
    } finally {
      if (mounted) setState(() => _loadingSuppliers = false);
    }
  }

  // ── Actions ─────────────────────────────────────────────────────────────

  void _addRow() => setState(() => _rows.add(_newRow()));

  void _removeRow(_OfferRow row) => setState(() {
    if (_rows.length == 1) {
      _rows[0] = _OfferRow();
    } else {
      _rows.remove(row);
    }
    row.dispose();
  });

  Future<void> _upload(_OfferRow row, _Paper paper) async {
    if (row.uploading.contains(paper)) return;
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    setState(() => row.uploading.add(paper));
    try {
      final url = await widget.api.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('the upload returned no file URL');
      if (!mounted) return;
      setState(() {
        row.urls[paper] = url;
        row.names[paper] = picked.name;
      });
    } catch (e) {
      if (mounted)
        setState(() => _error = 'Could not upload ${picked.name}: $e');
    } finally {
      if (mounted) setState(() => row.uploading.remove(paper));
    }
  }

  Future<void> _editComment(_OfferRow row) async {
    final controller = TextEditingController(text: row.comment);
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Comment'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            maxLines: 4,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'A note about this offer',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text != null && mounted) setState(() => row.comment = text);
  }

  Future<void> _close() async {
    if (_saving) return;
    // The X always asks, with the app's shared "Are you sure you want to close
    // this window?" popup.
    final leave = await showConfirmationPopup(context);
    if (leave != true || !mounted) return;
    Navigator.of(context).pop(false);
  }

  Future<void> _submit() async {
    final rows = _rows.where((r) => !r.isBlank).toList();
    if (rows.isEmpty) {
      return setState(() => _error = 'Fill in at least one supplier.');
    }
    for (var i = 0; i < rows.length; i++) {
      final problem = rows[i].problem(
        needsUsn: _needsUsn,
        targetPrice: widget.targetPrice,
      );
      if (problem != null) {
        return setState(
          () => _error = 'Row ${_rows.indexOf(rows[i]) + 1}: $problem.',
        );
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit([for (final r in rows) r.toInput(_onlyItemId)]);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Layout ──────────────────────────────────────────────────────────────

  TextStyle get _cell => AppTextStyles.tableData.copyWith(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w400,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF2F2F2F),
  );
  static const _hintGrey = Color(0xFFB0B0B0);
  TextStyle get _hint => _cell.copyWith(color: _hintGrey);

  /// Width the table can use (set in build()).
  double _avail = 0;

  static const List<(String, double)> _baseColumns = [
    ('SL', 60),
    ('Supplier', 180),
    // Item related columns (commented out)
    // ('Select USN', 170),
    // ('Item Name', 170),
    ('Offer Date', 160),
    ('Offer Price', 140),
    ('Negotiated Price', 160),
    // ('Supplier Capacity', 140),
    ('Delivery Date', 180),
    // ('Upload Material file', 200),
    // ('Upload Data Sheet file', 200),
    ('Upload Quotation Proof', 200),
    ('Action', 135),
  ];

  double get _baseWidth => _baseColumns.fold(0.0, (sum, c) => sum + c.$2);

  /// Column labels and widths, in order. When the popup is wider than the
  /// table, the columns grow and the last one (Action) takes what is left,
  /// so there is never an empty strip on the right.
  List<(String, double)> get _columns {
    if (_avail <= _baseWidth) return _baseColumns;
    final scale = _avail / _baseWidth;
    final list = [
      for (final c in _baseColumns) (c.$1, (c.$2 * scale).floorToDouble()),
    ];
    final usedByOthers = list
        .take(list.length - 1)
        .fold(0.0, (sum, c) => sum + c.$2);
    list[list.length - 1] = (list.last.$1, _avail - usedByOthers);
    return list;
  }

  Widget _box(double width, Widget child, {Alignment? align}) => Container(
    width: width,
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    alignment: align ?? Alignment.centerLeft,
    decoration: const BoxDecoration(
      border: Border(right: BorderSide(color: Color(0x0D000000))),
    ),
    child: child,
  );

  Widget _textInput(
    TextEditingController c,
    String hint, {
    bool number = false,
  }) => TextField(
    controller: c,
    enabled: !_saving,
    style: _cell,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    decoration: InputDecoration(
      isDense: true,
      border: InputBorder.none,
      hintText: hint,
      hintStyle: _hint,
    ),
    onChanged: (_) => setState(() {}),
  );

  /// Keeps this popup's own look (hint text, icon); only the calendar that
  /// opens is the project's standard one.
  Widget _dateInput(_OfferRow row, {required bool delivery}) {
    final value = delivery ? row.deliveryDate : row.offerDate;
    return IgnorePointer(
      ignoring: _saving,
      child: LabeledDateField(
        compact: true,
        hintText: delivery ? 'Select delivery date' : 'Select offer date',
        value: value,
        maxDate: delivery ? null : DateTime.now(),
        customChild: Row(
          children: [
            Expanded(
              child: Text(
                value == null
                    ? (delivery ? 'Select delivery date' : 'Select offer date')
                    : formatBiddingDate(value),
                style: value == null ? _hint : _cell,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.calendar_today_outlined, size: 14),
          ],
        ),
        onChanged: (d) => setState(() {
          if (delivery) {
            row.deliveryDate = d;
          } else {
            row.offerDate = d;
          }
        }),
      ),
    );
  }

  Widget _paperInput(_OfferRow row, _Paper paper) {
    if (row.uploading.contains(paper)) {
      return const Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final name = row.names[paper];
    if (name != null) {
      return Row(
        children: [
          const Icon(
            Icons.insert_drive_file_outlined,
            size: 14,
            color: AppColors.primary,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message: name,
              child: Text(
                name,
                style: _cell.copyWith(color: AppColors.primary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          InkWell(
            onTap: _saving
                ? null
                : () => setState(() {
                    row.urls.remove(paper);
                    row.names.remove(paper);
                  }),
            child: const Icon(Icons.close, size: 14),
          ),
        ],
      );
    }
    return InkWell(
      onTap: _saving ? null : () => _upload(row, paper),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.upload_file_outlined, size: 14, color: _hint.color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Upload a file',
              style: _hint,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// The app's shared searchable dropdown (the one Add Operational Breakdown
  /// uses): a search box above the list, opening right under the cell.
  Widget _select({
    required String? value,
    required String hint,
    required List<String> options,
    required ValueChanged<String> onSelected,
  }) => IgnorePointer(
    ignoring: _saving,
    child: TableSelectField(
      hintText: hint,
      value: value,
      options: options,
      onSelected: onSelected,
      hintStyle: _cell,
      // Same size, colours and icon size as the popup's other cells.
      fontSize: 12,
      hintColor: _hintGrey,
      valueColor: const Color(0xFF2F2F2F),
      arrowSize: 10.67,
      arrowColor: const Color(0xFF2F2F2F),
      searchable: true,
      menuMaxHeight: 220,
      fitMenuToOptions: true,
    ),
  );

  /// Supplier names as the dropdown lists them; two suppliers with the same
  /// name get their id added so each can still be told apart.
  Map<int, String> get _supplierLabels {
    final counts = <String, int>{};
    for (final s in _suppliers) {
      counts[s.supplierName] = (counts[s.supplierName] ?? 0) + 1;
    }
    return {
      for (final s in _suppliers)
        s.id: counts[s.supplierName]! > 1
            ? '${s.supplierName} (#${s.id})'
            : s.supplierName,
    };
  }

  Widget _row(int index, _OfferRow row) {
    final widths = [for (final c in _columns) c.$2];
    var col = 0;
    double w() => widths[col++];

    // final line = widget.lines.where((l) => l.itemId == row.itemId).firstOrNull;
    final supplierLabels = _supplierLabels;
    final hasComment = row.comment.isNotEmpty;

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x0D000000))),
      ),
      child: Row(
        children: [
          _box(
            w(),
            Text((index + 1).toString().padLeft(2, '0'), style: _cell),
            align: Alignment.center,
          ),
          _box(
            w(),
            _select(
              value: supplierLabels[row.supplierId],
              hint: _loadingSuppliers
                  ? 'Loading…'
                  : _suppliers.isEmpty
                  ? 'No available approved internal supplier for this category'
                  : 'Select a supplier',
              options: [
                for (final entry in supplierLabels.entries)
                  if (entry.key == row.supplierId ||
                      !_rows.any(
                        (other) => other != row && other.supplierId == entry.key,
                      ))
                    entry.value,
              ],
              onSelected: (label) => setState(() {
                row.supplierId = supplierLabels.entries
                    .firstWhere((e) => e.value == label)
                    .key;
              }),
            ),
          ),
          // Item related cells (commented out)
          // ...[
          //   _box(
          //     w(),
          //     _select(
          //       value: line?.usn,
          //       hint: 'All USNs (default)',
          //       options: [for (final l in widget.lines) l.usn],
          //       onSelected: (usn) => setState(() {
          //         row.itemId = widget.lines
          //             .firstWhere((l) => l.usn == usn)
          //             .itemId;
          //       }),
          //     ),
          //   ),
          //   _box(
          //     w(),
          //     Text(
          //       line?.itemName ?? 'All Items',
          //       style: line == null ? _hint : _cell,
          //       overflow: TextOverflow.ellipsis,
          //     ),
          //   ),
          // ],
          _box(w(), _dateInput(row, delivery: false)),
          _box(
            w(),
            _textInput(row.offerPrice, 'Enter offer price', number: true),
          ),
          _box(
            w(),
            _textInput(
              row.negotiatedPrice,
              'Enter negotiated price',
              number: true,
            ),
          ),
          // _box(w(), _textInput(row.capacity, 'Enter capacity')),
          _box(w(), _dateInput(row, delivery: true)),
          // _box(w(), _paperInput(row, _Paper.material)),
          // _box(w(), _paperInput(row, _Paper.dataSheet)),
          _box(w(), _paperInput(row, _Paper.quotation)),
          _box(
            w(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Comment icon
                Tooltip(
                  message: hasComment ? row.comment : 'Add a comment',
                  child: InkWell(
                    onTap: _saving ? null : () => _editComment(row),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Image.asset(
                            'assets/icons/comment.png',
                            width: 20,
                            height: 20,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.chat_outlined, size: 20),
                          ),
                          if (hasComment)
                            const Positioned(
                              top: 0,
                              right: 0,
                              child: CircleAvatar(
                                radius: 3.5,
                                backgroundColor: Color(0xFFFF383C),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Delete icon
                if (!_editing) ...[
                  const SizedBox(width: 14),
                  InkWell(
                    onTap: _saving ? null : () => _removeRow(row),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: Image.asset(
                          'assets/icons/delete_popup.png',
                          width: 20,
                          height: 20,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: Color(0xFFFF383C),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            align: Alignment.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.pageBackground,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1800, maxHeight: 800),
        child: AppSelectionArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Text(
                        _editing ? 'Edit Supplier Offer' : 'Select Supplier',
                        style: _cell.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (!_editing) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Add another supplier',
                          child: InkWell(
                            onTap: _saving ? null : _addRow,
                            customBorder: const CircleBorder(),
                            child: const Icon(
                              Icons.add_circle,
                              size: 24,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      InkWell(
                        onTap: _close,
                        child: const Icon(
                          Icons.close,
                          size: 20,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        // Popup wider than the table: stretch the columns.
                        _avail = box.maxWidth;

                        final header = Container(
                          height: 44,
                          color: const Color(0xFFF7F7F7),
                          child: Row(
                            children: [
                              for (final (label, width) in _columns)
                                _box(
                                  width,
                                  Text(
                                    label,
                                    style: _cell.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  align: label == 'SL' || label == 'Action'
                                      ? Alignment.center
                                      : Alignment.centerLeft,
                                ),
                            ],
                          ),
                        );

                        return Scrollbar(
                          controller: _hScroll,
                          thumbVisibility: true,
                          interactive: true,
                          notificationPredicate: (n) => n.depth == 0,
                          child: SingleChildScrollView(
                            controller: _hScroll,
                            scrollDirection: Axis.horizontal,
                            child: ScrollConfiguration(
                              behavior: ScrollConfiguration.of(
                                context,
                              ).copyWith(scrollbars: false),
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    header,
                                    for (var i = 0; i < _rows.length; i++)
                                      _row(i, _rows[i]),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Text(
                    _error!,
                    style: _cell.copyWith(color: const Color(0xFFD32F2F)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: PrimaryButton(
                    label: _saving
                        ? 'Saving…'
                        : (_editing ? 'Save' : 'Add Now'),
                    height: 44,
                    width: 140,
                    borderRadius: 4,
                    onPressed: _saving || _loadingSuppliers ? null : _submit,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
