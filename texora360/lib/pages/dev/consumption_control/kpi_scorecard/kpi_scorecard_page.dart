import 'package:flutter/material.dart';

import '../../../../data/mock_kpi_scorecard.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/stat_card_widget.dart';
import '../../../../widgets/universal_table_widget.dart';

/// Consumption Control → KPI Scorecard.
class KpiScorecardPage extends StatefulWidget {
  const KpiScorecardPage({super.key});

  @override
  State<KpiScorecardPage> createState() => _KpiScorecardPageState();
}

class _KpiScorecardPageState extends State<KpiScorecardPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<KpiDefinitionRow> get _filteredDefinitions {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return MockKpiScorecardData.kpiDefinitions;
    return MockKpiScorecardData.kpiDefinitions
        .where(
          (r) =>
              r.pillar.toLowerCase().contains(q) ||
              r.kpi.toLowerCase().contains(q) ||
              r.target.toLowerCase().contains(q) ||
              r.status.toLowerCase().contains(q) ||
              r.review.toLowerCase().contains(q),
        )
        .toList();
  }

  List<KpiIndividualScorecardRow> get _filteredScorecards {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return MockKpiScorecardData.individualScorecards;
    return MockKpiScorecardData.individualScorecards
        .where((r) => r.user.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final device = Responsive.getDeviceType(context);
    final pagePadding = Responsive.specFor(context).pagePadding;
    final sectionGap = switch (device) {
      DeviceType.mobile => 10.0,
      DeviceType.tablet => 12.0,
      DeviceType.laptop => 12.0,
      DeviceType.desktop => 16.0,
    };

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: pagePadding,
          child: Column(
            children: [
              _ScorecardTopBar(
                searchController: _searchController,
                onSearchChanged: (v) => setState(() => _searchQuery = v),
              ),
              SizedBox(height: sectionGap),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ScorecardStatRow(
                        stats: MockKpiScorecardData.summaryStats,
                      ),
                      SizedBox(height: sectionGap),
                      _KpiDefinitionsCard(rows: _filteredDefinitions),
                      SizedBox(height: sectionGap),
                      _IndividualScorecardCard(rows: _filteredScorecards),
                      SizedBox(height: sectionGap),
                      const _ScoringRulesCard(
                        rules: MockKpiScorecardData.scoringRules,
                      ),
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
}

class _ScorecardTopBar extends StatelessWidget {
  const _ScorecardTopBar({
    required this.searchController,
    required this.onSearchChanged,
  });

  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    const titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'KPI Scorecard'),
        Breadcrumb(
          crumbs: ['Dashboard', 'KPI Scorecard'],
          routes: ['/dev/dashboard'],
        ),
      ],
    );

    final searchAndActions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isLaptop ? 300 : 380),
            child: SearchWidget(
              controller: searchController,
              hintText: 'Search now',
              onChanged: onSearchChanged,
            ),
          ),
        ),
        const SizedBox(width: 10),
        const NotificationIconButton(),
        const SizedBox(width: 4),
        const ChatIconButton(),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (Responsive.isMobile(context) || constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 10),
              searchAndActions,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            titleBlock,
            const SizedBox(width: 16),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: searchAndActions,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScorecardStatRow extends StatelessWidget {
  const _ScorecardStatRow({required this.stats});

  final List<KpiScorecardStat> stats;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final gap = isLaptop ? 10.0 : 14.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = switch (constraints.maxWidth) {
          < 380 => 1,
          < 860 => 2,
          _ => 4,
        };

        if (columns < 4) {
          final cardWidth =
              (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final stat in stats)
                SizedBox(
                  width: cardWidth,
                  child: StatCardWidget(
                    label: stat.label,
                    value: stat.value,
                    cardHeight: 84,
                  ),
                ),
            ],
          );
        }

        return Row(
          children: [
            for (int i = 0; i < stats.length; i++) ...[
              Expanded(
                child: StatCardWidget(
                  label: stats[i].label,
                  value: stats[i].value,
                  cardHeight: isLaptop ? 80 : 90,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: isLaptop ? 14 : 18,
                    vertical: isLaptop ? 10 : 14,
                  ),
                ),
              ),
              if (i < stats.length - 1) SizedBox(width: gap),
            ],
          ],
        );
      },
    );
  }
}

class _KpiDefinitionsCard extends StatelessWidget {
  const _KpiDefinitionsCard({required this.rows});

