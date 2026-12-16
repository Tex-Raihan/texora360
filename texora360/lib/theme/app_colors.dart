import 'package:flutter/material.dart';

/// Central color palette for the Order Book UI, matching the mockup.
class AppColors {
  AppColors._();

  // Backgrounds
  static const Color pageBackground = Color(0xFFF5F5F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE5E7EB);
  static const Color tableHeaderBg = Color(0xFFF9FAFB);
  static const Color dropdownBg = Color(0xFFF4F4F4);
  static const Color dropdownBorder = Color(0x0D191919);
  static const Color filterButtonBorder = Color(0x1A191919);
  static const Color uploadBorder = Color(0x1A2084FF);
  static const Color uploadBarBg = Color(0xFFE9F3FF);
  static const Color uploadBarBorder = Color(0xFFC0DCFF);
  static const Color uploadFieldBorder = Color(0x662084FF); // 40% primary
  static const Color imagePlaceholder = Color(0xFFD9D9D9);
  static const Color sizeHeaderBg = Color(0xFFE5E5E5);
  static const Color sizeSubHeaderBg = Color(0xFFEEEEEE);
  static const Color sizeHeaderBorder = Color(0x1A000000); // 10% black
  static const Color inputSectionBg = Color(0xFFF9FAFB);
  static const Color inputFieldBorder = Color(0x1A000000); // 10% black

  // Brand
  static const Color primary = Color(0xFF2084FF);

  // Text
  static const Color textPrimary = Color(0xFF2F2F2F);
  static const Color textBody = Color(0xFF505050);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textLabel = Color(0xFF3E3E3E); // Foundation/Grey/grey-800
  static const Color textMuted = Color(0xFF707070);

  // Buttons
  static const Color buttonPrimaryBg = Color.fromARGB(255, 0, 75, 196);
  static const Color buttonSecondaryBg = Color(0xFFE5E7EB);
  static const Color buttonBg = Color(0xFF191919);
  static const Color secondaryOutlinedBg = Color(0x1A191919); // 10% #191919
  static const Color secondaryOutlinedBorder = Color(0x33191919); // 20% #191919
  static const Color flagBg = Color(0xFFC7C7C7);

  // Status - Good / Low (matches the Current Stage badge palette)
  static const Color statusGoodBg = Color(0x1A22BB33);
  static const Color statusGoodText = Color(0xFF22BB33);

  // Status - Critical / Medium (matches the Current Stage badge palette)
  static const Color statusCriticalBg = Color(0x1AF59E0B);
  static const Color statusCriticalText = Color(0xFFF59E0B);

  // Status - At risk / High (matches the Current Stage badge palette)
  static const Color statusAtRiskBg = Color(0x1AFF0000);
  static const Color statusAtRiskText = Color(0xFFFF0000);

  // Stage badges
  static const Color stageSewingBg = Color(0x1A22BB33);
  static const Color stageSewingText = Color(0xFF22BB33);
  static const Color stageCuttingBg = Color(0x1AF59E0B);
  static const Color stageCuttingText = Color(0xFFF59E0B);
  static const Color stageFabricBg = Color(0x1AF59E0B);
  static const Color stageFabricText = Color(0xFFF59E0B);
  static const Color stageSamplingBg = Color(0x1AFF0000);
  static const Color stageSamplingText = Color(0xFFFF0000);

  static const Color notificationDot = Color(0xFFEF4444);

  // Dashboard activity feed actions
  static const Color activityComment = Color(0xFFF59E0B);
  static const Color activityUpdate = Color(0xFFE80000);
  static const Color activityApproved = Color(0xFF1FAA2E);

  // Dashboard KPI charts
  static const Color kpiOnTime = Color(0xFF7BA575);
  static const Color kpiDelayed = Color(0xFFEF6B69);
  static const Color kpiDueSoon = Color(0xFFD6852A);
  static const Color kpiLatePending = Color(0xFFFECE52);
  static const Color kpiTrack = Color(0xFFF0F2F3);

  // Dashboard order-track progress states
  static const Color orderTrackComplete = Color(0xFF039487);
  static const Color orderTrackWarning = Color(0xFFF59E0B);
  static const Color orderTrackPending = Color(0xFFF9FAFB);
  static const Color orderTrackPendingIcon = Color(0xFF9E9E9E);
  static const Color orderTrackLine = Color(0xFFE5E7EB);

  // Sidebar
  static const Color sidebarActiveBlue = Color(0xFF2084FF);
  static const Color sidebarDivider = Color(0x1A000000); // ~10% black
  static const Color logoutRed = Color(0xFFE80000);

  // Order status pills (Order Forecast table)
  static const Color statusSubmittedBg = Color(0xFFFFEDD5);
  static const Color statusSubmittedText = Color(0xFFC2410C);
  static const Color statusAwaitingPoBg = Color(0xFFDBEAFE);
  static const Color statusAwaitingPoText = Color(0xFF2563EB);
  static const Color statusInDiscussionBg = Color(0xFFE5E7EB);
  static const Color statusInDiscussionText = Color(0xFF374151);

  // Order status pills (Aborted Orders table)
  static const Color statusConfirmBg = Color(0xFFDCFCE7);
  static const Color statusConfirmText = Color(0xFF15803D);
  static const Color statusCancelBg = Color(0xFFFEE2E2);
  static const Color statusCancelText = Color(0xFFDC2626);

  // Chart Colors
  static const Color chartProjection = Color(0xFF8979FF);
  static const Color chartOpenCapacity = Color(0xFFFF928A);
  // Quarterly Chart Donut Colors
  static const Color chartConfirmed = Color(0xFF22BB33);
  static const Color chartProjectionLight = Color(0xFF99E0A1);
  static const Color chartOpenRed = Color(0xFFFF8A8A);

  // Selected Card Colors (Q3 Highlight)
  static const Color cardSelectedBg = Color(0xFFEFF6FF);
  static const Color cardSelectedBorder = Color(0xFF93C5FD);

  // Timeline status pill (T&A details table) — "Upcoming" only; the rest of
  // that column reuses the good/critical/atRisk/awaitingPo tones above.
  static const Color statusUpcomingBg = Color(0x1A6366F1);
  static const Color statusUpcomingText = Color(0xFF6366F1);

  // Status pill (T&A details table) — "Approved" only.
  static const Color statusApprovedBg = Color(0x33039487);
  static const Color statusApprovedText = Color(0xFF039487);

  // Timeline status pill (T&A details table) — "On Time" only.
  static const Color statusOnTimeBg = Color(0x33039487);
  static const Color statusOnTimeText = Color(0xFF039487);

  // Costing activity timeline
  static const Color timelineIconBg = Color(0xFFF5F5F5);
  static const Color timelineIconBorder = Color(0x1A000000); // 10% black
  static const Color timelineIconShadow = Color(0x14000000); // 8% black

  // Line item stat pills (cost breakdown section headers) — background only,
  // text always renders in textPrimary per design.
  static const Color statUnitPriceBg = Color(0xFFFFF3EE);
  static const Color statAvgPriceBg = Color(0xFFFFF3EE);
  static const Color statQuantityBg = Color(0xFFFAFFE5);
  static const Color statTotalCostBg = Color(0xFFEAFFF9);
  static const Color statCostBg = Color(0xFFDFFFE1);
  static const Color statPlBg = Color(0xFFDFE4FF);
}
