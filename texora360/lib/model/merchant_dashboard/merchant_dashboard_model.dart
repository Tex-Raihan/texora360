class MerchantDashboardStats {
  const MerchantDashboardStats({
    required this.styles,
    required this.orderQty,
    required this.fobValue,
    required this.cmValue,
    required this.avgSmv,
    required this.mcEarningPerDay,
  });
  final int styles, orderQty;
  final double fobValue, cmValue, avgSmv, mcEarningPerDay;
  factory MerchantDashboardStats.fromJson(Map<String, dynamic> j) {
    // Keep this tolerant of older dashboard responses.  Some deployments
    // serialize aggregate values as strings and use the UI terminology for
    // the style/machine fields.
    final source = j['stats'] is Map<String, dynamic>
        ? j['stats'] as Map<String, dynamic>
        : j;
    return MerchantDashboardStats(
      styles: _i(_first(source, const ['styles', 'styleCount', 'noOfStyle'])),
      orderQty: _i(_first(source, const ['orderQty', 'orderQuantity'])),
      fobValue: _d(_first(source, const ['fobValue', 'fob'])),
      cmValue: _d(_first(source, const ['cmValue', 'cm'])),
      avgSmv: _d(_first(source, const ['avgSmv', 'averageSmv'])),
      mcEarningPerDay: _d(_first(source, const [
        'mcEarningPerDay',
        'machineEarning',
        'machineEarningPerDay',
      ])),
    );
  }
}

class MerchantCostSheet {
  const MerchantCostSheet({
    required this.id,
    required this.orderBookId,
    required this.orderNo,
    required this.buyer,
    required this.style,
    required this.styleImage,
    required this.factory,
    required this.qty,
    required this.status,
    required this.stage,
    required this.stageLabel,
    required this.daysSinceUpdate,
    this.csNumber = '',
    this.orderQty = '',
    this.itemName = '',
    this.createDate = '',
    this.dueSince = '',
    this.assignedTo = '',
  });
  final int id, orderBookId, qty, daysSinceUpdate;
  final String orderNo,
      buyer,
      style,
      styleImage,
      factory,
      status,
      stage,
      stageLabel;
  /// Newer dashboard responses expose these fields directly. They remain
  /// empty when the API does not provide them.
  final String csNumber, orderQty, itemName, createDate, dueSince, assignedTo;
  factory MerchantCostSheet.fromJson(Map<String, dynamic> j) =>
      MerchantCostSheet(
        id: _i(j['id']),
        orderBookId: _i(j['orderBookId']),
        orderNo: _s(j['orderNo']),
        buyer: _s(j['buyer']),
        style: _s(j['style']),
        styleImage: _s(j['styleImage']),
        factory: _s(j['factory']),
        qty: _i(j['qty']),
        status: _s(j['status']),
        stage: _s(j['stage']),
        stageLabel: _s(j['stageLabel']),
        daysSinceUpdate: _i(j['daysSinceUpdate']),
        csNumber: _firstString(j, const ['csNumber', 'costSheetNumber']),
        orderQty: _firstString(j, const ['orderQty', 'orderQuantity']),
        itemName: _firstString(j, const ['itemName']),
        createDate: _firstString(j, const ['createDate', 'createdAt']),
        dueSince: _firstString(j, const ['dueSince']),
        assignedTo: _firstString(j, const ['assignedTo', 'assignee']),
      );
}

class MerchantOrder {
  const MerchantOrder({
    required this.orderBookId,
    required this.orderNo,
    required this.styleNum,
    required this.buyerName,
    required this.factory,
    required this.orderQty,
    required this.sizeBreakdownPending,
    required this.costSheetId,
    required this.costSheetStage,
  });
  final int orderBookId, orderQty, costSheetId;
  final String orderNo, styleNum, buyerName, factory, costSheetStage;
  final bool sizeBreakdownPending;
  factory MerchantOrder.fromJson(Map<String, dynamic> j) => MerchantOrder(
    orderBookId: _i(j['orderBookId']),
    orderNo: _s(j['orderNo']),
    styleNum: _s(j['styleNum']),
    buyerName: _s(j['buyerName']),
    factory: _s(j['factory']),
    orderQty: _i(j['orderQty']),
    sizeBreakdownPending: j['sizeBreakdownPending'] == true,
    costSheetId: _i(j['costSheetId']),
    costSheetStage: _s(j['costSheetStage']),
  );
}

