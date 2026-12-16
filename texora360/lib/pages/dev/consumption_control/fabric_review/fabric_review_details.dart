import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../model/consumption_control/fabric_review_details_model.dart';
import '../../../../services/auth_storage.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/file_download.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/costing_activity_widget.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/universal_table_widget.dart';
import 'final_consumption_card.dart';
import 'supporting_documents_card.dart';

/// Consumption Control → Fabric Review details.
class FabricReviewDetailsPage extends StatefulWidget {
  final String csNumber;
  final int itemId;
  final int orderBookId;

  /// Opened from the submit page: the queries card has no "Add query" button.
  final bool fromSubmit;

  const FabricReviewDetailsPage({
    super.key,
    required this.csNumber,
    this.itemId = 0,
    this.orderBookId = 0,
    this.fromSubmit = false,
  });

  @override
  State<FabricReviewDetailsPage> createState() =>
      _FabricReviewDetailsPageState();
}

class _FabricReviewDetailsPageState extends State<FabricReviewDetailsPage> {
  late final FetchApi _api = FetchApi();
  late Future<FabricReviewDetails?> _detailsFuture;
  late final Future<List<FabricReviewOrderBreakdownRow>> _breakdownFuture =
      _loadBreakdown();
  final GlobalKey<FinalConsumptionCardState> _consumptionKey =
      GlobalKey<FinalConsumptionCardState>();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _detailsFuture = _loadDetails();
  }

  Future<FabricReviewDetails?> _loadDetails() async {
    if (widget.itemId <= 0) return null;
    return _api.fetchFabricReviewDetails(widget.itemId);
  }

  Future<void> _submitReview() async {
    if (_isSubmitting || widget.itemId <= 0) return;

    setState(() => _isSubmitting = true);
    try {
      final details = await _detailsFuture;
      final assigned = details?.history.any(
        (step) => step.key == 'assigned' && step.done,
      );
      final reviewed = details?.history.any(
        (step) => step.key == 'reviewed' && step.done,
      );
      if (details == null ||
          !details.canEdit ||
          assigned != true ||
          reviewed == true) {
        if (mounted) setState(() => _isSubmitting = false);
        return;
      }

      final values = _consumptionKey.currentState?.submissionValues;
      if (values == null) {
        throw StateError('Final Consumption is still loading.');
      }
      final updated = await _api.submitFabricReview(
        widget.itemId,
        finalConsumption: values,
      );
      if (!mounted) return;
      setState(() {
        _detailsFuture = Future.value(updated);
        _isSubmitting = false;
      });
      _snack(context, 'Fabric review submitted.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _snack(context, 'Could not submit the fabric review: $error');
    }
  }

  Widget _submitButton() {
    return FutureBuilder<FabricReviewDetails?>(
      future: _detailsFuture,
      builder: (context, snapshot) {
        final details = snapshot.data;
        final assigned = details?.history.any(
          (step) => step.key == 'assigned' && step.done,
        );
        final reviewed = details?.history.any(
          (step) => step.key == 'reviewed' && step.done,
        );
        final canSubmit = snapshot.connectionState == ConnectionState.done &&
            details?.canEdit == true &&
            assigned == true &&
            reviewed != true &&
            !_isSubmitting;

        return PrimaryButton(
          label: reviewed == true
              ? 'Submitted'
              : _isSubmitting
              ? 'Submitting...'
              : 'Submit',
          icon: reviewed == true ? Icons.check_circle : Icons.check,
          iconLeading: true,
          backgroundColor: AppColors.statusGoodText,
          width: 122,
          height: 46,
          borderRadius: 6,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          fontSize: 16,
          fontWeight: FontWeight.w500,
          iconSize: 18,
          onPressed: canSubmit ? _submitReview : null,
        );
      },
    );
  }

  Future<List<FabricReviewOrderBreakdownRow>> _loadBreakdown() async {
    // Prefer the ID supplied by the Fabric Review row. Some older sheets
    // omit orderBookId from the details payload, although the list row has it.
    var orderBookId = widget.orderBookId;
    if (orderBookId <= 0) {
      orderBookId = (await _detailsFuture)?.orderBookId ?? 0;
    }
    if (orderBookId <= 0) return const [];

    // The dedicated PO list contains all pages and statuses. Keep the
    // cost-sheet response as a fallback because it is the established read
    // path for this screen and may still contain rows when PO-list access is
    // restricted for a role.
    try {
      final purchaseOrders = await _api.fetchAllPoOrderBookSummaries(
        orderBookId: orderBookId,
      );
      final rows = FabricReviewOrderBreakdownRow.fromPurchaseOrders(
        purchaseOrders,
      );
      if (rows.isNotEmpty) return rows;
    } catch (_) {
      // Try the existing cost-sheet read path below.
    }

    final order = await _api.fetchOrderCostSheet(orderBookId);
    return FabricReviewOrderBreakdownRow.fromPurchaseOrders(
      order.purchaseOrders,
    );
  }

  // Keep what was typed when the cards move between side by side and
  // stacked.
  final _documentsKey = GlobalKey();
  // Also lets the "Add query" button under the cards open the card's form.
  final _queriesKey = GlobalKey<_QueriesCardState>();

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: isLaptop
                  ? Responsive.pagePadding(context)
                  : const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TopBar(
                    csNumber: widget.csNumber,
                    fromSubmit: widget.fromSubmit,
                  ),
                  const SizedBox(height: 16),
                  // Side by side on wide screens, stacked on narrow ones.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final info = _ItemInfoCard(
                        csNumber: widget.csNumber,
                        detailsFuture: _detailsFuture,
                      );
                      final queries = _QueriesCard(
                        key: _queriesKey,
                        api: _api,
                        itemId: widget.itemId,
                        detailsFuture: _detailsFuture,
                        canAddQuery: !widget.fromSubmit,
                      );
                      if (constraints.maxWidth < 1000) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [info, const SizedBox(height: 16), queries],
                        );
                      }
                      // Both cards the same height, as in the design.
                      return SizedBox(
                        height: 486,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 3, child: info),
                            const SizedBox(width: 16),
                            Expanded(flex: 2, child: queries),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _OrderBreakdownCard(rowsFuture: _breakdownFuture),
                  const SizedBox(height: 16),
                  FutureBuilder<FabricReviewDetails?>(
                    future: _detailsFuture,
                    builder: (context, detailsSnapshot) {
                      if (detailsSnapshot.connectionState != ConnectionState.done) {
                        return const SizedBox(
                          height: 180,
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (detailsSnapshot.hasError || detailsSnapshot.data == null) {
                        return const Text('Could not load Final Consumption details.');
                      }

                      final finalConsumption = widget.fromSubmit
                          ? detailsSnapshot.data!.finalConsumption
                          : const FabricFinalConsumption();
                      return LayoutBuilder(
                        builder: (context, constraints) {
                      final consumption = FinalConsumptionCard(
                        key: _consumptionKey,
                        decoration: _boxDecoration(),
                        submitted: widget.fromSubmit,
                        value: finalConsumption,
                      );
                      final documents = SupportingDocumentsCard(
                        key: _documentsKey,
                        decoration: _boxDecoration(),
                        api: _api,
                        itemId: widget.itemId,
                        submitted: widget.fromSubmit,
                      );
                      if (constraints.maxWidth < 1000) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            consumption,
                            const SizedBox(height: 16),
                            documents,
                          ],
                        );
                      }
                      return SizedBox(
                        height: 360,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 2, child: consumption),
                            const SizedBox(width: 16),
                            Expanded(flex: 3, child: documents),
                          ],
                        ),
                      );
                        },
                      );
                    },
                  ),
                  // Without the buttons, only the usual gap between cards.
                  SizedBox(height: widget.fromSubmit ? 16 : 48),
                  if (!widget.fromSubmit) ...[
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 16,
                      runSpacing: 12,
                      children: [
                        _AddQueryButton(
                          width: 148,
                          height: 46,
                          fontSize: 16,
                          onTap: () => _queriesKey.currentState?.openComposer(),
                        ),
                        _submitButton(),
                      ],
                    ),
                    const SizedBox(height: 48),
                  ],
                  _TaskHistoryCard(detailsFuture: _detailsFuture),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Title and breadcrumb on the left, notifications and chat on the right.
