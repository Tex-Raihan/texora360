import 'package:flutter/material.dart';

import '../../../data/supplier_business_options.dart';
import '../../../model/status/statusmap.dart';
import '../../../model/supplier/supplier_business_change_model.dart';
import '../../../model/supplier/supplier_buyer_nomination_model.dart';
import '../../../model/supplier/supplier_model.dart';
import '../../../model/supplier/supplier_insights_model.dart';
import '../../../services/auth_storage.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/file_download.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buyer_form_table_widget.dart' show TableStatusPillCell;
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/costing_activity_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/nomination_type_pill.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/supplier_business_config_section.dart';
import '../../../widgets/supplier_details_table_section.dart';
import '../../../widgets/supplier_info_dialog.dart';
import '../../../widgets/supplier_summary_card.dart';
import '../../../widgets/universal_table_widget.dart';
import '../role permission/permission_labels.dart';
import 'supplier_business_changes_review.dart';
import 'supplier_overview_cards.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "25 Oct, 2025", or "-" when [date] is missing.
String _formatDate(DateTime? date) => date == null
    ? '-'
    : '${date.day.toString().padLeft(2, '0')} ${_months[date.month - 1]}, ${date.year}';

String _formatIsoDate(String iso) => _formatDate(DateTime.tryParse(iso));

/// "14 Oct 2026, 11:40 AM" (local time), or "—" when [date] is missing.
String _formatDateTime(DateTime? date) {
  if (date == null) return '—';
  final d = date.toLocal();
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final period = d.hour < 12 ? 'AM' : 'PM';
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} '
      '${d.year}, ${hour.toString().padLeft(2, '0')}:$minute $period';
}

