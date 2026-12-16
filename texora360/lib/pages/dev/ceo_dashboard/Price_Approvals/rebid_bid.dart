import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/models/price_quotation_detail_model.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/approve_bid_quotation.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/price_quotation_details_page.dart';
import 'package:texora360/pages/dev/items_groups/launch_bidding_form.dart'
    show formatBiddingDate;
import 'package:texora360/services/fetchapi.dart';

/// How long after "Launch Re-bid" the re-bid starts. It is scheduled (so it
/// shows on the Schedule Bid List) rather than started on the spot.
const rebidStartDelay = Duration(minutes: 5);

String _group(double v) {
  final parts = v.abs().toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return v == v.roundToDouble() ? whole : '$whole.${parts[1]}';
}

String _capitalise(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The bid as the Re-Bid popup shows it, from `GET /bidding-events/:id/details`.
QuotationBid quotationBidFromDetails(BiddingDetails d) {
  final s = d.summary;
  final lines = [for (final l in d.event.items) l.line];
  final names = {
    for (final l in lines)
      if (l.itemName.isNotEmpty) l.itemName,
  };
  final categories = {
    for (final l in lines)
      if (l.category.isNotEmpty) l.category,
  };
  final csNumbers = {
    for (final l in lines)
      if (l.csNumber.isNotEmpty) l.csNumber,
  };
  final nominated = lines.where((l) => l.nominated).length;
  final best = d.suppliers.isEmpty ? null : d.suppliers.first;
  final budget = s.totalBudgetedValue;
  final pnl = best?.budgetDifference ?? 0;
  return QuotationBid(
    bidId: d.event.code,
    csPrice: s.avgBudgetedPrice,
    totalCsValue: budget,
    pnl: pnl,
    pnlPercent: budget > 0 ? (pnl / budget * 100).abs() : 0,
    startDate: s.startAt == null
        ? '-'
        : formatBiddingDate(s.startAt!.toLocal()),
    endDate: s.deadline == null
        ? '-'
        : formatBiddingDate(s.deadline!.toLocal()),
    itemName: s.itemName.isNotEmpty
        ? s.itemName
        : names.isEmpty
        ? '-'
        : names.length == 1
        ? names.first
        : '${names.length} items',
    itemCategory: s.categoryLabel.isNotEmpty
        ? s.categoryLabel
        : categories.isEmpty
        ? '-'
        : categories.length > 1
        ? 'Mixed'
        : _capitalise(categories.first),
    description: lines.isEmpty || lines.first.description.isEmpty
        ? '-'
        : lines.first.description,
    source: lines.isEmpty
        ? '-'
        : nominated == 0
        ? 'Non-Nominated'
        : nominated == lines.length
        ? 'Nominated'
        : 'Mixed',
    totalQty: '${_group(s.totalRequiredQty)} ${s.unit}'.trim(),
    csNumberCovered: '${csNumbers.length}',
    quotes: [
      for (final q in d.suppliers)
        QuotationSupplierQuote(
          supplierId: q.supplierId,
          rank: q.rank,
          supplier: q.supplierName,
          isLive: !d.isOffline(q.supplierId),
          price: q.bidPrice,
          pnl: q.budgetDifference,
          pnlPercent: q.budgetValue > 0
              ? (q.budgetDifference / q.budgetValue * 100).round()
              : 0,
          rating: 0,
          comments: q.commentCount,
        ),
    ],
  );
}

/// The popup's starting values: the bid's own target price, currency and
/// timeline, and the suppliers that bid (the user may drop some).
QuotationRebidInfo rebidInfoFromDetails(BiddingDetails d, QuotationBid bid) =>
    QuotationRebidInfo(
      targetPrice: d.summary.targetPrice > 0 ? d.summary.targetPrice : null,
      currency: d.summary.currency.isEmpty ? 'USD' : d.summary.currency,
      biddingDays: d.summary.biddingDays < 1 ? 1 : d.summary.biddingDays,
      biddingLink: '-',
      invitedSuppliers: bid.quotes,
    );

/// The "CS Number Covered" popup's rows, from the bid's lines.
QuotationCsGroup csGroupFromDetails(BiddingDetails d) {
  final lines = [for (final l in d.event.items) l.line];
  final groups = {
    for (final l in d.event.items)
      if (l.groupCode.isNotEmpty) l.groupCode,
  };
  return QuotationCsGroup(
    groupId: groups.isEmpty ? d.event.code : groups.join(', '),
    gross:
        '${_group(d.summary.totalRequiredQty)} ${d.summary.unit} - '
        '\$${_group(d.summary.totalBudgetedValue)}',
    itemName: d.summary.itemName.isEmpty ? '-' : d.summary.itemName,
    sourceType: '',
    items: [
      for (final l in lines)
        QuotationCsItem(
          itemId: l.itemId, 
          csNumber: l.csNumber,
          usn: l.usn,
          itemName: l.itemName,
          buyer: l.buyer,
          requiredQty: '${_group(l.qty)} ${l.unit}'.trim(),
          csPricePerPc: l.price,
          totalCsValue: l.totalValue,
        ),
    ],
  );
}

/// The red Re-Bid icon, from the Price Approvals list and the details page:
/// opens the Re-Bid popup for the bid [code] (with the bid's real data). After
/// "Launch Re-bid" the backend puts the same bid back to draft — its bidding id,
/// items and suppliers stay as they are — with the popup's target price,
/// currency and timeline, and schedules it, so it shows on the Schedule Bid
/// List. Only the CEO may re-bid; any other role
/// is told so before the popup opens. Returns true once it is scheduled.
Future<bool> startRebid(BuildContext context, FetchApi api, String code) async {
  void toast(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  final BiddingDetails details;
  final int eventId;
  try {
    eventId = await eventIdOfCode(api, code);
    // Only the CEO may re-bid a bid that is with Audit or the CEO; the backend
    // says whether the signed-in user may.
    final quotation = await api.fetchBidQuotation(eventId);
    final actions = quotation['actions'] as Map? ?? const {};
    if (actions['canRelaunch'] != true) {
      toast('Only the CEO can re-bid $code.');
      return false;
    }
    details = await api.fetchBiddingDetails(eventId);
  } catch (e) {
    toast('Could not open the re-bid for $code: $e');
    return false;
  }
  if (!context.mounted) return false;
  final bid = quotationBidFromDetails(details);
  final request = await showQuotationRebidDialog(
    context,
    bid: bid,
    info: rebidInfoFromDetails(details, bid),
    csGroup: csGroupFromDetails(details),
  );
  if (request == null || !context.mounted) return false;
  try {
    // The popup lists suppliers by name; the backend invites them by id.
    final chosen = request.supplierNames.toSet();
    final supplierIds = [
      for (final s in details.suppliers)
        if (chosen.contains(s.supplierName) && s.supplierId != 0) s.supplierId,
    ];
    // The CEO's note travels with the re-bid and shows on its overview.
    final next = await api.relaunchBiddingEvent(eventId, comment: request.note);
    await api.updateBiddingEvent(
      next.id,
      targetPrice: request.targetPrice,
      currency: request.currency,
      biddingDays: request.biddingDays,
    );
    // Inviting is best effort: the re-bid is still scheduled if it fails.
    var invitesFailed = false;
    if (supplierIds.isNotEmpty) {
      try {
        await api.addBiddingInvites(next.id, supplierIds);
      } catch (_) {
        invitesFailed = true;
      }
    }
    await api.scheduleBiddingEvent(
      next.id,
      DateTime.now().add(rebidStartDelay),
    );
    // The re-bid keeps the bid's id and its suppliers: next is the same bid.
    toast(
      '$code is re-bid, scheduled to start shortly'
      '${invitesFailed ? ' (the suppliers could not be invited; add them there)' : ''}.',
    );
    if (context.mounted) context.go('/dev/ceo-price-approvals');
    return true;
  } catch (e) {
    toast('Could not re-bid $code: $e');
    return false;
  }
}
