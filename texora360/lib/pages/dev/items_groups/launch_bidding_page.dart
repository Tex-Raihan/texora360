import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/auth_storage.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import 'add_item_popups.dart' show money, showAddItemPopup;
import 'launch_bidding_form.dart';
import 'system_suggest_suppliers_popup.dart';
import '../uns_pool/add_supplier_popup.dart';
import '../uns_pool/bidding_offers_section.dart';
import '../uns_pool/usn_link.dart';

/// A group on the page with the lines still going out with it.
class _BidGroup {
  final int id;
  final String code;
  final String itemName;
  final String subtitle;
  final List<UnsLine> items;

  _BidGroup(this.id, this.code, this.itemName, this.subtitle, this.items);

  double get grossValue => items.fold(0.0, (sum, i) => sum + i.totalValue);

  /// A nominated group holds nominated lines only, as on Item's Groups.
  bool get nominated => items.isNotEmpty && items.every((i) => i.nominated);

  /// Source Type label, the same wording as Item's Groups.
  String get sourceTypeLabel => nominated ? 'Nominated (M)' : 'Non-nominated';

  /// How far the group's lines are filled in: the lowest of its items', so
  /// the bar only reaches 100% once every line is complete.
  int get percent => items.isEmpty
      ? 0
      : items.map((i) => i.statusPercent).reduce((a, b) => a < b ? a : b);
}

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

/// Launch Bidding for both ways in, on one page:
/// - [biddingSourceItemGroups] — the groups ticked on Item's Groups
///   ([groupIds]), shown group by group;
/// - [biddingSourceUnsPool] — the USNs ticked in the UNS Pool ([itemIds]),
///   shown one row per USN.
///
/// Bid settings (target price, timeline) sit above the lines going out, and
/// the supplier offers added through "Add Supplier" below them. Saving makes
/// a bidding event (backend2 POST /bidding-events) that locks the lines;
/// [eventId] reopens a saved one.
class LaunchBiddingPage extends StatefulWidget {
  /// [biddingSourceItemGroups] or [biddingSourceUnsPool].
  final String source;

  /// Ids of the groups ticked on Item's Groups.
  final List<int> groupIds;

  /// Item ids of the USNs ticked in the UNS Pool.
  final List<int> itemIds;

  /// A saved bidding event to show instead of [groupIds] / [itemIds].
  final int? eventId;

  /// Open the Add Supplier popup once the lines have loaded — Item's
  /// Groups' per-group "Add Supplier" button.
  final bool openAddSupplier;

  /// Opened from a single UNS Pool row: an "Item Information" card replaces
  /// the stat cards, and the lines table is left out (UNS Pool only).
  final bool itemInfoView;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const LaunchBiddingPage({
    super.key,
    this.source = biddingSourceItemGroups,
    this.groupIds = const [],
    this.itemIds = const [],
    this.eventId,
    this.openAddSupplier = false,
    this.itemInfoView = false,
    this.api,
  });

  @override
  State<LaunchBiddingPage> createState() => _LaunchBiddingPageState();
}