/// 12000 -> "12,000".
String _thousands(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// The required fields a saved draft still lacks; the same ones Add Supplier
/// checks on Submit. Credit days and limit are not listed: 0 is a valid value.
List<String> _missingFields(Supplier s) {
  bool blank(String value) => value.trim().isEmpty;
  return [
    if (s.supplierName.trim().length < 2) 'Supplier name',
    if (blank(s.email)) 'Email',
    if (blank(s.phoneNumber)) 'Phone number',
    if (blank(s.website)) 'Website',
    if (s.employeeCount <= 0) 'Number of employees',
    if (blank(s.country)) 'Country',
    if (blank(s.city)) 'City',
    if (blank(s.factoryType)) 'Factory type',
    if (s.yearEstablished <= 0) 'Year of established',
    if (blank(s.address)) 'Address',
    if (blank(s.payment.paymentTerms)) 'Payment terms',
    if (blank(s.bank.bankName)) 'Bank name',
    if (blank(s.bank.branchName)) 'Branch name',
    if (blank(s.bank.accountHolderName)) 'Account holder name',
    if (blank(s.bank.accountNumber)) 'Account number',
    if (blank(s.bank.swiftCode)) 'SWIFT code',
    if (blank(s.bank.bankCountry)) 'Bank country',
    if (s.businessConfigs.isEmpty) 'Business configuration',
    if (s.certifications.isEmpty ||
        s.certifications.any((c) => blank(c.certificateFileUrl)))
      'Certification (name and file)',
    for (final slot in SupplierDocumentSlot.values)
      if (slot.isRequired && blank(s.documents.urlFor(slot))) slot.label,
  ];
}

/// Supplier detail page — loads the supplier from GET /suppliers/:id.
class SupplierDetailsPage extends StatefulWidget {
  final int supplierId;

  /// The API client; tests pass one with a mock HTTP client.
  final FetchApi? api;

  const SupplierDetailsPage({super.key, required this.supplierId, this.api});

  @override
  State<SupplierDetailsPage> createState() => _SupplierDetailsPageState();
}

class _SupplierDetailsPageState extends State<SupplierDetailsPage> {
  late final _fetchApi = widget.api ?? FetchApi();
  Supplier? _supplier;
  SupplierInsights? _insights;
  bool _isLoading = true;
  String? _error;

  /// The supplier's own Business Configuration change requests, newest
  /// first.
  List<SupplierBusinessConfigChange> _changes = const [];

  /// The buyers that nominate the supplier, and the nominations it declared
  /// itself; null when they couldn't be read (the declared ones on the
  /// supplier then show alone).
  SupplierBuyerNominations? _nominations;

  /// The signed-in user's role — decides which approval button (if any)
  /// the top bar shows.
  String _role = '';
  bool _isAdvancing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    // A client passed in belongs to the caller.
    if (widget.api == null) _fetchApi.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final roleFuture = AuthStorage.role;
      final nominationsFuture = _loadNominations();
      final results = await Future.wait([
        _fetchApi.fetchSupplier(widget.supplierId),
        _fetchApi.fetchSupplierInsights(widget.supplierId),
      ]);
      final supplier = results[0] as Supplier;
      final insights = results[1] as SupplierInsights;
      final changes = await _loadChanges();
      final role = await roleFuture;
      final nominations = await nominationsFuture;
      if (!mounted) return;
      setState(() {
        _supplier = supplier;
        _insights = insights;
        _changes = changes;
        _nominations = nominations;
        _role = role ?? '';
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _isLoading = false;
      });
    }
  }

  /// The supplier's nominations (GET /suppliers/:id/buyer-nominations);
  /// null when they can't be read.
  Future<SupplierBuyerNominations?> _loadNominations() async {
    try {
      return await _fetchApi.fetchSupplierBuyerNominations(widget.supplierId);
    } catch (_) {
      return null;
    }
  }

  /// The change requests; none when they can't be read (the table then
  /// shows the approved rows alone).
  Future<List<SupplierBusinessConfigChange>> _loadChanges() async {
    try {
      return await _fetchApi.fetchSupplierBusinessConfigChanges(
        widget.supplierId,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Reloads the supplier (its live rows change once the CEO approves) and
  /// its change requests after a review, without the full-page spinner.
  Future<void> _reloadBusiness() async {
    try {
      final supplier = await _fetchApi.fetchSupplier(widget.supplierId);
      final changes = await _loadChanges();
      if (!mounted) return;
      setState(() {
        _supplier = supplier;
        _changes = changes;
      });
    } catch (_) {
      // The page keeps what it showed.
    }
  }

  bool _hasRole(String role) =>
      _role.trim().toLowerCase() == role.toLowerCase();

  /// The approval button for this user and this supplier's status:
  ///   - Source reviews a submitted *external* supplier (accept/reject with
  ///     a comment, in a dialog);
  ///   - Audit sends a pending internal supplier — or an external one Source
  ///     accepted — for approval;
  ///   - CEO approves one that was sent.
  /// Each button stays on the page once its step is done, just disabled.
  _ApprovalAction? get _approvalAction {
    final supplier = _supplier;
    if (supplier == null) return null;
    final status = supplier.status;
    if (status == supplierDraftStatus &&
        !supplier.isExternal &&
        (_hasRole('Source') || _hasRole('ADMIN'))) {
      return const _ApprovalAction(
        label: 'Submit to Audit',
        step: _ApprovalStep.submitDraft,
      );
    }
    // New records use the explicit Source Verified status. The timestamp
    // fallback keeps older accepted records usable during migration.
    final sourceAccepted =
        supplier.isExternal &&
        (status == supplierSourceVerifiedStatus ||
            supplier.sourceReviewedAt != null) &&
        status != supplierRejectedStatus;

    if (_hasRole('Source') && supplier.isExternal) {
      if (status == supplierAddStatus && !sourceAccepted) {
        return const _ApprovalAction(
          label: 'Review Supplier',
          step: _ApprovalStep.sourceReview,
        );
      }
      if (sourceAccepted) {
        return const _ApprovalAction(
          label: 'Accepted',
          step: _ApprovalStep.sourceReview,
          enabled: false,
        );
      }
      if (status == supplierRejectedStatus &&
          supplier.sourceReviewedAt != null) {
        return const _ApprovalAction(
          label: 'Rejected',
          step: _ApprovalStep.sourceReview,
          enabled: false,
        );
      }
    }

    if (_hasRole('Audit')) {
      // An external supplier reaches Audit only after Source accepted it.
      final ready =
          (status == supplierAddStatus ||
              status == supplierSourceVerifiedStatus) &&
          (!supplier.isExternal || sourceAccepted);
      if (ready) {
        return const _ApprovalAction(
          label: 'Submit for Approval',
          step: _ApprovalStep.sendForApproval,
        );
      }
      if (status == supplierSentForApprovalStatus ||
          status == supplierActiveStatus) {
        return const _ApprovalAction(
          label: 'Submitted for Approval',
          step: _ApprovalStep.sendForApproval,
          enabled: false,
        );
      }
    }

    // CEO's button likewise stays, disabled, once the supplier is approved.
    if (_hasRole('CEO')) {
      if (status == supplierSentForApprovalStatus) {
        return const _ApprovalAction(
          label: 'Approve',
          step: _ApprovalStep.finalApprove,
        );
      }
      if (status == supplierActiveStatus) {
        return const _ApprovalAction(
          label: 'Approved',
          step: _ApprovalStep.finalApprove,
          enabled: false,
        );
      }
    }
    return null;
  }

  Future<void> _advance(_ApprovalAction action) async {
    final supplier = _supplier;
    if (supplier == null || _isAdvancing) return;

    // A draft is submitted only with every required field filled.
    if (action.step == _ApprovalStep.submitDraft) {
      final missing = _missingFields(supplier);
      if (missing.isNotEmpty) {
        _toast(
          'Please fill the required fields before submitting: '
          '${missing.join(', ')}',
        );
        return;
      }
    }

    // Source decides in a dialog first; closing it cancels.
    _SourceDecision? decision;
    if (action.step == _ApprovalStep.sourceReview) {
      decision = await showDialog<_SourceDecision>(
        context: context,
        builder: (_) =>
            _SourceReviewDialog(supplierName: supplier.supplierName),
      );
      if (decision == null || !mounted) return;
    }

    setState(() => _isAdvancing = true);
    try {
      final Supplier updated;
      final String done;
      switch (action.step) {
        case _ApprovalStep.sourceReview:
          updated = await _fetchApi.sourceReviewSupplier(
            supplier.id,
            accept: decision!.accept,
            comment: decision.comment,
          );
          done = decision.accept
              ? 'Supplier accepted — sent to Audit'
              : 'Supplier rejected — sent back to the supplier';
        case _ApprovalStep.sendForApproval:
          updated = await _fetchApi.sendSupplierForApproval(supplier.id);
          done = 'Supplier sent for approval';
        case _ApprovalStep.finalApprove:
          updated = await _fetchApi.finalApproveSupplier(supplier.id);
          done = 'Supplier approved';
        case _ApprovalStep.submitDraft:
          updated = await _fetchApi.patchSupplier(supplier.id, {
            'status': supplierAddStatus,
          }, version: supplier.meta.version);
          done = 'Supplier submitted to Audit';
      }
      if (!mounted) return;
      setState(() => _supplier = updated);
      _toast(done);
    } catch (e) {
      if (mounted) _toast('Failed: $e');
    } finally {
      if (mounted) setState(() => _isAdvancing = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// "Send portal invite" / "Resend invite": an approved internal supplier's
  /// supplier-portal login, for Source (and Admin). backend2 checks
  /// supplier:write too. Null when not offered.
  String? get _inviteLabel {
    final supplier = _supplier;
    if (supplier == null ||
        supplier.isExternal ||
        supplier.status != supplierActiveStatus ||
        !(_hasRole('Source') || _hasRole('ADMIN'))) {
      return null;
    }
    return supplier.portalInvitedAt == null
        ? 'Send portal invite'
        : 'Resend invite';
  }

  bool _inviting = false;

  Future<void> _sendInvite() async {
    final supplier = _supplier;
    if (supplier == null || _inviting) return;
    final email = supplier.email.trim();
    final sure = await showConfirmationPopup(
      context,
      message: email.isEmpty
          ? 'Send ${supplier.supplierName} its supplier portal invite?'
          : 'Email ${supplier.supplierName} a link to set its supplier '
                'portal password at $email?',
    );
    if (sure != true || !mounted) return;
    setState(() => _inviting = true);
    try {
      final updated = await _fetchApi.sendSupplierPortalInvite(supplier.id);
      if (!mounted) return;
      setState(() => _supplier = updated);
      _toast('Invite sent to ${updated.email}');
    } catch (e) {
      if (mounted) _toast('Could not send the invite: $e');
    } finally {
      if (mounted) setState(() => _inviting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = _approvalAction;
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SupplierDetailsTopBar(
                approvalLabel: action == null
                    ? null
                    : (_isAdvancing ? 'Saving…' : action.label),
                approvalEnabled: action?.enabled ?? false,
                onApproval: action == null || !action.enabled || _isAdvancing
                    ? null
                    : () => _advance(action),
                inviteLabel: _inviteLabel == null
                    ? null
                    : (_inviting ? 'Sending…' : _inviteLabel),
                onInvite: _inviting ? null : _sendInvite,
              ),
              const SizedBox(height: 20),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    final supplier = _supplier;
    if (_error != null || supplier == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load supplier', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(
              _error ?? 'Supplier not found',
              style: AppTextStyles.tableData,
            ),
            const SizedBox(height: 16),
            SecondaryButton(label: 'Retry', onPressed: _load),
          ],
        ),
      );
    }
    return _SupplierDetailsContent(
      supplier: supplier,
      insights: _insights ?? const SupplierInsights(),
      changes: _changes,
      nominations: _nominations,
      pendingChanges: SupplierBusinessChangesReview(
        api: _fetchApi,
        supplierId: supplier.id,
        changes: _changes,
        role: _role,
        onReviewed: _reloadBusiness,
      ),
    );
  }
}

class _SupplierDetailsContent extends StatelessWidget {
  final Supplier supplier;
  final SupplierInsights insights;

  /// The supplier's Business Configuration change requests.
  final List<SupplierBusinessConfigChange> changes;

  /// The review section for the open ones (SupplierBusinessChangesReview).
  final Widget pendingChanges;

  /// The buyers that nominate the supplier; null when they couldn't be
  /// read.
  final SupplierBuyerNominations? nominations;

  const _SupplierDetailsContent({
    required this.supplier,
    required this.insights,
    required this.changes,
    required this.pendingChanges,
    this.nominations,
  });

  /// The nominations the supplier declared itself that aren't linked to a
  /// buyer yet.
  List<SupplierNomination> get _declared =>
      nominations?.declared ?? supplier.nominations;

  /// The uploaded Business Profile file, when it is an image the card can
  /// show; any other file type falls back to the placeholder.
  String get _profileImageUrl {
    final url = supplier.documents.urlFor(SupplierDocumentSlot.businessProfile);
    const images = {'png', 'jpg', 'jpeg', 'jfif', 'webp', 'gif'};
    return images.contains(remoteFileExtensionFrom(url)) ? url : '';
  }

  List<String> _distinct(Iterable<String> values) => [
    ...{
      for (final value in values)
        if (value.trim().isNotEmpty) value.trim(),
    },
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SupplierSummaryCard(
            supplierName: supplier.supplierName,
            supplierCode: '${supplier.id}',
            statusLabel: supplierStatusLabel(
              supplier.status,
              isExternal: supplier.isExternal,
            ),
            imageAsset: 'assets/images/profile .png',
            imageUrl: _profileImageUrl,
            certifications: _distinct(
              supplier.certifications.map((c) => c.certificateName),
            ),
            supplierSince: _formatDate(supplier.meta.createdAt),
            profileLastUpdate: _formatDate(supplier.meta.updatedAt),
            categories: _distinct(
              supplier.businessConfigs.map(
                (b) => supplierItemCategoryLabel(b.itemCategory),
              ),
            ),
            onSupplierInfoTap: () => showDialog<void>(
              context: context,
              builder: (_) => SupplierInfoDialog(supplier: supplier),
            ),
          ),
          if (!supplier.isExternal) ...[
            const SizedBox(height: 8),
            _PortalAccessNote(supplier: supplier),
          ],
          const SizedBox(height: 16),
          SupplierOverviewCards(insights: insights),
          const SizedBox(height: 16),
          SupplierBusinessConfigSection(
            rows: supplierBusinessConfigView(supplier.businessConfigs, changes),
            headerActions: [
              TextButton.icon(
                onPressed: () =>
                    showSupplierBusinessHistoryDialog(context, changes),
                icon: const Icon(Icons.history, size: 16),
                label: const Text('History'),
              ),
            ],
          ),
          if (changes.any((c) => c.isOpen)) ...[
            const SizedBox(height: 16),
            pendingChanges,
          ],
          const SizedBox(height: 16),
          SupplierDetailsTableSection(
            title: 'Certification',
            iconAsset: 'assets/icons/certification.png',
            columns: const [
              '#',
              'Name of Certificate',
              'Certificate Expire Date',
              'Certificate File',
            ],
            columnWidths: const {
              0: FlexColumnWidth(.35),
              1: FlexColumnWidth(3.35),
              2: FlexColumnWidth(1.55),
              3: FlexColumnWidth(2.7),
            },
            rows: [
              for (var i = 0; i < supplier.certifications.length; i++)
                [
                  _TextCell('${i + 1}'),
                  _TextCell(supplier.certifications[i].certificateName),
                  _TextCell(
                    _formatIsoDate(supplier.certifications[i].expiryDate),
                  ),
                  _FileCell(supplier.certifications[i].certificateFileUrl),
                ],
            ],
          ),
          const SizedBox(height: 16),
          // The buyers' Nominated items rows naming the supplier (#1853d):
          // made on the buyer's profile or the supplier's edit page.
          if (nominations != null) ...[
            SupplierDetailsTableSection(
              title: 'Buyer Nominations',
              iconAsset: 'assets/icons/nomination_config.png',
              columns: const [
                '#',
                'Buyer',
                'Item / process',
                'Brand',
                'Nomination proof',
                'Validity',
                'Type',
                'Status',
              ],
              columnWidths: const {
                0: FlexColumnWidth(.35),
                1: FlexColumnWidth(1.5),
                2: FlexColumnWidth(1.35),
                3: FlexColumnWidth(1.1),
                4: FlexColumnWidth(2),
                5: FlexColumnWidth(1),
                6: FlexColumnWidth(1.1),
                7: FlexColumnWidth(1),
              },
              rows: [
                for (final (i, n) in nominations!.nominations.indexed)
                  [
                    _TextCell('${i + 1}'),
                    _TextCell(
                      n.buyerCode.isEmpty
                          ? n.buyerName
                          : '${n.buyerCode} · ${n.buyerName}',
                    ),
                    _TextCell(n.itemCategory),
                    _TextCell(n.brand.isEmpty ? 'All brands' : n.brand),
                    _FileCell(n.evidenceUrl, width: 280),
                    _TextCell(_formatIsoDate(n.validityDate)),
                    NominationTypePill(supplierCount: n.supplierCount),
                    _NominationStatusCell(n),
                  ],
              ],
            ),
            if (_declared.isNotEmpty) const SizedBox(height: 16),
          ],
          if (nominations == null || _declared.isNotEmpty)
            SupplierDetailsTableSection(
              title: nominations == null
                  ? 'Nomination Configuration'
                  : 'Declared by Supplier (not linked to a buyer)',
              iconAsset: 'assets/icons/nomination_config.png',
              columns: const [
                '#',
                'Product Category',
                'Product sub-category',
                'Buyer Name',
                'Brand',
                'Nomination proof',
                'Nomination Validity',
              ],
              columnWidths: const {
                0: FlexColumnWidth(.35),
                1: FlexColumnWidth(1.35),
                2: FlexColumnWidth(1.35),
                3: FlexColumnWidth(1.1),
                4: FlexColumnWidth(1.1),
                5: FlexColumnWidth(2),
                6: FlexColumnWidth(1.2),
              },
              rows: [
                for (var i = 0; i < _declared.length; i++)
                  [
                    _TextCell('${i + 1}'),
                    _TextCell(_declared[i].productCategory),
                    _TextCell(_declared[i].productSubCategory),
                    _TextCell(_declared[i].buyerName),
                    _TextCell(_declared[i].brand),
                    _FileCell(_declared[i].nominationLetterUrl, width: 324),
                    _TextCell(
                      _formatIsoDate(_declared[i].nominationValidityDate),
                    ),
                  ],
              ],
            ),
          const SizedBox(height: 16),
          _OrderHistoryCard(rows: insights.orderHistory),
          const SizedBox(height: 16),
          _SupplierActivityCard(supplier: supplier),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _TextCell extends StatelessWidget {
  final String value;
  const _TextCell(this.value);

  @override
  Widget build(BuildContext context) => Text(
    value.isEmpty ? '-' : value,
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 12, color: Color(0xFF3E3E3E)),
  );
}

/// A buyer nomination's status: Expired once its validity has passed, else
/// Verified (the supplier is approved) or Pending.
class _NominationStatusCell extends StatelessWidget {
  final SupplierBuyerNomination nomination;
  const _NominationStatusCell(this.nomination);

  @override
  Widget build(BuildContext context) {
    if (nomination.expired) {
      return const TableStatusPillCell(
        label: 'Expired',
        background: AppColors.statusAtRiskBg,
        textColor: AppColors.statusAtRiskText,
      );
    }
    final verified =
        nomination.verificationStatus.toLowerCase() == 'verified';
    return TableStatusPillCell(
      label: verified ? 'Verified' : 'Pending',
      background: verified
          ? AppColors.statusGoodBg
          : AppColors.statusCriticalBg,
      textColor: verified
          ? AppColors.statusGoodText
          : AppColors.statusCriticalText,
    );
  }
}

/// An uploaded file's name with a download action, or "-" when nothing was
/// uploaded.
class _FileCell extends StatelessWidget {
  final String url;
  final double width;
  const _FileCell(this.url, {this.width = 366});

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return const _TextCell('');
    return InkWell(
      onTap: () => downloadRemoteFile(context, url),
      child: Container(
        width: width,
        height: 36,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0x0D000000),
          border: Border.all(color: const Color(0x33000000)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Image.asset('assets/icons/pdf.png', width: 14, height: 14),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                remoteFileNameFrom(url),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: Color(0xFF3E3E3E)),
              ),
            ),
            const SizedBox(width: 4),
            Image.asset(
              'assets/icons/downloadi.png',
              width: 14,
              height: 14,
              color: const Color(0xFF2084FF),
            ),
          ],
        ),
      ),
    );
  }
}

