import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/universalfileuploder&downloder/universal_file_downloder.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora_supplier/portal/models/pi_models.dart';
import 'package:texora_supplier/portal/models/supplier_pi_model.dart';
import 'package:texora_supplier/portal/widgets/pi_common_section.dart';
import 'package:texora_supplier/supplier_paths.dart';

/// The PI form: a new PI for one booking ([bookingId]), a saved draft or a
/// returned PI ([piId]), or with neither a new bulk PI whose bookings are picked here.
/// The server checks what a PI needs; its message is shown as it is.
class IssuePiPage extends StatefulWidget {
  const IssuePiPage({super.key, this.bookingId, this.piId, this.api});

  final int? bookingId;
  final int? piId;
  final FetchApi? api;

  @override
  State<IssuePiPage> createState() => _IssuePiPageState();
}

class _IssuePiPageState extends State<IssuePiPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  late Future<void> _loading = _load();

  /// The PI's id once it is saved.
  late int? _piId = widget.piId;

  /// Why there is nothing to fill in, e.g. the booking already has a PI.
  String? _unavailable;

  PiDetails _details = PiDetails();

  /// The bookings that can be on this PI; [_lines] are the ones that are.
  /// The same objects, so a typed PI QTY survives a change of selection.
  List<SupplierPiLine> _options = [];
  List<SupplierPiLine> _lines = [];
  List<PiCharge> _charges = [];
  List<PiAttachment> _files = [];
  final _terms = TextEditingController();
  final _remarks = TextEditingController();

  /// Draft until the PI was returned.
  String _status = SupplierPi.draft;
  String _returnReason = '';

  bool _busy = false;
  bool _uploading = false;

  Future<void> _load() async {
    final free = (await _api.fetchMyPiBookings())
        .map(SupplierPiLine.fromJson)
        .toList();

    if (widget.piId case final id?) {
      final SupplierPi pi;
      try {
        pi = SupplierPi.fromJson(await _api.fetchMyPi(id));
      } on BuyerApiException catch (e) {
        if (e.statusCode != 404) rethrow;
        _unavailable = 'This PI was not found.';
        return;
      }
      if (!pi.isEditable) {
        _unavailable = 'This PI has already been sent.';
        return;
      }
      _status = pi.status;
      _returnReason = pi.returnReason;
      _details = pi.details;
      _lines = pi.lines;
      _options = [...pi.lines, ...free];
      _charges = pi.charges;
      _files = pi.documents;
      _terms.text = pi.terms;
      _remarks.text = pi.remarks;
    } else if (widget.bookingId case final id?) {
      _options = free.where((l) => l.bookingId == id).toList();
      if (_options.isEmpty) {
        _unavailable =
            'This booking is not confirmed yet, or already has a PI.';
        return;
      }
      _setLines(_options);
    } else {
      _options = free;
      if (free.isEmpty) {
        _unavailable = 'You have no confirmed booking without a PI.';
      }
    }
  }

  @override
  void dispose() {
    _terms.dispose();
    _remarks.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  /// Puts [lines] on the PI, taking what they say for what is still blank.
  void _setLines(List<SupplierPiLine> lines) {
    _lines = lines;
    _details.bookingNos = lines.map((l) => l.bookingNo).join(', ');
    if (lines.isEmpty) return;
    final first = lines.first;
    if (first.currency.isNotEmpty) _details.currency = first.currency;
    if (_details.paymentTerm.isEmpty) _details.paymentTerm = first.paymentTerm;
    _details.deliveryDate ??= first.requiredDate;
  }

  void _pickBookings(List<String> bookingNos) {
    final lines = [
      for (final l in _options)
        if (bookingNos.contains(l.bookingNo)) l,
    ];
    if (lines.map((l) => l.currency).toSet().length > 1) {
      _toast('All bookings on a PI must have the same currency');
      return;
    }
    setState(() => _setLines(lines));
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _upload() async {
    if (_uploading) return;
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final url = await _api.uploadFile(
        await picked.readAsBytes(),
        picked.name,
        path: '/supplier-portal/upload',
      );
      if (url.isEmpty) throw StateError('no file URL');
      if (!mounted) return;
      setState(() => _files.add(PiAttachment(name: picked.name, url: url)));
    } on BuyerApiException catch (e) {
      if (mounted) _toast('${picked.name} was not uploaded: ${e.message}');
    } catch (_) {
      if (mounted) _toast('${picked.name} was not uploaded. Please try again.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Map<String, dynamic> _body({required bool submit}) => {
    'submit': submit,
    'piNumber': _details.piNumber,
    'piDate': piIsoDate(_details.piDate),
    'validUntil': piIsoDate(_details.validUntil),
    'deliveryDate': piIsoDate(_details.deliveryDate),
    'paymentTerm': _details.paymentTerm,
    'terms': _terms.text,
    'remarks': _remarks.text,
    'charges': [
      for (final c in _charges)
        if (!c.isBlank) {'name': c.name, 'amount': c.amount ?? 0},
    ],
    'documents': [
      for (final f in _files) {'name': f.name, 'url': f.url},
    ],
    'lines': [
      for (final l in _lines) {'bookingId': l.bookingId, 'qty': l.qty},
    ],
  };

  Future<void> _save({required bool submit}) async {
    setState(() => _busy = true);
    try {
      final pi = SupplierPi.fromJson(
        await _api.saveMyPi(_body(submit: submit), id: _piId),
      );
      if (!mounted) return;
      _piId = pi.id;
      if (submit) {
        _toast('${pi.details.piNumber} sent');
        context.go('${SupplierPaths.piStatus}?pi=${pi.id}');
      } else {
        _toast(pi.isReturned ? 'Changes saved, not sent yet' : 'Draft saved');
      }
    } on BuyerApiException catch (e) {
      if (mounted) _toast(_sentence(e.message));
    } catch (_) {
      if (mounted) _toast('Could not reach the server. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _sentence(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  Future<void> _send() async {
    final charges = _charges.fold<double>(0, (s, c) => s + (c.amount ?? 0));
    final total = _lines.fold<double>(charges, (s, l) => s + l.value);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send PI'),
        content: Text(
          'Send ${_details.piNumber.trim()} for '
          '${_lines.length} ${_lines.length == 1 ? 'booking' : 'bookings'}, '
          'total ${_details.currency} ${piFmtMoney(total)} with charges? '
          'It can only be changed afterwards if it is returned to you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _save(submit: true);
  }

  List<Widget> _buttons({double? height}) {
    final enabled = !_busy && !_uploading;
    return [
      PiActionButton(
        label: _status == SupplierPi.returned
            ? 'Save changes'
            : 'Save as draft',
        icon: Icons.save_outlined,
        dark: false,
        height: height,
        onTap: enabled ? () => _save(submit: false) : null,
      ),
      PiActionButton(
        label: 'Send PI',
        icon: Icons.send_outlined,
        height: height,
        onTap: enabled ? _send : null,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) {
      final loaded = snapshot.connectionState == ConnectionState.done;
      final ready = loaded && !snapshot.hasError && _unavailable == null;
      final title = widget.bookingId == null && widget.piId == null
          ? 'Create Bulk PI'
          : 'Issue PI';
      return PiPageScaffold(
        header: PiPageHeader(
          title: title,
          chip: ready ? PiStatusChip(status: _status) : null,
          crumbs: ['Dashboard', 'PI Submission List', title],
          onCrumbTap: (i) {
            if (i == 0) context.go(SupplierPaths.dashboard);
            if (i == 1) context.go(SupplierPaths.piSubmission);
          },
          actions: ready ? _buttons() : const [],
        ),
        body: !loaded
            ? const Center(child: CircularProgressIndicator())
            : snapshot.hasError
            ? PiPageMessage(
                'Could not load the PI.',
                action: 'Retry',
                onAction: () => setState(() {
                  _loading = _load();
                }),
              )
            : _unavailable != null
            ? PiPageMessage(
                _unavailable!,
                action: 'Back to PI Submission List',
                onAction: () => context.go(SupplierPaths.piSubmission),
              )
            : _form(),
      );
    },
  );

  Widget _form() => AppSelectionArea(
    child: Column(
      children: [
        if (_status == SupplierPi.returned) PiReturnNotice(_returnReason),
        PiCommonSection(
          editable: true,
          details: _details,
          lines: _lines,
          // A PI opened for one booking stays with it.
          bookingOptions: widget.bookingId != null
              ? null
              : [for (final l in _options) l.bookingNo],
          selectedBookings: [for (final l in _lines) l.bookingNo],
          onBookingsChanged: _pickBookings,
          charges: _charges,
        ),
        const SizedBox(height: 16),
        PiDocumentsCard(
          termController: _terms,
          remarksController: _remarks,
          onUpload: _upload,
          uploadStatus: _uploading ? 'Your file is being uploaded' : null,
          files: _files,
          onOpenFile: (f) => UniversalFileDownloader.downloadFile(
            fileUrl: f.url,
            context: context,
          ),
          onRemoveFile: (f) => setState(() => _files.remove(f)),
        ),
        PiBottomBar(children: _buttons(height: 40)),
      ],
    ),
  );
}
