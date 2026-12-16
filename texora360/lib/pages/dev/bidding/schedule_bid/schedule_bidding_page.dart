import 'dart:async';

import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../../models/active_bid_list_model.dart';
import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/confirmation_popup.dart';
import '../../items_groups/add_item_popups.dart' show money;
import '../../items_groups/system_suggest_suppliers_popup.dart';
import '../../uns_pool/add_supplier_popup.dart';
import '../../items_groups/launch_bidding_form.dart';
import '../../uns_pool/bidding_offers_section.dart';
import '../../uns_pool/usn_link.dart';

// The Schedule Bid List (sidebar), where the details page is opened from.
const _scheduleListRoute = '/dev/schedule-bid-list';

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

/// A saved bid that is scheduled for later: its item(s), the quotation
/// overview and the supplier offers, all read-only, with Cancel Schedule and
/// Edit Schedule Time. Reached by saving "Schedule Bidding" on Launch
/// Bidding, or by opening a scheduled bid from the Schedule List.
class ScheduleBiddingPage extends StatefulWidget {
  /// The scheduled bid (backend2 /bidding-events/:id).
  final int eventId;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  /// Opened from a row of the Schedule Bid List (see
  /// ScheduleBiddingDetailsPage): the breadcrumb and the way back are the
  /// Schedule Bid List's, not the UNS Pool's / Item's Groups'.
  final bool details;

  const ScheduleBiddingPage({
    super.key,
    required this.eventId,
    this.api,
    this.details = false,
  });

  @override
  State<ScheduleBiddingPage> createState() => _ScheduleBiddingPageState();
}