/// Approved supplier awards from the database. Booking, PO, LC and settlement
/// columns are deliberately omitted until those modules store a supplier ID.
class _OrderHistoryCard extends StatelessWidget {
  final List<SupplierOrderHistory> rows;

  const _OrderHistoryCard({required this.rows});

  static const _columns = [
    ForecastTableColumn(label: '', flex: 13, minWidth: 92),
    ForecastTableColumn(label: '', flex: 11, minWidth: 80),
    ForecastTableColumn(label: '', flex: 16, minWidth: 110),
    ForecastTableColumn(label: 'Bid Ref', flex: 11, minWidth: 86),
    ForecastTableColumn(label: 'Approved Date', flex: 12, minWidth: 96),
    ForecastTableColumn(label: 'Unit Price', flex: 11, minWidth: 84),
    ForecastTableColumn(label: 'Qty', flex: 11, minWidth: 84),
    ForecastTableColumn(label: 'Quotation', flex: 11, minWidth: 86),
    ForecastTableColumn(label: 'Total Value', flex: 12, minWidth: 92),
    ForecastTableColumn(label: 'Buyer', flex: 13, minWidth: 96),
    ForecastTableColumn(label: 'Factory', flex: 13, minWidth: 96),
    ForecastTableColumn(label: 'Status', flex: 12, minWidth: 92),
  ];

