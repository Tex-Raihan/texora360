import 'package:flutter/material.dart';
import 'package:texora360/widgets/input_form_fields.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';

import '../../../calculations/monthly_capacity_calculation.dart';import 'package:provider/provider.dart';

import '../../../model/company/factory_model.dart';
import '../../../model/monthly_capacity/monthly_capacity_configuration_model.dart';
import '../../../model/monthly_capacity/monthly_capacity_model.dart';
import '../../../model/monthly_performance/monthly_performance_model.dart';
import '../../../providers/app_state_provider.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/dropdown_button_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';

/// Navigation args for [AddFactoryConfigurationPage], passed via
/// `GoRouterState.extra`. Unlike the details/edit page, this page always
/// starts in edit mode with zero-filled data, and with no factory selected
/// — the user must explicitly pick one from the page's own dropdown (its
/// factory list is loaded fresh via GET /factories) before anything can be
/// saved.
class AddFactoryConfigurationArgs {
  final int year;

  const AddFactoryConfigurationArgs({required this.year});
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

const String _noFactorySelectedLabel = 'Select Factory';

/// Dedicated "Add Factory Configuration" page, opened from the Factory
/// Configuration list's "Add Year" action. Always starts zero-filled and in
/// edit mode, with no factory picked yet — separate from
/// [FactoryConfigurationDetailsPage], which is used only for viewing/editing
/// an existing row.
class AddFactoryConfigurationPage extends StatefulWidget {
  final int year;

  const AddFactoryConfigurationPage({super.key, required this.year});

