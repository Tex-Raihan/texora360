import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../calculations/tna_calculation.dart';
import '../../../models/order_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/assign_users_widget.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/collapsible_card_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';

const List<ForecastTableColumn> _tnaColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Items Name', flex: 18, minWidth: 130),
  ForecastTableColumn(label: 'UM', flex: 7, minWidth: 55),
  ForecastTableColumn(label: 'Planned Date', flex: 11, minWidth: 100),
  ForecastTableColumn(label: 'Actual Date', flex: 11, minWidth: 100),
  ForecastTableColumn(label: 'Required Qty', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Pending Qty', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Status', flex: 11, minWidth: 90),
  ForecastTableColumn(label: 'Timeline Status', flex: 12, minWidth: 100),
  ForecastTableColumn(label: 'Risk', flex: 8, minWidth: 70),
];

Widget _cellText(String value) => Text(
  value,
  textAlign: TextAlign.center,
  style: AppTextStyles.forecastTableCell,
);

Widget _cellLink(String value) => Text(
  value,
  textAlign: TextAlign.center,
  style: AppTextStyles.forecastTableCell.copyWith(
    color: AppColors.primary,
    fontWeight: FontWeight.w600,
  ),
);

/// Planned Date renders in a bordered box (an editable-looking field) while
/// Actual Date stays plain text — matching the source design's distinction
/// between a still-adjustable plan date and a fixed historical actual date.
Widget _plannedDateCell(String value) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(6),
    border: Border.all(color: AppColors.border),
  ),
  child: Text(
    value,
    textAlign: TextAlign.center,
    style: AppTextStyles.forecastTableCell,
  ),
);

Widget _pill(String label, Color bgColor, Color textColor) => Container(
  padding: const EdgeInsets.all(6),
  decoration: BoxDecoration(
    color: bgColor,
    borderRadius: BorderRadius.circular(4),
  ),
  child: Text(
    label,
    style: AppTextStyles.badgeText.copyWith(
      color: textColor,
      fontWeight: FontWeight.w500,
    ),
  ),
);

/// An item's saved status (models.Item.Status, e.g. "pending").
Widget _statusPill(String status) {
  final label = status.trim();
  final (bg, text) = switch (label.toLowerCase()) {
    'approved' => (AppColors.statusApprovedBg, AppColors.statusApprovedText),
    'submitted' ||
    'received' => (AppColors.statusGoodBg, AppColors.statusGoodText),
    'rejected' ||
    'sendback' ||
    'send back' => (AppColors.statusAtRiskBg, AppColors.statusAtRiskText),
    _ => (AppColors.statusInDiscussionBg, AppColors.statusInDiscussionText),
  };
  return _pill(label[0].toUpperCase() + label.substring(1), bg, text);
}

String _orDash(String value) => value.trim().isEmpty ? '-' : value.trim();

Widget _dashCell() => _cellText('-');

/// Required Qty, then Pending Qty — nothing received yet, so the whole
/// requirement is still pending.
List<Widget> _qtyCells(double? requiredQty) => requiredQty == null
    ? [_dashCell(), _dashCell()]
    : [
        _cellText(formatTnaQty(requiredQty)),
        _cellText(formatTnaQty(requiredQty)),
      ];

List<Widget> _tnaItemCells(TnaLine row) => [
  row.usn.trim().isEmpty ? _dashCell() : _cellLink(row.usn.trim()),
  _cellText(_orDash(row.label)),
  _cellText(_orDash(row.unit)),
  _plannedDateCell(formatTnaDate(row.plannedDate)),
  _dashCell(),
  ..._qtyCells(row.requiredQty),
  row.status.trim().isEmpty
      ? _dashCell()
      : Center(child: _statusPill(row.status)),
  _dashCell(),
  switch (row.risk) {
    null => _dashCell(),
    final risk => Text(
      risk.label,
      textAlign: TextAlign.center,
      style: AppTextStyles.forecastTableCell.copyWith(
        color: risk.textColor,
        fontWeight: FontWeight.w600,
      ),
    ),
  },
];

class CostSheetTnaPage extends StatefulWidget {
  final int? orderBookId;
  final FetchApi? fetchApi;

  const CostSheetTnaPage({super.key, this.orderBookId, this.fetchApi});

  @override
  State<CostSheetTnaPage> createState() => _CostSheetTnaPageState();
}

class _CostSheetTnaPageState extends State<CostSheetTnaPage> {
  late final FetchApi _api = widget.fetchApi ?? FetchApi();