  @override
  Widget build(BuildContext context) {
    final tableRows = [
      for (final row in rows)
        [
          row.usn,
          row.category,
          row.itemName,
          row.bidId,
          _formatDate(row.approvedAt),
          '${row.currency} ${row.unitPrice.toStringAsFixed(2)}',
          '${_number(row.totalQty)} ${row.unit}',
          row.quotationId,
          '${row.currency} ${_number(row.totalValue)}',
          row.buyer,
          row.factory,
          row.statusLabel,
        ],
    ];
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Order History',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: Color(0xFF2F2F2F),
                ),
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                const naturalWidth = 1588.0;
                final visibleRowCount = tableRows.isEmpty
                    ? 1
                    : tableRows.length;
                final naturalHeight = 63.0 + visibleRowCount * 48.0 + 12;
                // The table columns use flex widths, so allow them to grow
                // with the card when the navigation rail is collapsed. Keep
                // the natural width only when it must be scaled down.
                final tableWidth = constraints.maxWidth > naturalWidth
                    ? constraints.maxWidth
                    : naturalWidth;
                final scale = constraints.maxWidth < naturalWidth
                    ? constraints.maxWidth / naturalWidth
                    : 1.0;

                return SizedBox(
                  height: naturalHeight * scale,
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: tableWidth,
                      height: naturalHeight,
                      child: ForecastTableWidget(
                        columns: _columns,
                        rows: [
                          if (tableRows.isEmpty)
                            const [
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('No approved order history'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                              _OrderHistoryCell('-'),
                            ],
                          for (final row in tableRows)
                            [
                              for (var i = 0; i < row.length; i++)
                                _OrderHistoryCell(row[i], isLink: i == 0),
                            ],
                        ],
                        showOuterBorder: false,
                        showBottomBorder: true,
                        groupLabels: const [
                          'USN',
                          'Category',
                          'Item',
                          'Bidding',
                          'Bidding',
                          'Approved Award',
                          'Approved Award',
                          'Approved Award',
                          'Approved Award',
                          'Buyer',
                          'Factory',
                          'Status',
                        ],
                        groupedMainHeaderHeight: 35,
                        groupedSubheaderHeight: 28,
                        filterValues: {
                          for (
                            var column = 0;
                            column < _columns.length;
                            column++
                          )
                            column: [for (final row in tableRows) row[column]],
                        },
                        activeFilters: const {},
                        onFilterApply: (_, _) {},
                        onFilterClear: (_) {},
                        onSort: (_, _) {},
                        dataRowHeight: 48,
                        dataCellPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        headerTextStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF2F2F2F),
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _number(double value) {
    if (value == value.roundToDouble()) return _thousands(value.toInt());
    return value.toStringAsFixed(2);
  }
}

class _OrderHistoryCell extends StatelessWidget {
  final String value;
  final bool isLink;
  const _OrderHistoryCell(this.value, {this.isLink = false});

  @override
  Widget build(BuildContext context) => Text(
    value,
    textAlign: TextAlign.center,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 11,
      height: 1.15,
      color: isLink ? const Color(0xFF2084FF) : const Color(0xFF3E3E3E),
    ),
  );
}

enum _ApprovalStep {
  /// Source accepts/rejects a submitted external supplier.
  sourceReview,

