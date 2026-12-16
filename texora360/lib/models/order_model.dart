import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Priority level for an order row.
enum OrderPriority { low, medium, high }

extension OrderPriorityX on OrderPriority {
  String get label => switch (this) {
        OrderPriority.low => 'Low',
        OrderPriority.medium => 'Medium',
        OrderPriority.high => 'High',
      };

  Color get bgColor => switch (this) {
        OrderPriority.low => AppColors.statusGoodBg,
        OrderPriority.medium => AppColors.statusCriticalBg,
        OrderPriority.high => AppColors.statusAtRiskBg,
      };

  Color get textColor => switch (this) {
        OrderPriority.low => AppColors.statusGoodText,
        OrderPriority.medium => AppColors.statusCriticalText,
        OrderPriority.high => AppColors.statusAtRiskText,
      };
        /// Solid fill for the Order Book priority pill (white text on top).
    Color get solidColor => switch (this) {
        OrderPriority.low => const Color(0xFF22B53C),
        OrderPriority.medium => const Color(0xFFF59E0B),
        OrderPriority.high => const Color(0xFFF21616),
      };
}

/// Production stage for an order, shown as an icon + text badge.
enum OrderStage { sewing, cutting, fabricInHouse, sampling }

extension OrderStageX on OrderStage {
  String get label => switch (this) {
        OrderStage.sewing => 'Sewing',
        OrderStage.cutting => 'Cutting',
        OrderStage.fabricInHouse => 'Fabric\nIn-house',
        OrderStage.sampling => 'Sampling',
      };

  String get iconAsset => switch (this) {
        OrderStage.sewing => 'assets/icons/sewing.png',
        OrderStage.cutting => 'assets/icons/cutting.png',
        OrderStage.fabricInHouse => 'assets/icons/fabric.png',
        OrderStage.sampling => 'assets/icons/sampling.png',
      };

  Color get bgColor => switch (this) {
        OrderStage.sewing => AppColors.stageSewingBg,
        OrderStage.cutting => AppColors.stageCuttingBg,
        OrderStage.fabricInHouse => AppColors.stageFabricBg,
        OrderStage.sampling => AppColors.stageSamplingBg,
      };

  Color get textColor => switch (this) {
        OrderStage.sewing => AppColors.stageSewingText,
        OrderStage.cutting => AppColors.stageCuttingText,
        OrderStage.fabricInHouse => AppColors.stageFabricText,
        OrderStage.sampling => AppColors.stageSamplingText,
      };
}

/// Health / risk-score status bucket, derived from a numeric score.
enum HealthStatus { good, critical, atRisk }

extension HealthStatusX on HealthStatus {
  String get label => switch (this) {
        HealthStatus.good => 'Good',
        HealthStatus.critical => 'Critical',
        HealthStatus.atRisk => 'At Risk',
      };

  Color get bgColor => switch (this) {
        HealthStatus.good => AppColors.statusGoodBg,
        HealthStatus.critical => AppColors.statusCriticalBg,
        HealthStatus.atRisk => AppColors.statusAtRiskBg,
      };

  Color get textColor => switch (this) {
        HealthStatus.good => AppColors.statusGoodText,
        HealthStatus.critical => AppColors.statusCriticalText,
        HealthStatus.atRisk => AppColors.statusAtRiskText,
      };
}

/// Whether a predicted ship date is ahead of, on, or behind schedule.
enum ShipDeltaStatus { early, onTime, late }

extension ShipDeltaStatusX on ShipDeltaStatus {
  Color get color => switch (this) {
        ShipDeltaStatus.early => AppColors.statusGoodText,
        ShipDeltaStatus.onTime => AppColors.primary,
        ShipDeltaStatus.late => AppColors.statusAtRiskText,
      };
}

/// A single row of order-book data.
class OrderRow {
  /// The order-book id this row stands for — row actions route by it,
  /// since [csNumber] is a display label the id can't be read back from.
  final int orderId;
  final String csNumber;
  final String buyer;
  final String brand;
  final String style;
  final String po;
    final String? styleImage;
  /// Factory the order's POs are placed with.
  final String factory;
  final String orderQty;
  final String shipDate;
  final String predShipDate;
  final String predShipDelta;
  final ShipDeltaStatus predShipDeltaStatus;
  /// Health, stage and priority aren't computed on every screen yet —
  /// when null the table renders a hyphen instead of a badge.
  final int? healthScore;
  final HealthStatus? healthStatus;
  final OrderStage? currentStage;
  final String pcdDate;
  final String alert;
  final String tna;
  final OrderPriority? priority;
  final String? aiExtractedBy;
  final DateTime? aiExtractedAt;

  const OrderRow({
    this.orderId = 0,
    required this.csNumber,
    required this.buyer,
    required this.brand,
    required this.style,
    required this.po,
    this.factory = '—',
    required this.orderQty,
    required this.shipDate,
    required this.predShipDate,
    required this.predShipDelta,
    required this.predShipDeltaStatus,
    this.healthScore,
    this.healthStatus,
    this.currentStage,
    required this.pcdDate,
    required this.alert,
    required this.tna,
    this.priority,
    this.styleImage,
    this.aiExtractedBy,
    this.aiExtractedAt,
  });
}
