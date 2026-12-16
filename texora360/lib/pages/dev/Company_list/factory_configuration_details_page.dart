import 'dart:typed_data';

import 'package:excel/excel.dart' hide Border;
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';

import '../../../calculations/monthly_capacity_calculation.dart';
import '../../../main.dart' show routeObserver;
import '../../../model/monthly_capacity/monthly_capacity_model.dart';
import '../../../model/monthly_capacity/monthly_overview_model.dart';
import '../../../model/monthly_performance/monthly_performance_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/dropdown_button_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';

/// Navigation args for [FactoryConfigurationDetailsPage], passed via
/// `GoRouterState.extra`. [startInEditMode] is true from "Add Year" (fresh,
/// zero-filled data to fill in) and false when opened from an existing row's
/// "Edit" action (populated data, shown read-only until "Edit" is tapped).
///
/// [factoryId] is the real backend2 factory id (models.Factory.ID). When
/// present, the page loads real data via FetchApi.fetchMonthlyOverview and
/// each panel's own Save button PUTs that panel's 12 months back
/// (backend2/controllers/monthly_capacity_controller.go,
/// monthly_performance_controller.go). When null (the Factory Configuration
/// list's rows are still mock data with no real factory id — see
/// factory_configuration_page.dart), the page falls back to
/// [initialCapacityValues]/[initialPerformanceValues] and Save is
/// display-only, same as before.
class FactoryConfigurationDetailsArgs {
  final int year;
  final int? factoryId;
  final List<String> factoryCodes;
  final String? selectedFactoryCode;
  final bool startInEditMode;
  final Map<String, List<double>>? initialCapacityValues;
  final Map<String, List<double>>? initialPerformanceValues;

  const FactoryConfigurationDetailsArgs({
    required this.year,
    this.factoryId,
    required this.factoryCodes,
    this.selectedFactoryCode,
    this.startInEditMode = true,
    this.initialCapacityValues,
    this.initialPerformanceValues,
  });
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// One metric row in [_MonthlyGrid], e.g. "Working Days" across the 12
/// months. [isPercent] renders each cell's value with a trailing "%".
/// [isComputed] rows are derived from other rows and always read-only.
class _MetricRow {
  final String label;
  final bool isPercent;
  final bool isComputed;
  final List<double> values;

  _MetricRow({
    required this.label,
    this.isPercent = false,
    this.isComputed = false,
    List<double>? initialValues,
  })
    : values = initialValues != null && initialValues.length == 12
          ? [...initialValues]
          : List.filled(12, 0);
}

/// Opened either fresh from "Add Year" (zero-filled, starts in edit mode) or
/// from an existing row's "Edit" action ([initialCapacityValues]/
/// [initialPerformanceValues] populated, starts read-only until "Edit" is
/// tapped). When [factoryId] is set, data is loaded from and saved to
/// backend2's Monthly Capacity/Performance endpoints instead of the mock
/// [initialCapacityValues]/[initialPerformanceValues] — see
/// FactoryConfigurationDetailsArgs's doc comment.
class FactoryConfigurationDetailsPage extends StatefulWidget {
  final int year;
  final int? factoryId;
  final List<String> factoryCodes;
  final String? selectedFactoryCode;
  final bool startInEditMode;
  final Map<String, List<double>>? initialCapacityValues;
  final Map<String, List<double>>? initialPerformanceValues;

  const FactoryConfigurationDetailsPage({
    super.key,
    required this.year,
    this.factoryId,
    required this.factoryCodes,
    this.selectedFactoryCode,
    this.startInEditMode = true,
    this.initialCapacityValues,
    this.initialPerformanceValues,
  });

