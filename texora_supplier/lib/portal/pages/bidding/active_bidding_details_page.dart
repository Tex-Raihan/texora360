import 'package:texora_supplier/portal/supplier_bid_updates.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora_supplier/portal/widgets/supplier_notification_button.dart';
import 'package:texora360/widgets/breadcrumb.dart';

import 'package:texora_supplier/portal/models/active_bid_model.dart';
import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora_supplier/portal/models/supplier_bidding_model.dart';
import 'package:texora_supplier/portal/models/waiting_bid_model.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora_supplier/portal/widgets/active_bid_info_widgets.dart';
import 'package:texora_supplier/portal/widgets/bid_action_dialogs.dart';
import 'package:texora_supplier/portal/widgets/bid_chat_box.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/portal/widgets/supplier_biddings_table.dart';

/// Details of ONE active bid, opened from the Active Bidding list:
/// /active-bidding/details?id=BID-005
///
/// Top: company card + time remaining. Then item information.
/// Bottom: the table of every supplier's bid on this item.
///
/// A bid invitation email links internal suppliers here. One that has no
/// offer on the bid yet (so it isn't an Active Bid) is sent on to the bid's
/// Waiting for Bidding details instead.
class ActiveBiddingDetailsPage extends StatefulWidget {
  const ActiveBiddingDetailsPage({
    super.key,
    required this.bidId,
    this.api,
    this.updates,
  });

  /// The `id` from the url. Null when the url has no `?id=...`.
  final String? bidId;

  /// The API client (a test passes one); the page makes its own otherwise.
  final FetchApi? api;
  final SupplierBidUpdates? updates;

  @override
  State<ActiveBiddingDetailsPage> createState() =>
      _ActiveBiddingDetailsPageState();
}