  final List<KpiDefinitionRow> rows;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'KPI definitions',
      child: _ResponsiveTableShell(
        minWidth: 900,
        child: UniversalTableWidget<KpiDefinitionRow>(
          pageKey: 'kpi_scorecard_definitions',
          rows: rows,
          rowHeight: 40,
          headerHeight: 38,
          autoAlign: false,
          columns: [
            UniversalListColumn<KpiDefinitionRow>.serial(flex: 5),
            UniversalListColumn<KpiDefinitionRow>(
              label: 'Pillar',
              flex: 10,
              hasFilter: true,
              valueOf: (r) => r.pillar,
              textCursor: true,
            ),
            UniversalListColumn<KpiDefinitionRow>(
              label: 'KPI',
              flex: 24,
              hasFilter: true,
              valueOf: (r) => r.kpi,
              textCursor: true,
            ),
            UniversalListColumn<KpiDefinitionRow>(
              label: 'Target',
              flex: 26,
              hasFilter: true,
              valueOf: (r) => r.target,
              textCursor: true,
            ),
            UniversalListColumn<KpiDefinitionRow>(
              label: 'Oct 2026',
              flex: 10,
              hasFilter: true,
              valueOf: (r) => r.currentValue,
              textCursor: true,
            ),
            UniversalListColumn<KpiDefinitionRow>(
              label: 'Status',
              flex: 11,
              hasFilter: true,
              valueOf: (r) => r.status,
              cellBuilder: (context, r) => _KpiStatusPill(status: r.status),
            ),
            UniversalListColumn<KpiDefinitionRow>(
              label: 'Review',
              flex: 10,
              hasFilter: true,
              valueOf: (r) => r.review,
              textCursor: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _IndividualScorecardCard extends StatelessWidget {
  const _IndividualScorecardCard({required this.rows});

  final List<KpiIndividualScorecardRow> rows;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Individual scorecard (CCT users)',
      child: _ResponsiveTableShell(
        minWidth: 820,
        child: UniversalTableWidget<KpiIndividualScorecardRow>(
          pageKey: 'kpi_scorecard_individual_users',
          rows: rows,
          rowHeight: 40,
          headerHeight: 38,
          autoAlign: false,
          columns: [
            UniversalListColumn<KpiIndividualScorecardRow>.serial(flex: 5),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'User',
              flex: 14,
              hasFilter: true,
              valueOf: (r) => r.user,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Tasks closed',
              flex: 11,
              hasFilter: true,
              valueOf: (r) => r.tasksClosed,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Avg turnaround',
              flex: 12,
              hasFilter: true,
              valueOf: (r) => r.avgTurnaround,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Within SLA',
              flex: 11,
              hasFilter: true,
              valueOf: (r) => r.withinSla,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Variance vs approved',
              flex: 14,
              hasFilter: true,
              valueOf: (r) => r.varianceVsApproved,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Shortage incidents',
              flex: 13,
              hasFilter: true,
              valueOf: (r) => r.shortageIncidents,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Docs complete',
              flex: 11,
              hasFilter: true,
              valueOf: (r) => r.docsComplete,
              textCursor: true,
            ),
            UniversalListColumn<KpiIndividualScorecardRow>(
              label: 'Score',
              flex: 9,
              hasFilter: true,
              valueOf: (r) => r.score,
              textCursor: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoringRulesCard extends StatelessWidget {
  const _ScoringRulesCard({required this.rules});

  final List<String> rules;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Scoring rules',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < rules.length; i++) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                child: Text(
                  rules[i],
                  style: AppTextStyles.tableData.copyWith(
                    color: const Color(0xFF2563EB),
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (i < rules.length - 1) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Text(
              title,
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          child,
        ],
      ),
    );
  }
}

class _KpiStatusPill extends StatelessWidget {
  const _KpiStatusPill({required this.status});

  final String status;

  Color _backgroundFor(String value) {
    switch (value.toLowerCase()) {
      case 'on target':
        return const Color(0xFF16A34A);
      case 'watch':
        return const Color(0xFFF59E0B);
      case 'off target':
        return const Color(0xFFDC2626);
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _backgroundFor(status),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          status,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// Ensures wide multi-column tables stay readable on mobile/tablet by allowing
/// horizontal scrolling below [minWidth], while filling 100% width on desktop.
class _ResponsiveTableShell extends StatelessWidget {
  const _ResponsiveTableShell({required this.minWidth, required this.child});

  final double minWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = constraints.maxWidth < minWidth
            ? minWidth
            : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: targetWidth, child: child),
        );
      },
    );
  }
}