  /// A draft internal supplier is finished and submitted to Audit.
  submitDraft,

  /// Audit sends the supplier for approval.
  sendForApproval,

  /// CEO gives the final approval.
  finalApprove,
}

/// The approval step the signed-in user can take on this supplier.
class _ApprovalAction {
  final String label;
  final _ApprovalStep step;

  /// false once the step is already done: the button is shown, disabled.
  final bool enabled;

  const _ApprovalAction({
    required this.label,
    required this.step,
    this.enabled = true,
  });
}

/// What Source decided in [_SourceReviewDialog].
class _SourceDecision {
  final bool accept;
  final String comment;

  const _SourceDecision({required this.accept, required this.comment});
}

/// Source's review popup: a comment box plus Accept / Reject. The comment
/// is optional to accept and required to reject — it is the reason the
/// supplier sees on the portal.
class _SourceReviewDialog extends StatefulWidget {
  final String supplierName;

  const _SourceReviewDialog({required this.supplierName});

  @override
  State<_SourceReviewDialog> createState() => _SourceReviewDialogState();
}

class _SourceReviewDialogState extends State<_SourceReviewDialog> {
  final _commentController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _decide(bool accept) {
    final comment = _commentController.text.trim();
    if (!accept && comment.isEmpty) {
      setState(() => _error = 'Add a comment explaining the rejection');
      return;
    }
    Navigator.of(
      context,
    ).pop(_SourceDecision(accept: accept, comment: comment));
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final buttonWidth = isLaptop ? 100.0 : 120.0;
    final buttonHeight = isLaptop ? 36.0 : 46.0;
    final buttonFontSize = isLaptop ? 12.0 : 16.0;
    final buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Row(
        children: [
          Expanded(
            child: Text(
              'Review Supplier',
              style: AppTextStyles.pageTitle.copyWith(
                fontSize: isLaptop ? 16 : 18,
              ),
            ),
          ),
          // Compact, so its 48px tap target doesn't pad the title row.
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      // Exactly 16px between the title row and the content.
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Accept to send ${widget.supplierName} on to Audit, or reject '
              'to send the application back to the supplier.',
              style: AppTextStyles.tableData,
            ),
            const SizedBox(height: 16),
            // Label/hint/value styles match the Add Supplier form's fields.
            const Text(
              'Comment',
              style: TextStyle(
                color: Color(0xFF2F2F2F),
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _commentController,
              minLines: 4,
              maxLines: 6,
              maxLength: 2000,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(
                color: Color(0xFF2F2F2F),
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                hintText: 'Write a comment (required to reject)',
                hintStyle: const TextStyle(
                  color: Color(0xFF9F9F9F),
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
                contentPadding: const EdgeInsets.all(16),
                errorText: _error,
                errorStyle: const TextStyle(fontSize: 11),
                filled: true,
                fillColor: const Color(0xFFF9FAFB),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0x1A000000)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0x1A000000)),
                ),
              ),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      actions: [
        // Both buttons share one fixed width; Reject has no fill of its own,
        // so the popup's background shows through.
        SecondaryButton(
          label: 'Reject',
          outlined: true,
          backgroundColor: Colors.transparent,
          borderColor: Colors.red,
          width: buttonWidth,
          height: buttonHeight,
          borderRadius: isLaptop ? 4 : 6,
          padding: buttonPadding,
          fontSize: buttonFontSize,
          textColor: Colors.red,
          onPressed: () => _decide(false),
        ),
        PrimaryButton(
          label: 'Accept',
          width: buttonWidth,
          height: buttonHeight,
          borderRadius: isLaptop ? 4 : 6,
          padding: buttonPadding,
          fontSize: buttonFontSize,
          onPressed: () => _decide(true),
        ),
      ],
    );
  }
}