class _ActiveBiddingDetailsPageState extends State<ActiveBiddingDetailsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  ActiveBid? _bid;
  Map<String, dynamic>? _details;
  String? _error;
  bool _loading = true;
  late final SupplierBidUpdates _live = widget.updates ?? SupplierBidUpdates();
  int _stateRevision = 0;
  Timer? _refresh;
  bool _refreshing = false;

  Future<void> _refreshBid() async {
    final id = _bid?.eventId;
    if (id == null || _loading || _refreshing) return;
    _refreshing = true;
    final revision = _stateRevision;
    try {
      final details = await _api.fetchMyBid(id);
      if (!mounted || _bid?.eventId != id || revision != _stateRevision) return;
      setState(() {
        _details = details;
        _bid = ActiveBid.fromJson(details);
      });
    } catch (_) {
      // Keep the last known state on temporary network failure; the API enforces writes.
    } finally {
      _refreshing = false;
    }
  }

  bool _allowed(String action) =>
      _details?['paused'] != true &&
      (_details?['actions'] as Map?)?[action] == true;
  bool _savingOffer = false;
  bool _withdrawingOffer = false;

  @override
  void initState() {
    super.initState();
    if (widget.api == null || widget.updates != null) {
      _live.start((state) {
        if (!mounted || state['id'] != _bid?.eventId || _details == null)
          return;
        setState(() {
          _stateRevision++;
          _details = {..._details!, ...state};
          final open =
              state['paused'] != true && state['status'] == '6220_bid_live';
          final actions = Map<String, dynamic>.from(
            (_details!['actions'] as Map?) ?? {},
          );
          actions['canBid'] = open && _details!['myOffer'] == null;
          actions['canRevise'] = open && _details!['myOffer'] != null;
          actions['canWithdraw'] = open && _details!['myOffer'] != null;
          _details!['actions'] = actions;
        });
        _refreshBid();
      }, onOpen: _refreshBid);
    }
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 5), (_) => _refreshBid());
  }

  @override
  void didUpdateWidget(covariant ActiveBiddingDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bidId != widget.bidId) _load();
  }

  @override
  void dispose() {
    _live.close();
    _refresh?.cancel();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _bid = null;
      _details = null;
    });

    try {
      final result = await _api.fetchMyActiveBids();
      final rows = result.map(ActiveBid.fromJson);
      ActiveBid? match;
      for (final row in rows) {
        if (row.bidId == widget.bidId) {
          match = row;
          break;
        }
      }

      if (match == null && widget.bidId != null) {
        // Not an Active Bid (no offer yet): a bid still waiting for this
        // supplier opens on Waiting for Bidding.
        for (final row in await _api.fetchMyWaitingBids()) {
          final waiting = WaitingBid.fromJson(row);
          if (waiting.bidId == widget.bidId && waiting.eventId > 0) {
            if (!mounted) return;
            context.go(
              Uri(
                path: SupplierPaths.bidDetails,
                queryParameters: {'id': '${waiting.eventId}'},
              ).toString(),
            );
            return;
          }
        }
      }

      Map<String, dynamic>? details;
      if (match != null && match.eventId > 0) {
        details = await _api.fetchMyBid(match.eventId);
      }
      if (!mounted) return;
      setState(() {
        _bid = match;
        _details = details;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SupplierPortalLayout(
        content: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return SupplierPortalLayout(
        content: Center(child: Text('Could not load bid: $_error')),
      );
    }

    final bid = _bid;
    final details = _details;

    if (bid == null || details == null) {
      return SupplierPortalLayout(
        content: Center(child: Text('Bid not found: ${widget.bidId ?? '-'}')),
      );
    }

    final detail = _toBidDetail(bid, details);
    final company = _toCompany(bid, details);
    final supplierRows = _toSupplierRows(details);
    final currency = _text(details['currency'], fallback: 'USD');

    final isLaptop = Responsive.isLaptop(context);
    final isNarrow =
        Responsive.isMobile(context) || Responsive.isTablet(context);

    final companyCard = ActiveBidCompanyCard(
      company: company,
      detail: detail,
      onChat: () => BidChatBox.show(context, eventId: bid.eventId, api: _api),
    );
    final timeCard = ActiveBidTimeCard(
      deadline: _date(details['deadline']) ?? bid.deadline,
      paused: details['paused'] == true,
      remainingSeconds: (details['remainingSeconds'] as num?)?.toInt(),
      pausedAt: _date(details['pausedAt']),
    );

    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(bid),
              const SizedBox(height: 16),
              Expanded(
                // The whole page scrolls; the table also scrolls inside itself.
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      if (isNarrow) ...[
                        companyCard,
                        const SizedBox(height: 12),
                        timeCard,
                      ] else
                        // A fixed height makes the two cards equally tall.
                        SizedBox(
                          height: 148,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 62, child: companyCard),
                              const SizedBox(width: 12),
                              Expanded(flex: 38, child: timeCard),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      ActiveBidItemGrid(detail: detail),
                      const SizedBox(height: 12),
                      SupplierBiddingsTable(
                        rows: supplierRows,
                        decimals: 4,
                        onRevise: _allowed('canRevise')
                            ? (row) => _revise(context, bid, row, currency)
                            : null,
                        onWithdraw: _allowed('canWithdraw')
                            ? (row) => _withdraw(context, bid)
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ActiveBidCompany _toCompany(ActiveBid bid, Map<String, dynamic> details) {
    final company = _map(details['company']);
    return ActiveBidCompany(
      name: _text(company['name'], fallback: bid.buyer),
      address: _text(company['address']),
      postedOn: _date(details['postedOn']) ?? bid.deadline,
    );
  }

  BidDetail _toBidDetail(ActiveBid bid, Map<String, dynamic> details) {
    final lines = _maps(details['lines']);
    final line = lines.isEmpty ? const <String, dynamic>{} : lines.first;
    final specs = <String, String>{};
    // A grouped bid can contain several cost-sheet lines. Keep the first
    // recorded value for each field instead of silently discarding every
    // line after the first one.
    for (final bidLine in lines) {
      for (final spec in _maps(bidLine['spec'])) {
        final key = _text(spec['key'], fallback: '').toLowerCase();
        final value = _text(spec['value']);
        if (key.isNotEmpty &&
            value != '-' &&
            (specs[key] == null || specs[key] == '-')) {
          specs[key] = value;
        }
      }
    }
    final deadline = _date(details['deadline']) ?? bid.deadline;
    final deliveryDate = _date(details['deliveryDate']);
    final currency = _text(details['currency'], fallback: 'USD');
    final targetPrice = _number(details['targetPrice']);
    final lineQuantity = lines.fold<double>(
      0,
      (total, bidLine) => total + _number(bidLine['quantity']),
    );
    final detailQuantity = _number(details['quantity']);
    final quantity = detailQuantity > 0
        ? detailQuantity
        : bid.quantity > 0
        ? bid.quantity.toDouble()
        : lineQuantity;

    return BidDetail(
      bid: WaitingBid(
        bidId: bid.bidId,
        buyer: _text(line['buyer'], fallback: bid.buyer),
        category: _text(line['category'], fallback: bid.category),
        itemName: _text(line['itemName'], fallback: bid.itemName),
        quantity: quantity,
        unit: _text(
          line['unit'],
          fallback: _text(details['unit'], fallback: bid.unit),
        ),
        startAt: _date(details['startAt']) ?? deadline,
        endAt: _date(details['endAt']) ?? deadline,
        deadline: deadline,
        invitedSuppliers: _integer(details['invitedSuppliers']),
      ),
      targetPrice:
          '${currency.isEmpty ? '' : '$currency '}'
          '${targetPrice.toStringAsFixed(4)}',
      currency: currency,
      itemDescription: _text(
        line['description'],
        fallback: _spec(specs, 'description'),
      ),
      composition: _specAny(specs, const [
        'compositions',
        'composition',
        'fiberComposition',
      ]),
      countWarp: _specAny(specs, const ['countWarp', 'warpYarnCount']),
      countWeft: _specAny(specs, const ['countWeft', 'weftYarnCount']),
      fabricConstruction: _specAny(specs, const [
        'construction',
        'fabricConstruction',
      ], fallback: _labelledParts(specs, const {'EPI': 'epi', 'PPI': 'ppi'})),
      gsm: _specAny(
        specs,
        const ['gsm'],
        fallback: _labelledParts(specs, const {
          'BW': 'gsmBeforeWash',
          'AW': 'gsmAfterWash',
        }),
      ),
      cuttableWidth: _specAny(specs, const ['cuttableWidth']),
      dyeType: _specAny(specs, const ['dyeType']),
      finishType: _specAny(specs, const ['finishType', 'texFinish']),
      shrinkage: _specAny(
        specs,
        const ['shrinkage'],
        fallback: _labelledParts(specs, const {
          'Length': 'shrinkageLength',
          'Width': 'shrinkageWidth',
        }),
      ),
      yarnCount: _specAny(
        specs,
        const ['yarnCount'],
        fallback: _labelledParts(specs, const {
          'WARP': 'countWarp',
          'WEFT': 'countWeft',
        }),
      ),
      um: _spec(specs, 'um', 'uom'),
      testRequirements: _stringsWithFallback(
        details['testRequirements'],
        specs['testrequirement'],
      ),
      certificates: _stringsWithFallback(
        details['certificates'],
        specs['certificaterequirement'],
      ),
      paymentTerms: _text(
        details['paymentTerms'],
        fallback: _spec(specs, 'paymentTerms'),
      ),
      deliveryDate: deliveryDate,
      deliveryAddress: _text(details['deliveryAddress']),
      note: _text(details['note'], fallback: _spec(specs, 'note')),
      attachments: _maps(details['attachments'])
          .map(
            (file) => BidAttachment(
              name: _text(file['name']),
              url: _text(file['url'], fallback: ''),
            ),
          )
          .toList(),
      itemFields: _maps(line['spec'])
          .map(
            (field) => BidItemField(
              key: _text(field['key'], fallback: ''),
              label: _text(field['label'], fallback: _text(field['key'])),
              value: _text(field['value']),
              side: _text(field['side'], fallback: ''),
            ),
          )
          .where((field) => field.key.isNotEmpty)
          .toList(),
    );
  }

  List<SupplierBidding> _toSupplierRows(Map<String, dynamic> details) {
    final myOffer = _map(details['myOffer']);
    final myUnitPrice = _number(
      myOffer['unitPrice'],
      fallback: _number(myOffer['price']),
    );
    return _maps(details['suppliers']).map((row) {
      final isMine = row['isMine'] == true;
      return SupplierBidding(
        supplierName: _text(row['supplierName']),
        country: _text(row['country']),
        rank: _integer(row['rank']),
        bidPrice: isMine && myUnitPrice > 0
            ? myUnitPrice
            : _number(row['bidPrice']),
        totalValue: _number(row['totalValue']),
        isLowest: row['isLowest'] == true,
        isMine: isMine,
      );
    }).toList();
  }

  Map<String, dynamic> _map(Object? value) =>
      value is Map<String, dynamic> ? value : const {};

  List<Map<String, dynamic>> _maps(Object? value) =>
      (value as List? ?? const []).whereType<Map<String, dynamic>>().toList();

  String _text(Object? value, {String fallback = '-'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  double _number(Object? value, {num fallback = 0}) =>
      value is num ? value.toDouble() : fallback.toDouble();

  int _integer(Object? value) => value is num ? value.toInt() : 0;

  DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  List<String> _strings(Object? value) {
    final values = (value is List ? value : const <Object?>[])
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList();
    return values.isEmpty ? const ['-'] : values;
  }

  List<String> _stringsWithFallback(Object? value, Object? fallback) {
    final values = _strings(value);
    if (values.length != 1 || values.single != '-') return values;

    final text = fallback?.toString().trim() ?? '';
    if (text.isEmpty || text == '-') return const ['-'];
    return text
        .split(RegExp(r'[,;|]'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  String _spec(Map<String, String> specs, String key, [String? alternate]) {
    return _specAny(specs, [key, if (alternate != null) alternate]);
  }

  String _specAny(
    Map<String, String> specs,
    List<String> keys, {
    String fallback = '-',
  }) {
    for (final key in keys) {
      final value = specs[key.toLowerCase()]?.trim() ?? '';
      if (value.isNotEmpty && value != '-') return value;
    }
    return fallback.isEmpty ? '-' : fallback;
  }

  String _labelledParts(Map<String, String> specs, Map<String, String> fields) {
    final parts = <String>[];
    for (final entry in fields.entries) {
      final value = specs[entry.value.toLowerCase()]?.trim() ?? '';
      if (value.isNotEmpty && value != '-') {
        parts.add('${entry.key}: $value');
      }
    }
    return parts.isEmpty ? '-' : parts.join(' | ');
  }

  Widget _buildHeader(ActiveBid bid) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Active Bidding'),
            Breadcrumb(
              crumbs: ['Dashboard', 'Active Bidding', bid.bidId, 'Details'],
            ),
          ],
        ),
        const Spacer(),
        const SupplierNotificationButton(),
        const SizedBox(width: 10),
        ChatIconButton(
          onTap: () =>
              BidChatBox.show(context, eventId: bid.eventId, api: _api),
        ),
      ],
    );
  }

  /// "Revised Bid" button: open the pop-up, wait for the new price.
  Future<void> _revise(
    BuildContext context,
    ActiveBid bid,
    SupplierBidding row,
    String currency,
  ) async {
    if (_savingOffer) return;
    // `await` pauses here until the pop-up closes.
    // newPrice is the typed price, or null if the user pressed X.
    final newPrice = await showReviseBidDialog(
      context,
      currentBid: row.bidPrice,
      currency: currency,
    );
    if (newPrice == null) return;
    if (!context.mounted) return; // the page may have closed meanwhile

    if (bid.eventId <= 0) {
      _snack(context, 'This bid has no valid event ID.');
      return;
    }

    setState(() => _savingOffer = true);
    try {
      final updated = await _api.putMyBidOffer(
        bid.eventId,
        price: newPrice,
        currency: currency,
      );
      if (!mounted || !context.mounted) return;
      setState(() => _details = updated);
      _snack(
        context,
        '${bid.bidId}: revised to $currency ${newPrice.toStringAsFixed(4)}',
      );
    } catch (error) {
      if (!context.mounted) return;
      _snack(context, 'Could not revise bid: $error');
    } finally {
      if (mounted) setState(() => _savingOffer = false);
    }
  }

  /// "Withdraw Bid" button: ask "Are you sure?" first.
  Future<void> _withdraw(BuildContext context, ActiveBid bid) async {
    if (_withdrawingOffer) return;

    final confirmed = await showWithdrawBidDialog(context);
    if (!confirmed) return; // NO, or clicked outside the pop-up
    if (!context.mounted) return;

    if (bid.eventId <= 0) {
      _snack(context, 'This bid has no valid event ID.');
      return;
    }

    setState(() => _withdrawingOffer = true);
    try {
      await _api.withdrawMyBidOffer(bid.eventId);
      if (!mounted || !context.mounted) return;

      context.go(SupplierPaths.waitingForBidding);
      _snack(
        context,
        '${bid.bidId}: bid withdrawn. You can join the bidding again.',
      );
    } catch (error) {
      if (!context.mounted) return;
      _snack(context, 'Could not withdraw bid: $error');
    } finally {
      if (mounted) setState(() => _withdrawingOffer = false);
    }
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