class _ScheduleBiddingPageState extends State<ScheduleBiddingPage>
    with LaunchBiddingForm<ScheduleBiddingPage> {
  @override
  late final FetchApi api = widget.api ?? FetchApi();

  List<UnsLine> _lines = [];
  List<BiddingOffer> _offers = [];

  /// The suppliers invited to the bid (System Suggest Suppliers, or matched
  /// when it was made). One without an offer yet still gets a row in the
  /// table — see [_tableOffers].
  List<BiddingInvite> _invites = [];
  BidSummary? _summary;
  bool _loading = true;
  String? _error;

  @override
  String get source => event?.source ?? biddingSourceUnsPool;
  @override
  String get backRoute => widget.details
      ? _scheduleListRoute
      : source == biddingSourceItemGroups
      ? '/dev/items-groups'
      : '/dev/uns-pool';
  @override
  String get scheduleListRoute =>
      widget.details ? _scheduleListRoute : super.scheduleListRoute;
  @override
  List<int> get pickedItemIds => const [];
  @override
  List<int> get pickedGroupIds => const [];
  @override
  List<UnsLine> get lines => _lines;

  @override
  void showEvent(BiddingEvent event) {
    _lines = [for (final l in event.items) l.line];
    _loadOffers(event.id);
    _loadInvites(event.id);
    _loadSummary(event.id);
  }

  Future<void> _loadInvites(int eventId) async {
    try {
      final invites = await api.fetchBiddingInvites(eventId);
      if (mounted) setState(() => _invites = invites);
    } catch (_) {
      // The table just shows the offers.
    }
  }

  /// The supplier table: the offers, then a row for every invited supplier
  /// that has no offer yet (its prices read "-" until an offer is entered).
  /// Those rows have a negative id (minus the supplier's) so they can be told
  /// from real offers.
  List<BiddingOffer> get _tableOffers {
    final offered = {for (final o in _offers) o.supplierId};
    final rows = [..._offers];
    for (final invite in _invites) {
      if (invite.supplierId == 0 || offered.contains(invite.supplierId)) {
        continue;
      }
      offered.add(invite.supplierId);
      rows.add(
        BiddingOffer(
          id: -invite.supplierId,
          supplierId: invite.supplierId,
          supplierName: invite.supplierName,
          rank: rows.length + 1,
        ),
      );
    }
    return rows;
  }

  /// The bid's real figures (invited suppliers, suppliers who bid) from
  /// backend2 GET /bidding-events/:id/details, the same source as the Active
  /// Bids page. Until it lands, the overview falls back to the offers table.
  Future<void> _loadSummary(int eventId) async {
    try {
      final details = await api.fetchBiddingDetails(eventId);
      if (mounted) setState(() => _summary = details.summary);
    } catch (_) {
      // The overview keeps counting from the offers table.
    }
  }

  /// How many suppliers the system has — the rows of the Suppliers List page.
  /// Null until loaded (or when it could not be).
  int? _systemSuppliers;

  Future<void> _loadSystemSuppliers() async {
    try {
      final suppliers = await api.fetchSupplierSummaries();
      if (mounted) setState(() => _systemSuppliers = suppliers.length);
    } catch (_) {
      // The overview falls back to the bid's own count.
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSystemSuppliers();
    _load();
  }

  Future<void> _load() async {
    try {
      final e = await api.fetchBiddingEvent(widget.eventId);
      if (mounted) setState(() => applyEvent(e));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOffers(int eventId) async {
    try {
      final offers = await api.fetchBiddingOffers(eventId);
      if (mounted) setState(() => _offers = offers);
    } catch (_) {
      // The offers table just stays empty; the rest of the page still shows.
    }
  }

  /// The "System Suggest Suppliers" popup behind the System Invited Supplier
  /// number — the same one Launch Bidding opens. Ticking suppliers there and
  /// pressing Add Now invites them to the scheduled bid; unticking an invited
  /// one removes the invite.
  Future<void> _openSuggestedSuppliers() async {
    final current = event;
    if (current == null || busy) return;
    final changes = await showSystemSuggestSuppliersPopup(
      context,
      api: api,
      eventId: current.id,
    );
    if (changes == null || !mounted) return;
    await runBidding(() async {
      var invites = _invites;
      for (final supplierId in changes.removed) {
        invites = await api.deleteBiddingInvite(current.id, supplierId);
      }
      if (changes.added.isNotEmpty) {
        invites = await api.addBiddingInvites(current.id, changes.added);
      }
      // The suppliers just added show in the table straight away.
      if (mounted) setState(() => _invites = invites);
      await _loadSummary(current.id);
      if (mounted) snack('Updated invited suppliers.');
    }, 'Could not invite suppliers');
  }

  /// Edits a supplier's offer in the same popup Launch Bidding uses.
  Future<void> _editOffer(BiddingOffer offer) async {
    final current = event;
    if (current == null) return;
    final ok = await showAddSupplierPopup(
      context,
      api: api,
      lines: _lines,
      editing: offer,
      onSubmit: (rows) async {
        // A supplier that is only invited has no offer yet: the popup's row
        // becomes its first one. Otherwise the existing offer is updated.
        final offers = offer.id < 0
            ? await api.addBiddingOffers(current.id, rows)
            : await api.updateBiddingOffer(current.id, offer.id, rows.first);
        if (mounted) setState(() => _offers = offers);
        unawaited(_loadSummary(current.id));
      },
    );
    if (ok && mounted) snack('Updated ${offer.supplierName}\'s offer.');
  }

  /// Removes a supplier's offer from the scheduled bid — or, for a supplier
  /// that is only invited (no offer yet), the invite itself.
  Future<void> _deleteOffer(BiddingOffer offer) async {
    final current = event;
    if (current == null) return;
    if (offer.id < 0) {
      final sure = await showConfirmationPopup(
        context,
        message: 'Remove ${offer.supplierName} from this bid?',
      );
      if (sure != true || !mounted) return;
      await runBidding(() async {
        final invites = await api.deleteBiddingInvite(
          current.id,
          offer.supplierId,
        );
        if (mounted) setState(() => _invites = invites);
        unawaited(_loadSummary(current.id));
      }, 'Could not remove the supplier');
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Remove ${offer.supplierName}\'s offer?',
    );
    if (confirmed != true || !mounted) return;
    await runBidding(() async {
      final offers = await api.deleteBiddingOffer(current.id, offer.id);
      if (mounted) setState(() => _offers = offers);
      unawaited(_loadSummary(current.id));
    }, 'Could not delete the offer');
  }

  // ── Text styles ───────────────────────────────────────────────────────
  TextStyle get _cell => AppTextStyles.tableData.copyWith(
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF2F2F2F),
  );
  TextStyle get _label => _cell.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: const Color(0xFF707070),
  );
  TextStyle get _value => _cell.copyWith(fontSize: 14);
  TextStyle get _link => _value.copyWith(
    color: AppColors.primary,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );

  // One group per field: a drag selects (and Ctrl+C copies) the label and its
  // value together, never the neighbouring fields.
  Widget _field(String label, Widget value) => SelectableTextGroup(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableOverflowText(label, style: _label),
        const SizedBox(height: 6),
        value,
      ],
    ),
  );

  Widget _text(String value, {bool link = false}) => SelectableOverflowText(
    value.isEmpty ? '-' : value,
    style: link ? _link : _value,
  );

  Widget _card({required List<Widget> children}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: _cardShadow,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  Widget _cardTitle(String title) => SelectableOverflowText(
    title,
    style: AppTextStyles.pageTitle.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w500,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: isLaptop
                ? Responsive.pagePadding(context)
                : const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(isLaptop),
                const SizedBox(height: 20),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Text(
                    'Could not load the scheduled bid: $_error',
                    style: _cell.copyWith(color: const Color(0xFFD32F2F)),
                  )
                else ...[
                  for (final line in _lines) ...[
                    _buildItemInformation(line),
                    const SizedBox(height: 16),
                  ],
                  _buildOverview(),
                  if (_tableOffers.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    BiddingOffersSection(
                      offers: _tableOffers,
                      lines: _lines,
                      // Same as Launch Bidding: a price opens the edit popup
                      // and the bin deletes the offer, while the bid can
                      // still take offers (it is scheduled) and the user may.
                      canChange:
                          canManage && !busy && (event?.takesOffers ?? false),
                      onEdit: _editOffer,
                      onDelete: _deleteOffer,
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

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    final crumbs = widget.details
        ? ['Dashboard', 'Schedule Bid List', event?.code ?? 'Details']
        : [
            'Dashboard',
            source == biddingSourceItemGroups ? "Item's Groups" : 'USN Pool',
            'Waiting for bidding',
          ];

    final routes = widget.details
        ? <String?>['/dev/dashboard', _scheduleListRoute, null]
        : <String?>['/dev/dashboard', backRoute, null];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableOverflowText(
                'Schedule Bidding',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Schedule Bidding', selectable: true),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final padding = EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20);
    final fontSize = isLaptop ? 12.0 : 16.0;
    final enabled = !busy && !_loading && event != null;

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (canEdit) ...[
          PrimaryButton(
            label: 'Cancel Schedule',
            icon: Icons.close,
            iconLeading: true,
            backgroundColor: const Color(0xFFFF0000),
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: enabled ? cancelSchedule : null,
          ),
          PrimaryButton(
            label: 'Edit Schedule Time',
            iconWidget: Image.asset(
              'assets/icons/edit.png',
              width: 16,
              height: 16,
              color: Colors.white,
            ),
            iconLeading: true,
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: enabled ? editScheduleTime : null,
          ),
        ],
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const SizedBox(width: 16),
        Expanded(child: actions),
      ],
    );
  }

  // ── Item Information ──────────────────────────────────────────────────
  Widget _buildItemInformation(UnsLine l) {
    final sourceType = !l.nominated
        ? 'Non-nominated'
        : (l.supplier.isEmpty ? 'Nominated' : 'Nominated (${l.supplier})');
    final rows = [
      [
        _field('CS Number:', _text(l.csNumber, link: true)),
        _field(
          'USN:',
          UsnLink(
            itemId: l.itemId,
            csNumber: l.csNumber,
            usn: l.usn,
            api: api,
            child: _text(l.usn, link: true),
          ),
        ),
        _field('Buyer:', _text(l.buyer)),
        _field('Source:', _text(sourceType)),
        _field('Category:', _text(l.categoryLabel)),
      ],
      [
        _field('Item Name:', _text(l.itemName)),
        _field('Item Description:', _text(l.description)),
        _field('QTY:', _text(l.qtyLabel)),
        _field('CS Price/pc:', _text(money(l.price))),
        _field('Total CS Value:', _text(money(l.totalValue))),
      ],
    ];
    final narrow = MediaQuery.sizeOf(context).width < 900;
    return _card(
      children: [
        _cardTitle('Item Information'),
        const SizedBox(height: 12),
        if (narrow)
          // Small screens: fields wrap into fixed-width columns.
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final row in rows)
                for (final f in row) SizedBox(width: 160, child: f),
            ],
          )
        else
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in rows[r])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: f,
                    ),
                  ),
              ],
            ),
          ],
      ],
    );
  }

  // ── Quotation Overview ────────────────────────────────────────────────
  static const _overviewFlex = [20, 20, 20, 22, 20, 20, 18];

  /// The CEO Comment box's width: the first three overview sections together
  /// on a normal screen (the same as Launch Bidding's).
  static const double _ceoCommentWidth = 660;

  Widget _buildOverview() {
    final e = event;
    final target = double.tryParse(targetPrice.text.replaceAll(',', '')) ?? 0;

    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        statusLabel,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
    );

    // System Invited Supplier and Bids Received come from the backend's bid
    // details; until they load, from the offers table (the same count
    // Launch Bidding shows).
    final summary = _summary;
    // System Invited Supplier is every supplier the system has (the Suppliers
    // List's rows): 5 suppliers there reads 5 here.
    final invited =
        _systemSuppliers ??
        summary?.invitedSupplierCount ??
        {
          for (final o in _offers)
            o.supplierId != 0 ? 's${o.supplierId}' : 'n${o.supplierName}',
        }.length;
    final bids = summary?.bidsReceived ?? _offers.length;

    // The bid's link: the route that opens it once it is live, the same
    // link the Active Bids page shows (there is no supplier-facing page).
    final link = e == null
        ? '-'
        : '/dev/active-bids-list/'
              '${ActiveBidListItem.fromEvent(e, serial: 0).isMulti ? 'multi' : 'single-group'}'
              '/${e.id}';

    final cells = [
      _field('Target Price:', _text(money(target))),
      _field(
        'System Invited Supplier:',
        // Clickable: opens System Suggest Suppliers, as on Launch Bidding.
        InkWell(
          onTap: _openSuggestedSuppliers,
          child: Text('$invited', style: _link),
        ),
      ),
      _field('Bids Received:', _text(bids == 0 ? '-' : '$bids')),
      _field(
        'Bidding Start Date:',
        _text(e?.startAt == null ? '-' : formatBiddingDate(e!.startAt!)),
      ),
      _field('Bidding Deadline:', _text(deadlineLabel)),
      _field(
        'Bidding Status:',
        Align(alignment: Alignment.centerLeft, child: statusPill),
      ),
      _field('Bidding Link:', _text(link, link: link != '-')),
    ];

    final narrow = MediaQuery.sizeOf(context).width < 900;
    return _card(
      children: [
        _cardTitle('Quotation Overview'),
        const SizedBox(height: 12),
        if (narrow)
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [for (final c in cells) SizedBox(width: 160, child: c)],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cells.length; i++)
                Expanded(flex: _overviewFlex[i], child: cells[i]),
            ],
          ),
        // The note the CEO wrote when re-bidding this bid.
        if ((e?.ceoComment ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 20),
          // In the same box as Launch Bidding's Target Price field (same
          // fill, border, corner and padding), at a fixed width — the first
          // three overview sections together on a normal screen — that only
          // shrinks if the card is narrower. The height follows the text.
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _ceoCommentWidth),
              child: _field(
                'CEO Comment:',
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 44),
                  // Even on the left and right, a little roomier than the
                  // Target Price box, with a looser line height.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x1A000000),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0x33000000)),
                  ),
                  child: SelectableText(
                    e!.ceoComment.trim(),
                    // Justified: lines fill the box edge to edge, so word
                    // wrapping leaves no ragged gap on the right.
                    textAlign: TextAlign.justify,
                    style: _value.copyWith(height: 1.5),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