class _SupplierDetailsTopBar extends StatelessWidget {
  /// The approval button's label, or null to show no button.
  final String? approvalLabel;

  /// false shows the button faded and unclickable (step already done).
  final bool approvalEnabled;
  final VoidCallback? onApproval;

  /// "Send portal invite" / "Resend invite", or null to show no button.
  final String? inviteLabel;
  final VoidCallback? onInvite;

  const _SupplierDetailsTopBar({
    this.approvalLabel,
    this.approvalEnabled = true,
    this.onApproval,
    this.inviteLabel,
    this.onInvite,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    // Same sizing as the Suppliers List's "Add Supplier" button.
    final buttonHeight = isLaptop ? 36.0 : 46.0;
    final buttonRadius = isLaptop ? 4.0 : 6.0;
    final buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);
    final buttonFontSize = isLaptop ? 12.0 : 16.0;
    final Widget? approvalButton;
    if (approvalLabel == null) {
      approvalButton = null;
    } else if (approvalEnabled) {
      approvalButton = PrimaryButton(
        label: approvalLabel!,
        height: buttonHeight,
        borderRadius: buttonRadius,
        padding: buttonPadding,
        fontSize: buttonFontSize,
        expandForText: true,
        onPressed: onApproval,
      );
    } else {
      // Disabled: the pagination's disabled "Prev" look — no fill, faint
      // border, muted grey text — at the same size as the enabled button.
      approvalButton = MouseRegion(
        cursor: SystemMouseCursors.forbidden,
        child: Container(
          height: buttonHeight,
          padding: buttonPadding,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(buttonRadius),
            border: Border.all(color: const Color(0x1A000000)),
          ),
          child: Text(
            approvalLabel!,
            style: AppTextStyles.buttonSecondary.copyWith(
              color: const Color(0xFF707070),
              fontSize: buttonFontSize,
              fontWeight: FontWeight.w500,
              height: 1.2,
              letterSpacing: 0,
            ),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final heading = const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Supplier Details'),
            SizedBox(height: 4),
            Breadcrumb(
              crumbs: ['Dashboard', 'Supplier List', 'Supplier Details'],
              routes: ['/dev/dashboard', '/dev/suppliers-list', null],
            ),
          ],
        );

        final actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (inviteLabel != null) ...[
              SecondaryButton(
                label: inviteLabel!,
                outlined: true,
                height: buttonHeight,
                borderRadius: buttonRadius,
                padding: buttonPadding,
                fontSize: buttonFontSize,
                onPressed: onInvite,
              ),
              const SizedBox(width: 12),
            ],
            if (approvalButton != null) ...[
              approvalButton,
              const SizedBox(width: 12),
            ],
            const NotificationIconButton(),
            const SizedBox(width: 8),
            const ChatIconButton(),
          ],
        );

