import 'package:texora_supplier/portal/supplier_bid_updates.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/widgets/breadcrumb.dart';

import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora_supplier/portal/models/waiting_bid_model.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora_supplier/portal/widgets/bid_attachments_widget.dart';
import 'package:texora_supplier/portal/widgets/bid_chat_box.dart';
import 'package:texora_supplier/portal/widgets/bid_clock_widget.dart';
import 'package:texora_supplier/portal/widgets/bid_item_information.dart';
import 'package:texora_supplier/portal/widgets/bid_price_card.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/utility/file_download.dart';
import 'package:texora360/theme/app_colors.dart';

/// Details of ONE bid, opened from the Waiting for Bidding list:
/// /waiting-for-bidding/details?id=12
///
/// Left : bidding price + item information (one white box).
/// Right: countdown clock + attachments + chat box.
class BidDetailsPage extends StatefulWidget {
  const BidDetailsPage({
    super.key,
    required this.bidId,
    this.api,
    this.updates,
    this.enableChat = true,
  });

  /// The `id` from the url. Null when the url has no `?id=...`.
  final String? bidId;

  /// The API client (a test passes one); the page makes its own otherwise.
  final FetchApi? api;
  final SupplierBidUpdates? updates;
  final bool enableChat;

  @override
  State<BidDetailsPage> createState() => _BidDetailsPageState();
}

