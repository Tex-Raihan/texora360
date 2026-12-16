import 'package:flutter/material.dart';
import '../../../../services/fetchapi.dart';
import 'schedule_bidding_page.dart';

/// The details of a scheduled bid, opened from a row of the Schedule Bid List
/// (the sidebar page). It shows the same read-only cards as the Schedule
/// Bidding page a bid lands on right after it is scheduled (Item Information,
/// Quotation Overview, the supplier offers, Cancel Schedule / Edit Schedule
/// Time), but its breadcrumb and its way back are the Schedule Bid List's.
class ScheduleBiddingDetailsPage extends StatelessWidget {
  /// The scheduled bid (backend2 /bidding-events/:id).
  final int eventId;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const ScheduleBiddingDetailsPage({
    super.key,
    required this.eventId,
    this.api,
  });

  @override
  Widget build(BuildContext context) =>
      ScheduleBiddingPage(eventId: eventId, api: api, details: true);
}