        if (constraints.maxWidth < 600) {
          return Row(
            children: [
              Expanded(child: heading),
              actions,
            ],
          );
        }

        return SizedBox(
          height: 64,
          child: Row(children: [heading, const Spacer(), actions]),
        );
      },
    );
  }
}

/// "Supplier Activity" — the supplier's approval trail (Created By ->
/// Checked By -> Approved By) on the same stepper as the cost sheet's
/// Costing Activity.
class _SupplierActivityCard extends StatelessWidget {
  final Supplier supplier;

  const _SupplierActivityCard({required this.supplier});

  /// Index of the last completed step. Internal: Created(0) → Checked(1) →
  /// Approved(2). External adds Source Reviewed between Created and
  /// Checked: Created(0) → Source(1) → Checked(2) → Approved(3). Source's
  /// review (accept, which leaves the status Pending, or reject) completes
  /// step 1.
  int get _completedThrough {
    final offset = supplier.isExternal ? 1 : 0;
    return switch (supplier.status) {
      supplierActiveStatus => 2 + offset,
      supplierSentForApprovalStatus => 1 + offset,
      supplierSourceVerifiedStatus => 1,
      _ when supplier.isExternal && supplier.sourceReviewedAt != null => 1,
      _ => 0,
    };
  }

  static String _orDash(String value) => value.isEmpty ? '—' : value;