  @override
  State<AddFactoryConfigurationPage> createState() =>
      _AddFactoryConfigurationPageState();
}

class _AddFactoryConfigurationPageState
    extends State<AddFactoryConfigurationPage> {
  late int _selectedYear = widget.year;
  String _selectedFactory = _noFactorySelectedLabel;
  int? _selectedFactoryId;
  bool _capacityEditing = true;
  bool _performanceEditing = true;
  bool _capacitySaving = false;
  bool _performanceSaving = false;
  bool _creatingConfiguration = false;

  // True once the user has actually saved capacity or performance data —
  // used to warn before leaving the page with unsaved work.
  bool _hasSaved = false;

  final _fetchApi = FetchApi();

  // Real factories for the dropdown, loaded on open.
  List<Factory> _factories = [];
  bool _loadingFactories = true;

  // Every (factoryId, year) pair that already has a saved configuration —
  // loaded alongside the factory list so the dropdown can exclude any
  // factory already configured for the currently selected year (POST
  // /factories/:id/configuration/:year 409s on those anyway, but filtering
  // them out up front stops the user picking one that will just fail).
  Set<int> _configuredFactoryIdsForSelectedYear = {};
  List<({int factoryId, int year})> _allConfiguredPairs = [];

  late List<_MetricRow> _capacityRows = [
    _MetricRow(label: 'Working Days'),
    _MetricRow(label: 'Sewing Line'),
    _MetricRow(label: 'Machines/Line'),
    _MetricRow(label: 'Manpower/Line'),
    _MetricRow(label: 'Working Hours/Day'),
    _MetricRow(label: 'Line Efficiency Target %', isPercent: true),
    _MetricRow(label: 'Total Monthly Capacity (Min)', isComputed: true),
  ];

  late List<_MetricRow> _performanceRows = [
    _MetricRow(label: 'Utilization %'),
    _MetricRow(label: 'Working hours'),
    _MetricRow(label: 'EPM (\$)'),
    _MetricRow(label: 'SMV'),
    _MetricRow(label: 'Machine earning (\$)'),
    _MetricRow(label: 'Sales (\$ M)'),
    _MetricRow(label: 'COGS (\$ M)'),
    _MetricRow(label: 'Expense (\$ M)'),
    _MetricRow(label: 'Others (\$ M)'),
    _MetricRow(label: 'P&L (\$ M)'),
  ];

  // Bumped on every capacity/performance cell edit so only that section's
  // ValueListenableBuilder rebuilds — typing must not rebuild the whole
  // page (top bar, the other grid, etc.) on every keystroke.
  final ValueNotifier<int> _capacityTick = ValueNotifier(0);
  final ValueNotifier<int> _performanceTick = ValueNotifier(0);

  AppStateProvider? _appState;

  @override
  void initState() {
    super.initState();
    _loadFactories();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Registered here (not initState) because it needs an InheritedWidget
    // lookup; re-set on every call so it always wraps the latest
    // _confirmLeave closure (harmless — didChangeDependencies re-runs
    // rarely after the first frame).
    _appState = context.read<AppStateProvider>();
    _appState!.unsavedChangesGuard = _confirmLeave;
  }

  @override
  void dispose() {
    if (_appState?.unsavedChangesGuard == _confirmLeave) {
      _appState!.unsavedChangesGuard = null;
    }
    _fetchApi.close();
    _capacityTick.dispose();
    _performanceTick.dispose();
    super.dispose();
  }

  /// Loads the real factory list for the dropdown (GET /factories) plus
  /// every existing (factory, year) configuration (GET
  /// /factory-configurations), so the dropdown can exclude factories
  /// already configured for the selected year. The dropdown starts
  /// unselected — the user must pick one explicitly.
  Future<void> _loadFactories() async {
    try {
      final results = await Future.wait([
        _fetchApi.fetchFactories(),
        _fetchApi.fetchMonthlyCapacityConfigurations(),
      ]);
      if (!mounted) return;
      final factories = results[0] as List<Factory>;
      final configurations =
          results[1] as List<MonthlyCapacityConfiguration>;
      setState(() {
        _factories = factories;
        _allConfiguredPairs = [
          for (final c in configurations)
            (factoryId: c.factoryId, year: c.year),
        ];
        _recomputeConfiguredFactoryIdsForSelectedYear();
        _loadingFactories = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingFactories = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load factories: $e')),
      );
    }
  }

  void _recomputeConfiguredFactoryIdsForSelectedYear() {
    _configuredFactoryIdsForSelectedYear = {
      for (final pair in _allConfiguredPairs)
        if (pair.year == _selectedYear) pair.factoryId,
    };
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

  Future<void> _saveCapacity() async {
    if (_selectedFactoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a factory first.')),
      );
      return;
    }

    setState(() => _capacitySaving = true);
    try {
      await _saveCapacityToBackend();
      if (!mounted) return;
      setState(() {
        _capacitySaving = false;
        _capacityEditing = false;
        _hasSaved = true;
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

  Future<void> _savePerformance() async {
    if (_selectedFactoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a factory first.')),
      );
      return;
    }

    setState(() => _performanceSaving = true);
    try {
      await _savePerformanceToBackend();
      if (!mounted) return;
      setState(() {
        _performanceSaving = false;
        _performanceEditing = false;
        _hasSaved = true;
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

  Future<void> _exportGrid() async {
    if (!await ensurePermission(context, PermissionCodes.facExport) || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Export not wired up yet')),
    );
  }

  /// Whether it's safe to leave the page without prompting: either
  /// something was already saved, or a factory was never picked and no
  /// data could have been entered/saved in the first place.
  bool get _canLeaveWithoutWarning => _hasSaved || _selectedFactoryId == null;

  Future<bool> _confirmLeave() async {
    if (_canLeaveWithoutWarning) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text(
          'You have not saved any data for this factory configuration. '
          'If you leave now, your changes will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  void _onYearSelected(int year) {
    setState(() {
      _selectedYear = year;
      // A factory already picked for the old year may not apply to the
      // new one (and may now itself be excluded) — the user must
      // reselect, which re-runs the create call for the new year.
      _selectedFactory = _noFactorySelectedLabel;
      _selectedFactoryId = null;
      _hasSaved = false;
      _recomputeConfiguredFactoryIdsForSelectedYear();
    });
  }

  /// Handles picking a factory from the dropdown: creates the
  /// configuration on the backend (POST /factories/:id/configuration/:year
  /// — zero-valued capacity+performance rows) before the grids become
  /// editable, so a factory is never "selected" here without a real
  /// backend record behind it.
  Future<void> _onFactorySelected(Factory factory) async {
    setState(() => _creatingConfiguration = true);
    try {
      await _fetchApi.createFactoryConfiguration(factory.id, _selectedYear);
      if (!mounted) return;
      setState(() {
        _selectedFactory = factory.displayName;
        _selectedFactoryId = factory.id;
        _configuredFactoryIdsForSelectedYear.add(factory.id);
        _allConfiguredPairs = [
          ..._allConfiguredPairs,
          (factoryId: factory.id, year: _selectedYear),
        ];
        _creatingConfiguration = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _creatingConfiguration = false);
      final isConflict =
          e is MonthlyCapacityApiException && e.statusCode == 409;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isConflict
                ? '${factory.displayName} already has a $_selectedYear configuration.'
                : 'Failed to create configuration: $e',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final factoryPicked = _selectedFactoryId != null;
    final availableFactories = [
      for (final f in _factories)
        if (!_configuredFactoryIdsForSelectedYear.contains(f.id)) f,
    ];

    return PopScope(
      canPop: _canLeaveWithoutWarning,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _confirmLeave() && mounted) {
          Navigator.of(context).pop();
        }
      },
      child: PageLayout(
        content: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  selectedYear: _selectedYear,
                  selectedFactory: _creatingConfiguration
                      ? 'Creating…'
                      : _selectedFactory,
                  factoryCodes: [
                    for (final f in availableFactories) f.displayName,
                  ],
                  onYearSelected: _onYearSelected,
                  onFactorySelected: (name) {
                    if (_creatingConfiguration || factoryPicked) return;
                    final factory = availableFactories.firstWhere(
                      (f) => f.displayName == name,
                    );
                    _onFactorySelected(factory);
                  },
                ),
                const SizedBox(height: 20),
                if (!factoryPicked) ...[
                  Text(
                    _loadingFactories
                        ? 'Loading factories…'
                        : availableFactories.isEmpty
                        ? 'Every factory already has a $_selectedYear configuration — pick a different year.'
                        : 'Select a factory above to start entering its $_selectedYear configuration.',
                    style: AppTextStyles.tableData.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Expanded(
                  child: SingleChildScrollView(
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
                                onExport: _exportGrid,
                                isEditing: _capacityEditing,
                                isSaving: _capacitySaving,
                                onToggleEdit: factoryPicked
                                    ? _saveCapacity
                                    : null,
                                child: _MonthlyGrid(
                                  rows: _capacityRows,
                                  readOnly: !_capacityEditing || !factoryPicked,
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
                            onExport: _exportGrid,
                            isEditing: _performanceEditing,
                            isSaving: _performanceSaving,
                            onToggleEdit: factoryPicked
                                ? _savePerformance
                                : null,
                            child: _MonthlyGrid(
                              rows: _performanceRows,
                              readOnly: !_performanceEditing || !factoryPicked,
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
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final int selectedYear;
  final String selectedFactory;
  final List<String> factoryCodes;
  final ValueChanged<int> onYearSelected;
  final ValueChanged<String> onFactorySelected;

  const _TopBar({
    required this.selectedYear,
    required this.selectedFactory,
    required this.factoryCodes,
    required this.onYearSelected,
    required this.onFactorySelected,
  });

  @override
  Widget build(BuildContext context) {
    final years = [
      for (var y = selectedYear - 5; y <= selectedYear + 5; y++) '$y',
    ];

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
              const HeaderTitle(title: 'Add Factory Configuration'),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: const ['Dashboard', 'Factory Configuration', 'Add'],
                routes: const ['/dev/dashboard', '/dev/factory-configuration'],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FactoryDropdownButton(
                label: '$selectedYear',
                options: years,
                onSelected: (value) => onYearSelected(int.parse(value)),
              ),
              if (factoryCodes.isNotEmpty)
                FactoryDropdownButton(
                  label: selectedFactory,
                  options: factoryCodes,
                  onSelected: onFactorySelected,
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
                    icon: Icons.save_outlined,
                    label: isSaving ? 'Saving...' : 'Save',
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
  // recomputed Total cell) has to be pushed into it here. Skipped when the
  // text already parses to the new value, so typing "8." in an editable
  // cell isn't overwritten mid-edit.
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
                inputFormatters: decimalInputFormatters,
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
