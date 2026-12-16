import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../config/api_config.dart';
import '../../../../model/permission/permission_codes.dart';
import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../models/fabric_short_info_model.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/permission_service.dart';
import '../../../../services/sse_client.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/confirmation_popup.dart';
import '../../../../widgets/page_layout.dart';
import '../../uns_pool/add_supplier_popup.dart';
import '../live_biding/active_bid_page.dart' show formatBidMoney;
import 'bid_supplier_comments_dialog.dart';
import 'manual_supplier_offers_dialog.dart';

/// What [BiddingDetailsLoader] hands its builder: the loaded bid and the
/// actions the details pages offer on it.
class BiddingDetailsView {
  const BiddingDetailsView({
    required this.details,
    required this.refreshing,
    required this.reload,
    required this.toggleBid,
    required this.openComments,
    required this.addSupplier,
    required this.fabricInfo,
    this.editSupplier,
    this.deleteSupplier,
    this.offerChangesBlocked,
  });

  final BiddingDetails details;
  final FabricShortInfo fabricInfo;

  /// A reload is in flight behind the page already on screen.
  final bool refreshing;

  final Future<void> Function() reload;

  /// Bid On (true) / Bid Off (false) — resume or pause the event.
  final Future<void> Function(bool on) toggleBid;

  /// Opens a supplier's comment thread and marks it read.
  final void Function(SupplierBid supplier) openComments;

  /// Opens the Add Supplier popup to key offers in by hand. Null when the
  /// user may not write offers, or when the bid no longer takes them
  /// (closed, cancelled, or paused).
  final VoidCallback? addSupplier;

  /// Edit / delete a manually added (Offline) supplier's offer. Null when
  /// offers can't change now — [offerChangesBlocked] says why.
  final Future<void> Function(SupplierBid supplier)? editSupplier;
  final Future<void> Function(SupplierBid supplier)? deleteSupplier;
  final String? offerChangesBlocked;
}

/// Loads one bidding event's details (backend2
/// `GET /bidding-events/:id/details`) for the Active Bidding detail pages
/// and keeps them current: it refetches when the server says the event,
/// its offers or its invites changed, and it owns pause / resume and the
/// per-supplier comment threads.
///
/// Both detail pages ([SingleGroupBidPage] and [MultiBidPage]) are routed
/// by the event's numeric id and load through this, so a refresh or a
/// shared link opens the bid instead of bouncing back to the list.
class BiddingDetailsLoader extends StatefulWidget {
  const BiddingDetailsLoader({
    super.key,
    required this.eventId,
    required this.builder,
    this.api,
    this.sseClient,
    this.liveSync = true,
  });

  final int eventId;
  final Widget Function(BuildContext context, BiddingDetailsView view) builder;

  /// Injectable for tests; defaults to a fresh [FetchApi] / [SseClient].
  final FetchApi? api;
  final SseClient? sseClient;

  /// Subscribe to the bidding SSE topics. Off in tests that do not want a
  /// standing connection.
  final bool liveSync;

  @override
  State<BiddingDetailsLoader> createState() => _BiddingDetailsLoaderState();
}

class _BiddingDetailsLoaderState extends State<BiddingDetailsLoader> {
  /// The three topics that can change what this page shows. A refetch is
  /// debounced, so a burst of offers costs one request.
  static const _topics =
      'bidding_event:all,bidding_offer:all,'
      'bidding_invite:all';
  static const _events = {
    'bidding_event.changed',
    'bidding_offer.changed',
    'bidding_invite.changed',
  };
  static const _debounce = Duration(milliseconds: 300);

  late final FetchApi _api = widget.api ?? FetchApi();
  SseClient? _sse;
  StreamSubscription<SseEvent>? _sub;
  Timer? _refetch;