  /// "Dev Admin (Admin)", "Rahim (Merchant)", "Karim (CEO)" — the person
  /// plus their role code formatted for display; either part alone when
  /// the other is missing.
  static String _person(String name, String role) {
    final roleLabel = role.trim().isEmpty ? '' : permissionLabel(role.trim());
    if (name.isEmpty) return _orDash(roleLabel);
    return roleLabel.isEmpty ? name : '$name ($roleLabel)';
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final approved = supplier.status == supplierActiveStatus;
    final sourceRejected =
        supplier.status == supplierRejectedStatus &&
        supplier.sourceReviewedAt != null;
    final comment = supplier.sourceComment.trim();
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isLaptop ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x0D000000)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _timeline(sourceRejected, approved),
          if (comment.isNotEmpty) ...[
            SizedBox(height: isLaptop ? 12 : 16),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: sourceRejected
                        ? 'Source rejection comment: '
                        : 'Source comment: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: sourceRejected ? Colors.red : null,
                    ),
                  ),
                  TextSpan(text: comment),
                ],
              ),
              style: AppTextStyles.tableData.copyWith(
                fontSize: isLaptop ? 12 : 14,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _timeline(bool sourceRejected, bool approved) {
    return CostingActivityTimeline(
      title: 'Supplier Activity',
      completedThrough: _completedThrough,
      centerLabels: true,
      steps: [
        CostingActivityStep(
          iconAsset: 'assets/icons/created.png',
          label: 'Created By',
          // Suppliers created before backend2 stamped createdByName still
          // carry the creator's name as the row's origin (ouName).
          name: _person(
            supplier.meta.createdByName.isNotEmpty
                ? supplier.meta.createdByName
                : supplier.meta.ouName,
            supplier.meta.createdByRole,
          ),
          timestamp: _formatDateTime(supplier.meta.createdAt),
        ),
        // External suppliers only: Source's accept/reject.
        if (supplier.isExternal)
          CostingActivityStep(
            iconAsset: 'assets/icons/submitted.png',
            label: sourceRejected ? 'Rejected By' : 'Source Reviewed By',
            name: _person(
              supplier.sourceReviewedByName,
              supplier.sourceReviewedByRole,
            ),
            timestamp: _formatDateTime(supplier.sourceReviewedAt),
          ),
        // Set by Audit's "Submit for Approval".
        CostingActivityStep(
          iconAsset: 'assets/icons/audited.png',
          label: 'Checked By',
          name: _person(supplier.checkedByName, supplier.checkedByRole),
          timestamp: _formatDateTime(supplier.checkedAt),
        ),
        // Set by CEO's "Approve". An external supplier approved through
        // the portal review has only reviewedAt.
        CostingActivityStep(
          iconAsset: 'assets/icons/approved.png',
          label: 'Approved By',
          name: _person(supplier.approvedByName, supplier.approvedByRole),
          timestamp: approved
              ? _formatDateTime(supplier.approvedAt ?? supplier.reviewedAt)
              : '—',
        ),
      ],
    );
  }
}

/// An internal supplier's supplier-portal access, under the summary card:
/// invited (and when), not invited yet, or invited once the CEO approves it.
class _PortalAccessNote extends StatelessWidget {
  final Supplier supplier;

  const _PortalAccessNote({required this.supplier});

  @override
  Widget build(BuildContext context) {
    final invited = supplier.portalInvitedAt;
    final text = supplier.status != supplierActiveStatus
        ? 'Supplier portal: the sign-in invite is emailed once the CEO approves it.'
        : invited != null
        ? 'Supplier portal: invite sent ${_formatDateTime(invited)}'
              '${supplier.email.isEmpty ? '' : ' to ${supplier.email}'}.'
        : 'Supplier portal: not invited yet.';
    return Row(
      children: [
        const Icon(Icons.vpn_key_outlined, size: 14, color: Color(0xFF707070)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 12,
              color: const Color(0xFF707070),
            ),
          ),
        ),
      ],
    );
  }
}
