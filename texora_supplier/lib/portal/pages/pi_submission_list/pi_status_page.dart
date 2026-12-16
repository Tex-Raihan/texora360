import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/universalfileuploder&downloder/universal_file_downloder.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora_supplier/portal/models/supplier_pi_model.dart';
import 'package:texora_supplier/portal/widgets/pi_common_section.dart';
import 'package:texora_supplier/supplier_paths.dart';

/// A PI as it was sent, read-only. Opened as `SupplierPaths.piStatus?pi=<id>`.
class PiStatusPage extends StatefulWidget {
  const PiStatusPage({super.key, this.piId, this.api});

  final int? piId;
  final FetchApi? api;

  @override
  State<PiStatusPage> createState() => _PiStatusPageState();
}

class _PiStatusPageState extends State<PiStatusPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  late Future<SupplierPi?> _pi = _load();

  Future<SupplierPi?> _load() async {
    final id = widget.piId;
    if (id == null) return null;
    try {
      return SupplierPi.fromJson(await _api.fetchMyPi(id));
    } on BuyerApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SupplierPi?>(
    future: _pi,
    builder: (context, snapshot) {
      final pi = snapshot.data;
      return PiPageScaffold(
        header: PiPageHeader(
          title: 'PI Status',
          chip: pi == null ? null : PiStatusChip(status: pi.status),
          crumbs: const ['Dashboard', 'PI Submission List', 'PI Status'],
          onCrumbTap: (i) {
            if (i == 0) context.go(SupplierPaths.dashboard);
            if (i == 1) context.go(SupplierPaths.piSubmission);
          },
          actions: [
            if (pi != null && pi.isReturned)
              PiActionButton(
                label: 'Correct PI',
                icon: Icons.edit_outlined,
                onTap: () =>
                    context.go('${SupplierPaths.issuePi}?pi=${pi.id}'),
              ),
          ],
        ),
        body: snapshot.connectionState != ConnectionState.done
            ? const Center(child: CircularProgressIndicator())
            : snapshot.hasError
            ? PiPageMessage(
                'Could not load the PI.',
                action: 'Retry',
                onAction: () => setState(() {
                  _pi = _load();
                }),
              )
            : pi == null
            ? PiPageMessage(
                'This PI was not found.',
                action: 'Back to PI Submission List',
                onAction: () => context.go(SupplierPaths.piSubmission),
              )
            : AppSelectionArea(
                child: Column(
                  children: [
                    if (pi.isReturned) PiReturnNotice(pi.returnReason),
                    PiCommonSection(
                      editable: false,
                      details: pi.details,
                      lines: pi.lines,
                      onBookingTap: pi.lines.length != 1
                          ? null
                          : () => context.go(
                              '${SupplierPaths.bookingDetails}'
                              '?id=${pi.lines.single.bookingId}',
                            ),
                      charges: pi.charges,
                    ),
                    const SizedBox(height: 16),
                    PiOthersCard(
                      files: pi.documents,
                      terms: pi.terms,
                      remarks: pi.remarks,
                      onOpenFile: (f) => UniversalFileDownloader.downloadFile(
                        fileUrl: f.url,
                        context: context,
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
      );
    },
  );
}