  BiddingDetails? _details;
  FabricShortInfo _fabricInfo = const FabricShortInfo();
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.liveSync) _startLiveSync();
  }

  @override
  void didUpdateWidget(covariant BiddingDetailsLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.eventId != oldWidget.eventId) {
      _details = null;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _refetch?.cancel();
    _sub?.cancel();
    _sse?.close();
    super.dispose();
  }

  void _startLiveSync() {
    _sse = widget.sseClient ?? SseClient();
    var opened = false;
    _sub = _sse!
        .connect(
          apiUri('/events', {'topics': _topics}),
          // Back after a drop: the events in between are not replayed, so
          // reload (#1464). The first connection follows the initial load.
          onOpen: () {
            if (opened && mounted) _load();
            opened = true;
          },
        )
        .listen(_onServerEvent, onError: (_) {});
  }

  /// Refetches when the envelope's id is this event. The topics carry
  /// every bid's changes, so anything else is another page's business.
  void _onServerEvent(SseEvent event) {
    if (!_events.contains(event.event)) return;
    try {
      final envelope = jsonDecode(event.data);
      if (envelope is! Map<String, dynamic>) return;
      final id = envelope['id'];
      if (id is num && id.toInt() != widget.eventId) return;
    } catch (_) {
      return; // malformed payload — leave the page as it is
    }
    _refetch?.cancel();
    _refetch = Timer(_debounce, () {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _refreshing = true;
      if (_details == null) _error = null;
    });
    try {
      final details = await _api.fetchBiddingDetails(widget.eventId);
      if (!mounted) return;
      // Pause status and the countdown must not wait for item enrichment.
      setState(() {
        _details = details;
        _error = null;
      });
      // The Short Information card represents the first selected item only.
      // Do not merge fields from later items in a multi-item bid.
      final firstItem = details.event.items.isEmpty
          ? null
          : details.event.items.first;
      final statuses = firstItem == null
          ? <UnsStatusDetail>[]
          : <UnsStatusDetail>[
              await _api
                  .fetchUnsStatus(firstItem.line.itemId, byCategory: true)
                  .catchError(
                    (_) => UnsStatusDetail(itemId: firstItem.line.itemId),
                  ),
            ];
      final fabricInfo = _fabricInfoFrom(
        statuses,
        category: firstItem?.line.category.trim().isNotEmpty == true
            ? firstItem!.line.category
            : details.summary.categoryLabel,
      );
      if (!mounted) return;
      setState(() {
        _fabricInfo = fabricInfo;
      });
    } catch (e) {
      if (!mounted) return;
      // A reload failing leaves the page on what it already shows and
      // says so; a first load has nothing to fall back on.
      if (_details == null) {
        setState(() => _error = '$e');
      } else {
        _snack('Could not refresh this bid: $e');
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  FabricShortInfo _fabricInfoFrom(
    List<UnsStatusDetail> statuses, {
    required String category,
  }) {
    // Use the first item's status response verbatim so this card stays in
    // sync with that USN's details popup for every category, including trims
    // and packing items.
    final status = statuses.isEmpty ? null : statuses.first;
    if (status != null && status.fields.isNotEmpty) {
      return FabricShortInfo(
        title:
            '${category.trim().isEmpty ? 'Item' : category.trim()} '
            'Short Information',
        itemRows: [
          for (final field in status.fields)
            (
              label: '${field.label.replaceFirst(RegExp(r':\s*$'), '')}:',
              value: field.value.trim().isEmpty ? '–' : field.value.trim(),
            ),
        ],
      );
    }

    // Compatibility fallback for older API responses which did not include
    // display labels with each field.
    final values = <String, String>{};
    for (final status in statuses) {
      for (final field in status.fields) {
        final value = field.value.trim();
        if (value.isNotEmpty && (values[field.key] ?? '').isEmpty) {
          values[field.key] = value;
        }
      }
    }
    String value(String key) => values[key] ?? '';
    String first(List<String> keys) {
      for (final key in keys) {
        final candidate = value(key);
        if (candidate.isNotEmpty) return candidate;
      }
      return '';
    }

    return FabricShortInfo(
      fabricType: value('category'),
      fabricSubType: value('type'),
      composition: first(['compositions', 'composition']),
      yarnCount: value('yarnCount'),
      warpYarnCount: value('countWarp'),
      weftYarnCount: value('countWeft'),
      construction: value('construction'),
      epi: value('epi'),
      ppi: value('ppi'),
      cuttableWidth: value('cuttableWidth'),
      shrinkageLength: value('shrinkageLength'),
      shrinkageWidth: value('shrinkageWidth'),
      shrinkage: value('shrinkage'),
      // Stitching/packing items call this field `texFinish`; fabric
      // categories use `finishType`.
      finishType: first(['finishType', 'texFinish', 'texFinishType']),
      dyeType: value('dyeType'),
      gsmBefore: value('gsmBeforeWash'),
      gsmAfter: value('gsmAfterWash'),
      gsm: value('gsm'),
      colorCount: int.tryParse(first(['colorCount', 'noColor'])) ?? 0,
    );
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// Bid On / Bid Off. The event the call answers carries the new paused
  /// state and deadline, but the countdown and every figure beside it
  /// come from the details response, so the page reloads.
  Future<void> _toggleBid(bool on) async {
    try {
      if (on) {
        await _api.resumeBiddingEvent(widget.eventId);
      } else {
        await _api.pauseBiddingEvent(widget.eventId);
      }
    } catch (e) {
      _snack('Could not turn the bid ${on ? 'on' : 'off'}: $e');
      await _load();
      rethrow; // puts the switch back where it was
    }
    await _load();
  }

  /// Opens the supplier's thread. Their comments live on their invite, so
  /// a supplier with no invite (nothing to key the thread by) says so.
  Future<void> _openComments(SupplierBid supplier) async {
    if (supplier.inviteId == 0) {
      _snack('${supplier.supplierName} has no comment thread on this bid');
      return;
    }
    await showBidSupplierCommentsDialog(
      context,
      api: _api,
      inviteId: supplier.inviteId,
      supplierName: supplier.supplierName,
    );
    // The dialog marks the thread read and may have added comments, so
    // the unread dot and the counts need a fresh read.
    if (mounted) await _load();
  }

  /// Keys supplier offers in by hand, the same popup Launch Bidding
  /// uses, over this event's lines.
  Future<void> _addSupplier(BiddingDetails details) async {
    var added = 0;
    final ok = await showAddSupplierPopup(
      context,
      api: _api,
      lines: [for (final item in details.event.items) item.line],
      excludedSupplierIds: {
        for (final supplier in details.suppliers) supplier.supplierId,
      },
      onSubmit: (rows) async {
        await _api.addBiddingOffers(widget.eventId, rows);
        added = rows.length;
      },
    );
    if (!mounted) return;
    if (ok) {
      _snack('Added $added supplier offer${added == 1 ? '' : 's'}.');
      await _load();
    }
  }

  /// A manually added supplier's offers on this bid, for Edit / Delete.
  /// One offer is acted on directly; several (one per USN) are picked from
  /// a list first. Null when there is nothing to act on.
  Future<(BiddingOffer, ManualOfferAction)?> _pickOffer(
    SupplierBid supplier,
    ManualOfferAction action,
    BiddingDetails details,
  ) async {
    final List<BiddingOffer> offers;
    try {
      offers = [
        for (final o in await _api.fetchBiddingOffers(widget.eventId))
          if (o.supplierId == supplier.supplierId) o,
      ];
    } catch (e) {
      _snack('Could not load ${supplier.supplierName}\'s offers: $e');
      return null;
    }
    if (!mounted) return null;
    if (offers.isEmpty) {
      _snack('${supplier.supplierName} has no offer on this bid any more.');
      await _load();
      return null;
    }
    if (offers.length == 1) return (offers.single, action);
    return showManualSupplierOffersDialog(
      context,
      supplierName: supplier.supplierName,
      offers: offers,
      money: (price) =>
          formatBidMoney(price, currency: details.summary.currency),
    );
  }

  Future<void> _editSupplier(
    SupplierBid supplier,
    BiddingDetails details,
  ) async {
    final picked = await _pickOffer(supplier, ManualOfferAction.edit, details);
    if (picked == null || !mounted) return;
    final (offer, action) = picked;
    if (action == ManualOfferAction.delete) {
      return _removeOffer(offer, details);
    }
    final ok = await showAddSupplierPopup(
      context,
      api: _api,
      lines: [for (final item in details.event.items) item.line],
      editing: offer,
      onSubmit: (rows) async {
        await _api.updateBiddingOffer(widget.eventId, offer.id, rows.first);
      },
    );
    if (!mounted || !ok) return;
    _snack('Updated ${offer.supplierName}\'s offer.');
    await _load();
  }

  Future<void> _deleteSupplier(
    SupplierBid supplier,
    BiddingDetails details,
  ) async {
    final picked = await _pickOffer(
      supplier,
      ManualOfferAction.delete,
      details,
    );
    if (picked == null || !mounted) return;
    final (offer, action) = picked;
    if (action == ManualOfferAction.edit) {
      return _editSupplier(supplier, details);
    }
    await _removeOffer(offer, details);
  }

  /// Deletes [offer]. When it was the supplier's last, the supplier leaves
  /// the bid altogether: its invite, which the keyed-in offer created, goes
  /// too, so it no longer counts as Manual Added.
  Future<void> _removeOffer(BiddingOffer offer, BiddingDetails details) async {
    final sure = await showConfirmationPopup(
      context,
      message: offer.usn.isEmpty
          ? 'Remove ${offer.supplierName} from this bid?'
          : 'Remove ${offer.supplierName}\'s offer for ${offer.usn}?',
    );
    if (sure != true || !mounted) return;
    try {
      final left = await _api.deleteBiddingOffer(widget.eventId, offer.id);
      final stillBids = left.any((o) => o.supplierId == offer.supplierId);
      if (!stillBids && details.isOffline(offer.supplierId)) {
        await _api.deleteBiddingInvite(widget.eventId, offer.supplierId);
      }
      _snack(
        stillBids
            ? 'Removed ${offer.supplierName}\'s offer.'
            : 'Removed ${offer.supplierName} from this bid.',
      );
    } catch (e) {
      _snack('Could not remove the offer: $e');
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    if (details == null) {
      return PageLayout(
        content: SafeArea(
          child: Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Failed to load this bid',
                          style: AppTextStyles.pageTitle,
                        ),
                        const SizedBox(height: 8),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        SecondaryButton(label: 'Retry', onPressed: _load),
                      ],
                    ),
                  ),
          ),
        ),
      );
    }
    // Keying an offer in is a bid write, and backend2 refuses offer
    // changes on a paused or finished event, so the button is hidden
    // rather than left to fail.
    final canWrite =
        context.read<PermissionService?>()?.can(PermissionCodes.srcManageBid) ??
        false;
    final takesOffers = details.event.takesOffers && !details.summary.paused;
    final blocked = !canWrite
        ? 'You can\'t change offers on this bid'
        : !details.event.takesOffers
        ? 'This bid no longer takes offers'
        : details.summary.paused
        ? 'Turn the bid on to edit offers'
        : null;
    return widget.builder(
      context,
      BiddingDetailsView(
        details: details,
        fabricInfo: _fabricInfo,
        refreshing: _refreshing,
        reload: _load,
        toggleBid: _toggleBid,
        openComments: _openComments,
        addSupplier: canWrite && takesOffers
            ? () => _addSupplier(details)
            : null,
        editSupplier: blocked == null
            ? (supplier) => _editSupplier(supplier, details)
            : null,
        deleteSupplier: blocked == null
            ? (supplier) => _deleteSupplier(supplier, details)
            : null,
        offerChangesBlocked: blocked,
      ),
    );
  }
}