class _TopBar extends StatelessWidget {
  final String csNumber;


  final bool fromSubmit;

  const _TopBar({required this.csNumber, this.fromSubmit = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(
                title: 'Fabric Review Details',
                selectable: true,
              ),
              Breadcrumb(
                crumbs: [
                  'Dashboard',
                  'Fabric Review',
                  if (fromSubmit) 'Submit Details',
                  'Fabric Review Details',
                  // csNumber.isEmpty ? 'Details' : csNumber,
                ],
                routes: [
                  '/dev/dashboard',
                  '/dev/consumption-control/fabric-review',
                  if (fromSubmit)
                    '/dev/consumption-control/fabric-review/submit',
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        NotificationIconButton(onTap: () {}),
        const SizedBox(width: 10),
        ChatIconButton(onTap: () {}),
      ],
    );
  }
}

// ── Formatting ──────────────────────────────────────────────────────────

String _two(int v) => v.toString().padLeft(2, '0');

String _hourMinute(DateTime t, {bool padHour = false}) {
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final h = padHour ? _two(hour) : hour.toString();
  return '$h:${_two(t.minute)} ${t.hour >= 12 ? 'PM' : 'AM'}';
}

/// "11/01/2026, 12:22 PM", as the query rows show it.
String _queryTime(DateTime? t) => t == null
    ? '-'
    : '${_two(t.month)}/${_two(t.day)}/${t.year}, ${_hourMinute(t)}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "15 Oct 2026, 03:38 PM", as the Task history shows it.
String _historyTime(DateTime? t) => t == null
    ? ''
    : '${t.day} ${_months[t.month - 1]} ${t.year}, '
          '${_hourMinute(t, padHour: true)}';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

// ── Cards ───────────────────────────────────────────────────────────────

const _cardShadow = [
  BoxShadow(
    color: AppColors.timelineIconShadow,
    offset: Offset(0, 1),
    blurRadius: 4,
  ),
];

BoxDecoration _boxDecoration({bool border = false}) => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(8),
  border: border ? Border.all(color: AppColors.border) : null,
  boxShadow: border ? null : _cardShadow,
);