  @override
  State<FactoryConfigurationDetailsPage> createState() =>
      _FactoryConfigurationDetailsPageState();
}

class _FactoryConfigurationDetailsPageState
    extends State<FactoryConfigurationDetailsPage> with RouteAware {
  late int _selectedYear = widget.year;
  late String _selectedFactory =
      widget.selectedFactoryCode ??
      (widget.factoryCodes.isNotEmpty ? widget.factoryCodes.first : '');
  late int? _selectedFactoryId = widget.factoryId;
  late bool _capacityEditing = widget.startInEditMode;
  late bool _performanceEditing = widget.startInEditMode;
  bool _capacitySaving = false;
  bool _performanceSaving = false;

  final _fetchApi = FetchApi();
  bool _loading = false;
  String? _loadError;

  // Bumped on every capacity/performance cell edit so only that section's
  // ValueListenableBuilder rebuilds — typing must not rebuild the whole
  // page (top bar, the other grid, etc.) on every keystroke.
  final ValueNotifier<int> _capacityTick = ValueNotifier(0);
  final ValueNotifier<int> _performanceTick = ValueNotifier(0);

  late List<_MetricRow> _capacityRows = [
    _MetricRow(
      label: 'Working Days',
      initialValues: widget.initialCapacityValues?['Working Days'],
    ),
    _MetricRow(
      label: 'Sewing Line',
      initialValues: widget.initialCapacityValues?['Sewing Line'],
    ),
    _MetricRow(
      label: 'Machines/Line',
      initialValues: widget.initialCapacityValues?['Machines/Line'],
    ),
    _MetricRow(
      label: 'Manpower/Line',
      initialValues: widget.initialCapacityValues?['Manpower/Line'],
    ),
    _MetricRow(
      label: 'Working Hours/Day',
      initialValues: widget.initialCapacityValues?['Working Hours/Day'],
    ),
    _MetricRow(
      label: 'Line Efficiency Target %',
      isPercent: true,
      initialValues: widget.initialCapacityValues?['Line Efficiency Target %'],
    ),
    _MetricRow(
      label: 'Total Monthly Capacity (Min)',
      isComputed: true,
      initialValues:
          widget.initialCapacityValues?['Total Monthly Capacity (Min)'],
    ),
  ];

  late List<_MetricRow> _performanceRows = [
    _MetricRow(
      label: 'Utilization %',
      initialValues: widget.initialPerformanceValues?['Utilization %'],
    ),
    _MetricRow(
      label: 'Working hours',
      initialValues: widget.initialPerformanceValues?['Working hours'],
    ),
    _MetricRow(
      label: 'EPM (\$)',
      initialValues: widget.initialPerformanceValues?['EPM (\$)'],
    ),
    _MetricRow(
      label: 'SMV',
      initialValues: widget.initialPerformanceValues?['SMV'],
    ),
    _MetricRow(
      label: 'Machine earning (\$)',
      initialValues: widget.initialPerformanceValues?['Machine earning (\$)'],
    ),
    _MetricRow(
      label: 'Sales (\$ M)',
      initialValues: widget.initialPerformanceValues?['Sales (\$ M)'],
    ),
    _MetricRow(
      label: 'COGS (\$ M)',
      initialValues: widget.initialPerformanceValues?['COGS (\$ M)'],
    ),
    _MetricRow(
      label: 'Expense (\$ M)',
      initialValues: widget.initialPerformanceValues?['Expense (\$ M)'],
    ),
    _MetricRow(
      label: 'Others (\$ M)',
      initialValues: widget.initialPerformanceValues?['Others (\$ M)'],
    ),
    _MetricRow(
      label: 'P&L (\$ M)',
      initialValues: widget.initialPerformanceValues?['P&L (\$ M)'],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _recomputeTotalCapacity();
    if (widget.factoryId != null) {
      _loadFromBackend();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context) as PageRoute);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _fetchApi.close();
    _capacityTick.dispose();
    _performanceTick.dispose();
    super.dispose();
  }

  /// Fires when a route pushed on top of this page is popped back to it —
  /// reloads so any changes made there (or elsewhere) are reflected here
  /// instead of showing stale data from this page's first load.
  @override
  void didPopNext() {
    if (widget.factoryId != null) {
      _loadFromBackend();
    }
  }

  /// Loads real data via GET /factories/:id/overview/:year and replaces
  /// the mock-seeded rows above with it. Only called when
  /// [_selectedFactoryId] is set.
  Future<void> _loadFromBackend() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final months = await _fetchApi.fetchMonthlyOverview(
        _selectedFactoryId!,
        _selectedYear,
      );
      // Server always returns exactly 12 entries (month 1-12, gap-filled)
      // — see backend2/controllers/monthly_overview_controller.go — but
      // guard anyway rather than trust that blindly.
      final byMonth = {for (final m in months) m.month: m};
      final ordered = [
        for (var m = 1; m <= 12; m++)
          byMonth[m] ?? MonthlyOverviewMonth(month: m),
      ];

      setState(() {
        _capacityRows = [
          _MetricRow(
            label: 'Working Days',
            initialValues: [for (final m in ordered) m.workingDays.toDouble()],
          ),
          _MetricRow(
            label: 'Sewing Line',
            initialValues: [for (final m in ordered) m.sewingLines.toDouble()],
          ),
          _MetricRow(
            label: 'Machines/Line',
            initialValues: [
              for (final m in ordered) m.machinesPerLine.toDouble(),
            ],
          ),
          _MetricRow(
            label: 'Manpower/Line',
            initialValues: [
              for (final m in ordered) m.manpowerPerLine.toDouble(),
            ],
          ),
          _MetricRow(
            label: 'Working Hours/Day',
            initialValues: [for (final m in ordered) m.workingHoursDay],
          ),
          _MetricRow(
            label: 'Line Efficiency Target %',
            isPercent: true,
            initialValues: [for (final m in ordered) m.lineEfficiencyPct],
          ),
          _MetricRow(
            label: 'Total Monthly Capacity (Min)',
            isComputed: true,
          ),
        ];
        _recomputeTotalCapacity();
        _performanceRows = [
          _MetricRow(
            label: 'Utilization %',
            initialValues: [for (final m in ordered) m.utilizationPct],
          ),
          _MetricRow(
            label: 'Working hours',
            initialValues: [for (final m in ordered) m.workingHours],
          ),
          _MetricRow(
            label: 'EPM (\$)',
            initialValues: [for (final m in ordered) m.epmUsd],
          ),
          _MetricRow(
            label: 'SMV',
            initialValues: [for (final m in ordered) m.smv],
          ),
          _MetricRow(
            label: 'Machine earning (\$)',
            initialValues: [for (final m in ordered) m.machineEarningUsd],
          ),
          _MetricRow(
            label: 'Sales (\$ M)',
            initialValues: [for (final m in ordered) m.salesMusd],
          ),
          _MetricRow(
            label: 'COGS (\$ M)',
            initialValues: [for (final m in ordered) m.cogsMusd],
          ),
          _MetricRow(
            label: 'Expense (\$ M)',
            initialValues: [for (final m in ordered) m.expenseMusd],
          ),
          _MetricRow(
            label: 'Others (\$ M)',
            initialValues: [for (final m in ordered) m.othersMusd],
          ),
          _MetricRow(
            label: 'P&L (\$ M)',
            initialValues: [for (final m in ordered) m.pnlMusd],
          ),
        ];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Failed to load: $e';
      });
    }
  }

  double get _totalAnnualCapacity =>
      _capacityRows.last.values.fold(0, (sum, v) => sum + v);

  double get _averageMonthlyCapacity => _totalAnnualCapacity / 12;

  double get _highestMonthlyCapacity => _capacityRows.last.values.isEmpty
      ? 0
      : _capacityRows.last.values.reduce((a, b) => a > b ? a : b);

  double get _lowestMonthlyCapacity => _capacityRows.last.values.isEmpty
      ? 0
      : _capacityRows.last.values.reduce((a, b) => a < b ? a : b);

  _MetricRow _rowByLabel(List<_MetricRow> rows, String label) =>
      rows.firstWhere((r) => r.label == label);

  /// Fills the "Total Monthly Capacity (Min)" row from the input rows via
  /// calculateMonthlyCapacityMin (lib/calculations/).
  void _recomputeTotalCapacity() {
    final workingDays = _rowByLabel(_capacityRows, 'Working Days').values;
    final sewingLines = _rowByLabel(_capacityRows, 'Sewing Line').values;
    final manpowerPerLine = _rowByLabel(_capacityRows, 'Manpower/Line').values;
    final workingHoursDay = _rowByLabel(
      _capacityRows,
      'Working Hours/Day',
    ).values;
    final lineEfficiencyPct = _rowByLabel(
      _capacityRows,
      'Line Efficiency Target %',
    ).values;
    final total = _rowByLabel(_capacityRows, 'Total Monthly Capacity (Min)');

    for (var i = 0; i < 12; i++) {
      total.values[i] = calculateMonthlyCapacityMin(
        manpowerPerLine: manpowerPerLine[i],
        workingHoursDay: workingHoursDay[i],
        sewingLines: sewingLines[i],
        workingDays: workingDays[i],
        lineEfficiencyPct: lineEfficiencyPct[i],
      );
    }
  }

  /// PUTs the Capacity panel's 12 months. "Total Monthly Capacity (Min)"
  /// is computed client-side (MonthlyCapacityMonth.totalCapacityMin) and
  /// included in the request as totalMonthlyCapacity — the backend just
  /// stores whatever value it's given, no server-side math.
  Future<void> _saveCapacityToBackend() async {
    final workingDays = _rowByLabel(_capacityRows, 'Working Days').values;
    final sewingLines = _rowByLabel(_capacityRows, 'Sewing Line').values;
    final machinesPerLine = _rowByLabel(_capacityRows, 'Machines/Line').values;
    final manpowerPerLine = _rowByLabel(_capacityRows, 'Manpower/Line').values;
    final workingHoursDay = _rowByLabel(
      _capacityRows,
      'Working Hours/Day',
    ).values;
    final lineEfficiencyPct = _rowByLabel(
      _capacityRows,
      'Line Efficiency Target %',
    ).values;

    final months = [
      for (var i = 0; i < 12; i++)
        MonthlyCapacityMonth(
          month: i + 1,
          workingDays: workingDays[i].round(),
          sewingLines: sewingLines[i].round(),
          machinesPerLine: machinesPerLine[i].round(),
          manpowerPerLine: manpowerPerLine[i].round(),
          workingHoursDay: workingHoursDay[i],
          lineEfficiencyPct: lineEfficiencyPct[i],
        ),
    ];

    await _fetchApi.putMonthlyCapacity(
      _selectedFactoryId!,
      _selectedYear,
      MonthlyCapacityUpsertRequest(months: months),
    );
  }

  /// PUTs the Performance panel's 12 months — "P&L (\$ M)" is never sent,
  /// it's computed client-side (MonthlyPerformanceMonth.pnlMusd).
  Future<void> _savePerformanceToBackend() async {
    final utilizationPct = _rowByLabel(
      _performanceRows,
      'Utilization %',
    ).values;
    final workingHours = _rowByLabel(_performanceRows, 'Working hours').values;
    final epmUsd = _rowByLabel(_performanceRows, 'EPM (\$)').values;
    final smv = _rowByLabel(_performanceRows, 'SMV').values;
    final machineEarningUsd = _rowByLabel(
      _performanceRows,
      'Machine earning (\$)',
    ).values;
    final salesMusd = _rowByLabel(_performanceRows, 'Sales (\$ M)').values;
    final cogsMusd = _rowByLabel(_performanceRows, 'COGS (\$ M)').values;
    final expenseMusd = _rowByLabel(_performanceRows, 'Expense (\$ M)').values;
    final othersMusd = _rowByLabel(_performanceRows, 'Others (\$ M)').values;

    final months = [
      for (var i = 0; i < 12; i++)
        MonthlyPerformanceMonth(
          month: i + 1,
          utilizationPct: utilizationPct[i],
          workingHours: workingHours[i],
          epmUsd: epmUsd[i],
          smv: smv[i],
          machineEarningUsd: machineEarningUsd[i],
          salesMusd: salesMusd[i],
          cogsMusd: cogsMusd[i],
          expenseMusd: expenseMusd[i],
          othersMusd: othersMusd[i],
        ),
    ];

    await _fetchApi.putMonthlyPerformance(
      _selectedFactoryId!,
      _selectedYear,
      MonthlyPerformanceUpsertRequest(months: months),
    );
  }

  Future<void> _toggleCapacityEditing() async {
    if (!_capacityEditing) {
      if (!await ensurePermission(context, PermissionCodes.facManageConfig) ||
          !mounted) {
        return;
      }
      setState(() => _capacityEditing = true);
      return;
    }

    if (_selectedFactoryId == null) {
      setState(() => _capacityEditing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved')));
      return;
    }

    setState(() => _capacitySaving = true);
    try {
      await _saveCapacityToBackend();
      if (!mounted) return;
      setState(() {
        _capacitySaving = false;
        _capacityEditing = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _capacitySaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save: $e')));
    }
  }

  Future<void> _togglePerformanceEditing() async {
    if (!_performanceEditing) {
      if (!await ensurePermission(context, PermissionCodes.facManageConfig) ||
          !mounted) {
        return;
      }
      setState(() => _performanceEditing = true);
      return;
    }

    if (_selectedFactoryId == null) {
      setState(() => _performanceEditing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved')));
      return;
    }

    setState(() => _performanceSaving = true);
    try {
      await _savePerformanceToBackend();
      if (!mounted) return;
      setState(() {
        _performanceSaving = false;
        _performanceEditing = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _performanceSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save: $e')));
    }
  }

  /// Builds a single-sheet .xlsx from [rows] (metric label + 12 monthly
  /// values, matching what's shown in the on-screen grid) and saves it via
  /// FileSaver, same download path used elsewhere in the app (see
  /// lib/utility/file_download.dart).
  Future<void> _exportGrid(String sheetTitle, List<_MetricRow> rows) async {
    if (!await ensurePermission(context, PermissionCodes.facExport) || !mounted) {
      return;
    }
    final workbook = Excel.createExcel();
    final sheet = workbook[sheetTitle];
    workbook.setDefaultSheet(sheetTitle);
    final defaultSheet = workbook.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != sheetTitle) {
      workbook.delete(defaultSheet);
    }

    sheet.appendRow([
      TextCellValue('Metric'),
      for (final month in _months) TextCellValue(month),
    ]);

    for (final row in rows) {
      sheet.appendRow([
        TextCellValue(row.label),
        for (final value in row.values)
          TextCellValue(
            row.isPercent
                ? '${_formatExportValue(value)}%'
                : _formatExportValue(value),
          ),
      ]);
    }

    final bytes = workbook.save();
    if (bytes == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to build export')));
      return;
    }

    final fileName =
        '${_selectedYear}_${_selectedFactory}_${sheetTitle.replaceAll(' ', '_')}';
    try {
      await FileSaver.instance.saveFile(
        name: fileName,
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to export: $e')));
    }
  }

  String _formatExportValue(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(selectedYear: _selectedYear, selectedFactory: _selectedFactory),
              const SizedBox(height: 20),
              if (_loadError != null) ...[
                Text(
                  _loadError!,
                  style: AppTextStyles.tableData.copyWith(color: Colors.red),
                ),
                const SizedBox(height: 12),
              ],
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ValueListenableBuilder<int>(
                              valueListenable: _capacityTick,
                              builder: (context, _, _) => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _SectionCard(
                                    title: 'Capacity Summary',
                                    child: _CapacitySummaryRow(
                                      totalAnnual: _totalAnnualCapacity,
                                      averageMonthly: _averageMonthlyCapacity,
                                      highestMonthly: _highestMonthlyCapacity,
                                      lowestMonthly: _lowestMonthlyCapacity,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  _SectionCard(
                                    title: 'Monthly Capacity Overview',
                                    onExport: () => _exportGrid(
                                      'Monthly Capacity Overview',
                                      _capacityRows,
                                    ),
                                    isEditing: _capacityEditing,
                                    isSaving: _capacitySaving,
                                    onToggleEdit: _toggleCapacityEditing,
                                    child: _MonthlyGrid(
                                      rows: _capacityRows,
                                      readOnly: !_capacityEditing,
                                      onChanged: () {
                                        _recomputeTotalCapacity();
                                        _capacityTick.value++;
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            ValueListenableBuilder<int>(
                              valueListenable: _performanceTick,
                              builder: (context, _, _) => _SectionCard(
                                title: 'Performance overview',
                                onExport: () => _exportGrid(
                                  'Performance Overview',
                                  _performanceRows,
                                ),
                                isEditing: _performanceEditing,
                                isSaving: _performanceSaving,
                                onToggleEdit: _togglePerformanceEditing,
                                child: _MonthlyGrid(
                                  rows: _performanceRows,
                                  readOnly: !_performanceEditing,
                                  onChanged: () => _performanceTick.value++,
                                ),
                              ),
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

class _TopBar extends StatelessWidget {
  final int selectedYear;
  final String selectedFactory;

  const _TopBar({required this.selectedYear, required this.selectedFactory});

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
              const HeaderTitle(title: 'Factory Configuration'),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: const ['Dashboard', 'Factory Configuration'],
                routes: const ['/dev/dashboard', '/dev/factory-configuration'],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Year and factory are fixed for this page — it's opened for
              // one specific existing row, so both are shown read-only
              // (not FactoryDropdownButton) rather than switchable.
              FactoryDropdownDisplay(label: '$selectedYear'),
              FactoryDropdownDisplay(label: selectedFactory),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final VoidCallback? onExport;
  final bool isEditing;
  final bool isSaving;
  final VoidCallback? onToggleEdit;

  const _SectionCard({
    required this.title,
    required this.child,
    this.onExport,
    this.isEditing = false,
    this.isSaving = false,
    this.onToggleEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: AppTextStyles.pageTitle.copyWith(fontSize: 16)),
                ),
                if (onExport != null) ...[
                  _smallButton(
                    icon: Icons.file_download_outlined,
                    label: 'Export Excel',
                    filled: false,
                    onTap: onExport!,
                  ),
                  const SizedBox(width: 8),
                ],
                if (onToggleEdit != null)
                  _smallButton(
                    icon: isEditing ? Icons.save_outlined : Icons.edit_outlined,
                    label: isSaving ? 'Saving...' : (isEditing ? 'Save' : 'Edit'),
                    filled: true,
                    onTap: isSaving ? null : onToggleEdit!,
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _smallButton({
    required IconData icon,
    required String label,
    required bool filled,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: filled ? AppColors.buttonBg : const Color(0xFFEEEEEE),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: filled ? Colors.white : AppColors.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTextStyles.buttonSecondary.copyWith(
                  fontSize: 12,
                  color: filled ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CapacitySummaryRow extends StatelessWidget {
  final double totalAnnual;
  final double averageMonthly;
  final double highestMonthly;
  final double lowestMonthly;

  const _CapacitySummaryRow({
    required this.totalAnnual,
    required this.averageMonthly,
    required this.highestMonthly,
    required this.lowestMonthly,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth - 3 * 12) / 4;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _tile(tileWidth, 'Total Annual Capacity', totalAnnual, 'Minutes'),
            _tile(
              tileWidth,
              'Average Monthly Capacity',
              averageMonthly,
              'Minutes',
            ),
            _tile(tileWidth, 'Highest Monthly Capacity', highestMonthly, '-'),
            _tile(tileWidth, 'Lowest Monthly Capacity', lowestMonthly, '-'),
          ],
        );
      },
    );
  }

  Widget _tile(double width, String label, double value, String unit) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value == value.roundToDouble()
                ? value.toInt().toString()
                : value.toStringAsFixed(1),
            style: AppTextStyles.pageTitle.copyWith(
              fontSize: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            unit,
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyGrid extends StatelessWidget {
  final List<_MetricRow> rows;
  final VoidCallback onChanged;
  final bool readOnly;

  const _MonthlyGrid({
    required this.rows,
    required this.onChanged,
    this.readOnly = false,
  });

  static const double _metricColumnWidth = 180;
  static const double _monthColumnMinWidth = 64;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fitsWithoutScroll =
            constraints.maxWidth >=
            _metricColumnWidth + _months.length * _monthColumnMinWidth;

        final table = Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: {
            0: const FixedColumnWidth(_metricColumnWidth),
            for (var i = 1; i <= _months.length; i++)
              i: fitsWithoutScroll
                  ? const FlexColumnWidth()
                  : const FixedColumnWidth(_monthColumnMinWidth),
          },
          children: [
            TableRow(
              children: [
                _headerCell('Metric', alignLeft: true),
                for (final month in _months) _headerCell(month),
              ],
            ),
            for (final row in rows)
              TableRow(
                children: [
                  _labelCell(row.label),
                  for (var i = 0; i < _months.length; i++)
                    _valueCell(row, i, onChanged),
                ],
              ),
          ],
        );

        if (fitsWithoutScroll) {
          return SizedBox(width: constraints.maxWidth, child: table);
        }

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width:
                _metricColumnWidth + _months.length * _monthColumnMinWidth,
            child: table,
          ),
        );
      },
    );
  }

  Widget _headerCell(String label, {bool alignLeft = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Text(
        label,
        textAlign: alignLeft ? TextAlign.left : TextAlign.center,
        style: AppTextStyles.tableHeader.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _labelCell(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Text(
        label,
        style: AppTextStyles.tableData.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _valueCell(_MetricRow row, int monthIndex, VoidCallback onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: _NumberCell(
        key: ValueKey('${row.label}_$monthIndex'),
        value: row.values[monthIndex],
        suffix: row.isPercent ? '%' : null,
        readOnly: readOnly || row.isComputed,
        onChanged: (value) {
          row.values[monthIndex] = value;
          onChanged();
        },
      ),
    );
  }
}

class _NumberCell extends StatefulWidget {
  final double value;
  final String? suffix;
  final bool readOnly;
  final ValueChanged<double> onChanged;

  const _NumberCell({
    super.key,
    required this.value,
    required this.onChanged,
    this.suffix,
    this.readOnly = false,
  });

  @override
  State<_NumberCell> createState() => _NumberCellState();
}

class _NumberCellState extends State<_NumberCell> {
  late final TextEditingController _controller = TextEditingController(
    text: _format(widget.value),
  );
  final FocusNode _focusNode = FocusNode();

  String _format(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : double.parse(value.toStringAsFixed(2)).toString();

  // The controller is created once, so a value changed from outside (a
  // recomputed Total cell, or rows reloaded from the backend) has to be
  // pushed into it here. Skipped when the text already parses to the new
  // value, so typing "8." in an editable cell isn't overwritten mid-edit.
  @override
  void didUpdateWidget(covariant _NumberCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (double.tryParse(_controller.text) != widget.value) {
      _controller.text = _format(widget.value);
    }
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      // Clear the placeholder "0" so the user can type straight in.
      if (_controller.text == '0') {
        _controller.clear();
      }
    } else {
      // Restore "0" if the field was left empty on blur.
      if (_controller.text.isEmpty) {
        _controller.text = _format(widget.value);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.readOnly ? null : () => _focusNode.requestFocus(),
      child: Container(
        height: 34,
        decoration: BoxDecoration(
          color: widget.readOnly ? AppColors.tableHeaderBg : AppColors.dropdownBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.dropdownBorder),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                readOnly: widget.readOnly,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  color: widget.readOnly
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 6),
                ),
                onChanged: (text) {
                  final parsed = double.tryParse(text);
                  if (parsed != null) widget.onChanged(parsed);
                },
              ),
            ),
            if (widget.suffix != null)
              Text(
                widget.suffix!,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
