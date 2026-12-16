import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/data/mock_active_bids.dart';
import 'package:texora_supplier/portal/data/mock_bid_details.dart';
import 'package:texora_supplier/portal/data/mock_bookings.dart';
import 'package:texora_supplier/portal/data/mock_waiting_bids.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';
import 'package:texora_supplier/supplier_paths.dart';

// "Item and Bidding Information" popup, opened from the PO and PI pages.
// Still mock data: its lines come from [bookingMockData].

class _BreakdownLine {
  const _BreakdownLine({
    required this.sl,
    required this.style,
    required this.csNumber,
    required this.usn,
    required this.itemName,
    required this.itemDescription,
    required this.poNo,
    required this.color,
    required this.size,
    required this.qty,
    required this.unitPrice,
    required this.requiredDate,
    required this.bidId,
    required this.bidUrl,
  });

  final int sl;
  final String style;
  final String csNumber;
  final String usn;
  final String itemName;
  final String itemDescription;
  final String poNo;
  final String color;
  final String size;
  final int qty;
  final double unitPrice;
  final DateTime? requiredDate;
  final String bidId;
  final String bidUrl;

  double get totalValue => qty * unitPrice;
}

Widget _tableLink(
  BuildContext context,
  String text, {
  VoidCallback? onTap,
}) {
  final label = Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Responsive.tableRowText(context, AppTextStyles.tableLink).copyWith(
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    ),
  );
  if (onTap == null) return label;
  return InkWell(onTap: onTap, child: label);
}

void showBookingItemBiddingDialog(BuildContext context, String? bookingId) {
  final booking = findBooking(bookingId) ?? bookingMockData.first;
  _showItemBiddingDialog(context, _linesFor(booking));
}

void _showItemBiddingDialog(
  BuildContext context,
  List<_BreakdownLine> lines,
) {
  showDialog<void>(
    context: context,
    builder: (_) => _ItemBiddingDialog(lines: lines),
  );
}

class _ItemBiddingDialog extends StatelessWidget {
  const _ItemBiddingDialog({required this.lines});

  final List<_BreakdownLine> lines;

  void _openBid(BuildContext context, String bidId) {
    Navigator.of(context).pop();
    context.go(
      Uri(
        path: SupplierPaths.activeBiddingDetails,
        queryParameters: {'id': bidId},
      ).toString(),
    );
  }

  List<UniversalListColumn<_BreakdownLine>> _columns() {
    return [
      UniversalListColumn<_BreakdownLine>(
        label: 'SL',
        flex: 48,
        valueOf: (r) => r.sl.toString().padLeft(2, '0'),
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'Item Name',
        flex: 200,
        hasFilter: true,
        valueOf: (r) => r.itemName,
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'Item Description',
        flex: 210,
        hasFilter: true,
        valueOf: (r) => r.itemDescription,
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'Style',
        flex: 130,
        hasFilter: true,
        valueOf: (r) => r.style,
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'CS Number',
        flex: 115,
        hasFilter: true,
        valueOf: (r) => r.csNumber,
        cellBuilder: (context, r) => _tableLink(context, r.csNumber),
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'USN Number',
        flex: 140,
        hasFilter: true,
        valueOf: (r) => r.usn,
        cellBuilder: (context, r) => _tableLink(context, r.usn),
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'Approved Price',
        flex: 130,
        hasFilter: true,
        valueOf: (r) => '\$ ${r.unitPrice.toStringAsFixed(4)}',
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'Ref. Bid ID:',
        flex: 120,
        hasFilter: true,
        valueOf: (r) => r.bidId,
        cellBuilder: (context, r) => _tableLink(
          context,
          r.bidId,
          onTap: () => _openBid(context, r.bidId),
        ),
      ),
      UniversalListColumn<_BreakdownLine>(
        label: 'Bid URL',
        flex: 190,
        hasFilter: true,
        valueOf: (r) => r.bidUrl,
        cellBuilder: (context, r) => _tableLink(
          context,
          r.bidUrl,
          onTap: () => _openBid(context, r.bidId),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: AppSelectionArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Item and Bidding Information',
                      style: AppTextStyles.sectionTitle.copyWith(
                        fontSize: isLaptop ? 15 : 18,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      size: 20,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x1A000000)),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final minWidth = isLaptop ? 1050.0 : 1220.0;
                        final tableWidth = constraints.maxWidth < minWidth
                            ? minWidth
                            : constraints.maxWidth;
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: tableWidth,
                            child: UniversalTableWidget<_BreakdownLine>(
                              pageKey: 'supplier_item_bidding_info',
                              rows: lines,
                              rowHeight: 44,
                              headerHeight: 44,
                              columns: _columns(),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

List<_BreakdownLine> _linesFor(BookingRow b) {
  const colors = [
    'Red',
    'Blue',
    'Green',
    'Yellow',
    'Black',
    'White',
    'Navy',
    'Grey',
    'Pink',
    'Orange',
  ];
  const sizes = ['All', 'M', 'L', 'All', 'All', 'All', 'S', 'XL', 'All', 'All'];
  // 9 weights (sum 0.90); the 10th line takes the remaining ~10%.
  const weights = [0.14, 0.13, 0.12, 0.11, 0.10, 0.09, 0.08, 0.07, 0.06];

  final start = bookingMockData.indexOf(b);
  final offset = start < 0 ? 0 : start;
  var remaining = b.quantity.toInt();
  final lines = <_BreakdownLine>[];
  for (var i = 0; i < colors.length; i++) {
    final isLast = i == colors.length - 1;
    final qty = isLast
        ? remaining
        : math.min(remaining, (b.quantity * weights[i]).round());
    remaining -= qty;
    final idx = offset + i;
    final row = bookingMockData[idx % bookingMockData.length];
    final waiting = mockWaitingBids[idx % mockWaitingBids.length];
    final active = mockActiveBids[idx % mockActiveBids.length];
    final detail = mockBidDetailFor(waiting);
    lines.add(
      _BreakdownLine(
        sl: i + 1,
        style: row.style,
        csNumber: 'G26-${101 + (idx % 900)}',
        usn: 'F591-${row.bookingId.substring(row.bookingId.length - 5)}',
        itemName: active.itemName,
        itemDescription: detail.itemDescription,
        poNo:
            'PO-${b.garmentPo.padLeft(4, '0')}-${(i + 1).toString().padLeft(3, '0')}',
        color: colors[i],
        size: sizes[i],
        qty: qty,
        unitPrice: row.unitPrice,
        requiredDate: row.requiredDate,
        bidId: row.bidId,
        bidUrl: 'https://texora.com/bids?id=pq${1548879 + idx}tx',
      ),
    );
  }
  return lines;
}
