import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/services/fetchapi.dart';

/// How far an approval got.
enum BidApprovalResult {
  /// Audit passed the quotation on to the CEO; it is still on Price Approvals.
  passedAudit,

  /// The CEO approved it; it is now in the Approved Quotation List.
  approved,
}

/// The green tick, shared by the Price Approvals list and its details page:
/// approves the closed bid [eventId] at the stage the signed-in user may —
/// Audit passes it on to the CEO, and the CEO's approval moves it to the
/// Approved Quotation List. Throws a readable message when the user may do
/// neither (the bid is at another stage, or the user lacks the permission).
Future<BidApprovalResult> approveBidAtMyStage(
  FetchApi api,
  int eventId, {
  List<int>? supplierIds,
}) async {
  final detail = await api.fetchBidQuotation(eventId);
  final actions = detail['actions'] as Map? ?? const {};
  final quotationId = ((detail['quotation'] as Map?)?['id'] as num?)?.toInt();
  if (quotationId == null) {
    throw 'it has no quotation to approve yet.';
  }
  if (actions['canAuditApprove'] == true) {
    await api.auditApproveBidQuotation(quotationId);
    return BidApprovalResult.passedAudit;
  }
  if (actions['canCeoApprove'] == true) {
    // List approvals select winners on the server per item, including ties.
    if (supplierIds == null) {
      await api.ceoApproveBidQuotation(quotationId, lowestPricePerItem: true);
      return BidApprovalResult.approved;
    }
    final suppliers = BiddingDetails.fromJson(detail).suppliers;
    final selected = supplierIds.isEmpty
        ? (suppliers.isEmpty ? const <SupplierBid>[] : [suppliers.first])
        : suppliers
              .where((supplier) => supplierIds.contains(supplier.supplierId))
              .toList();
    final zeroPriced = selected
        .where((supplier) => supplier.bidPrice <= 0)
        .map((supplier) => supplier.supplierName)
        .toList();
    if (zeroPriced.isNotEmpty) {
      throw 'a zero-priced bid cannot be awarded'
          '${zeroPriced.first.isEmpty ? '.' : ' (${zeroPriced.join(', ')}).'}';
    }
    await api.ceoApproveBidQuotation(quotationId, supplierIds: supplierIds);
    return BidApprovalResult.approved;
  }
  throw 'you cannot approve it at this stage '
      '(${detail['statusLabel'] ?? detail['status']}).';
}

/// The id of the closed bid with this [code] ("BE-0035"), for a page that was
/// opened by code only. Throws when there is none.
Future<int> eventIdOfCode(FetchApi api, String code) async {
  final found = await api.fetchBiddingEvents(
    statuses: const [biddingStatusClosed],
    search: code,
    pageSize: 50,
  );
  final match = found.items.where((e) => e.code == code);
  if (match.isEmpty) throw 'bid $code was not found.';
  return match.first.id;
}
