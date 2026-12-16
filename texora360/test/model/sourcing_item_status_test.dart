import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';

void main() {
  test('bid and quotation loop has cost-sheet item labels', () {
    expect(sourcingItemStatusLabel(biddingStatusLive), 'Bidding Live');
    expect(sourcingItemStatusLabel(biddingStatusClosed), 'Bid Closed');
    expect(
      sourcingItemStatusLabel(biddingQuotationCeoReviewStatus),
      'Pending CEO Approval',
    );
    expect(
      sourcingItemStatusLabel(biddingQuotationApprovedStatus),
      'CEO Approved',
    );
  });

  test('a status owned by another process is preserved', () {
    expect(isSourcingItemStatus(unsQueryStatus), isFalse);
    expect(sourcingItemStatusLabel(unsQueryStatus), unsQueryStatus);
    expect(sourcingItemStatusLabel('booking_in_progress'), 'booking_in_progress');
  });

  test('cost-sheet line preserves another process over sourcing', () {
    final bidding = CostSheetLine.fromJson({
      'category': 'fabric',
      'itemName': 'Cotton',
      'status': 'pending',
      'sourcingStatus': biddingStatusLive,
    });
    expect(bidding.currentStatus, biddingStatusLive);

    final queried = CostSheetLine.fromJson({
      'category': 'fabric',
      'itemName': 'Cotton',
      'status': unsQueryStatus,
      'sourcingStatus': biddingQuotationCeoReviewStatus,
    });
    expect(queried.currentStatus, unsQueryStatus);
  });

  test('every sourcing item status remains in the shared status map', () {
    const expected = <String>{
      biddingStatusDraft,
      biddingStatusScheduled,
      biddingStatusLive,
      biddingStatusClosed,
      biddingStatusCancelled,
      biddingQuotationBidCompletedStatus,
      biddingQuotationDraftStatus,
      biddingQuotationSentBackStatus,
      biddingQuotationAuditReviewStatus,
      biddingQuotationCeoReviewStatus,
      biddingQuotationApprovedStatus,
    };

    expect(statusMap.values.toSet(), containsAll(expected));
  });
}
