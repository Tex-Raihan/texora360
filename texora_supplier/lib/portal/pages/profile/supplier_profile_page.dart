import 'package:flutter/material.dart';
import 'package:texora360/data/supplier_business_options.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/supplier/supplier_business_change_model.dart';
import 'package:texora360/model/supplier/supplier_insights_model.dart';
import 'package:texora360/model/supplier/supplier_model.dart';
import 'package:texora360/pages/dev/role permission/permission_labels.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_overview_cards.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/file_download.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/costing_activity_widget.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/supplier_details_table_section.dart';
import 'package:texora360/widgets/supplier_info_dialog.dart';
import 'package:texora360/widgets/supplier_summary_card.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/pages/profile/profile_business_configuration.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/portal/widgets/supplier_notification_button.dart';
import 'package:texora_supplier/supplier_paths.dart';

// The signed-in supplier's own details, opened from the sidebar's profile
// picture. A copy of the staff app's Supplier Details page
// (texora360/lib/pages/dev/supplier_list/supplier_details_page.dart): the
// same summary card, overview cards, Business Configuration, Certification
// and Nomination tables, Order History and Supplier Activity, but in the
// portal's shell, loaded from GET /supplier-portal/me, and without the staff
// approval buttons (Source review, Audit, CEO). Keep the two in step. Its
// Business Configuration is the supplier's to change: each add, edit or
// delete is sent for approval (ProfileBusinessConfiguration).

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

/// The supplier's own details page — loads GET /supplier-portal/me.
class SupplierProfilePage extends StatefulWidget {
  /// The API client; tests pass one with a mock HTTP client.
  final FetchApi? api;

  const SupplierProfilePage({super.key, this.api});

  @override
  State<SupplierProfilePage> createState() => _SupplierProfilePageState();
}

class _SupplierProfilePageState extends State<SupplierProfilePage> {
  late final _fetchApi = widget.api ?? FetchApi();
  Supplier? _supplier;
  SupplierInsights? _insights;

  /// The supplier's Business Configuration change requests, newest first.
  List<SupplierBusinessConfigChange> _changes = const [];
  bool _isLoading = true;
  String? _error;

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
      _insights = null;
    });
    try {
      final supplier = await _fetchApi.fetchMySupplier();
      // Supplier master data and operational insights have different access
      // rules. Portal accounts can always read /supplier-portal/me, while
      // some deployments restrict the staff-facing insights route. A denied
      // optional request must not hide the supplier's own profile.
      SupplierInsights insights;
      try {
        insights = await _fetchApi.fetchSupplierInsights(supplier.id);
      } catch (_) {
        insights = const SupplierInsights();
      }
      final changes = await _loadChanges();
      if (!mounted) return;
      setState(() {
        _supplier = supplier;
        _insights = insights;
        _changes = changes;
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

  /// The change requests; none when they can't be read (the table then
  /// shows the approved rows alone).
  Future<List<SupplierBusinessConfigChange>> _loadChanges() async {
    try {
      return await _fetchApi.fetchMyBusinessConfigChanges();
    } catch (_) {
      return const [];
    }
  }

  /// Reloads the supplier and its changes after a change request, without
  /// the full-page spinner.
  Future<void> _reloadBusiness() async {
    try {
      final supplier = await _fetchApi.fetchMySupplier();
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

  @override
  Widget build(BuildContext context) {
    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SupplierProfileTopBar(),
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
            Text('Failed to load your details', style: AppTextStyles.pageTitle),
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
      businessConfiguration: ProfileBusinessConfiguration(
        api: _fetchApi,
        supplier: supplier,
        changes: _changes,
        onChanged: _reloadBusiness,
      ),
    );
  }
}

/// The page heading and the portal's notification and chat buttons (as the
/// other portal pages have), with no approval button.
class _SupplierProfileTopBar extends StatelessWidget {
  const _SupplierProfileTopBar();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Supplier Details'),
            SizedBox(height: 4),
            Breadcrumb(
              crumbs: ['Dashboard', 'Supplier Details'],
              routes: [SupplierPaths.dashboard, null],
            ),
          ],
        );
        const actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SupplierNotificationButton(),
            SizedBox(width: 8),
            ChatIconButton(),
          ],
        );
        if (constraints.maxWidth < 600) {
          return const Row(
            children: [
              Expanded(child: heading),
              actions,
            ],
          );
        }
        return const SizedBox(
          height: 64,
          child: Row(children: [heading, Spacer(), actions]),
        );
      },
    );
  }
}

class _SupplierDetailsContent extends StatelessWidget {
  final Supplier supplier;
  final SupplierInsights insights;

  /// The Business Configuration section (ProfileBusinessConfiguration).
  final Widget businessConfiguration;

  const _SupplierDetailsContent({
    required this.supplier,
    required this.insights,
    required this.businessConfiguration,
  });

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
            statusLabel: supplierStatusLabel(supplier.status),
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
          const SizedBox(height: 16),
          // Bidding, award, and engagement figures persisted by the backend.
          SupplierOverviewCards(insights: insights),
          const SizedBox(height: 16),
          businessConfiguration,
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
          SupplierDetailsTableSection(
            title: 'Nomination Configuration',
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
              for (var i = 0; i < supplier.nominations.length; i++)
                [
                  _TextCell('${i + 1}'),
                  _TextCell(supplier.nominations[i].productCategory),
                  _TextCell(supplier.nominations[i].productSubCategory),
                  _TextCell(supplier.nominations[i].buyerName),
                  _TextCell(supplier.nominations[i].brand),
                  _FileCell(
                    supplier.nominations[i].nominationLetterUrl,
                    width: 324,
                  ),
                  _TextCell(
                    _formatIsoDate(
                      supplier.nominations[i].nominationValidityDate,
                    ),
                  ),
                ],
            ],
          ),
          const SizedBox(height: 16),
          // Approved quotation awards persisted for this supplier.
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

/// Approved supplier awards loaded from the database. Booking, PO, LC and
/// settlement fields are omitted until those modules store a supplier ID.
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
