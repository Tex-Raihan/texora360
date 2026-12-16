import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/live_events_provider.dart';

/// Keeps a workflow board current (#1464): when one of the resources it
/// shows changes on the server ([LiveEvents.changes]), or the live
/// connection comes back after a drop ([LiveEvents.reconnected]), the board
/// re-runs its own load — so its role filters, paging and derived rules stay
/// exactly as they are.
///
/// ```dart
/// class _MyBoardState extends State<MyBoard> with LiveRefresh<MyBoard> {
///   @override
///   void initState() {
///     super.initState();
///     _load();
///     listenLive(resources: const {'costsheet'}, onChange: _load);
///   }
///
///   Future<void> _load() async {
///     // A live refresh happens behind the board: no spinner, same page,
///     // and a failure keeps the rows (the next change retries).
///     final quiet = liveRefreshing && _rows.isNotEmpty;
///     if (!quiet) setState(() => _loading = true);
///     …
///   }
/// }
/// ```
///
/// A live refresh never piles up, however fast the changes come:
/// - changes are gathered for [liveRefreshWindow] from the first one, and
///   the window doesn't move with each new change, so a steady stream still
///   reloads about once per window;
/// - only one reload runs at a time: changes during a reload queue a single
///   follow-up, which starts when it finishes.
///
/// A tree without [LiveEvents] (a test, a preview) simply never refreshes.
mixin LiveRefresh<T extends StatefulWidget> on State<T> {
  /// How long changes are gathered before the board reloads.
  static const liveRefreshWindow = Duration(milliseconds: 600);

  final List<StreamSubscription<void>> _liveSubs = [];
  Timer? _liveTimer;
  FutureOr<void> Function()? _liveReload;
  bool _liveRunning = false;
  bool _liveQueued = false;

  /// True while a live-triggered reload runs: loaders read it at their start
  /// to keep the refresh behind the board (see the class doc).
  bool get liveRefreshing => _liveRunning;

  /// Reloads with [onChange] when any of [resources] changes, and after a
  /// reconnect. Call once, from initState.
  void listenLive({
    required Set<String> resources,
    required FutureOr<void> Function() onChange,
  }) {
    LiveEvents? live;
    try {
      live = Provider.of<LiveEvents>(context, listen: false);
    } on ProviderNotFoundException {
      return;
    }
    _liveReload = onChange;
    _liveSubs
      ..add(live.changes.where(resources.contains).listen((_) => _liveSchedule()))
      ..add(live.reconnected.listen((_) => _liveSchedule()));
  }

  /// A change came in: start the window unless one is already open.
  void _liveSchedule() {
    if (_liveTimer?.isActive ?? false) return;
    _liveTimer = Timer(liveRefreshWindow, _liveRun);
  }

  Future<void> _liveRun() async {
    final reload = _liveReload;
    if (!mounted || reload == null) return;
    if (_liveRunning) {
      _liveQueued = true; // one follow-up, however many changes
      return;
    }
    _liveRunning = true;
    try {
      await reload();
    } catch (_) {
      // The board's own loader reports its failures; a live refresh that
      // throws just waits for the next change.
    } finally {
      _liveRunning = false;
    }
    if (_liveQueued && mounted) {
      _liveQueued = false;
      _liveSchedule();
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    for (final sub in _liveSubs) {
      sub.cancel();
    }
    super.dispose();
  }
}