/// USN and CS Number, then the item's fields in two columns.
class _ItemInfoCard extends StatelessWidget {
  final String csNumber;
  final Future<FabricReviewDetails?> detailsFuture;

  const _ItemInfoCard({required this.csNumber, required this.detailsFuture});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _boxDecoration(),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSelectionArea(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  FutureBuilder<FabricReviewDetails?>(
                    future: detailsFuture,
                    builder: (context, snapshot) {
                      final usn = snapshot.data?.usn.trim() ?? '';
                      return Text(
                        'USN:  ${usn.isEmpty ? '-' : usn}  |  CS Number:',
                        style: AppTextStyles.statCardValueMedium.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    },
                  ),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ClickNotDrag(
                      // No record ID yet: add ?orderBookId= with the API.
                      onClick: () => context.go('/dev/cost-sheet/details'),
                      child: Text(
                        csNumber.isEmpty ? '-' : csNumber,
                        style: AppTextStyles.statCardValueMedium
                            .copyWith(fontWeight: FontWeight.w500)
                            .copyWith(
                              color: AppColors.primary,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.primary,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: _boxDecoration(border: true),
              child: FutureBuilder<FabricReviewDetails?>(
                future: detailsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return Text(
                      'Could not load item information: ${snapshot.error}',
                      style: AppTextStyles.selectionCardSubtitle,
                    );
                  }
                  final details = snapshot.data;
                  if (details == null || details.fields.isEmpty) {
                    return Text(
                      'No item information available.',
                      style: AppTextStyles.selectionCardSubtitle,
                    );
                  }

                  final leftFields = details.fields
                      .where((field) => field.side.toLowerCase() == 'left')
                      .toList();
                  final rightFields = details.fields
                      .where((field) => field.side.toLowerCase() == 'right')
                      .toList();
                  final left = _FieldColumn(fields: leftFields);
                  final right = _FieldColumn(fields: rightFields);
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 480) {
                        return Column(
                          children: [left, if (rightFields.isNotEmpty) right],
                        );
                      }
                      // 16 | divider | 16 between the two columns.
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: left),
                              const SizedBox(width: 33),
                              Expanded(child: right),
                            ],
                          ),
                          Positioned(
                            top: -3,
                            bottom: -3,
                            left: 0,
                            right: 0,
                            child: IgnorePointer(
                              child: Center(
                                child: SizedBox(
                                  width: 1,
                                  height: double.infinity,
                                  child: ColoredBox(color: AppColors.border),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldColumn extends StatelessWidget {
  final List<FabricReviewDetailsField> fields;

  const _FieldColumn({required this.fields});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < fields.length; i++)
          _FieldRow(field: fields[i], last: i == fields.length - 1),
      ],
    );
  }
}

/// Icon, label and value (or chips). The icon is the asset named after the
/// label, as in the USN status popup.
class _FieldRow extends StatelessWidget {
  final FabricReviewDetailsField field;
  final bool last;

  const _FieldRow({required this.field, required this.last});

  Widget _icon(String asset, {ImageErrorWidgetBuilder? errorBuilder}) =>
      Image.asset(asset, width: 20, height: 20, errorBuilder: errorBuilder);

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.dropdownBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: _icon(
              'assets/icons/${field.label}.png',
              errorBuilder: (_, _, _) => _icon('assets/icons/document.png'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            // One group per field: its label and value copy together.
            child: AppSelectionArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    field.label,
                    style: AppTextStyles.selectionCardSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  if (field.chips.isEmpty)
                    Text(
                      field.value.trim().isEmpty ? '-' : field.value,
                      style: AppTextStyles.selectionCardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final chip in field.chips) _Chip(label: chip),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;

  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.imagePlaceholder,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        label,
        style: AppTextStyles.statusPillText.copyWith(
          fontWeight: FontWeight.w500,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// "Queries with merchant": the Add query form and the line's query
/// history, one row per query, oldest first. Raised, answered and read
/// through the backend (GET/POST /fabric-reviews/:id/queries,
/// /item-queries/:id/answer and /read).
class _QueriesCard extends StatefulWidget {
  final FetchApi api;
  final int itemId;
  final Future<FabricReviewDetails?> detailsFuture;

  /// False hides the Add query button (opened from the submit page).
  final bool canAddQuery;

  const _QueriesCard({
    super.key,
    required this.api,
    required this.itemId,
    required this.detailsFuture,
    required this.canAddQuery,
  });

  @override
  State<_QueriesCard> createState() => _QueriesCardState();
}

class _QueriesCardState extends State<_QueriesCard> {
  List<FabricReviewQuery> _queries = const [];
  List<String> _titles = const [];
  int? _userId;
  bool _loading = true;
  String? _error;

  bool _composing = false;
  bool _submitting = false;
  String? _title;

  /// True while the "+" button has the title as free text instead of the
  /// dropdown of the line's fields.
  bool _customMode = false;
  final _customTitle = TextEditingController();
  final _description = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    // Typing enables Submit, as in the USN status popup.
    _customTitle.addListener(_refresh);
    _description.addListener(_refresh);
  }

  void _refresh() {
    if (_composing && mounted) setState(() {});
  }

  @override
  void dispose() {
    _customTitle.dispose();
    _description.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The title the composer would send: typed, or the one picked.
  String get _chosenTitle =>
      (_customMode ? _customTitle.text : _title ?? '').trim();

  bool get _canSubmit =>
      !_submitting && _chosenTitle.isNotEmpty && _description.text.trim().isNotEmpty;

  /// Brings the composer (below the queries) into view.
  void _showComposer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _load() async {
    if (widget.itemId <= 0) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.fetchFabricReviewQueries(widget.itemId),
        widget.detailsFuture.catchError((_) => null),
        AuthStorage.userId,
      ]);
      if (!mounted) return;
      final details = results[1] as FabricReviewDetails?;
      setState(() {
        _queries = results[0] as List<FabricReviewQuery>;
        _titles = details == null
            ? const []
            : (details.queryTitles.isNotEmpty
                  ? details.queryTitles
                  : [for (final f in details.fields) f.label]);
        _userId = results[2] as int?;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load queries: $error';
      });
    }
  }

  /// Opens the empty Add query form at the top of the card.
  void openComposer() {
    if (!widget.canAddQuery || widget.itemId <= 0) return;
    setState(() {
      _composing = true;
      _title = null;
      _customMode = false;
      _customTitle.clear();
      _description.clear();
    });
    _showComposer();
  }

  Future<void> _submit() async {
    final title = _chosenTitle;
    final description = _description.text.trim();
    if (title.isEmpty || description.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final created = await widget.api.createFabricReviewQuery(
        widget.itemId,
        title: title,
        description: description,
      );
      if (!mounted) return;
      setState(() {
        _queries = [..._queries, created];
        _composing = false;
        _submitting = false;
      });
      _snack(context, 'Query sent to the merchandiser.');
      _showComposer();
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _snack(context, 'Could not submit query: $error');
    }
  }

  void _replace(FabricReviewQuery updated) {
    setState(() {
      _queries = [for (final q in _queries) q.id == updated.id ? updated : q];
    });
  }

  Future<bool> _answer(FabricReviewQuery query, String answer) async {
    try {
      _replace(
        await widget.api.answerFabricReviewQuery(query.id, answer: answer),
      );
      if (mounted) _snack(context, 'Answer sent.');
      return true;
    } catch (error) {
      if (mounted) _snack(context, 'Could not send answer: $error');
      return false;
    }
  }

  /// Opening an answered query clears its unread dot (the server ignores
  /// it when the one opening it is the one who answered).
  Future<void> _opened(FabricReviewQuery query) async {
    if (!query.hasUnread || query.answeredById == _userId) return;
    try {
      _replace(await widget.api.markFabricReviewQueryRead(query.id));
    } catch (_) {
      // The dot stays; nothing else depends on it.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _boxDecoration(),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Queries with merchant',
                    style: AppTextStyles.statCardValueMedium.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                if (widget.canAddQuery && widget.itemId > 0)
                  _AddQueryButton(onTap: openComposer),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _error!,
                        style: AppTextStyles.selectionCardSubtitle,
                      ),
                    ),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              )
            else if (_queries.isEmpty && !_composing)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  'No queries yet.',
                  style: AppTextStyles.selectionCardSubtitle,
                ),
              )
            else
              for (var i = 0; i < _queries.length; i++) ...[
                SizedBox(height: i == 0 ? 16 : 8),
                _QueryRow(
                  key: ValueKey(_queries[i].id),
                  number: i + 1,
                  query: _queries[i],
                  // Anyone but the asker may answer: the sheet's
                  // merchandiser opening this page.
                  canAnswer:
                      !_queries[i].answered &&
                      !_queries[i].confirmed &&
                      _userId != null &&
                      _queries[i].askedById != _userId,
                  onOpened: () => _opened(_queries[i]),
                  onAnswer: (text) => _answer(_queries[i], text),
                ),
              ],
            // The query being written sits below the ones already asked,
            // numbered after them, as in the USN status popup.
            if (_composing && !_loading) ...[
              SizedBox(height: _queries.isEmpty ? 16 : 8),
              _QueryComposer(
                number: _queries.length + 1,
                titles: _titles,
                title: _title,
                customMode: _customMode,
                customTitle: _customTitle,
                description: _description,
                submitting: _submitting,
                canSubmit: _canSubmit,
                onTitleChanged: (value) => setState(() {
                  _title = value;
                  _customMode = false;
                }),
                onToggleCustom: () => setState(() {
                  _customMode = !_customMode;
                  if (_customMode) _title = null;
                }),
                onCancel: () => setState(() => _composing = false),
                onSubmit: _submit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A dashed-outline area with a heading: "Your Query Area" or "Merchandiser
/// Answer Area" (the same panel as the USN status popup's query card).
class _QueryArea extends StatelessWidget {
  final String heading;
  final Widget child;

  const _QueryArea({required this.heading, required this.child});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DashedOutline(color: Color(0xFFBFBFBF), radius: 6),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              heading,
              style: AppTextStyles.selectionCardTitle.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// The dashed outline around a query panel.
class _DashedOutline extends CustomPainter {
  static const _dash = 4.0;
  static const _gap = 3.0;

  final Color color;
  final double radius;

  const _DashedOutline({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in outline.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = (start + _dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(start, end), paint);
        start = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) =>
      old.color != color || old.radius != radius;
}

/// Two areas side by side, stacked when the card is narrow.
class _QueryAreas extends StatelessWidget {
  final Widget query;
  final Widget answer;

  const _QueryAreas({required this.query, required this.answer});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [query, const SizedBox(height: 10), answer],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: query),
              const SizedBox(width: 12),
              Expanded(child: answer),
            ],
          ),
        );
      },
    );
  }
}