  TnaReport? _report;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CostSheetTnaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderBookId != widget.orderBookId) _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.orderBookId;
    if (id == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await TnaReport.load(_api, id);
      if (!mounted) return;
      setState(() => _report = report);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final data = _report?.data;
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  orderBookId: widget.orderBookId,
                  costSheetNo: _orDash(
                    data?.costSheet?.orderNo.trim().isNotEmpty == true
                        ? data!.costSheet!.orderNo
                        : data?.orderBook.styleNum ?? '',
                  ),
                  onAction: (label) =>
                      _toast(context, '$label is not wired up yet'),
                ),
                const SizedBox(height: 20),
                ..._body(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    if (widget.orderBookId == null) {
      return const [
        _Message(
          'Open T&A from a cost sheet to see its items. '
          'Each cost sheet has its own T&A.',
        ),
      ];
    }
    if (_loading && _report == null) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 80),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) {
      return [
        _Message(
          'Could not load T&A data.\n$_error',
          actionLabel: 'Retry',
          onAction: _load,
        ),
      ];
    }
    final report = _report;
    if (report == null) return const [];
    return [
      _StatCardsRow(
        stats: report.stats,
        imageUrl: report.data.orderBook.styleImages.firstOrNull,
      ),
      const SizedBox(height: 16),
      for (final group in report.sections) ...[
        CollapsibleCard(
          title: '${group.label}:',
          extraAction: const FeedbackDotIcon(),
          child: group.lines.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    group.label == tnaSampleLabel
                        ? 'No samples or Materials List items for this '
                              'cost sheet.'
                        : 'No ${group.label} items on this cost sheet.',
                    style: AppTextStyles.subText,
                  ),
                )
              : ForecastTableWidget(
                  columns: _tnaColumns,
                  rows: group.lines.map(_tnaItemCells).toList(),
                  // Square, edge-to-edge like the Cost Details tables.
                  showLeftBorder: false,
                  showRightBorder: false,
                  borderRadius: 0,
                ),
        ),
        const SizedBox(height: 16),
      ],
      Center(
        child: PrimaryButton(
          label: 'T&A Submit',
          onPressed: () => _toast(context, 'T&A submitted'),
        ),
      ),
      const SizedBox(height: 8),
    ];
  }
}

class _Message extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Message(this.message, {this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.subText,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 12),
              PrimaryButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCardsRow extends StatelessWidget {
  final List<(String, String)> stats;

  final String? imageUrl;

  const _StatCardsRow({required this.stats, this.imageUrl});

  static const double _spacing = 16;
  static const double _imageCardHeight = 100;

  List<StatCardWidget> get _statCards => [
    for (final (label, value) in stats)
      StatCardWidget(label: label, value: value),
  ];

  @override
  Widget build(BuildContext context) {
    final statCards = _statCards;
    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet => 3,
      DeviceType.laptop || DeviceType.desktop => statCards.length + 1,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - _spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          children: [
            for (final card in statCards)
              SizedBox(width: itemWidth, child: card),
            SizedBox(
              width: itemWidth,
              height: _imageCardHeight,
              // The cost sheet's style image, as on Cost Details.
              child: ProductImageCard(imageUrl: imageUrl),
            ),
          ],
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  final int? orderBookId;
  final String costSheetNo;
  final ValueChanged<String> onAction;

  const _TopBar({
    required this.orderBookId,
    required this.costSheetNo,
    required this.onAction,
  });

  String _withOrderId(String path) =>
      orderBookId == null ? path : '$path?orderBookId=$orderBookId';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'T&A'),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: [
                  'Dashboard',
                  'All Cost Sheet',
                  'Cost details',
                  costSheetNo,
                  'T&A',
                ],
                routes: [
                  '/dev/dashboard',
                  '/dev/cost-sheet',
                  _withOrderId('/dev/cost-sheet/details'),
                  _withOrderId('/dev/cost-sheet/details'),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tab in [
                'Cost Sheet',
                'Order Breakdown',
                'Feasibility',
                'T&A',
                'Trim Card',
              ])
                if (tab == 'T&A')
                  PrimaryButton(
                    label: tab,
                    backgroundColor: AppColors.primary,
                    onPressed: () {},
                  )
                else
                  SecondaryButton(
                    label: tab,
                    onPressed: switch (tab) {
                      'Cost Sheet' => () => context.go(
                        _withOrderId('/dev/cost-sheet/details'),
                      ),
                      'Order Breakdown' => () => context.go(
                        _withOrderId('/dev/cost-sheet/order-breakdown'),
                      ),
                      'Feasibility' => () => context.go(
                        _withOrderId('/dev/cost-sheet/feasibility'),
                      ),
                      'Trim Card' => () => context.go(
                        _withOrderId('/dev/cost-sheet/trim-card'),
                      ),
                      _ => () => onAction(tab),
                    },
                  ),
              SecondaryButton(
                label: 'Assign To',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const AssignUsersDialog(),
                ),
              ),
              SecondaryButton(
                label: 'Export',
                icon: Icons.file_download_outlined,
                onPressed: () => onAction('Export'),
              ),
              SecondaryButton(
                label: 'Print',
                icon: Icons.print_outlined,
                onPressed: () => onAction('Print'),
              ),
              NotificationIconButton(onTap: () => onAction('Notifications')),
              ChatIconButton(onTap: () => onAction('Chat')),
            ],
          ),
        ],
      ),
    );
  }
}
