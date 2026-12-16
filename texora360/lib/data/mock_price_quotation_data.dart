import 'package:texora360/models/price_quotation_detail_model.dart';

// TODO: replace each loader below with its API call.

// supplier, isLive, addedBy, price, pnl, pnl%, rating, comments
const List<List<Object?>> _quoteSeed = [
  ['Etasia Interlinings Ltd.', true, null, 1.20, -2500.00, -20, 4.8, 9],
  ['Nova Fabrics Co.', true, null, 1.50, -1800.00, -15, 4.5, 8],
  ['Aurelia Textiles', true, null, 1.75, -3200.00, -25, 4.9, 12],
  ['Silk Road Fabrics', true, null, 2.00, -4000.00, -30, 4.6, 10],
  ['Eco Weave Ltd.', false, 'Joybordhan', 1.80, -2700.00, -22, 4.7, 7],
  ['Textile Innovations', false, 'Joybordhan', 1.60, -1900.00, -18, 4.4, 6],
  ['Canvas & Cotton Co.', false, 'Joybordhan', 1.90, -3500.00, -28, 4.8, 11],
  ['Threads & Textures', true, null, 2.25, -4500.00, -32, 5.0, 15],
  ['Premier Linings Inc.', true, null, 1.30, -2200.00, -19, 4.3, 5],
  ['Heritage Fabrics', true, null, 1.70, -3000.00, -27, 4.2, 9],
];

/// GET price quotation details by bid id.
QuotationBid loadQuotationBid(String bidId) {
  return QuotationBid(
    bidId: bidId,
    csPrice: 1.25,
    totalCsValue: 1591.26,
    pnl: -834.44,
    pnlPercent: 34.40,
    startDate: '01 Nov, 2026',
    endDate: '09 Nov, 2026',
    itemName: '100% Poly Polar Fleece with bonded sherpa',
    itemCategory: 'Stitching Trim',
    description:
        'Yarn Count -150D / 288F Anti-pill both sides brushed 220 GSM',
    source: 'Non-Nominated',
    totalQty: '80,856.80 PCs',
    csNumberCovered: '10',
    quotes: [
      for (var i = 0; i < _quoteSeed.length; i++)
        () {
          final s = _quoteSeed[i];
          return QuotationSupplierQuote(
            rank: i + 1,
            supplier: s[0] as String,
            isLive: s[1] as bool,
            addedBy: s[2] as String?,
            price: s[3] as double,
            pnl: s[4] as double,
            pnlPercent: s[5] as int,
            rating: s[6] as double,
            comments: s[7] as int,
          );
        }(),
    ],
  );
}

/// GET the covered CS list (the "CS Number Covered" popup) by bid id.
QuotationCsGroup loadQuotationCsGroup(String bidId) {
  return const QuotationCsGroup(
    groupId: 'GR-001',
    gross: '10030 Pcs - \$20K',
    itemName: 'Non-Woven Interlining',
    sourceType: 'Non-nominated',
    items: [
      QuotationCsItem(
        csNumber: 'G26-587',
        usn: 'F591-ERY098',
        itemName: 'Non-Woven Interlining',
        buyer: 'RedTape',
        requiredQty: '4600.00 MTR',
        csPricePerPc: 2.900,
        totalCsValue: 13340.00,
      ),
      QuotationCsItem(
        csNumber: 'G28-999',
        usn: 'F593-NKOPD9',
        itemName: 'Non-Woven Interlining',
        buyer: 'GreenTape',
        requiredQty: '4500.00 MTR',
        csPricePerPc: 1.890,
        totalCsValue: 8505.00,
      ),
      QuotationCsItem(
        csNumber: 'G29-102',
        usn: 'F594-PTYQW5',
        itemName: 'Non-Woven Interlining',
        buyer: 'YellowTape',
        requiredQty: '6000.00 MTR',
        csPricePerPc: 2.450,
        totalCsValue: 14700.00,
      ),
      QuotationCsItem(
        csNumber: 'G30-303',
        usn: 'F595-URQJB4',
        itemName: 'Main Fabric',
        buyer: 'BlackTape',
        requiredQty: '4000.00 MTR',
        csPricePerPc: 2.780,
        totalCsValue: 11120.00,
      ),
      QuotationCsItem(
        csNumber: 'G26-585',
        usn: 'F595-URQJB4',
        itemName: 'Main Fabric',
        buyer: 'American Eagle',
        requiredQty: '4000.00 MTR',
        csPricePerPc: 2.780,
        totalCsValue: 11120.00,
      ),
      QuotationCsItem(
        csNumber: 'G27-786',
        usn: 'F592-MKJYH7',
        itemName: 'Main Fabric',
        buyer: 'BlueTape',
        requiredQty: '3200.00 MTR',
        csPricePerPc: 3.150,
        totalCsValue: 10080.00,
      ),
    ],
  );
}

/// GET the starting values of the Re-Bid popup by bid id.
/// Mock: the top 3 ranked suppliers are invited.
QuotationRebidInfo loadQuotationRebidInfo(String bidId) {
  return QuotationRebidInfo(
    targetPrice: null,
    currency: 'USD',
    biddingDays: 3,
    biddingLink: 'bids=id=pq1548879.texora360.com',
    invitedSuppliers: loadQuotationBid(bidId).quotes.take(3).toList(),
  );
}