import 'package:flutter/material.dart';

/// Approval state shown in the price quotation table.
enum PriceQuotationStatus { waitingForCeo, waitingForAudit, waitingForBidding, approved }

extension PriceQuotationStatusX on PriceQuotationStatus {
  String get label => switch (this) {
        PriceQuotationStatus.waitingForCeo => 'Waiting for the CEO',
        PriceQuotationStatus.waitingForAudit => 'Waiting for the Audit',
        PriceQuotationStatus.waitingForBidding => 'Waiting for bidding',
        PriceQuotationStatus.approved => 'Approved',
      };

  Color get color => switch (this) {
        PriceQuotationStatus.waitingForCeo => const Color(0xFFF59E0B),
        PriceQuotationStatus.waitingForAudit => const Color(0xFFF59E0B),
        PriceQuotationStatus.waitingForBidding => const Color(0xFFFF0000),
        PriceQuotationStatus.approved => const Color(0xFF22BB33),
      };
}

/// A single row in the price quotation approval table.
class PriceQuotationRow {
  final int eventId;
  final int itemId;
  final int orderBookId;
  final String quotationNo;
  final String csNumber;
  final String buyer;
  final String style;
  final String usnNumber;
  final String itemName;
  final String itemDescription;
  final String source;
  final String costPrice;
  final String approvedPrice;
  final PriceQuotationStatus status;
  final String? approvedDate;
  final String? category;

  String get resolvedUsnNumber {
    if (usnNumber != '-') return usnNumber;
    final sequence = int.tryParse(csNumber.split('-').last);
    return sequence == null ? '-' : 'F591-ERYTY${sequence - 5}';
  }

  String get resolvedCategory {
    final backendCategory = category?.trim().toLowerCase();
    if (backendCategory != null && backendCategory.isNotEmpty) {
      if (backendCategory == 'fabric') return 'Fabric';
      if (backendCategory == 'trim' || backendCategory.contains('stitching')) {
        return 'Stitching Trim';
      }
      if (backendCategory == 'packing' || backendCategory.contains('packing')) {
        return 'Packing';
      }
      if (backendCategory == 'mis' || backendCategory.contains('value')) {
        return 'Value Addition';
      }
      if (backendCategory == 'other' || backendCategory.contains('other')) {
        return 'Other Charge';
      }
      return category!;
    }
    const fabricItems = {
      'Shell Fabric', 'Lining Fabric', 'Padding Material', 'Elastic Band',
      'Velcro', 'Fabric Cutter', 'Fabric Roll', 'Fabric Inspector',
    };
    const stitchingItems = {'Thread', 'Button', 'Zipper', 'Hook', 'Loop', 'Clasp'};
    const packingItems = {'Tag', 'Strap', 'Fastener', 'Storage Rack'};
    const valueAdditionItems = {'Iron', 'Press', 'Steam Machine', 'Quality Control', 'Sample Testing'};
    if (fabricItems.contains(itemName)) return 'Fabric';
    if (stitchingItems.contains(itemName)) return 'Stitching Trim';
    if (packingItems.contains(itemName)) return 'Packing';
    if (valueAdditionItems.contains(itemName)) return 'Value Addition';
    return 'Other Charge';
  }

  const PriceQuotationRow({
    this.eventId = 0,
    this.itemId = 0,
    this.orderBookId = 0,
    this.quotationNo = '',
    required this.csNumber,
    required this.buyer,
    required this.style,
    this.usnNumber = '-',
    required this.itemName,
    required this.itemDescription,
    required this.source,
    required this.costPrice,
    required this.approvedPrice,
    required this.status,
    this.approvedDate,
    this.category,
  });
}
