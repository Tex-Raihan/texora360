import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/schedule_bid_dialog.dart';

const _scheduleListRoute = '/dev/waiting-price-bidding/schedule-list';

/// The bid settings and actions both Launch Bidding pages share (USNs
/// picked in the UNS Pool, or groups picked in Item's Groups): target
/// price, currency and timeline, and Save as Draft / Schedule Bidding /
/// Launch Bidding against backend2's bidding events. Saving reserves the
/// picked lines; once there is an [event], later saves edit it.
mixin LaunchBiddingForm<T extends StatefulWidget> on State<T> {
  FetchApi get api;

  /// [biddingSourceUnsPool] or [biddingSourceItemGroups].
  String get source;

  /// Where the page goes back to once bidding is scheduled or launched.
  String get backRoute;

  /// The list Cancel Schedule goes back to.
  String get scheduleListRoute => _scheduleListRoute;

  /// What a first save sends: pool lines, or whole groups.
  List<int> get pickedItemIds;
  List<int> get pickedGroupIds;

  /// The lines on the page, for the overview.
  List<UnsLine> get lines;

  /// The page shows [event]'s lines instead of the picked ones.
  void showEvent(BiddingEvent event);

  /// The saved event, once there is one.
  BiddingEvent? event;

  /// True while a request runs; the actions are disabled.
  bool busy = false;

  /// Why the bid cannot go out yet, shown instead of launching or
  /// scheduling it. Null once it can. Saving a draft is never blocked.
  String? get launchBlocker => null;

  final TextEditingController targetPrice = TextEditingController();
  bool targetPriceInvalid = false;

  /// Whether launching needs a target price. Without one, offers and
  /// negotiated prices have no target to stay within.
  bool get requiresTargetPrice => true;
  String currency = 'USD';
  int biddingDays = 3;

  @override
  void dispose() {
    targetPrice.dispose();
    super.dispose();
  }

  bool get canManage =>
      PermissionService.maybeOf(
        context,
        listen: false,
      )?.can(PermissionCodes.srcManageBid) ??
      true;

  /// Whether the actions show: allowed, and the event (if any) can still
  /// change.
  bool get canEdit => canManage && (event?.editable ?? true);

  void snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// Loads [e] into the form and the page.
  void applyEvent(BiddingEvent e) {
    event = e;
    targetPrice.text = e.targetPrice == 0 ? '' : '${e.targetPrice}';
    currency = e.currency.isEmpty ? currency : e.currency;
    biddingDays = e.biddingDays < 1 ? biddingDays : e.biddingDays;
    showEvent(e);
  }

  double get _targetPrice =>
      double.tryParse(targetPrice.text.replaceAll(',', '').trim()) ?? 0;

  String? get targetPriceError =>
      targetPriceInvalid ? 'Enter a valid target price.' : null;

  void targetPriceChanged(String _) {
    if (targetPriceInvalid && _targetPrice > 0) {
      setState(() => targetPriceInvalid = false);
    }
  }

  /// Runs [action] with the actions disabled; a failure is shown as
  /// "[failure]: error".
  Future<bool> runBidding(
    Future<void> Function() action,
    String failure,
  ) async {
    setState(() => busy = true);
    try {
      await action();
      return true;
    } catch (e) {
      if (mounted) snack('$failure: $e');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Suppliers picked in System Suggest Suppliers before the bid exists: they
  /// are invited to the bid the moment it is created (as a draft, scheduled
  /// or launched), by [_create].
  List<int> get pendingInviteIds => const [];

  /// The bid's invites once the picked suppliers were added to it.
  void invitesSaved(List<BiddingInvite> invites) {}

  /// Creates the bid with the suppliers picked so far invited (a bid of
  /// non-verified USNs goes out to those only), then reads its invites.
  Future<BiddingEvent> _create(String action, {DateTime? startAt}) async {
    final picked = pendingInviteIds;
    final created = await api.createBiddingEvent(
      source: source,
      itemIds: pickedItemIds,
      groupIds: pickedGroupIds,
      targetPrice: _targetPrice,
      currency: currency,
      biddingDays: biddingDays,
      action: action,
      startAt: startAt,
      inviteSupplierIds: picked,
    );
    if (picked.isNotEmpty) {
      try {
        invitesSaved(await api.addBiddingInvites(created.id, picked));
      } catch (e) {
        if (mounted) {
          snack(
            'Saved ${created.code}, but could not invite the picked '
            'suppliers: $e',
          );
        }
      }
    }
    return created;
  }

  /// Saves the form's settings onto the existing event.
  Future<BiddingEvent> _saveSettings(BiddingEvent e) => api.updateBiddingEvent(
    e.id,
    targetPrice: _targetPrice,
    currency: currency,
    biddingDays: biddingDays,
  );

  Future<void> saveDraft() async {
    if (lines.isEmpty) return snack('There are no USNs to save.');
    await runBidding(() async {
      final current = event;
      final saved = current == null
          ? await _create(biddingActionDraft)
          : await _saveSettings(current);
      if (!mounted) return;
      setState(() => applyEvent(saved));
      snack('Saved ${saved.code} as ${saved.statusLabel.toLowerCase()}.');
    }, 'Could not save');
  }

  /// The saved event; with none yet, the page is saved as a draft first
  /// (supplier offers belong to a saved event). Null when that fails.
  Future<BiddingEvent?> ensureSaved() async {
    final current = event;
    if (current != null) return current;
    if (lines.isEmpty) {
      snack('There are no USNs to save.');
      return null;
    }
    BiddingEvent? saved;
    await runBidding(() async {
      final created = await _create(biddingActionDraft);
      saved = created;
      if (!mounted) return;
      setState(() => applyEvent(created));
      snack('Saved ${created.code} as a draft so suppliers can be added.');
    }, 'Could not save');
    return saved;
  }

  Future<void> scheduleBidding() async {
    if (lines.isEmpty) return snack('There are no USNs to schedule.');
    // The "Schedule This Bid Now" popup: start and end date and time. A bid
    // can be scheduled with or without suppliers (they can be added before
    // it starts), so there is no supplier check here — only Launch has one.
    final window = await showScheduleBidDialog(context);
    if (window == null || !mounted) return;
    final start = window.start;
    if (!start.isAfter(DateTime.now())) {
      return snack(
        'Pick a start time in the future (picked $start, now ${DateTime.now()}).',
      );
    }
    // The bid runs from the start to the end: its length in whole days
    // (at least 1) is the bidding timeline the backend takes.
    setState(() {
      biddingDays = window.end.difference(start).inDays.clamp(1, 365);
    });
    BiddingEvent? scheduled;
    final ok = await runBidding(() async {
      final current = event;
      final saved = current == null
          ? await _create(biddingActionSchedule, startAt: start)
          : await api.scheduleBiddingEvent(
              (await _saveSettings(current)).id,
              start,
            );
      scheduled = saved;
      if (mounted) {
        snack('${saved.code} is scheduled for ${formatBiddingDate(start)}.');
      }
    }, 'Could not schedule');
    // On to the Schedule Bidding page for the saved bid.
    final saved = scheduled;
    if (ok && saved != null && mounted) {
      context.go('/dev/schedule-bidding?event=${saved.id}');
    }
  }

  /// True for a saved bid that is waiting for its start time.
  bool get isScheduled => event?.status == biddingStatusScheduled;

  /// Cancels the scheduled bid (its lines go back to the pool) and returns to
  /// the Schedule List.
  Future<void> cancelSchedule() async {
    final current = event;
    if (current == null) return;
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Are you sure you want to cancel this scheduled bid?',
    );
    if (confirmed != true || !mounted) return;
    final ok = await runBidding(
      () => api.cancelBiddingEvent(current.id),
      'Could not cancel',
    );
    if (!ok || !mounted) return;
    snack('Schedule cancelled');
    context.go(scheduleListRoute);
  }

  /// Picks a new start (date, then time) for the scheduled bid and saves it.
  Future<void> editScheduleTime() async {
    final current = event;
    if (current == null) return;
    // The same "Schedule This Bid Now" popup as when scheduling, opened on
    // the start and end already set so they can be changed.
    final window = await showScheduleBidDialog(
      context,
      initialStart: current.startAt,
      initialEnd: current.endAt,
    );
    if (window == null || !mounted) return;
    final start = window.start;
    if (!start.isAfter(DateTime.now())) {
      return snack('Pick a start time in the future.');
    }
    setState(() {
      biddingDays = window.end.difference(start).inDays.clamp(1, 365);
    });
    await runBidding(() async {
      final saved = await api.scheduleBiddingEvent(
        (await _saveSettings(current)).id,
        start,
      );
      if (!mounted) return;
      setState(() => applyEvent(saved));
      snack('${saved.code} is now scheduled for ${formatBiddingDate(start)}.');
    }, 'Could not change the schedule');
  }

  Future<void> launchBidding() async {
    if (lines.isEmpty) return snack('There are no USNs to launch.');
    final blocker = launchBlocker;
    if (blocker != null) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unable to launch bidding'),
          content: Text(blocker),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    if (requiresTargetPrice && _targetPrice <= 0) {
      setState(() => targetPriceInvalid = true);
      return snack('Target price is required to launch bidding.');
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Launch bidding?'),
        content: Text(
          '${lines.length} USN${lines.length == 1 ? '' : 's'} go out to bid '
          'now, for $biddingDays day${biddingDays == 1 ? '' : 's'}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Launch'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await runBidding(() async {
      final current = event;
      final saved = current == null
          ? await _create(biddingActionLaunch)
          : await api.launchBiddingEvent((await _saveSettings(current)).id);
      if (mounted) snack('${saved.code} is live.');
    }, 'Could not launch');
    if (ok && mounted) context.go(backRoute);
  }

  /// Takes [line] off a saved event (it goes back to the pool); before the
  /// first save, [removeLocally] just drops it from the page.
  Future<void> removeLine(UnsLine line, VoidCallback removeLocally) async {
    final current = event;
    if (current == null) return setState(removeLocally);
    await runBidding(() async {
      final saved = await api.updateBiddingEvent(
        current.id,
        removeItemIds: [line.itemId],
      );
      if (mounted) setState(() => applyEvent(saved));
    }, 'Could not remove');
  }

  /// The lines' categories, e.g. "Fabric, Trim".
  String get categoriesLabel {
    final cats = {for (final l in lines) l.categoryLabel};
    return cats.isEmpty ? '-' : cats.join(', ');
  }

  /// Nominated, Non-Nominated, or Mixed.
  String get sourceLabel {
    if (lines.isEmpty) return '-';
    final nominated = lines.where((l) => l.nominated).length;
    if (nominated == lines.length) return 'Nominated';
    return nominated == 0 ? 'Non-Nominated' : 'Mixed';
  }

  /// The event's end, or when it would end if launched now.
  String get deadlineLabel {
    final end =
        event?.endAt ??
        (event?.startAt ?? DateTime.now()).add(Duration(days: biddingDays));
    return formatBiddingDate(end);
  }

  String get statusLabel => event == null
      ? 'Waiting for launch bidding'
      : '${event!.code} · ${event!.statusLabel}';

  /// The lines' unit when they share one, for the Required Qty card.
  String? get qtyUnit {
    final units = {for (final l in lines) l.unit};
    return units.length == 1 && units.first.isNotEmpty ? units.first : null;
  }
}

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

/// "02 Aug, 2026".
String formatBiddingDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, ${d.year}';

/// "48,402.5": thousands separated, at most one decimal.
String formatBiddingNumber(double v) {
  final fixed = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return parts.length > 1 ? '$whole.${parts[1]}' : whole;
}
