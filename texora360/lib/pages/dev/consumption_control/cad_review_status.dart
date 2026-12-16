import 'package:flutter/material.dart';

import '../../../model/status/statusmap.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';

/// What the two CAD review lists (Fabric Review and Trims And Others) show in
/// their Status column: the line's own status exactly as the Cost Sheet page
/// states it (`_cellStatus` in pages/dev/cost_sheet/cost_details_page.dart),
/// so a line reads the same on both screens.

/// The label: the query tag, "New" for a line with no status yet, else the
/// sourcing label ("Bid Closed", "CEO Approved", "for verification", ...).
String cadReviewStatusLabel(String status) => status == unsQueryStatus
    ? 'Query'
    : status.isEmpty
    ? 'New'
    : sourcingItemStatusLabel(status);

/// Its colour: green once the CEO approved it, blue while with sourcing,
/// amber for anything else (a verification request, a plain "pending").
Color cadReviewStatusColor(String status) => status == unsQueryStatus
    ? AppColors.primary
    : status == biddingQuotationApprovedStatus
    ? const Color(0xFF167C3A)
    : isSourcingItemStatus(status)
    ? const Color(0xFF2563EB)
    : const Color(0xFFF59E0B);

/// Each line's own status from the sheets behind [orderBookIds], by item id.
///
/// `/fabric-reviews` and `/trims-and-others` do not carry it (they send the
/// sheet's status code and "cad_approved" once submitted), so the sheets
/// themselves are read: the same `CostSheetLine.currentStatus` the Cost Sheet
/// page shows for that USN. Each sheet is loaded once, in parallel. A sheet
/// that fails to load — or a line missing from it — is simply absent from the
/// map, so the caller keeps its row's sheet-level status.
Future<Map<int, String>> fetchCadReviewLineStatuses(
  FetchApi api,
  Iterable<int> orderBookIds,
) async {
  final ids = <int>{
    for (final id in orderBookIds)
      if (id > 0) id,
  };
  final statuses = <int, String>{};
  await Future.wait(
    ids.map((orderBookId) async {
      try {
        final sheet = await api.fetchOrderCostSheet(orderBookId);
        final lines = sheet.costSheet?.items;
        if (lines == null) return;
        for (final line in lines) {
          statuses[line.id] = line.currentStatus;
        }
      } catch (_) {
        // Keep the sheet-level status for this sheet's rows.
      }
    }),
  );
  return statuses;
}