class MerchantPriceApproval {
  const MerchantPriceApproval({
    required this.itemId,
    required this.costSheetId,
    required this.orderBookId,
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.styleImage,
    required this.usn,
    required this.itemName,
    required this.status,
    required this.statusLabel,
    required this.approvedDate,
  });
  final int itemId, costSheetId, orderBookId;
  final String csNumber,
      buyer,
      style,
      styleImage,
      usn,
      itemName,
      status,
      statusLabel;

  /// When the line's quotation was CEO-approved; null until then.
  final DateTime? approvedDate;
  factory MerchantPriceApproval.fromJson(Map<String, dynamic> j) =>
      MerchantPriceApproval(
        itemId: _i(j['itemId']),
        costSheetId: _i(j['costSheetId']),
        orderBookId: _i(j['orderBookId']),
        csNumber: _s(j['csNumber']),
        buyer: _s(j['buyer']),
        style: _s(j['style']),
        styleImage: _s(j['styleImage']),
        usn: _s(j['usn']),
        itemName: _s(j['itemName']),
        status: _s(j['status']),
        statusLabel: _s(j['statusLabel']),
        approvedDate: _dt(j['approvedDate']),
      );
}

class MerchantConversation {
  const MerchantConversation({
    required this.costSheetId,
    required this.orderBookId,
    required this.orderNo,
    required this.buyer,
    required this.style,
    required this.messageCount,
    required this.unreadCount,
  });
  final int costSheetId, orderBookId, messageCount, unreadCount;
  final String orderNo, buyer, style;
  factory MerchantConversation.fromJson(Map<String, dynamic> j) =>
      MerchantConversation(
        costSheetId: _i(j['costSheetId']),
        orderBookId: _i(j['orderBookId']),
        orderNo: _s(j['orderNo']),
        buyer: _s(j['buyer']),
        style: _s(j['style']),
        messageCount: _i(j['messageCount']),
        unreadCount: _i(j['unreadCount']),
      );
}

class MerchantTrackStep {
  const MerchantTrackStep({
    required this.state,
    required this.stage,
    required this.stageLabel,
    this.totalUsn = 0,
    this.approved = 0,
    this.sentBackBy = '',
  });
  final String state, stage, stageLabel;

  /// Price Approval only: how many of the sheet's USNs are approved, of
  /// its total. Zero (and unused) for the Costing step.
  final int totalUsn, approved;

  /// Costing only: which role ('ie'/'audit'/'ceo') sent it back, when
  /// [stage] is 'sent_back'. Empty otherwise.
  final String sentBackBy;

  /// '33%' while some but not all USNs are approved; null when there is
  /// nothing to show a fraction of (no USNs, or every one already done).
  String? get percentLabel => totalUsn > 0 && approved < totalUsn
      ? '${(approved / totalUsn * 100).round()}%'
      : null;

  /// Costing only: the cost sheet's approval chain has 4 steps after draft
  /// (With IE, With Audit, With CEO, Approved). '25%'/'50%'/'75%' while it
  /// sits at one of the first 3 (a sent-back sheet counts at the stage it
  /// was sent back from); null for Draft, Approved, or anything else.
  static const _costingSteps = ['ie', 'audit', 'ceo', 'approved'];
  String? get costingPercentLabel {
    final at = stage == 'sent_back' ? sentBackBy : stage;
    final index = _costingSteps.indexOf(at);
    if (index < 0 || index == _costingSteps.length - 1) return null;
    return '${((index + 1) / _costingSteps.length * 100).round()}%';
  }

  factory MerchantTrackStep.fromJson(Map<String, dynamic> j) =>
      MerchantTrackStep(
        state: _s(j['state']),
        stage: _s(j['stage']),
        stageLabel: _s(j['stageLabel']),
        totalUsn: _i(j['totalUsn']),
        approved: _i(j['approved']),
        sentBackBy: _s(j['sentBackBy']),
      );
}

