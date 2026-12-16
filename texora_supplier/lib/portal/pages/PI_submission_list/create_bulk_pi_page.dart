import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora_supplier/portal/models/pi_models.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora_supplier/portal/widgets/pi_common_section.dart';

/// Create Bulk PI: one PI for several bookings. The supplier picks the
/// bookings, the lines of those bookings appear, then the PI is filled and
/// sent (or saved as a draft) exactly like Issue PI.
/// Opened from the "Create Bulk PI" button of the PI Submission List.
class CreateBulkPiPage extends StatefulWidget {
  const CreateBulkPiPage({super.key});

  @override
  State<CreateBulkPiPage> createState() => _CreateBulkPiPageState();
}

class _CreateBulkPiPageState extends State<CreateBulkPiPage> {
  // Dummy data: real values will come from the API.
  // 5 bookings, 2 lines each, taken from the 10 dummy PI lines.
  static const _linesPerBooking = 2;
  final List<String> _bookingOptions = List.generate(
    5,
    (i) => 'BKN-${2464317 + i}',
  );
  final List<PiLine> _allLines = piLinesDummy();

  final PiDetails _details = PiDetails(bookingId: '');
  final List<PiCharge> _charges = [PiCharge()];

  final TextEditingController _term = TextEditingController();
  final TextEditingController _remarks = TextEditingController();

  List<String> _selectedBookings = [];

  /// Lines of the selected bookings (the same PiLine objects each time, so
  /// a typed PI QTY is kept when the selection changes).
  List<PiLine> _lines = [];

  /// e.g. 'Your file is being uploaded'. Null hides the status line.
  String? _uploadStatus;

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

  void _onBookingsChanged(List<String> ids) {
    final lines = <PiLine>[];
    for (final id in ids) {
      final start = _bookingOptions.indexOf(id) * _linesPerBooking;
      lines.addAll(_allLines.skip(start).take(_linesPerBooking));
    }
    setState(() {
      _selectedBookings = ids;
      _lines = lines;
      _details.bookingId = ids.join(', ');
    });
  }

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
    if (_selectedBookings.isEmpty) {
      _toast('Select at least one booking');
      return;
    }
    if (d.piNumber.trim().isEmpty) {
      _toast('Enter your PI number');
      return;
    }
    if (d.piDate == null || d.validUntil == null || d.deliveryDate == null) {
      _toast('Select PI Date, Valid Until and Delivery Date');
      return;
    }
    if (_lines.every((l) => l.piQty <= 0)) {
      _toast('Enter PI QTY for at least one line');
      return;
    }
    if (_term.text.trim().isEmpty) {
      _toast('Enter the Term & Condition');
      return;
    }
    // TODO: call the API to send the bulk PI.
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
        title: 'Create PI',
        chip: const PiStatusChip(kind: PiChipKind.draft),
        crumbs: const ['Dashboard', 'PI Submission List', 'Create Bulk PI'],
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
              // Bulk: "Booking" becomes a multi-select.
              bookingOptions: _bookingOptions,
              selectedBookings: _selectedBookings,
              onBookingsChanged: _onBookingsChanged,
              charges: _charges,
              onExport: () {}, // TODO: export invoice
              onPrint: () {}, // TODO: print invoice
              onUsnTap: (line) {}, // TODO: open USN details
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