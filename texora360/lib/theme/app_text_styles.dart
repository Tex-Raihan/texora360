import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Central typography scale for the Order Book UI.
class AppTextStyles {
  AppTextStyles._();

  static final TextStyle _base = GoogleFonts.inter(
    color: AppColors.textPrimary,
  );

  static TextStyle get pageTitle =>
      _base.copyWith(fontSize: 24, fontWeight: FontWeight.w600);

  static TextStyle get breadcrumb => _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static TextStyle get breadcrumbActive => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  // Body Small Text/Body Small Medium, grey-800 — form field label, e.g.
  // "Buyer Name" above an input.
  static TextStyle get fieldLabel => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.2,
    color: AppColors.textLabel,
  );

  static TextStyle get sectionTitle => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
    height: 1.2,
  );

  static TextStyle get navItem => _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
    height: 1.2,
  );

  static TextStyle get navItemActive => _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: Colors.white,
    height: 1.2,
  );

  static TextStyle get tableHeader => _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: const Color(0xFF3E3E3E),
    height: 1.2,
    letterSpacing: 0,
  );

  static TextStyle get tableData => _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
    height: 1.2,
  );

  // Dashboard table rows.
  static TextStyle get dashboardTableData => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textLabel,
    height: 1.2,
  );

  static TextStyle get activityText => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textLabel,
    height: 1.2,
  );

  static TextStyle get tableLink =>
      tableData.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600);

  static TextStyle get subText =>
      _base.copyWith(fontSize: 11, fontWeight: FontWeight.w500);

  static TextStyle get badgeText =>
      _base.copyWith(fontSize: 12, fontWeight: FontWeight.w600);

  static TextStyle get buttonPrimary => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  static TextStyle get buttonSecondary => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static TextStyle get searchHint => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static TextStyle get profileName =>
      _base.copyWith(fontSize: 14, fontWeight: FontWeight.w500);

  static TextStyle get profileRole =>
      _base.copyWith(fontSize: 12, fontWeight: FontWeight.w400);

  // Body Regular Text/Body Regular Medium — stat card label.
  static TextStyle get statCardLabel => _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textSecondary,
  );

  // Body Large Text/Body Large Bold — stat card primary value.
  static TextStyle get statCardValueLarge => _base.copyWith(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  );

  // Body Medium Text/Body Medium Semi Bold — stat card secondary value.
  static TextStyle get statCardValueMedium => _base.copyWith(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  );

  // Filter dropdown label.
  static TextStyle get dropdownLabel =>
      _base.copyWith(fontSize: 16, fontWeight: FontWeight.w500, height: 1.2);

  // ─── Revision Log selection card ───

  // FC/SC card title: Inter Medium, 14, lh 120%, ls 0%
  static TextStyle get selectionCardTitle => _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
  );

  // FC/SC card subtitle: Inter Regular, 12, lh 120%, ls 0%, #707070
  static TextStyle get selectionCardSubtitle => _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF707070),
  );

  // Shared 12px/w500 cell style for the forecast table.
  static TextStyle get forecastTableCell =>
      _base.copyWith(fontSize: 12, fontWeight: FontWeight.w500, height: 1.2);

  // Body 2 Extra Small Text/Body 2 Extra Small Semi Bold — status pill text.
  static TextStyle get statusPillText => _base.copyWith(
    fontSize: 10,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  );
}