InputDecoration _inputDecoration(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: AppTextStyles.selectionCardSubtitle,
  isDense: true,
  filled: true,
  fillColor: AppColors.surface,
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(4),
    borderSide: const BorderSide(color: AppColors.inputFieldBorder),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(4),
    borderSide: const BorderSide(color: AppColors.inputFieldBorder),
  ),
);

Widget _label(String text) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: Text(text, style: AppTextStyles.selectionCardSubtitle),
);

Widget _readonly(String text) => Container(
  width: double.infinity,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  decoration: BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(4),
    border: Border.all(color: AppColors.inputFieldBorder),
  ),
  child: Text(
    text.trim().isEmpty ? '-' : text,
    style: AppTextStyles.selectionCardTitle,
  ),
);

Widget _noInformation() => Padding(
  padding: const EdgeInsets.symmetric(vertical: 32),
  child: Center(
    child: Text(
      'No information here...',
      style: AppTextStyles.selectionCardSubtitle,
    ),
  ),
);

/// The Add query form, as in the USN status popup: "Q n.", then Title (a
/// searchable dropdown of the line's fields, or free text via the "+"
/// button) and Description on the left, the empty answer area on the right,
/// Submit underneath (greyed until a title and a description are given).
class _QueryComposer extends StatelessWidget {
  final int number;
  final List<String> titles;
  final String? title;
  final bool customMode;
  final TextEditingController customTitle;
  final TextEditingController description;
  final bool submitting;
  final bool canSubmit;
  final ValueChanged<String?> onTitleChanged;
  final VoidCallback onToggleCustom;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  const _QueryComposer({
    required this.number,
    required this.titles,
    required this.title,
    required this.customMode,
    required this.customTitle,
    required this.description,
    required this.submitting,
    required this.canSubmit,
    required this.onTitleChanged,
    required this.onToggleCustom,
    required this.onCancel,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.inputFieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Q $number.',
              style: AppTextStyles.selectionCardTitle.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _QueryAreas(
            query: _QueryArea(
              heading: 'Your Query Area',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _label('Title'),
                  Row(
                    children: [
                      Expanded(
                        child: customMode
                            ? TextField(
                                controller: customTitle,
                                maxLength: 150,
                                enabled: !submitting,
                                style: AppTextStyles.selectionCardTitle,
                                decoration: _inputDecoration(
                                  'Enter a custom comment title',
                                ).copyWith(counterText: ''),
                              )
                            : FilterDropdownWidget(
                                label: title ?? 'Select a query name',
                                options: titles,
                                onSelected: onTitleChanged,
                                searchable: true,
                                forceOpenBelow: true,
                                menuListMaxHeight: 220,
                                width: null,
                                height: 40,
                                borderRadius: 4,
                                backgroundColor: AppColors.surface,
                                borderColor: AppColors.inputFieldBorder,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                labelStyle: title == null
                                    ? AppTextStyles.selectionCardSubtitle
                                    : AppTextStyles.selectionCardTitle,
                                optionStyle: AppTextStyles.selectionCardTitle,
                                optionHeight: 34,
                              ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: customMode
                            ? 'Choose a field of this line'
                            : 'Add a custom comment',
                        child: InkWell(
                          onTap: submitting ? null : onToggleCustom,
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              border: Border.all(
                                color: AppColors.inputFieldBorder,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Icon(
                              customMode ? Icons.list : Icons.add,
                              size: 20,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _label('Description'),
                  TextField(
                    controller: description,
                    enabled: !submitting,
                    minLines: 4,
                    maxLines: 6,
                    style: AppTextStyles.selectionCardTitle,
                    decoration: _inputDecoration(
                      'Add query description here...',
                    ),
                  ),
                ],
              ),
            ),
            answer: _QueryArea(
              heading: 'Merchandiser Answer Area',
              child: _noInformation(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: submitting ? null : onCancel,
                child: const Text('Cancel'),
              ),
              Opacity(
                opacity: canSubmit ? 1 : 0.5,
                child: PrimaryButton(
                  label: submitting ? 'Submitting...' : 'Submit',
                  icon: Icons.check,
                  iconLeading: true,
                  backgroundColor: AppColors.statusGoodText,
                  width: 108,
                  height: 36,
                  borderRadius: 4,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  iconSize: 16,
                  onPressed: canSubmit ? onSubmit : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One query of the history, which opens to show the question and the
/// merchandiser's answer (or, for the merchandiser, a box to answer it).
class _QueryRow extends StatefulWidget {
  final int number;
  final FabricReviewQuery query;
  final bool canAnswer;
  final VoidCallback onOpened;
  final Future<bool> Function(String answer) onAnswer;

  const _QueryRow({
    super.key,
    required this.number,
    required this.query,
    required this.canAnswer,
    required this.onOpened,
    required this.onAnswer,
  });

  @override
  State<_QueryRow> createState() => _QueryRowState();
}

class _QueryRowState extends State<_QueryRow> {
  bool _open = false;
  bool _sending = false;
  final _reply = TextEditingController();

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (_open) widget.onOpened();
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty) {
      _snack(context, 'Please write an answer.');
      return;
    }
    setState(() => _sending = true);
    final ok = await widget.onAnswer(text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) _reply.clear();
  }

  Widget _answerArea() {
    final q = widget.query;
    if (q.answered) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _label('Answer'),
          _readonly(q.answer),
          if (q.attachmentName.isNotEmpty) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: q.attachmentUrl.isEmpty
                  ? null
                  : () => saveHostedFile(context, q.attachmentUrl),
              child: Row(
                children: [
                  const Icon(Icons.attach_file, size: 16),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      q.attachmentName,
                      style: AppTextStyles.selectionCardSubtitle.copyWith(
                        color: q.attachmentUrl.isEmpty
                            ? null
                            : AppColors.primary,
                        decoration: q.attachmentUrl.isEmpty
                            ? null
                            : TextDecoration.underline,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${q.answeredByName.isEmpty ? 'Merchandiser' : q.answeredByName}'
            '  ·  ${_queryTime(q.answeredAt)}',
            style: AppTextStyles.selectionCardSubtitle,
          ),
        ],
      );
    }
    if (!widget.canAnswer) return _noInformation();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _reply,
          enabled: !_sending,
          minLines: 3,
          maxLines: 5,
          style: AppTextStyles.selectionCardTitle,
          decoration: _inputDecoration('Write your answer here...'),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: PrimaryButton(
            label: _sending ? 'Sending...' : 'Send',
            icon: Icons.send,
            iconLeading: true,
            backgroundColor: AppColors.statusGoodText,
            width: 96,
            height: 34,
            borderRadius: 4,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            fontSize: 13,
            fontWeight: FontWeight.w500,
            iconSize: 14,
            onPressed: _sending ? null : _send,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.inputFieldBorder),
        boxShadow: _cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            // A click opens the row; a drag still selects the text.
            child: ClickNotDrag(
              onClick: _toggle,
              // 44 + the 1px border above and below = 46.
              child: Container(
                height: 44,
                color: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 15),
                child: Row(
                  children: [
                    Expanded(
                      child: AppSelectionArea(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Q ${widget.number}.  ${q.title}',
                                style: AppTextStyles.selectionCardTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // An answer not read yet: the dot sits raised,
                            // beside the title's top.
                            if (q.hasUnread)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(
                                  left: 4,
                                  bottom: 12,
                                ),
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                _queryTime(q.askedAt),
                                style: AppTextStyles.selectionCardSubtitle
                                    .copyWith(color: AppColors.textBody),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      q.confirmed
                          ? 'Closed'
                          : (q.answered ? 'Answered' : 'Waiting'),
                      style: AppTextStyles.selectionCardSubtitle.copyWith(
                        color: q.answered
                            ? AppColors.statusGoodText
                            : AppColors.textBody,
                      ),
                    ),
                    Icon(
                      _open ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                      size: 24,
                      color: Colors.black,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: AppSelectionArea(
                child: _QueryAreas(
                  query: _QueryArea(
                    heading: 'Your Query Area',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _label('Title'),
                        _readonly(q.title),
                        const SizedBox(height: 10),
                        _label('Description'),
                        _readonly(q.description),
                        const SizedBox(height: 8),
                        Text(
                          '${q.askedByName.isEmpty ? '-' : q.askedByName}'
                          '  ·  ${_queryTime(q.askedAt)}',
                          style: AppTextStyles.selectionCardSubtitle,
                        ),
                      ],
                    ),
                  ),
                  answer: _QueryArea(
                    heading: 'Merchandiser Answer Area',
                    child: _answerArea(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The same "Add query" button as the USN status popup's footer.
class _AddQueryButton extends StatelessWidget {
  final VoidCallback onTap;
  final double? width;
  final double height;
  final double fontSize;

  const _AddQueryButton({
    required this.onTap,
    this.width,
    this.height = 38,
    this.fontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: width,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: width == null ? 16 : 8),
        decoration: BoxDecoration(
          color: AppColors.buttonBg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add, size: 16, color: Colors.white),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'Add query',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.buttonPrimary.copyWith(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Order Breakdown ─────────────────────────────────────────────────────

String _grouped(int value) =>
    value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// Quantities by colour and size, on the shared [ForecastTableWidget].
class _OrderBreakdownCard extends StatelessWidget {
  final Future<List<FabricReviewOrderBreakdownRow>> rowsFuture;

  const _OrderBreakdownCard({required this.rowsFuture});

  static const _slFlex = 1;
  static const _flex = 4;

  /// Narrower than this the table scrolls sideways.
  static const _minTableWidth = 720.0;

  /// Left inset of every header label and cell.
  static const _inset = 16.0;

  Widget _cell(String text) => Builder(
    builder: (context) {
      // On laptops the shared table pads each cell by 4 itself.
      final own = Responsive.getDeviceType(context) == DeviceType.laptop
          ? _inset - 4
          : _inset;
      return Container(
        width: double.infinity,
        padding: EdgeInsets.only(left: own),
        child: Text(
          text,
          style: AppTextStyles.tableData,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _boxDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Order Breakdown',
            style: AppTextStyles.statCardValueMedium.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<FabricReviewOrderBreakdownRow>>(
            future: rowsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Text(
                  'Could not load order breakdown: ${snapshot.error}',
                  style: AppTextStyles.selectionCardSubtitle,
                );
              }
              final data = snapshot.data ?? const [];
              if (data.isEmpty) {
                return Text(
                  'No order breakdown available.',
                  style: AppTextStyles.selectionCardSubtitle,
                );
              }
              return _buildTable(context, data);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTable(
    BuildContext context,
    List<FabricReviewOrderBreakdownRow> data,
  ) {
    final sizes = <String>[];
    for (final row in data) {
      for (final size in row.quantitiesBySize.keys) {
        if (!sizes.contains(size)) sizes.add(size);
      }
    }
    final labels = ['SL', 'Color', ...sizes, 'Total'];
    final totalShare = _flex / (_slFlex + _flex * (labels.length - 1));
    final rows = <List<Widget>>[
      for (var i = 0; i < data.length; i++)
        [
          _cell('${i + 1}'.padLeft(2, '0')),
          _cell(data[i].colour),
          for (final size in sizes)
            _cell(_grouped(data[i].quantitiesBySize[size] ?? 0)),
          _cell(_grouped(data[i].total)),
        ],
      [
        _cell(''),
        _cell('Grand Total'),
        for (final size in sizes)
          _cell(
            _grouped(
              data.fold<int>(
                0,
                (sum, row) => sum + (row.quantitiesBySize[size] ?? 0),
              ),
            ),
          ),
        _cell(_grouped(data.fold<int>(0, (sum, row) => sum + row.total))),
      ],
    ];
    final table = ForecastTableWidget(
      enableTextSelection: true,
      selectableHeader: false,
      expandToAvailableWidth: true,
      headerTextStyle: AppTextStyles.tableData,
      headerHeight: 44,
      dataRowHeight: 44,
      dataCellPadding: EdgeInsets.zero,
      columns: [
        for (var i = 0; i < labels.length; i++)
          ForecastTableColumn(label: '', flex: i == 0 ? _slFlex : _flex),
      ],
      rows: rows,
      rowBackgrounds: [
        for (var i = 0; i < data.length; i++) null,
        AppColors.dropdownBg,
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < _minTableWidth
            ? _minTableWidth
            : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Stack(
              children: [
                table,
                Positioned(
                  top: 1,
                  left: 1,
                  right: 1,
                  height: 43,
                  child: Row(
                    children: [
                      for (var i = 0; i < labels.length; i++)
                        Expanded(
                          flex: i == 0 ? _slFlex : _flex,
                          child: Padding(
                            padding: const EdgeInsets.only(left: _inset + 1),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                labels[i],
                                style: AppTextStyles.tableData,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerRight,
                      widthFactor: totalShare,
                      child: const ColoredBox(color: Color(0x08000000)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── Task history ────────────────────────────────────────────────────────

/// The shared [CostingActivityTimeline] with the line's Task history from
/// GET /fabric-reviews/:id: task created (CEO approval), assigned to the
/// buyer's CAD users, reviewed by (the CAD user who submitted).
class _TaskHistoryCard extends StatelessWidget {
  final Future<FabricReviewDetails?> detailsFuture;

  const _TaskHistoryCard({required this.detailsFuture});

  static const _icons = {
    'created': 'assets/icons/created.png',
    'assigned': 'assets/icons/submitted.png',
    'reviewed': 'assets/icons/audited.png',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _boxDecoration(),
      child: FutureBuilder<FabricReviewDetails?>(
        future: detailsFuture,
        builder: (context, snapshot) {
          final history = snapshot.data?.history ?? const [];
          if (history.isEmpty) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Task history',
                  style: AppTextStyles.statCardValueMedium.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                if (snapshot.connectionState != ConnectionState.done)
                  const Center(child: CircularProgressIndicator())
                else
                  Text(
                    snapshot.hasError
                        ? 'Could not load the task history.'
                        : 'No task history yet.',
                    style: AppTextStyles.selectionCardSubtitle,
                  ),
              ],
            );
          }
          return CostingActivityTimeline(
            title: 'Task history',
            endConnectorWidth: 60,
            centerLabels: true,
            completedThrough: snapshot.data!.completedThrough,
            steps: [
              for (final step in history)
                CostingActivityStep(
                  iconAsset: _icons[step.key] ?? 'assets/icons/created.png',
                  label: step.label,
                  name: step.name.isEmpty ? '-' : step.name,
                  timestamp: step.done ? _historyTime(step.at) : 'Pending',
                ),
            ],
          );
        },
      ),
    );
  }
}
