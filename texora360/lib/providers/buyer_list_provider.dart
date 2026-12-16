import 'package:flutter/foundation.dart';

import '../model/buyer/buyer_summary_model.dart';
import '../services/fetchapi.dart';
import '../services/sse_client.dart';
import 'live_list_provider.dart';

/// Holds the buyer list's live data.
///
/// Buyer is a deliberate, intentional exception to this codebase's old
/// "invalidate-on-navigation... no polling, no websocket/SSE" rule (see
/// NotificationsProvider for the app's other standing-SSE exception): Buyer
/// is the one resource with a real backend-fetching list provider today, so
/// it's the first to move onto backend2's generalized SSE list-sync (see
/// backend2/controllers/sse_publish.go and lib/providers/live_list_provider.dart).
/// This supersedes the old decision specifically for Buyer — a global
/// (no-owner) resource where "did someone else just add/edit/remove one
/// while I'm looking" is exactly what live list-sync is for — not a silent
/// contradiction of it.
///
/// [fetch] is unchanged and still runs once per page visit (initState) and
/// once per mutating screen popping back with `true` — intentional
/// defense-in-depth for the window while the SSE connection is mid-reconnect,
/// not leftover dead code.
class BuyerListNotifier extends ChangeNotifier with LiveListSync<BuyerSummary> {
  BuyerListNotifier({FetchApi? fetchApi, SseClient? sseClient})
    : _fetchApi = fetchApi ?? FetchApi() {
    startLiveSync(sseClient: sseClient);
  }

  final FetchApi _fetchApi;

  List<BuyerSummary> get buyers => items;
  bool isLoading = false;
  String? error;

  @override
  String get eventName => 'buyer.changed';
  @override
  String get topic => 'buyer:all';
  @override
  BuyerSummary fromJson(Map<String, dynamic> json) => BuyerSummary.fromJson(json);
  @override
  Object idOf(BuyerSummary item) => item.id;

  Future<void> fetch() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      items = await _fetchApi.fetchSummaries();
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stopLiveSync();
    _fetchApi.close();
    super.dispose();
  }
}
