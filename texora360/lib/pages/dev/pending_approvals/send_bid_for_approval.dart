import 'package:texora360/services/fetchapi.dart';

/// Gives each USN, in full, to the supplier with the lowest offer for it (an
/// offer for that USN, or one for the whole bid). A USN with no required
/// quantity has nothing to award. Throws when a USN has no offer to award.
List<Map<String, Object?>> _awardsOf(Map<String, dynamic> quotation) {
  final offers = [
    for (final o in (quotation['offers'] as List? ?? const []))
      if (o is Map<String, dynamic>) o,
  ];
  final awards = <Map<String, Object?>>[];
  final seen = <int>{};
  for (final line in (quotation['costSheets'] as List? ?? const [])) {
    if (line is! Map<String, dynamic>) continue;
    final itemId = (line['itemId'] as num?)?.toInt() ?? 0;
    if (!seen.add(itemId)) continue;
    if (((line['requiredQty'] as num?)?.toDouble() ?? 0) <= 0) continue;
    Iterable<Map<String, dynamic>> pick(int forItem) => offers.where(
      (o) =>
          ((o['itemId'] as num?)?.toInt() ?? 0) == forItem &&
          ((o['unitPrice'] as num?)?.toDouble() ?? 0) > 0,
    );
    // An offer for the USN itself; else one for the whole bid (item 0).
    var candidates = pick(itemId).toList();
    if (candidates.isEmpty) candidates = pick(0).toList();
    if (candidates.isEmpty) {
      throw '${line['usn'] ?? 'A USN'} has no supplier price to award. '
          'Inviting suppliers is not enough: at least one supplier needs an '
          'offer price for it (added with Add Supplier while the bid is live) '
          'before it can be sent to the CEO.';
    }
    candidates.sort(
      (a, b) => ((a['unitPrice'] as num).toDouble()).compareTo(
        (b['unitPrice'] as num).toDouble(),
      ),
    );
    final best = candidates.first;
    awards.add({
      'itemId': itemId,
      'supplierId': (best['supplierId'] as num).toInt(),
      'offerId': (best['id'] as num?)?.toInt(),
      'qty': (line['requiredQty'] as num).toDouble(),
      'approvedPrice': (best['unitPrice'] as num).toDouble(),
    });
  }
  return awards;
}

/// "Send for approval", shared by the Pending Approvals list's Action menu and
/// its details page: awards every USN of the closed bid [eventId] to its
/// lowest offer and sends the quotation straight to the CEO (past Audit), where
/// it shows on the Price Approvals page. Throws a readable message when it
/// cannot be sent.
Future<void> sendBidToCeo(FetchApi api, int eventId) async {
  final quotation = await api.fetchBidQuotation(eventId);
  final summary = quotation['summary'] as Map? ?? const {};
  final bidsReceived = (summary['bidsReceived'] as num?)?.toInt() ?? 0;
  if (bidsReceived == 0) {
    throw 'a bid with no supplier response cannot be sent for approval';
  }
  final actions = quotation['actions'] as Map? ?? const {};
  if (actions['canSubmit'] != true) {
    throw 'this bid cannot be submitted '
        '(${quotation['statusLabel'] ?? quotation['status']})';
  }
  await api.submitBidQuotation(eventId, _awardsOf(quotation), skipAudit: true);
}
