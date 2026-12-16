import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/approve_bid_quotation.dart';
import 'package:texora360/services/fetchapi.dart';

class _ApprovalApi extends FetchApi {
  bool audit = false;
  bool? lowestPrice;
  List<int>? selected;
  int? approvedQuotation;

  @override
  Future<Map<String, dynamic>> fetchBidQuotation(int eventId) async => {
    'quotation': {'id': 42},
    'actions': {'canAuditApprove': audit, 'canCeoApprove': !audit},
    'suppliers': [
      {'supplierId': 1, 'bidPrice': 2},
      {'supplierId': 2, 'bidPrice': 2},
    ],
  };

  @override
  Future<Map<String, dynamic>> ceoApproveBidQuotation(
    int quotationId, {
    List<int>? supplierIds,
    bool lowestPricePerItem = false,
  }) async {
    approvedQuotation = quotationId;
    selected = supplierIds;
    lowestPrice = lowestPricePerItem;
    return {};
  }

  @override
  Future<Map<String, dynamic>> auditApproveBidQuotation(int quotationId) async {
    approvedQuotation = quotationId;
    return {};
  }
}

void main() {
  test(
    'list approval asks the server for per-item lowest prices and ties',
    () async {
      final api = _ApprovalApi();
      expect(await approveBidAtMyStage(api, 7), BidApprovalResult.approved);
      expect(api.approvedQuotation, 42);
      expect(api.lowestPrice, isTrue);
      expect(api.selected, isNull);
    },
  );

  test('explicit supplier selection remains available in details', () async {
    final api = _ApprovalApi();
    await approveBidAtMyStage(api, 7, supplierIds: [2]);
    expect(api.selected, [2]);
    expect(api.lowestPrice, isFalse);
  });

  test('Audit forwards to CEO without awarding suppliers', () async {
    final api = _ApprovalApi()..audit = true;
    expect(await approveBidAtMyStage(api, 7), BidApprovalResult.passedAudit);
    expect(api.approvedQuotation, 42);
    expect(api.lowestPrice, isNull);
  });
}