class MerchantTrackItem {
  const MerchantTrackItem({
    required this.orderBookId,
    required this.orderNo,
    required this.styleNum,
    required this.buyerName,
    required this.costSheetId,
    required this.costing,
    required this.priceApproval,
  });
  final int orderBookId, costSheetId;
  final String orderNo, styleNum, buyerName;
  final MerchantTrackStep costing, priceApproval;
  factory MerchantTrackItem.fromJson(Map<String, dynamic> j) =>
      MerchantTrackItem(
        orderBookId: _i(j['orderBookId']),
        orderNo: _s(j['orderNo']),
        styleNum: _s(j['styleNum']),
        buyerName: _s(j['buyerName']),
        costSheetId: _i(j['costSheetId']),
        costing: MerchantTrackStep.fromJson(
          j['costing'] is Map<String, dynamic> ? j['costing'] : const {},
        ),
        priceApproval: MerchantTrackStep.fromJson(
          j['priceApproval'] is Map<String, dynamic>
              ? j['priceApproval']
              : const {},
        ),
      );
}

class MerchantDashboard {
  const MerchantDashboard({
    required this.stats,
    required this.costSheetCounts,
    required this.costSheetTotal,
    required this.costSheets,
    required this.ordersBooked,
    required this.pendingSizes,
    required this.orders,
    required this.priceCounts,
    required this.priceTotal,
    required this.priceApprovals,
    required this.conversationThreads,
    required this.unreadThreads,
    required this.unreadMessages,
    required this.conversations,
    required this.orderTrackTotal,
    required this.orderTrack,
  });
  final MerchantDashboardStats stats;
  final Map<String, int> costSheetCounts, priceCounts;
  final int costSheetTotal,
      ordersBooked,
      pendingSizes,
      priceTotal,
      conversationThreads,
      unreadThreads,
      unreadMessages,
      orderTrackTotal;
  final List<MerchantCostSheet> costSheets;
  final List<MerchantOrder> orders;
  final List<MerchantPriceApproval> priceApprovals;
  final List<MerchantConversation> conversations;
  final List<MerchantTrackItem> orderTrack;
  factory MerchantDashboard.fromJson(Map<String, dynamic> j) {
    final cs = j['costSheets'] is Map<String, dynamic>
        ? j['costSheets'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final orders = j['orders'] is Map<String, dynamic>
        ? j['orders'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final prices = j['priceApprovals'] is Map<String, dynamic>
        ? j['priceApprovals'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final chats = j['conversations'] is Map<String, dynamic>
        ? j['conversations'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final track = j['orderTrack'] is Map<String, dynamic>
        ? j['orderTrack'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return MerchantDashboard(
      stats: MerchantDashboardStats.fromJson(
        j['stats'] is Map<String, dynamic> ? j['stats'] : const {},
      ),
      costSheetCounts: _counts(cs['counts']),
      costSheetTotal: _i(cs['total']),
      costSheets: _list(cs['items'], MerchantCostSheet.fromJson),
      ordersBooked: _i(orders['booked']),
      pendingSizes: _i(orders['pendingSizes']),
      orders: _list(orders['items'], MerchantOrder.fromJson),
      priceCounts: _counts(prices['counts']),
      priceTotal: _i(prices['total']),
      priceApprovals: _list(prices['items'], MerchantPriceApproval.fromJson),
      conversationThreads: _i(chats['threads']),
      unreadThreads: _i(chats['unreadThreads']),
      unreadMessages: _i(chats['unread']),
      conversations: _list(chats['items'], MerchantConversation.fromJson),
      orderTrackTotal: _i(track['total']),
      orderTrack: _list(track['items'], MerchantTrackItem.fromJson),
    );
  }
}

String _s(Object? v) => v?.toString() ?? '';
Object? _first(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    if (json.containsKey(key) && json[key] != null) return json[key];
  }
  return null;
}
String _firstString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = _s(json[key]);
    if (value.isNotEmpty) return value;
  }
  return '';
}
int _i(Object? v) => v is num ? v.toInt() : int.tryParse(_s(v).replaceAll(',', '').trim()) ?? 0;
DateTime? _dt(Object? v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
double _d(Object? v) => v is num ? v.toDouble() : double.tryParse(_s(v).replaceAll(',', '').trim()) ?? 0;
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) parse) => v is List
    ? [
        for (final e in v)
          if (e is Map<String, dynamic>) parse(e),
      ]
    : const [];
Map<String, int> _counts(Object? v) => v is Map
    ? {for (final e in v.entries) e.key.toString(): _i(e.value)}
    : const {};