class _BidDetailsPageState extends State<BidDetailsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  WaitingBid? _bid;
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
        _bid = WaitingBid.fromJson(details);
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

  /// On a wide screen the page is never shorter than this.
  /// A shorter window scrolls instead of squeezing the chat box.
  static const _minPageHeight = 520.0;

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
    _loadBid();
    _refresh = Timer.periodic(const Duration(seconds: 5), (_) => _refreshBid());
  }

  @override
  void didUpdateWidget(covariant BidDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bidId != widget.bidId) _loadBid();
  }

  @override
  void dispose() {
    _live.close();
    _refresh?.cancel();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _loadBid() async {
    setState(() {
      _loading = true;
      _error = null;
      _bid = null;
      _details = null;
    });

    try {
      final now = DateTime.now();
      final eventId = int.tryParse(widget.bidId ?? '');
      WaitingBid? match;
      Map<String, dynamic>? details;

      if (eventId != null) {
        final row = await _api.fetchMyBid(eventId);
        details = row;
        match = WaitingBid.fromJson({
          ...row,
          'startAt': row['startAt'] ?? now.toIso8601String(),
          'endAt': row['endAt'] ?? row['deadline'],
          'invitedSuppliers':
              row['invitedSuppliers'] ?? row['responseSuppliers'],
        });
      } else {
        // Compatibility for old links that used the visible BE-... code.
        final rows = await _api.fetchMyWaitingBids();
        for (final row in rows) {
          final bid = WaitingBid.fromJson({
            ...row,
            'startAt': row['startAt'] ?? now.toIso8601String(),
            'endAt': row['endAt'] ?? row['deadline'],
            'invitedSuppliers':
                row['invitedSuppliers'] ?? row['responseSuppliers'],
          });
          if (bid.bidId == widget.bidId) {
            match = bid;
            if (bid.eventId > 0) {
              details = await _api.fetchMyBid(bid.eventId);
            }
            break;
          }
        }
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
    final isLaptop = Responsive.isLaptop(context);
    final isNarrow =
        Responsive.isMobile(context) || Responsive.isTablet(context);

    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HeaderTitle(title: 'Bid Details'),
              Breadcrumb(
                crumbs: ['Dashboard', 'Waiting for Bidding', bid.bidId],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: isNarrow
                    // Small screen: everything in one scrolling column.
                    ? SingleChildScrollView(
                        child: Column(
                          children: [
                            _rightColumn(context, detail, chatHeight: 480),
                            const SizedBox(height: 12),
                            _leftColumn(context, detail),
                          ],
                        ),
                      )
                    // Wide screen: both columns have the SAME height.
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final pageHeight =
                              constraints.maxHeight < _minPageHeight
                              ? _minPageHeight
                              : constraints.maxHeight;

                          return SingleChildScrollView(
                            child: SizedBox(
                              height: pageHeight,
                              child: Row(
                                // stretch = both children are as tall as the row
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: 63,
                                    child: _leftColumn(
                                      context,
                                      detail,
                                      fillHeight: true,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 37,
                                    child: _rightColumn(context, detail),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  BidDetail _toBidDetail(WaitingBid bid, Map<String, dynamic> details) {
    final lines = _maps(details['lines']);
    final line = lines.isEmpty ? const <String, dynamic>{} : lines.first;
    final specs = <String, String>{};
    // Grouped bids can contain multiple cost-sheet lines. Preserve the first
    // real value for every field instead of showing dashes for later lines.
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
        eventId: bid.eventId,
        bidId: bid.bidId,
        buyer: _text(line['buyer'], fallback: bid.buyer),
        category: _text(line['category'], fallback: bid.category),
        itemName: _text(line['itemName'], fallback: bid.itemName),
        quantity: quantity,
        unit: _text(
          line['unit'],
          fallback: _text(details['unit'], fallback: bid.unit),
        ),
        startAt: _date(details['startAt']) ?? bid.startAt,
        endAt: _date(details['endAt']) ?? bid.endAt,
        deadline: deadline,
        invitedSuppliers: _integer(
          details['invitedSuppliers'] ?? details['responseSuppliers'],
        ),
      ),
      targetPrice: '$currency ${targetPrice.toStringAsFixed(4)}',
      targetValue: targetPrice,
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
      attachments: _maps(details['attachments']).map((file) {
        final url = _text(file['url'] ?? file['fileUrl'], fallback: '');
        return BidAttachment(
          name: _text(
            file['name'] ?? file['fileName'],
            fallback: remoteFileNameFrom(url),
          ),
          url: url,
        );
      }).toList(),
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

  List<Map<String, dynamic>> _maps(Object? value) =>
      (value as List? ?? const []).whereType<Map<String, dynamic>>().toList();

  String _text(Object? value, {String fallback = '-'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  double _number(Object? value, {num fallback = 0}) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback.toDouble();
  }

  int _integer(Object? value) => _number(value).toInt();

  DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  List<String> _strings(Object? value) {
    final values = (value as List? ?? const [])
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
      if (value.isNotEmpty && value != '-') parts.add('${entry.key}: $value');
    }
    return parts.isEmpty ? '-' : parts.join(' | ');
  }

  /// [fillHeight] true: the white box is as tall as its row and scrolls
  /// inside itself if the content is longer.
  Widget _leftColumn(
    BuildContext context,
    BidDetail detail, {
    bool fillHeight = false,
  }) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_details?['paused'] == true) const Text('Bidding paused by buyer'),
        BidPriceCard(
          enabled: _allowed('canBid'),
          currency: detail.currency,
          targetPrice: detail.targetValue,
          onJoin: (price, currency) =>
              _joinBidding(context, detail.bid, price, currency),
        ),
        const SizedBox(height: 16),
        BidItemInformation(detail: detail),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(8)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 20,
          ),
        ],
      ),
      child: fillHeight ? SingleChildScrollView(child: content) : content,
    );
  }

  Future<void> _joinBidding(
    BuildContext context,
    WaitingBid bid,
    double price,
    String currency,
  ) async {
    if (bid.eventId <= 0) {
      _snack(context, 'This bid has no valid event ID.');
      return;
    }

    try {
      await _api.putMyBidOffer(bid.eventId, price: price, currency: currency);
      if (!context.mounted) return;
      _snack(
        context,
        'Joined ${bid.bidId} with $currency ${price.toStringAsFixed(2)}',
      );
      context.go(
        Uri(
          path: SupplierPaths.activeBiddingDetails,
          queryParameters: {'id': bid.bidId},
        ).toString(),
      );
    } catch (error) {
      if (!context.mounted) return;
      _snack(context, 'Could not join bidding: $error');
    }
  }

  /// [chatHeight] null: the chat box takes ALL leftover height.
  /// [chatHeight] a number: the chat box has exactly that height.
  Widget _rightColumn(
    BuildContext context,
    BidDetail detail, {
    double? chatHeight,
  }) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.all(Radius.circular(8)),
            boxShadow: [
              BoxShadow(
                color: Color(0x14000000),
                offset: Offset(0, 1),
                blurRadius: 20,
              ),
            ],
          ),
          child: BidClockWidget(
            deadline: detail.bid.deadline,
            paused: _details?['paused'] == true,
            remainingSeconds: (_details?['remainingSeconds'] as num?)?.toInt(),
            pausedAt: _date(_details?['pausedAt']),
          ),
        ),
        const SizedBox(height: 12),
        BidAttachmentsWidget(
          attachments: detail.attachments,
          onDownload: (file) => file.url.isEmpty
              ? _snack(context, 'This attachment has no download link.')
              : downloadRemoteFile(context, file.url),
        ),
        const SizedBox(height: 12),
        if (!widget.enableChat)
          const SizedBox.shrink()
        else if (chatHeight == null)
          Expanded(
            child: BidChatBox(eventId: detail.bid.eventId, api: _api),
          )
        else
          SizedBox(
            height: chatHeight,
            child: BidChatBox(eventId: detail.bid.eventId, api: _api),
          ),
      ],
    );
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
