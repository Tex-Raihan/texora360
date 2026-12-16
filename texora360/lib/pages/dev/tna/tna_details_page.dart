import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../calculations/tna_calculation.dart';
import '../../../models/tna_row_model.dart';
import '../../../services/fetchapi.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';

class TnaDetailsPage extends StatefulWidget {
  final int? orderBookId;
  final FetchApi? fetchApi;

  const TnaDetailsPage({super.key, this.orderBookId, this.fetchApi});

  @override
  State<TnaDetailsPage> createState() => _TnaDetailsPageState();
}

class _TnaDetailsPageState extends State<TnaDetailsPage> {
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
  void didUpdateWidget(TnaDetailsPage oldWidget) {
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

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(),
                const SizedBox(height: 20),
                ..._body(),
                // const SizedBox(height: 24),
                // const _StatusDetailsSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    if (widget.orderBookId == null) {
      return const [_Message('Open a T&A from the T&A list to see its items.')];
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
    final groups = [
      for (final section in report.sections)
        TnaDetailsGroup(
          label: section.label,
          items: section.lines.map(_detailsItemOf).toList(),
        ),
    ];
    return [
      _StatCardsRow(
        stats: report.stats,
        imageUrl: report.data.orderBook.styleImages.firstOrNull,
      ),
      const SizedBox(height: 16),
      if (groups.every((g) => g.items.isEmpty))
        const _Message('No T&A items for this cost sheet yet.')
      else
        TnaDetailsTableWidget(groups: groups), //TnaDetailsTableWidget - widgets
    ];
  }
}

/// A T&A item as a details-table row; nothing recorded yet shows "-".
TnaDetailsItem _detailsItemOf(TnaLine line) {
  final qty = line.requiredQty;
  // Nothing received yet → the whole requirement is still pending.
  final qtyText = qty == null ? '-' : formatTnaQty(qty);
  return TnaDetailsItem(
    name: line.label.isEmpty ? '-' : line.label,
    unit: line.unit.trim().isEmpty ? '-' : line.unit.trim(),
    plannedDate: formatTnaDate(line.plannedDate),
    actualDate: '-',
    requiredQty: qtyText,
    pendingQty: qtyText,
    status: tnaDetailsStatusFrom(line.status),
    risk: line.risk,
  );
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

class _TopBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop (1024-1440) → compact title block + small buttons.
    // Desktop / tablet / mobile → original sizes.
    final Widget titleBlock = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'T&A',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(crumbs: ['Dashboard', 'T&A','T&A Details'], routes: ['/dev/dashboard', '/dev/tna',null],
),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'T&A'),
              SizedBox(height: 4),
              Breadcrumb(crumbs: ['Dashboard', 'T&A','T&A Details'], routes: ['/dev/dashboard', '/dev/tna',null],
),
            ],
          );

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          titleBlock,
          Wrap(
            spacing: isLaptop ? 8 : 10,
            runSpacing: isLaptop ? 8 : 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SecondaryButton(
                label: 'Export',
                icon: Icons.file_download_outlined,
                iconSize: isLaptop ? 12 : 16,
                width: isLaptop ? 93 : null,
                height: isLaptop ? 37 : null,
                borderRadius: isLaptop ? 4 : null,
                padding: isLaptop
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                    : null,
                fontSize: isLaptop ? 12 : null,
                fontWeight: isLaptop ? FontWeight.w600 : null,
                onPressed: () => ensurePermission(context, PermissionCodes.tnaExport),
              ),
              SecondaryButton(
                label: 'Print',
                icon: Icons.print_outlined,
                iconSize: isLaptop ? 12 : 16,
                width: isLaptop ? 93 : null,
                height: isLaptop ? 37 : null,
                borderRadius: isLaptop ? 4 : null,
                padding: isLaptop
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : null,
                fontSize: isLaptop ? 12 : null,
                fontWeight: isLaptop ? FontWeight.w600 : null,
                onPressed: () => ensurePermission(context, PermissionCodes.tnaPrint),
              ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCardsRow extends StatelessWidget {
  final List<(String, String)> stats;
  final String? imageUrl;

  const _StatCardsRow({required this.stats, this.imageUrl});

  static const double _spacing = 8;
  static const double _imageCardHeight = 100;
  static const double _imageCardHeightLaptop = 76;

  @override
  Widget build(BuildContext context) {
    final statCards = [
      for (final (label, value) in stats)
        StatCardWidget(label: label, value: value),
    ];
    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;

    final columns = switch (deviceType) {
      DeviceType.mobile => 2,
      DeviceType.tablet => 3,
      // Laptop keeps the same 5-column layout as desktop, so every card
      // stays in one row at its original width.
      DeviceType.laptop || DeviceType.desktop => statCards.length + 1,
    };

    final imageHeight = isLaptop ? _imageCardHeightLaptop : _imageCardHeight;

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
              height: imageHeight,
              // The cost sheet's style image, as on Cost Details.
              child: ProductImageCard(imageUrl: imageUrl),
            ),
          ],
        );
      },
    );
  }
}