class _LaunchBiddingPageState extends State<LaunchBiddingPage>
    with LaunchBiddingForm<LaunchBiddingPage> {
  // Optional for now: set this back to true (or remove it) to require it.
  @override
  bool get requiresTargetPrice => false;

  /// The Source role sees the target price and currency but cannot change
  /// them. True until the role is read, so they are never open meanwhile.
  bool _isSource = true;

  Future<void> _loadRole() async {
    final role = await AuthStorage.role;
    if (!mounted) return;
    setState(() => _isSource = role?.trim().toLowerCase() == 'source');
  }

  static const _groupsRoute = '/dev/items-groups';
  static const _poolRoute = '/dev/uns-pool';
  static const _maxPageSize = 100;

  @override
  late final FetchApi api = widget.api ?? FetchApi();

  List<_BidGroup> _groups = [];
  List<UnsLine> _rows = [];
  bool get _isUns => widget.source == biddingSourceUnsPool;
  bool _loading = true;
  String? _error;

  /// The event's supplier offers (backend2 /bidding-events/:id/offers).
  List<BiddingOffer> _offers = [];
  List<BiddingInvite> _invites = [];
  int _suggestedSupplierCount = 0;

  /// Who the bid goes out to ([SupplierSuggestions.mode]): verified USNs
  /// only to the buyer profile's suppliers ([_modeSuppliers]), non-verified
  /// ones to the suggested suppliers Sourcing ticks ([_modeSuppliers] to
  /// tick from), the rest to every supplier of their category.
  String _inviteMode = inviteModeMatching;
  List<SuggestedSupplier> _modeSuppliers = const [];

  /// The suppliers added to the group(s) on Item's Groups before the bid exists:
  /// they sit on the group in the database (no bid, no bid number) and join the
  /// bid when it is saved as a draft, scheduled or launched. [_groupOfferOwner]
  /// says which group each offer is on.
  List<BiddingOffer> _groupOffers = [];
  final Map<int, int> _groupOfferOwner = {};

  /// The suppliers a cancelled bid left on these UNS Pool lines. They stay on
  /// the line until deleted here, and join the next bid saved with it.
  List<BiddingOffer> _heldOffers = [];
  String? _offersError;

  /// The suppliers picked in System Suggest Suppliers before the bid exists
  /// (supplier id → name). They are kept on this page, so the group stays on
  /// Item's Groups, and invited when the bid is saved as a draft, scheduled or
  /// launched ([pendingInviteIds]). Leaving the page drops them.
  final Map<int, String> _pendingInvites = {};

  @override
  List<int> get pendingInviteIds => _pendingInvites.keys.toList();

  @override
  void invitesSaved(List<BiddingInvite> invites) {
    if (!mounted) return;
    setState(() {
      _invites = invites;
      _pendingInvites.clear();
    });
  }

  @override
  String get source => widget.source;
  @override
  String get backRoute => _isUns ? _poolRoute : _groupsRoute;
  @override
  List<int> get pickedItemIds =>
      _isUns ? [for (final r in _rows) r.itemId] : const [];
  @override
  List<int> get pickedGroupIds =>
      _isUns ? const [] : [for (final g in _groups) g.id];
  @override
  List<UnsLine> get lines =>
      _isUns ? _rows : [for (final g in _groups) ...g.items];

  /// A bid must have somebody to receive it. This is especially important
  /// when several Item's Groups are opened together: supplier pickers work on
  /// one group at a time, so that page can otherwise launch an empty bid.
  @override
  String? get launchBlocker {
    if (_systemInvitedSupplierCount >= 1) return null;
    return _inviteMode == inviteModePick
        ? 'Tick at least one suggested supplier before the bidding can go '
              'out: these USNs are nominated but not verified, so nobody is '
              'invited automatically.'
        : 'Add at least one system invited supplier before the bidding can go out.';
  }

  /// Who the bid goes out to: the buyer profile's suppliers for verified
  /// USNs, the ticked ones for non-verified USNs, else the total supplier
  /// rows of the suggestion popup.
  int get _systemInvitedSupplierCount => switch (_inviteMode) {
    inviteModeNominatedOnly => _modeSuppliers.length,
    inviteModePick => event == null ? _pendingInvites.length : _invites.length,
    _ => _suggestedSupplierCount,
  };

  /// The event's lines, gathered back into the groups they went out with.
  @override
  void showEvent(BiddingEvent event) {
    // A saved bid holds its suppliers itself now.
    _groupOffers = [];
    _groupOfferOwner.clear();
    // The saved bid has taken the held suppliers over.
    _heldOffers = [];
    if (_isUns) {
      _rows = [for (final l in event.items) l.line];
      _loadOffers(event.id);
      _loadInvites(event.id);
      return;
    }
    final byId = <int, _BidGroup>{};
    for (final l in event.items) {
      final id = l.itemGroupId ?? 0;
      byId
          .putIfAbsent(
            id,
            () => _BidGroup(
              id,
              l.groupCode.isEmpty ? '-' : l.groupCode,
              l.line.itemName,
              '',
              [],
            ),
          )
          .items
          .add(l.line);
    }
    _groups = byId.values.toList();
    // A saved event can have offers, and removing a USN drops its offers.
    _loadOffers(event.id);
    _loadInvites(event.id);
  }

  @override
  void initState() {
    super.initState();
    _loadRole();
    _load();
  }

  Future<void> _load() async {
    try {
      final eventId = widget.eventId;
      if (eventId != null) {
        final e = await api.fetchBiddingEvent(eventId);
        if (mounted) setState(() => applyEvent(e));
        await _loadSuggestedSupplierCount();
      } else if (_isUns && widget.itemIds.isNotEmpty) {
        final rows = <UnsLine>[];
        for (var page = 1; ; page++) {
          final result = await api.fetchUnsPool(
            page: page,
            pageSize: _maxPageSize,
            ids: widget.itemIds,
          );
          rows.addAll(result.items);
          if (page >= result.pageCount) break;
        }
        if (mounted) setState(() => _rows = rows);
        await _loadSuggestedSupplierCount();
        // The suppliers a cancelled bid left on these lines.
        await _loadHeldOffers();
      } else if (!_isUns && widget.groupIds.isNotEmpty) {
        final groups = await _fetchGroups(widget.groupIds);
        if (mounted) setState(() => _groups = groups);
        await _loadSuggestedSupplierCount();
        // The suppliers already added to these groups on Item's Groups.
        await _loadGroupOffers();
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    // Arrived from a group's "Add Supplier": open the popup over the loaded
    // page (it saves the lines as a draft first, as the button here does).
    if (widget.openAddSupplier && mounted && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addSupplier();
      });
    }
  }

  Future<List<_BidGroup>> _fetchGroups(List<int> ids) async {
    final groups = <_BidGroup>[];
    for (var page = 1; ; page++) {
      final result = await api.fetchItemGroups(
        page: page,
        pageSize: _maxPageSize,
        ids: ids,
      );
      groups.addAll([
        for (final g in result.items)
          _BidGroup(g.id, g.code, g.itemName, g.subtitle, [...g.items]),
      ]);
      if (page >= result.pageCount) break;
    }
    return groups;
  }

  /// The groups again after a USN was added to one: off the saved event
  /// when there is one, otherwise straight off the groups.
  Future<void> _reloadGroups() async {
    try {
      final current = event;
      if (current != null) {
        final e = await api.fetchBiddingEvent(current.id);
        if (mounted) setState(() => applyEvent(e));
        return;
      }
      final ids = [for (final g in _groups) g.id];
      if (ids.isEmpty) return;
      final groups = await _fetchGroups(ids);
      if (mounted) setState(() => _groups = groups);
      await _loadGroupOffers();
    } catch (e) {
      if (mounted) snack('Could not reload the groups: $e');
    }
  }

  /// "Add Item" on a group — the same popup as Item's Groups'. The lines
  /// it adds join the group here too, so the page reloads after one.
  Future<void> _openAddItem(_BidGroup group) async {
    var added = false;
    await showAddItemPopup(
      context,
      api: api,
      groupId: group.id,
      groupCode: group.code,
      onAdd: (_) => added = true,
    );
    if (added && mounted) await _reloadGroups();
  }

  /// Before the first save the line leaves its group for the pool, as on
  /// Item's Groups; after, it comes off the saved event.
  Future<void> _removeItem(_BidGroup group, UnsLine item) async {
    if (event != null) return removeLine(item, () {});
    await runBidding(() async {
      final groupDeleted = await api.removeItemFromGroup(group.id, item.itemId);
      if (!mounted) return;
      setState(() {
        group.items.remove(item);
        if (groupDeleted || group.items.isEmpty) _groups.remove(group);
      });
      snack('${item.usn} went back to the USN Pool.');
    }, 'Could not remove');
  }

  Future<void> _loadOffers(int eventId) async {
    try {
      final offers = await api.fetchBiddingOffers(eventId);
      if (mounted) {
        setState(() {
          _offers = offers;
          _offersError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _offersError = '$e');
    }
  }

  Future<void> _loadInvites(int eventId) async {
    try {
      final invites = await api.fetchBiddingInvites(eventId);
      if (mounted) setState(() => _invites = invites);
    } catch (_) {}
  }

  /// Offers can be added: allowed, and the event (if any) still takes them.
  bool get _canChangeOffers => canManage && (event?.takesOffers ?? true);

  /// The group the suppliers are saved on while there is no bid yet: only for a
  /// page of one Item's Groups group.
  _BidGroup? get _soleGroup =>
      event == null && !_isUns && _groups.length == 1 ? _groups.first : null;

  /// Loads the same supplier total shown by the suggestion popup. This does
  /// not select, add or invite any supplier.
  Future<void> _loadSuggestedSupplierCount() async {
    final currentEvent = event;
    final group = _soleGroup;
    final item = _isUns && _rows.length == 1 ? _rows.first : null;
    if (currentEvent == null && group == null && item == null) return;

    try {
      // Use the popup's page size. The backend currently reports totalCount as
      // the requested page length in some responses, so pageSize: 1 always
      // produced the incorrect overview value 1.
      final result = currentEvent != null
          ? await api.fetchSupplierSuggestions(currentEvent.id, pageSize: 50)
          : group != null
          ? await api.fetchGroupSupplierSuggestions(group.id, pageSize: 50)
          : await api.fetchUnsSupplierSuggestions(item!.itemId, pageSize: 50);
      if (!mounted) return;
      final loadedCount = result.all.items.length;
      final supplierCount = result.all.totalCount > loadedCount
          ? result.all.totalCount
          : loadedCount;
      setState(() {
        _suggestedSupplierCount = supplierCount;
        _inviteMode = result.mode;
        _modeSuppliers = result.mode == inviteModeNominatedOnly
            ? result.nominated
            : result.all.items;
      });
    } catch (_) {
      // The popup still reports its own load error when opened. A suggestion
      // lookup must not prevent the rest of Launch Bidding from loading.
    }
  }

  /// Loads the suppliers held on this page's group(s).
  Future<void> _loadGroupOffers() async {
    if (_isUns || event != null || _groups.isEmpty) return;
    try {
      final byGroup = await api.fetchGroupOffers([
        for (final g in _groups) g.id,
      ]);
      if (!mounted) return;
      setState(() {
        _groupOffers = [for (final list in byGroup.values) ...list];
        _groupOfferOwner
          ..clear()
          ..addEntries([
            for (final e in byGroup.entries)
              for (final o in e.value) MapEntry(o.id, e.key),
          ]);
      });
    } catch (e) {
      if (mounted) setState(() => _offersError = '$e');
    }
  }

  /// Loads the suppliers held on this page's UNS Pool lines.
  Future<void> _loadHeldOffers() async {
    if (!_isUns || event != null || _rows.isEmpty) return;
    try {
      final held = await api.fetchHeldOffers([for (final r in _rows) r.itemId]);
      if (mounted) setState(() => _heldOffers = held);
    } catch (e) {
      if (mounted) setState(() => _offersError = '$e');
    }
  }

  void _setGroupOffers(int groupId, List<BiddingOffer> offers) {
    setState(() {
      _groupOffers = [
        for (final o in _groupOffers)
          if (_groupOfferOwner[o.id] != groupId) o,
        ...offers,
      ];
      _groupOfferOwner.removeWhere((_, g) => g == groupId);
      for (final o in offers) {
        _groupOfferOwner[o.id] = groupId;
      }
    });
  }

  Future<void> _addSupplier() async {
    if (busy) return;
    // No bid yet and one group: the suppliers are saved on the group, not in a
    // new bid. The bid is only made (and given its number) when the user saves
    // it as a draft, schedules it or launches it.
    final sole = _soleGroup;
    if (sole != null) {
      var addedToGroup = 0;
      final ok = await showAddSupplierPopup(
        context,
        api: api,
        lines: lines,
        excludedSupplierIds: {
          for (final offer in _groupOffers) offer.supplierId,
        },
        targetPrice:
            double.tryParse(targetPrice.text.replaceAll(',', '').trim()) ?? 0,
        onSubmit: (rows) async {
          final offers = await api.addGroupOffers(sole.id, rows);
          addedToGroup = rows.length;
          _setGroupOffers(sole.id, offers);
        },
      );
      if (ok && mounted) {
        snack(
          'Added $addedToGroup supplier offer${addedToGroup == 1 ? '' : 's'}.',
        );
      }
      return;
    }
    // Several groups at once have no single group to hold the suppliers, and a
    // bid must not be made behind the user's back (it would leave Item's Groups).
    if (event == null && !_isUns) {
      snack('Add Supplier works on one group at a time: open a single group.');
      return;
    }
    final saved = await ensureSaved();
    if (saved == null || !mounted) return;
    var added = 0;
    final ok = await showAddSupplierPopup(
      context,
      api: api,
      lines: lines,
      excludedSupplierIds: {for (final offer in _offers) offer.supplierId},
      targetPrice:
          double.tryParse(targetPrice.text.replaceAll(',', '').trim()) ?? 0,
      onSubmit: (rows) async {
        final offers = await api.addBiddingOffers(saved.id, rows);
        added = rows.length;
        if (mounted) setState(() => _offers = offers);
      },
    );
    if (ok && mounted) {
      snack('Added $added supplier offer${added == 1 ? '' : 's'}.');
    }
  }

  // TEMP DUMMY DATA — remove when asked: suppliers picked in "System Suggest
  // Suppliers" are shown in the offers table with made-up prices until the
  // backend adds them as real offers. Their ids are negative.
  List<BiddingOffer> get _shownOffers => [
    ..._offers,
    ..._groupOffers,
    ..._heldOffers,
  ];

  bool _isHeld(BiddingOffer offer) =>
      event == null && _heldOffers.any((o) => o.id == offer.id);

  /// The supplier table: the offers, then a row for every supplier invited to
  /// the saved bid (System Suggest Suppliers) that has no offer yet, with its
  /// prices reading "-" until an offer is entered. Those rows have a negative
  /// id (minus the supplier's) so they can be told from real offers.
  List<BiddingOffer> get _tableOffers {
    final rows = [..._shownOffers];
    if (event == null) {
      // The suppliers picked in System Suggest Suppliers, invited once the
      // bid is saved: no prices yet.
      final offered = {for (final o in rows) o.supplierId};
      for (final pick in _pendingInvites.entries) {
        if (offered.add(pick.key)) {
          rows.add(
            BiddingOffer(
              id: -pick.key,
              supplierId: pick.key,
              supplierName: pick.value,
              rank: rows.length + 1,
            ),
          );
        }
      }
      return rows;
    }
    final offered = {for (final o in rows) o.supplierId};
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

  Future<void> _openSuggestedSuppliers() async {
    if (busy) return;
    // No bid yet: a page of one group (or one USN) is not saved behind the
    // user's back (a group would leave Item's Groups for the draft list). The
    // popup suggests from that group's or USN's items and the picks are kept
    // on this page; they are invited when the bid is saved as a draft,
    // scheduled or launched.
    final soleGroup = _soleGroup;
    final soleUsn = event == null && _isUns && _rows.length == 1
        ? _rows.first
        : null;
    if (event == null && !_isUns && soleGroup == null) {
      snack(
        'Suggested suppliers work on one group at a time: open a single group.',
      );
      return;
    }
    if (soleGroup != null || soleUsn != null) {
      final picked = await showSystemSuggestSuppliersPopup(
        context,
        api: api,
        groupId: soleGroup?.id ?? 0,
        itemId: soleUsn?.itemId ?? 0,
        alreadyInvited: _pendingInvites.keys.toSet(),
      );
      if (picked == null || !mounted) return;
      setState(() {
        for (final id in picked.removed) {
          _pendingInvites.remove(id);
        }
        for (final id in picked.added) {
          _pendingInvites[id] = picked.addedNames[id] ?? '';
        }
      });
      snack(
        'Updated invited suppliers. They are invited when the bid is saved.',
      );
      return;
    }
    final saved = await ensureSaved();
    if (saved == null || !mounted) return;
    final changes = await showSystemSuggestSuppliersPopup(
      context,
      api: api,
      eventId: saved.id,
    );
    if (changes == null || !mounted) return;
    await runBidding(() async {
      var invites = _invites;
      for (final supplierId in changes.removed) {
        invites = await api.deleteBiddingInvite(saved.id, supplierId);
      }
      if (changes.added.isNotEmpty) {
        invites = await api.addBiddingInvites(saved.id, changes.added);
      }
      if (mounted) setState(() => _invites = invites);
      if (mounted) {
        snack('Updated invited suppliers.');
      }
    }, 'Could not invite suppliers');
  }

  Future<void> _editOffer(BiddingOffer offer) async {
    if (_isHeld(offer)) {
      snack(
        'Save the bid as a draft first, then edit ${offer.supplierName}\x27s '
        'offer.',
      );
      return;
    }
    // A supplier picked before the bid exists has no offer to edit yet.
    if (event == null &&
        offer.id < 0 &&
        _pendingInvites.containsKey(offer.supplierId)) {
      snack(
        'Save the bid as a draft first, then enter ${offer.supplierName}\x27s '
        'offer.',
      );
      return;
    }
    final owner = _groupOfferOwner[offer.id];
    if (owner != null && event == null) {
      final ok = await showAddSupplierPopup(
        context,
        api: api,
        lines: lines,
        editing: offer,
        targetPrice:
            double.tryParse(targetPrice.text.replaceAll(',', '').trim()) ?? 0,
        onSubmit: (rows) async {
          final offers = await api.updateGroupOffer(
            owner,
            offer.id,
            rows.first,
          );
          _setGroupOffers(owner, offers);
        },
      );
      if (ok && mounted) snack('Updated ${offer.supplierName}\x27s offer.');
      return;
    }
    final current = event;
    if (current == null) return;
    final ok = await showAddSupplierPopup(
      context,
      api: api,
      lines: lines,
      editing: offer,
      targetPrice:
          double.tryParse(targetPrice.text.replaceAll(',', '').trim()) ?? 0,
      onSubmit: (rows) async {
        // A supplier that is only invited has no offer yet: the popup's row
        // becomes its first one. Otherwise the existing offer is updated.
        final offers = offer.id < 0
            ? await api.addBiddingOffers(current.id, rows)
            : await api.updateBiddingOffer(current.id, offer.id, rows.first);
        if (mounted) setState(() => _offers = offers);
      },
    );
    if (ok && mounted) snack('Updated ${offer.supplierName}\'s offer.');
  }

  Future<void> _deleteOffer(BiddingOffer offer) async {
    // A supplier that is only invited (no offer yet): remove the invite.
    final saved = event;
    // A supplier picked before the bid exists: just drop the pick.
    if (offer.id < 0 &&
        saved == null &&
        _pendingInvites.containsKey(offer.supplierId)) {
      final sure = await showConfirmationPopup(
        context,
        message: 'Remove ${offer.supplierName} from this bid?',
      );
      if (sure != true || !mounted) return;
      setState(() => _pendingInvites.remove(offer.supplierId));
      return;
    }
    if (offer.id < 0 && saved != null) {
      final sure = await showConfirmationPopup(
        context,
        message: 'Remove ${offer.supplierName} from this bid?',
      );
      if (sure != true || !mounted) return;
      await runBidding(() async {
        final invites = await api.deleteBiddingInvite(
          saved.id,
          offer.supplierId,
        );
        if (mounted) setState(() => _invites = invites);
      }, 'Could not remove the supplier');
      return;
    }
    if (_isHeld(offer)) {
      final sure = await showConfirmationPopup(
        context,
        message: 'Remove ${offer.supplierName}\x27s offer?',
      );
      if (sure != true || !mounted) return;
      await runBidding(() async {
        await api.deleteHeldOffer(offer.id);
        if (!mounted) return;
        setState(() => _heldOffers.removeWhere((o) => o.id == offer.id));
      }, 'Could not delete the offer');
      return;
    }
    final owner = _groupOfferOwner[offer.id];
    if (owner != null && event == null) {
      final sure = await showConfirmationPopup(
        context,
        message: 'Remove ${offer.supplierName}\x27s offer?',
      );
      if (sure != true || !mounted) return;
      await runBidding(() async {
        final offers = await api.deleteGroupOffer(owner, offer.id);
        _setGroupOffers(owner, offers);
      }, 'Could not delete the offer');
      return;
    }
    final current = event;
    if (current == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete offer?'),
        content: Text(
          'Remove ${offer.supplierName}\'s offer'
          '${offer.usn.isEmpty ? '' : ' for ${offer.usn}'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF383C),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await runBidding(() async {
      final offers = await api.deleteBiddingOffer(current.id, offer.id);
      if (mounted) setState(() => _offers = offers);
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
  TextStyle get _header => _cell.copyWith(fontWeight: FontWeight.w400);
  TextStyle get _link => _cell.copyWith(
    color: const Color(0xFF2084FF),
    decoration: TextDecoration.underline,
    decorationColor: const Color(0xFF2084FF),
  );
  TextStyle get _unsLink => _cell.copyWith(
    color: AppColors.primary,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );
  TextStyle get _label => _cell.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: const Color(0xFF707070),
  );
  TextStyle get _value => _cell.copyWith(fontSize: 14);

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
                if (_itemInfoMode)
                  _buildItemInformation(_rows.first)
                else
                  _buildStatCards(isLaptop),
                const SizedBox(height: 16),
                _buildOverview(),
                if (_inviteMode != inviteModeMatching) ...[
                  const SizedBox(height: 16),
                  _buildInviteModeSection(),
                ],
                if (!_itemInfoMode) ...[
                  const SizedBox(height: 16),
                  _isUns ? _buildUnsTable() : _buildGroupsTable(),
                ],
                if (_offersError != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Could not load the supplier offers: $_offersError',
                    style: _cell.copyWith(color: const Color(0xFFD32F2F)),
                  ),
                ],
                if (_tableOffers.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  BiddingOffersSection(
                    offers: _tableOffers,
                    lines: lines,
                    canChange: _canChangeOffers && !busy,
                    onEdit: _editOffer,
                    onDelete: _deleteOffer,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// "Submit" in the "..." menu: sends the bid to the CEO for approval.
  /// Front end only for now — the backend has no approval step for a bid,
  /// so nothing is saved or changed; it asks, then confirms with a message.
  Future<void> _submitForApproval() async {
    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Are you sure you want to submit this bid to the CEO for approval?',
    );
    if (confirmed != true || !mounted) return;
    // TODO: send the bid for CEO approval once the backend has the step.
    snack('Bid submitted to the CEO for approval.');
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    final crumbs = [
      'Dashboard',
      _isUns ? 'USN Pool' : "Item's Groups",
      'Waiting for bidding',
    ];
    final routes = <String?>[
      '/dev/dashboard',
      _isUns ? _poolRoute : _groupsRoute,
    ];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableOverflowText(
                'Launch Bidding',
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
              HeaderTitle(title: 'Launch Bidding', selectable: true),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final padding = EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20);
    final fontSize = isLaptop ? 12.0 : 16.0;
    final enabled = !busy && !_loading;

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Always shown and always clickable: it opens the Add Supplier popup
        // whatever the bid's status (the backend refuses what it cannot take).
        // "+", 8px gap, "Add Supplier", then a 1px gap and a horizontal
        // line running under both.
        InkWell(
          onTap: _addSupplier,
          // Same height and corner radius as the buttons beside it, so the
          // hover background is the same size as theirs.
          borderRadius: BorderRadius.circular(radius),
          child: Container(
            height: height,
            padding: padding,
            // widthFactor 1: hug the content — an `alignment` on the
            // Container would stretch it across the whole button row.
            child: Center(
              widthFactor: 1,
              // The line is the bottom border of the content itself (1px
              // gap, then 1px line), so it always matches the content's
              // width — no intrinsic-width measuring, which overflowed.
              child: Container(
                padding: const EdgeInsets.only(bottom: 1),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppColors.primary, width: 1),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add, size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Add Supplier',
                      style: TextStyle(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (canEdit) ...[
          SecondaryButton(
            label: 'Save as Draft',
            icon: Icons.save_outlined,
            iconLeading: true,
            outlined: true,
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: enabled ? saveDraft : null,
          ),
          if (isScheduled) ...[
            SecondaryButton(
              label: 'Cancel Schedule',
              icon: Icons.event_busy_outlined,
              iconLeading: true,
              outlined: true,
              height: height,
              borderRadius: radius,
              padding: padding,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: enabled ? cancelSchedule : null,
            ),
            SecondaryButton(
              label: 'Edit Schedule Time',
              icon: Icons.edit_calendar_outlined,
              iconLeading: true,
              backgroundColor: const Color(0x4D000000),
              borderColor: const Color(0x1A191919),
              height: height,
              borderRadius: radius,
              padding: padding,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: enabled ? editScheduleTime : null,
            ),
          ] else
            SecondaryButton(
              label: 'Schedule Bidding',
              icon: Icons.event_note_outlined,
              iconLeading: true,
              backgroundColor: const Color(0x4D000000),
              borderColor: const Color(0x1A191919),
              height: height,
              borderRadius: radius,
              padding: padding,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: enabled ? scheduleBidding : null,
            ),
          PrimaryButton(
            label: 'Launch Bidding',
            icon: Icons.tune,
            iconLeading: true,
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: enabled ? launchBidding : null,
          ),
          // The "..." menu (the Order Book row-action one) holding "Submit".
          // Only once a supplier has been added; UI only for now: the bid
          // has no submit step on the backend.
          if (_shownOffers.isNotEmpty)
            SizedBox(
              width: 40,
              height: height,
              child: RowActionMenuButton(
                items: [
                  RowMenuItem(
                    label: 'Submit',
                    icon: const Icon(
                      Icons.check,
                      size: 18,
                      color: AppColors.textPrimary,
                    ),
                    onTap: _submitForApproval,
                  ),
                ],
              ),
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

  // ── Stat cards (follow the lines still on the page) ───────────────────
  Widget _buildStatCards(bool isLaptop) {
    const color = Color(0xFF2F2F2F);
    final rows = lines;
    final total = rows.fold<double>(0, (s, r) => s + r.totalValue);
    final qty = rows.fold<double>(0, (s, r) => s + r.qty);
    final avg = rows.isEmpty
        ? 0.0
        : rows.fold<double>(0, (s, r) => s + r.price) / rows.length;

    StatCardWidget card(String label, String value, {String? unit}) =>
        StatCardWidget(
          label: label,
          value: value,
          unit: unit,
          labelColor: color,
          valueColor: color,
          boxShadow: _cardShadow,
        );

    final cards = [
      card('Total Gross CS Price', money(total)),
      card('Total Required Qty', formatBiddingNumber(qty), unit: qtyUnit),
      card('Avg. Budgeted price', '\$${avg.toStringAsFixed(4)}'),
      card('Category', categoriesLabel),
    ];
    final spacing = isLaptop ? 8.0 : 16.0;
    final columns = Responsive.getDeviceType(context) == DeviceType.mobile
        ? 2
        : cards.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }

  // ── Item Information (opened from a UNS Pool row) ─────────────────────
  // A scheduled single-USN bid shows the same card (the Schedule Bidding view).
  bool get _itemInfoMode => widget.itemInfoView && _isUns && _rows.length == 1;

  Widget _buildItemInformation(UnsLine l) {
    final source = !l.nominated
        ? 'Non-nominated'
        : (l.supplier.isEmpty ? 'Nominated' : 'Nominated (${l.supplier})');
    Widget field(
      String label,
      String value, {
      bool link = false,
      bool usn = false,
    }) {
      final text = SelectableOverflowText(
        value.isEmpty ? '-' : value,
        style: link ? _unsLink.copyWith(fontSize: 14) : _value,
      );
      return _field(
        label,
        usn
            ? UsnLink(
                itemId: l.itemId,
                csNumber: l.csNumber,
                usn: l.usn,
                child: text,
              )
            : text,
      );
    }

    final rows = [
      [
        field('CS Number:', l.csNumber, link: true),
        field('USN:', l.usn, link: true, usn: true),
        field('Buyer:', l.buyer),
        field('Source:', source),
        field('Category:', l.categoryLabel),
      ],
      [
        field('Item Name:', l.itemName),
        field('Item Description:', l.description),
        field('QTY:', l.qtyLabel),
        field('CS Price/pc:', money(l.price)),
        field('Total CS Value:', money(l.totalValue)),
      ],
    ];
    final narrow = MediaQuery.sizeOf(context).width < 900;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableOverflowText(
            'Item Information',
            style: AppTextStyles.pageTitle.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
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
      ),
    );
  }

  // ── Overview ──────────────────────────────────────────────────────────
  static const _overviewFlex = [20, 20, 20, 22, 20, 20, 18];

  /// The CEO Comment box's width: the first three overview sections (Target
  /// Price, System Invited Supplier, Bids Received) together on a normal
  /// screen. Fixed, so it does not follow the text or the window.
  static const double _ceoCommentWidth = 660;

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

  Widget _stepperButton(IconData icon, VoidCallback? onTap) => InkResponse(
    onTap: onTap,
    radius: 18,
    child: Container(
      width: 28,
      height: 28,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 4),
            blurRadius: 8,
          ),
        ],
      ),
      child: Icon(icon, size: 18, color: const Color(0xFF191919)),
    ),
  );

  Widget _buildOverview() {
    Widget targetPriceBox = LabeledTextField(
      label: 'Target Price:',
      labelStyle: _label,
      labelGap: 6,
      hintText: _isSource ? '–' : 'Enter your target price',
      hintStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.2,
        color: Color(0xFF8D8D8D),
      ),
      controller: targetPrice,
      onChanged: targetPriceChanged,
      readOnly: _isSource || !canEdit,
      height: 44,
      borderRadius: 4,
      keyboardType: TextInputType.number,
      backgroundColor: const Color(0x1A000000),
      borderColor: const Color(0x33000000),
      isRequired: requiresTargetPrice,
      errorText: targetPriceError,
      inputFormatters: decimalInputFormatters,
      // Vertical padding makes the field fill the 44px box, so the
      // hint / typed price sits on its vertical centre (with none it
      // hung a few px low next to the currency chip).
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      suffixPadding: const EdgeInsets.only(right: 10),
      suffix: CurrencySuffix(
        currency: currency,
        plain: true,
        // No options: the menu does not open.
        options: _isSource ? const [] : kCurrencyOptions,
        onChanged: canEdit ? (v) => setState(() => currency = v) : null,
      ),
    );
    // Source cannot type here, so a click says who can. AbsorbPointer hands
    // the click to the Tooltip rather than to the field.
    if (_isSource) {
      targetPriceBox = Tooltip(
        message: 'Only CEO can add target price',
        triggerMode: TooltipTriggerMode.tap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AbsorbPointer(child: targetPriceBox),
        ),
      );
    }
    final targetPriceField = Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 288),
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: targetPriceBox,
        ),
      ),
    );

    final timeline = _field(
      'Bidding Timeline :',
      Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: const Color(0xFFE0E0E0),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _stepperButton(
              Icons.remove,
              canEdit
                  ? () => setState(() {
                      if (biddingDays > 1) biddingDays--;
                    })
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '${biddingDays.toString().padLeft(2, '0')} Days',
                style: _value,
              ),
            ),
            _stepperButton(
              Icons.add,
              canEdit
                  ? () => setState(() {
                      if (biddingDays < 60) biddingDays++;
                    })
                  : null,
            ),
          ],
        ),
      ),
    );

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

    // Use the same count for the overview and launch validation.
    final invited = _systemInvitedSupplierCount;

    final rows = [
      [
        targetPriceField,
        _field(
          'System Invited Supplier:',
          // Clickable: a later task hangs the supplier list off this number.
          InkWell(
            onTap: _openSuggestedSuppliers,
            child: Text(
              '$invited',
              key: const Key('system-invited-supplier-count'),
              style: _value.copyWith(
                color: const Color(0xFF2084FF),
                decoration: TextDecoration.underline,
                decorationColor: const Color(0xFF2084FF),
              ),
            ),
          ),
        ),
        _field(
          'Bids Received:',
          Text(_offers.isEmpty ? '-' : '${_offers.length}', style: _value),
        ),
        timeline,
        _field('Bidding Deadline:', Text(deadlineLabel, style: _value)),
        _field(
          'Bidding Status:',
          Align(alignment: Alignment.centerLeft, child: statusPill),
        ),
        _field(
          'Bidding Link:',
          Text('-', style: _value.copyWith(color: const Color(0xFF2084FF))),
        ),
      ],
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableOverflowText(
            'Quotation Overview',
            style: AppTextStyles.pageTitle.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < rows[r].length; c++)
                  Expanded(flex: _overviewFlex[c], child: rows[r][c]),
              ],
            ),
          ],
          // The note the CEO wrote when re-bidding this bid.
          if ((event?.ceoComment ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            // In the same box as the Target Price field (same fill, border,
            // corner and padding). The width is fixed at [_ceoCommentWidth]
            // — the width of the first three overview sections together on a
            // normal screen — and only shrinks if the card itself is
            // narrower. The height is not fixed: it follows the text.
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
                    // Target Price box, with a looser line height for reading
                    // several lines.
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(26, 243, 243, 243),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0x33000000)),
                    ),
                    child: SelectableText(
                      event!.ceoComment.trim(),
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
      ),
    );
  }

  // ── Invited suppliers by nomination ───────────────────────────────────
  bool _isPicked(int supplierId) => event == null
      ? _pendingInvites.containsKey(supplierId)
      : _invites.any((i) => i.supplierId == supplierId);

  /// Ticks or unticks [s] for a bid of non-verified USNs: kept on the page
  /// until the bid is saved, else invited (or taken back) at once.
  Future<void> _togglePick(SuggestedSupplier s, bool pick) async {
    final current = event;
    if (current == null) {
      setState(() {
        if (pick) {
          _pendingInvites[s.supplierId] = s.supplierName;
        } else {
          _pendingInvites.remove(s.supplierId);
        }
      });
      return;
    }
    await runBidding(() async {
      final invites = pick
          ? await api.addBiddingInvites(current.id, [s.supplierId])
          : await api.deleteBiddingInvite(current.id, s.supplierId);
      if (mounted) setState(() => _invites = invites);
    }, 'Could not update the invited suppliers');
  }

  /// Verified USNs: the buyer profile's suppliers, the only ones the system
  /// invites (read-only). Non-verified USNs: the suggested suppliers, each
  /// with a checkbox (unticked to start); only the ticked ones are invited.
  /// Add Supplier stays open to every supplier either way.
  Widget _buildInviteModeSection() {
    final pick = _inviteMode == inviteModePick;
    final muted = _cell.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF505050),
    );
    final enabled = canEdit && !busy;
    return Container(
      key: const ValueKey('invite-mode-section'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableOverflowText(
            pick ? 'Suggested Suppliers' : 'System Invited Suppliers',
            style: AppTextStyles.pageTitle.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            pick
                ? 'These USNs are nominated but not verified by the buyer '
                      'profile: tick the suppliers to invite.'
                : 'Verified USNs go out to the buyer profile\'s nominated '
                      'suppliers only.',
            style: muted,
          ),
          const SizedBox(height: 8),
          if (_modeSuppliers.isEmpty)
            Text(
              pick
                  ? 'No supplier deals in these USNs\' category yet.'
                  : 'The buyer profile names no active supplier.',
              style: muted,
            ),
          for (final s in _modeSuppliers)
            pick
                // The card's fill would hide the tile's ink otherwise.
                ? Material(
                    type: MaterialType.transparency,
                    child: CheckboxListTile(
                      key: ValueKey('pick-supplier-${s.supplierId}'),
                      value: _isPicked(s.supplierId),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(s.supplierName, style: _cell),
                      subtitle: s.country.isEmpty
                          ? null
                          : Text(s.country, style: muted),
                      onChanged: enabled
                          ? (v) => _togglePick(s, v ?? false)
                          : null,
                    ),
                  )
                : Padding(
                    key: ValueKey('nominated-supplier-${s.supplierId}'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      s.country.isEmpty
                          ? s.supplierName
                          : '${s.supplierName} · ${s.country}',
                      style: _cell,
                    ),
                  ),
        ],
      ),
    );
  }

  // ── USN table ─────────────────────────────────────────────────────────
  Widget _removeButton(VoidCallback? onTap) => InkResponse(
    onTap: onTap,
    radius: 16,
    child: Container(
      width: 24,
      height: 24,
      decoration: const BoxDecoration(
        color: Color(0xFFFF383C),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.remove, size: 16, color: Colors.white),
    ),
  );

  Widget _buildUnsTable() {
    if (_loading || _error != null || _rows.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          boxShadow: _cardShadow,
        ),
        alignment: Alignment.center,
        child: _loading
            ? const CircularProgressIndicator()
            : Text(
                _error != null
                    ? 'Could not load the USNs: $_error'
                    : 'No USNs picked. Tick USNs in the USN Pool first.',
                style: _cell,
              ),
      );
    }

    UniversalListColumn<UnsLine> column(
      String label,
      int flex,
      String Function(UnsLine r) value, {
      bool link = false,
      bool usn = false,
      TextAlign align = TextAlign.left,
    }) => UniversalListColumn<UnsLine>(
      label: label,
      flex: flex,
      textAlign: align,
      hasFilter: true,
      headerStyle: _header,
      valueOf: value,
      cellBuilder: (context, r) {
        final text = Text(
          value(r),
          style: link ? _unsLink : _cell,
          textAlign: align,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
        return usn
            ? UsnLink(
                itemId: r.itemId,
                csNumber: r.csNumber,
                usn: r.usn,
                child: text,
              )
            : text;
      },
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: UniversalTableWidget<UnsLine>(
        pageKey: 'uns_launch_bidding',
        rows: _rows,
        rowHeight: 52,
        headerHeight: 48,
        columns: [
          column('CS Number', 8, (r) => r.csNumber, link: true),
          column('Buyer', 9, (r) => r.buyer),
          column('Category', 8, (r) => r.categoryLabel),
          column('USN', 9, (r) => r.usn, link: true, usn: true),
          column('Item Name', 12, (r) => r.itemName),
          column('Item Description', 14, (r) => r.description),
          column('QTY', 8, (r) => r.qtyLabel),
          column('CS Price/pc', 7, (r) => money(r.price)),
          column('Total CS Value', 8, (r) => money(r.totalValue)),
          column('Due Day', 6, (r) => r.dueDaysLabel, align: TextAlign.center),
          column(
            'Suggested Group',
            9,
            (r) => r.suggestedGroupLabel(),
            align: TextAlign.center,
          ),
          if (canEdit)
            UniversalListColumn<UnsLine>(
              label: 'Action',
              flex: 7,
              textAlign: TextAlign.center,
              headerStyle: _header,
              valueOf: (r) => '',
              cellBuilder: (context, r) => _removeButton(
                busy ? null : () => removeLine(r, () => _rows.remove(r)),
              ),
            ),
        ],
      ),
    );
  }

  // ── Groups table ──────────────────────────────────────────────────────
  static const _lead = [9, 14, 8];
  static const _leadLabels = ['Group ID', 'Item Name', 'Source Type'];
  static const _sub = [8, 8, 13, 10, 8, 6, 8, 5, 5];
  static const _line = BorderSide(color: AppColors.border);

  /// The small outlined "Add Item" button, as on Item's Groups.
  Widget _outlinedButton(String label, VoidCallback? onTap) {
    final color = onTap == null
        ? const Color(0xFF9CC7FF)
        : const Color(0xFF2084FF);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 12, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A selectable text that looks like a link: the hand cursor over it (the
  /// selection area would otherwise show the I-beam), still copyable.
  Widget _linkText(String value, {TextStyle? style}) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: DefaultSelectionStyle.merge(
      mouseCursor: SystemMouseCursors.click,
      child: SelectableOverflowText(value, style: style ?? _link),
    ),
  );

  Widget _buildGroupsTable() {
    if (_loading || _error != null || _groups.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          boxShadow: _cardShadow,
        ),
        alignment: Alignment.center,
        child: _loading
            ? const CircularProgressIndicator()
            : Text(
                _error != null
                    ? 'Could not load the groups: $_error'
                    : "No groups picked. Tick groups on Item's Groups first.",
                style: _cell,
              ),
      );
    }

    const labels = [
      'CS Number',
      'USN',
      'Item Name',
      'Buyer',
      'Required Qty',
      'CS Price/pc',
      'Total CS Value',
      'Due Days',
      'Action',
    ];

    // Every column is ruled off from the next, the last one by the table's
    // own edge.
    Widget headCell(
      int flex,
      String label, {
      bool center = false,
      bool divider = true,
    }) => Expanded(
      flex: flex,
      child: Container(
        height: 44,
        alignment: center ? Alignment.center : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          border: Border(right: divider ? _line : BorderSide.none),
        ),
        child: SelectableOverflowText(label, style: _header),
      ),
    );

    final header = Container(
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: _line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _leadLabels.length; i++)
            headCell(_lead[i], _leadLabels[i]),
          for (var i = 0; i < labels.length; i++)
            headCell(
              _sub[i],
              labels[i],
              center: i == labels.length - 1,
              divider: i != labels.length - 1,
            ),
        ],
      ),
    );

    Widget subRow(_BidGroup group, UnsLine item, bool last) {
      // [cursor]: the I-beam over the whole cell for text, the hand for a
      // link-looking one, nothing for the Action cell (its button has its own).
      Widget cell(
        int i,
        Widget child, {
        bool center = false,
        MouseCursor? cursor = SystemMouseCursors.text,
      }) => Expanded(
        flex: _sub[i],
        child: MouseRegion(
          cursor: cursor ?? MouseCursor.defer,
          child: Container(
            // Minimum, not fixed: the lines share out whatever height the
            // group's lead cells need, so their dividers run the full block.
            constraints: const BoxConstraints(minHeight: 40),
            alignment: center ? Alignment.center : Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              // Ruled off from the next column, as in the header; the last
              // one stops at the table's edge.
              border: Border(
                right: i == _sub.length - 1 ? BorderSide.none : _line,
              ),
            ),
            child: child,
          ),
        ),
      );
      // Selectable and copyable in full (never cut off with "…").
      Widget text(String v, {TextStyle? style}) =>
          SelectableOverflowText(v, style: style ?? _cell, tooltip: true);

      return DecoratedBox(
        decoration: BoxDecoration(
          // The divider on the left is the Source Type cell's right border.
          border: Border(bottom: last ? BorderSide.none : _line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cell(0, _linkText(item.csNumber), cursor: SystemMouseCursors.click),
            cell(
              1,
              UsnLink(
                itemId: item.itemId,
                csNumber: item.csNumber,
                usn: item.usn,
                child: _linkText(item.usn),
              ),
              cursor: SystemMouseCursors.click,
            ),
            cell(2, text(item.itemName)),
            cell(3, text(item.buyer)),
            cell(4, text(item.qtyLabel)),
            cell(5, text(money(item.price))),
            cell(6, text(money(item.totalValue))),
            cell(7, text(item.dueDays == null ? '-' : '${item.dueDays} Days')),
            cell(
              8,
              canEdit
                  ? DeleteIconButton(
                      filled: true,
                      onTap: busy ? null : () => _removeItem(group, item),
                    )
                  : const SizedBox.shrink(),
              center: true,
              cursor: null,
            ),
          ],
        ),
      );
    }

    Widget groupBlock(_BidGroup group) => Container(
      decoration: const BoxDecoration(border: Border(bottom: _line)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Group ID: the code, with "Add Item" under it as on Item's
            // Groups.
            Expanded(
              flex: _lead[0],
              child: Container(
                decoration: const BoxDecoration(border: Border(right: _line)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 16,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _linkText(group.code),
                    if (canManage) ...[
                      const SizedBox(height: 6),
                      Tooltip(
                        message: _offers.isEmpty
                            ? ''
                            : 'Suppliers have been added: the USNs they bid '
                                  'on cannot change now.',
                        child: _outlinedButton(
                          'Add Item',
                          busy || _offers.isNotEmpty
                              ? null
                              : () => _openAddItem(group),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Item Name: how far the group is filled in on top, its items
            // below.
            Expanded(
              flex: _lead[1],
              child: MouseRegion(
                cursor: SystemMouseCursors.text,
                child: Container(
                  decoration: const BoxDecoration(border: Border(right: _line)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 16,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TnaProgressBar(
                        percentage: group.percent,
                        progressColor: group.percent >= 100
                            ? const Color(0xFF2E9E3E)
                            : const Color(0xFFE53935),
                      ),
                      // Wraps over several lines, so it is a selectable group
                      // (one drag runs from the name to the subtitle) rather
                      // than the one-line SelectableOverflowText.
                      SelectableTextGroup(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.itemName,
                              style: _cell.copyWith(fontSize: 14),
                            ),
                            if (group.subtitle.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                group.subtitle,
                                style: _cell.copyWith(fontSize: 14),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Source Type: nominated or not, as on Item's Groups.
            Expanded(
              flex: _lead[2],
              child: MouseRegion(
                cursor: group.nominated
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.text,
                child: Container(
                  decoration: const BoxDecoration(border: Border(right: _line)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 16,
                  ),
                  alignment: Alignment.centerLeft,
                  child: group.nominated
                      ? _linkText(
                          group.sourceTypeLabel,
                          style: _link.copyWith(color: const Color(0xFF2D8CFF)),
                        )
                      : SelectableOverflowText(
                          group.sourceTypeLabel,
                          style: _cell,
                        ),
                ),
              ),
            ),
            Expanded(
              flex: _sub.reduce((a, b) => a + b),
              child: Column(
                children: [
                  // Expanded: the lines split the block's height between
                  // them, so the last one reaches its bottom edge.
                  for (var i = 0; i < group.items.length; i++)
                    Expanded(
                      child: subRow(
                        group,
                        group.items[i],
                        i == group.items.length - 1,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, for (final group in _groups) groupBlock(group)],
      ),
    );
  }
}
