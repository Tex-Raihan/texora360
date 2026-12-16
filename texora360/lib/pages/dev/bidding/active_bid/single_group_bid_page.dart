import 'package:flutter/material.dart';

import '../../../../services/fetchapi.dart';
import '../live_biding/active_bid_page.dart';
import 'bidding_details_loader.dart';

/// Live bidding details for a Single Group or Single USN bid: the bid's
/// summary cards and information, its price trend with the Summary
/// Insights, and the supplier ranking.
///
/// Everything comes from backend2's `GET /bidding-events/:id/details`,
/// loaded by [BiddingDetailsLoader] from the event id in the route.
class SingleGroupBidPage extends StatelessWidget {
  const SingleGroupBidPage({super.key, required this.eventId, this.api});

  final int eventId;

  /// Injectable for tests.
  final FetchApi? api;

  @override
  Widget build(BuildContext context) => BiddingDetailsLoader(
    eventId: eventId,
    api: api,
    builder: (context, view) => ActiveBidPage(
      details: view.details,
      fabricInfo: view.fabricInfo,
      refreshing: view.refreshing,
      onToggleBid: view.toggleBid,
      onOpenComments: view.openComments,
      onAddSupplier: view.addSupplier,
      onEditSupplier: view.editSupplier,
      onDeleteSupplier: view.deleteSupplier,
      offerChangesBlocked: view.offerChangesBlocked,
    ),
  );
}