/// The legend at the bottom of the page explaining what each Timeline
/// Status / Status / Risk value in the table above means.
// class _StatusDetailsSection extends StatelessWidget {
//   const _StatusDetailsSection();

//   static const List<(String, Color, String)> _timelineLegend = [
//     ('Early', AppColors.statusGoodText, 'Actual Date is before Planned Date'),
//     (
//       'On Time',
//       AppColors.statusOnTimeText,
//       'Actual Date is equal to Planned Date',
//     ),
//     (
//       'At Risk',
//       AppColors.statusCriticalText,
//       'Planned Date passed but not completed',
//     ),
//     (
//       'Delayed',
//       AppColors.statusAtRiskText,
//       'Actual Date is after planned Date',
//     ),
//     ('Upcoming', AppColors.statusUpcomingText, 'Planned Date is in future'),
//   ];

//   static const List<(String, Color, String)> _statusLegend = [
//     (
//       'Submitted',
//       AppColors.statusGoodText,
//       'Actual Date is before Planned Date',
//     ),
//     (
//       'Approved',
//       AppColors.statusGoodText,
//       'Actual Date is equal to Planned Date',
//     ),
//     (
//       'Partial',
//       AppColors.statusCriticalText,
//       'Planned Date passed but not completed',
//     ),
//     (
//       'Not Submit',
//       AppColors.statusInDiscussionText,
//       'Actual Date is after planned Date',
//     ),
//     ('Done', AppColors.statusAwaitingPoText, 'Planned Date is in future'),
//   ];

//   static const List<(String, Color, String)> _riskLegend = [
//     ('Low', AppColors.statusGoodText, 'Low impact or no critical item'),
//     ('Medium', AppColors.statusCriticalText, 'Important Item delayed'),
//     ('High', AppColors.statusAtRiskText, 'Critical item delayed/at risk'),
//   ];

//   @override
//   Widget build(BuildContext context) {
//     return CollapsibleCard(
//       title: 'Status Details',
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Expanded(
//             child: _LegendCard(title: 'Timeline Status', entries: _timelineLegend),
//           ),
//           const SizedBox(width: 16),
//           Expanded(
//             child: _LegendCard(title: 'Status', entries: _statusLegend),
//           ),
//           const SizedBox(width: 16),
//           Expanded(
//             child: _LegendCard(title: 'Risk', entries: _riskLegend),
//           ),
//         ],
//       ),
//     );
//   }
// }

// class _LegendCard extends StatelessWidget {
//   final String title;
//   final List<(String, Color, String)> entries;

//   const _LegendCard({required this.title, required this.entries});

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: AppColors.surface,
//         borderRadius: BorderRadius.circular(8),
//         border: Border.all(color: AppColors.border),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Text(title, style: AppTextStyles.fieldLabel),
//           const SizedBox(height: 12),
//           for (final entry in entries)
//             Padding(
//               padding: const EdgeInsets.only(bottom: 8),
//               child: Row(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Container(
//                     width: 96,
//                     padding: const EdgeInsets.only(top: 2),
//                     child: Row(
//                       mainAxisSize: MainAxisSize.min,
//                       children: [
//                         Container(
//                           width: 6,
//                           height: 6,
//                           margin: const EdgeInsets.only(right: 6),
//                           decoration: BoxDecoration(
//                             color: entry.$2,
//                             shape: BoxShape.circle,
//                           ),
//                         ),
//                         Flexible(
//                           child: Text(
//                             entry.$1,
//                             style: AppTextStyles.tableData.copyWith(
//                               color: entry.$2,
//                               fontWeight: FontWeight.w600,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                   Expanded(
//                     child: Text(
//                       entry.$3,
//                       style: AppTextStyles.tableData.copyWith(
//                         color: AppColors.textSecondary,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//         ],
//       ),
//     );
//   }
// }
