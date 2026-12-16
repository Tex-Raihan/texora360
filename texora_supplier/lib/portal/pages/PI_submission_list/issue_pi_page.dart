import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora_supplier/portal/models/pi_models.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_details_page.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora_supplier/portal/widgets/pi_common_section.dart';

/// Issue PI: the supplier fills a PI for a booking and sends it (or saves a
/// draft). Opened as `SupplierPaths.issuePi?id=<bookingId>`.
/// Resubmit PI (from a returned PI) lands here too.
class IssuePiPage extends StatefulWidget {
  final String? bookingId;
  const IssuePiPage({super.key, this.bookingId});

  @override
  State<IssuePiPage> createState() => _IssuePiPageState();
}

class _IssuePiPageState extends State<IssuePiPage> {
  late final PiDetails _details;
  late final List<PiLine> _lines;
  final List<PiCharge> _charges = [PiCharge()];

  final TextEditingController _term = TextEditingController();
  final TextEditingController _remarks = TextEditingController();

  /// e.g. 'Your file is being uploaded'. Null hides the status line.
  String? _uploadStatus;

  String get _bookingId => _details.bookingId;

  @override
  void initState() {
    super.initState();
    // Dummy data: real value will come from the API.
    final id = widget.bookingId;
    _details = PiDetails(
      bookingId: (id == null || id.isEmpty) ? 'BKN-2464317' : id,
    );
    _lines = piLinesDummy();
  }

  @override
  void dispose() {
    _term.dispose();
    _remarks.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openBooking() => showBookingItemBiddingDialog(context, _bookingId);

  Future<void> _upload() async {
    // TODO: pick a file and upload it. Dummy: show the status for 2 seconds.
    setState(() => _uploadStatus = 'Your file is being uploaded');
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() => _uploadStatus = null);
  }

  void _saveDraft() {
    // TODO: call the API to save the draft.
    _toast('Draft saved');
  }

  void _send() {
    final d = _details;
    if (d.piNumber.trim().isEmpty) {
      _toast('Enter your PI number');
      return;
    }
    if (d.piDate == null || d.validUntil == null || d.deliveryDate == null) {
      _toast('Select PI Date, Valid Until and Delivery Date');
      return;
    }
    if (_term.text.trim().isEmpty) {
      _toast('Enter the Term & Condition');
      return;
    }
    // TODO: call the API to send the PI (lines + _charges + documents).
    _toast('PI sent');
    context.go(SupplierPaths.piSubmission);
  }

  @override
  Widget build(BuildContext context) {
    final saveButton = PiActionButton(
      label: 'Save as draft',
      icon: Icons.save_outlined,
      dark: false,
      onTap: _saveDraft,
    );
    final sendButton = PiActionButton(
      label: 'Send PI',
      icon: Icons.send_outlined,
      onTap: _send,
    );

    return PiPageScaffold(
      header: PiPageHeader(
        title: 'Issue PI',
        chip: const PiStatusChip(kind: PiChipKind.draft),
        crumbs: const ['Dashboard', 'PI Submission List', 'Issue PI'],
        // 0 = Dashboard, 1 = PI Submission List, 2 = current page.
        onCrumbTap: (i) {
          if (i == 0) context.go(SupplierPaths.dashboard);
          if (i == 1) context.go(SupplierPaths.piSubmission);
        },
        actions: [saveButton, sendButton],
      ),
      body: AppSelectionArea(
        child: Column(
          children: [
            PiCommonSection(
              mode: PiLinesMode.draft,
              details: _details,
              lines: _lines,
              linesTitle: 'PI lines',
              requiredDateLabel: 'Delivery Date',
              onBookingTap: _openBooking,
              charges: _charges,
              onExport: () {}, // TODO: export invoice
              onPrint: () {}, // TODO: print invoice
              onUsnTap: (line) {}, // TODO: open USN details
              // currencyFlag: Image.asset('assets/icons/us_flag.png', width: 18),
            ),
            const SizedBox(height: 16),
            PiDocumentsCard(
              termController: _term,
              remarksController: _remarks,
              onUpload: _upload,
              uploadStatus: _uploadStatus,
            ),
            PiBottomBar(
              children: [
                PiActionButton(
                  label: 'Save as draft',
                  icon: Icons.save_outlined,
                  dark: false,
                  height: 40,
                  onTap: _saveDraft,
                ),
                PiActionButton(
                  label: 'Send PI',
                  icon: Icons.send_outlined,
                  height: 40,
                  onTap: _send,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}