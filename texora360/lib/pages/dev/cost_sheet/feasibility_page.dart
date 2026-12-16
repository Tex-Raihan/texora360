import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/calculations/feasibility_calculation.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/efficiency/efficiency_other.dart';
import 'package:texora360/model/efficiency/efficiency_req_model.dart';
import 'package:texora360/models/assemble_efficiency_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/learning_efficiency_table_widget.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/production_costing_table_widget.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../theme/app_colors.dart';

const List<String> _feasibilityTabs = [
  'Cost Sheet',
  'Order Breakdown',
  'Feasibility',
  'T&A',
  'Trim Card',
];

class FeasibilityPage extends StatefulWidget {
  final int? orderBookId;
  final FetchApi? fetchApi;

  const FeasibilityPage({super.key, this.orderBookId, this.fetchApi});

  @override
  State<FeasibilityPage> createState() => _FeasibilityPageState();
}

class _FeasibilityPageState extends State<FeasibilityPage> {
  late final FetchApi _api = widget.fetchApi ?? FetchApi();

  OrderCostSheet? _data;
  List<EfficiencyReqModel> _efficiencies = const [];
  EfficiencyOther _efficiencyOther = const EfficiencyOther();
  FeasibilityReport? _report;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FeasibilityPage oldWidget) {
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
      final results = await Future.wait([
        _api.fetchOrderCostSheet(id),
        _api.fetchEfficiencies(),
        _api.fetchEfficiencyOther(),
      ]);
      if (!mounted) return;
      _data = results[0] as OrderCostSheet;
      _efficiencies = results[1] as List<EfficiencyReqModel>;
      _efficiencyOther = results[2] as EfficiencyOther;
      _recalculate();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _recalculate() {
    final data = _data;
    if (data == null || _efficiencies.isEmpty) {
      setState(() => _report = null);
      return;
    }
    setState(() {
      _report = FeasibilityReport.calculate(
        input: FeasibilityInput.fromOrderCostSheet(data),
        efficiencies: _efficiencies,
        changes: _efficiencyOther.isEmpty ? const [] : [_efficiencyOther],
      );
    });
  }

  String _withOrderId(String path) {
    final id = widget.orderBookId;
    return id == null ? path : '$path?orderBookId=$id';
  }

  List<AssembleEfficiencyRow> get _assembleRows => [
    for (final e in _efficiencies)
      AssembleEfficiencyRow(
        minSmv: e.minSMV,
        maxSmv: e.maxSMV,
        dayPercentages: e.dailyValues,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isLaptop ? 12 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(
                onAction: (_) {},
                isLaptop: isLaptop,
                styleNumber: _data?.orderBook.styleNum ?? '',
                onTabTap: (tab) {
                  if (tab == 'Cost Sheet') {
                    context.go(_withOrderId('/dev/cost-sheet/details'));
                  } else if (tab == 'Order Breakdown') {
                    context.go(_withOrderId('/dev/cost-sheet/order-breakdown'));
                  } else if (tab == 'T&A') {
                    context.go(_withOrderId('/dev/cost-sheet/tna'));
                  } else if (tab == 'Trim Card') {
                    context.go(_withOrderId('/dev/cost-sheet/trim-card'));
                  }
                },
                onAddMore: () {},
              ),
              SizedBox(height: isLaptop ? 12 : 20),
              Expanded(child: _body(isLaptop)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(bool isLaptop) {
    if (widget.orderBookId == null) {
      return const _Message(
        'Open the Feasibility report from a cost sheet to see its calculation.',
      );
    }
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _Message(
        'Could not load feasibility data.\n$_error',
        actionLabel: 'Retry',
        onAction: _load,
      );
    }
    if (_efficiencies.isEmpty) {
      return _Message(
        'No efficiency rows yet. Add the SMV-wise day 1–10 efficiencies on the Efficiency page.',
        actionLabel: 'Open Efficiency',
        onAction: () => context.go('/dev/efficiency'),
      );
    }
    final report = _report;
    if (report == null) return const SizedBox.shrink();

    final gap = SizedBox(height: isLaptop ? 12 : 20);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_efficiencyOther.isEmpty)
            _Notice(
              'Dollar rate, production cost and working time are not set — '
              'cost figures below use 0. Add them under Efficiency → Other Data.',
              actionLabel: 'Open Efficiency',
              onAction: () => context.go('/dev/efficiency'),
            ),
          if (!report.hasMatchingEfficiency)
            _Notice(
              'No efficiency row covers SMV ${report.reqSmv.toStringAsFixed(2)} — '
              'add a matching Assemble Range on the Efficiency page.',
              actionLabel: 'Open Efficiency',
              onAction: () => context.go('/dev/efficiency'),
            ),
          ProductionCostingTableWidget(   //table 1
            rows: report.productionCostingRows(),
            compact: isLaptop,
          ),
          gap,
          LearningEfficiencyTableWidget( //table 2
            rows: report.learningEfficiencyRows(),
            totalRow: report.learningEfficiencyTotal(),
            assembleEfficiencyRows: _assembleRows,
            compact: isLaptop,
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _Notice(
    this.message, {
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.statusCriticalBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            size: 16,
            color: AppColors.statusCriticalText,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableOverflowText(
              message,
              style: AppTextStyles.tableData.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Message(this.message, {this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableOverflowText(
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
    );
  }
}

class _TopBar extends StatelessWidget {
  final ValueChanged<String> onAction;
  final bool isLaptop;
  final String styleNumber;

  const _TopBar({
    required this.onAction,
    required this.onTabTap,
    required this.onAddMore,
    required this.isLaptop,
    required this.styleNumber,
  });
  final ValueChanged<String> onTabTap;
  final VoidCallback onAddMore;

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        isLaptop
            ? SelectableOverflowText(
                'Feasibility Report',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              )
            : const HeaderTitle(title: 'Feasibility Report', selectable: true),
        SizedBox(height: isLaptop ? 2 : 4),
        Breadcrumb(
          crumbs: [
            'Dashboard',
            'All Cost Sheet',
            'Cost details',
            if (styleNumber.isNotEmpty) styleNumber,
            'Feasibility',
          ],
          routes: [
            '/dev/dashboard',
            '/dev/cost-sheet',
            '/dev/cost-sheet/details',
            if (styleNumber.isNotEmpty) '/dev/cost-sheet/details',
          ],
        ),
      ],
    );

    final buttons = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final tab in _feasibilityTabs)
          if (tab == 'Feasibility')
            PrimaryButton(
              label: tab,
              backgroundColor: AppColors.primary,
              height: isLaptop ? 32 : 46,
              borderRadius: isLaptop ? 4 : 6,
              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              fontSize: isLaptop ? 12 : 16,
              onPressed: () {},
            )
          else
            SecondaryButton(
              label: tab,
              height: isLaptop ? 32 : 46,
              borderRadius: isLaptop ? 4 : 6,
              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              fontSize: isLaptop ? 12 : 16,
              onPressed: () => onTabTap(tab),
            ),

        SecondaryButton(
          label: 'Print',
          icon: Icons.print_outlined,
          iconSize: isLaptop ? 12 : 16,
          height: isLaptop ? 32 : 46,
          borderRadius: isLaptop ? 4 : 6,
          padding: isLaptop
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          fontSize: isLaptop ? 12 : 16,
          onPressed: () => onTabTap('Print'),
        ),
        SecondaryButton(
          label: 'learning efficiency curve',
          height: isLaptop ? 32 : 46,
          borderRadius: isLaptop ? 4 : 6,
          padding: isLaptop
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          fontSize: isLaptop ? 12 : 16,
          onPressed: () => onAction('learning efficiency curve'),
        ),
        NotificationIconButton(onTap: () => onTabTap('Notifications')),
        ChatIconButton(onTap: () => onTabTap('Chat')),
      ],
    );

    // On mobile, the title (with its 5-crumb breadcrumb) has no room to sit
    // beside the button row without overflowing — stack them instead, and
    // let the buttons wrap onto multiple lines rather than being squeezed
    // into one via FittedBox (which would render them illegibly small).
    if (Responsive.isMobile(context) || Responsive.isTablet(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, const SizedBox(height: 12), buttons],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        SizedBox(width: isLaptop ? 10 : 16),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: buttons),
        ),
      ],
    );
  }
}
