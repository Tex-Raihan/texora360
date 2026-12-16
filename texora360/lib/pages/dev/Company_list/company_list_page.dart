import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:provider/provider.dart';

import '../../../model/company/company_summary_model.dart';
import '../../../providers/app_state_provider.dart';
import '../../../providers/company_list_provider.dart';
import '../../../services/table_filter_store.dart';
import '../../../utility/table_values.dart';
import 'add_company_dialog.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';

const List<ForecastTableColumn> _companyListColumns = [
  ForecastTableColumn(label: '#', flex: 6, minWidth: 54),
  ForecastTableColumn(label: 'Factory ID', flex: 12, minWidth: 96),
  ForecastTableColumn(label: 'Factory Name', flex: 15, minWidth: 120),
  ForecastTableColumn(label: 'Short Name', flex: 12, minWidth: 100),
  ForecastTableColumn(label: 'Address', flex: 14, minWidth: 96),
  ForecastTableColumn(label: 'Contact Person', flex: 17, minWidth: 140),
  ForecastTableColumn(label: 'Email', flex: 22, minWidth: 190),
  ForecastTableColumn(label: 'Phone Number', flex: 16, minWidth: 130),
  ForecastTableColumn(label: 'Country', flex: 14, minWidth: 120),
  ForecastTableColumn(label: 'Region', flex: 14, minWidth: 120),
  ForecastTableColumn(label: 'Action', flex: 8, minWidth: 64),
];

/// The company index page — mirrors [BuyerListPage]'s structure. No
/// backend endpoint exists for companies yet, so [CompanyListNotifier]
/// serves mock rows until a real API is wired up.
class CompanyListPage extends StatefulWidget {
  const CompanyListPage({super.key});

  @override
  State<CompanyListPage> createState() => _CompanyListPageState();
}

/// The text column [column] shows for [company] (indexes match
/// [_companyListColumns]); '' for # and Action.
String _companyValue(CompanySummary company, int column) => switch (column) {
  1 => 'Fac-${company.id}',
  2 => company.companyName,
  3 => company.shortName,
  4 => company.contactPersonName,
  5 => company.email,
  6 => company.phoneNumber,
  7 => company.address,
  8 => company.country,
  9 => company.region,
  _ => '',
};

class _CompanyListPageState extends State<CompanyListPage> {
  static const _pageKey = 'company_list';

  late final CompanyListNotifier _notifier;

  /// The column filters and sort (B5), kept per page in TableFilterStore.
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumn;
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    _notifier = CompanyListNotifier()..fetch();
    _activeFilters = Map.of(TableFilterStore.getFilters(_pageKey));
    final sort = TableFilterStore.getSort(_pageKey);
    _sortColumn = sort.columnIndex;
    _sortAscending = sort.ascending;
  }

  @override
  void dispose() {
    _notifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CompanyListNotifier>.value(
      value: _notifier,
      child: Consumer<CompanyListNotifier>(
        builder: (context, notifier, _) => _CompanyListView(
          notifier: notifier,
          activeFilters: _activeFilters,
          sortColumn: _sortColumn,
          sortAscending: _sortAscending,
          onFilterApply: (column, values) {
            setState(
              () => _activeFilters = {..._activeFilters, column: values},
            );
            TableFilterStore.setFilters(_pageKey, _activeFilters);
          },
          onFilterClear: (column) {
            setState(
              () => _activeFilters = {..._activeFilters}..remove(column),
            );
            TableFilterStore.setFilters(_pageKey, _activeFilters);
          },
          onSort: (column, ascending) {
            setState(() {
              _sortColumn = column;
              _sortAscending = ascending;
            });
            TableFilterStore.setSort(_pageKey, column, ascending);
          },
        ),
      ),
    );
  }
}

class _CompanyListView extends StatelessWidget {
  final CompanyListNotifier notifier;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumn;
  final bool sortAscending;
  final void Function(int column, Set<String> values) onFilterApply;
  final void Function(int column) onFilterClear;
  final void Function(int column, bool ascending) onSort;

  const _CompanyListView({
    required this.notifier,
    required this.activeFilters,
    required this.sortColumn,
    required this.sortAscending,
    required this.onFilterApply,
    required this.onFilterClear,
    required this.onSort,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(notifier: notifier),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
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
                  child: _buildBody(context, state),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppStateProvider state) {
    if (notifier.isLoading && notifier.companies.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(48),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (notifier.error != null && notifier.companies.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Failed to load companies', style: AppTextStyles.pageTitle),
              const SizedBox(height: 8),
              Text(
                notifier.error!,
                style: AppTextStyles.tableData.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              SecondaryButton(label: 'Retry', onPressed: notifier.fetch),
            ],
          ),
        ),
      );
    }

    // Column filters, then the sort (numbers and dates by value); by id
    // when no column is sorted.
    final sortedCompanies = [
      for (final c in notifier.companies)
        if (activeFilters.entries.every(
          (e) => e.value.contains(_companyValue(c, e.key)),
        ))
          c,
    ];
    final column = sortColumn;
    if (column == null) {
      sortedCompanies.sort((a, b) => a.id.compareTo(b.id));
    } else {
      sortedCompanies.sort((a, b) {
        final c = compareTableValues(
          _companyValue(a, column),
          _companyValue(b, column),
        );
        return sortAscending ? c : -c;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ForecastTableWidget(
            columns: _companyListColumns,
            rows: [
              for (var i = 0; i < sortedCompanies.length; i++)
                _buildRowCells(context, sortedCompanies[i], i),
            ],
            showBottomBorder: true,
            pinHeader: true,
            // Column filters (B5): each column offers only what the other
            // filters leave.
            filterValues: {
              for (var c = 1; c < _companyListColumns.length - 1; c++)
                c: cascadingValues<CompanySummary>(
                  rows: notifier.companies,
                  activeFilters: activeFilters,
                  valueOf: _companyValue,
                  column: c,
                ),
            },
            activeFilters: activeFilters,
            onFilterApply: onFilterApply,
            onFilterClear: onFilterClear,
            onSort: onSort,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerRight,
            child: PaginationWidget(
              currentPage: state.currentPage,
              totalPages: state.totalPages,
              onPageChanged: context.read<AppStateProvider>().setPage,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildRowCells(
    BuildContext context,
    CompanySummary company,
    int index,
  ) {
    Widget text(String value) {
      return Text(
        value,
        textAlign: TextAlign.center,
        style: AppTextStyles.tableData.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w500,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return [
      text('${index + 1}'),
      text('Fac-${company.id}'),
      text(company.companyName),
      text(company.shortName),
      text(company.address),
      text(company.contactPersonName),
      text(company.email),
      text(company.phoneNumber),
      text(company.country),
      text(company.region),
      RowActionMenuButton(
        showAddPo: false,
        onSelected: (action) => _handleRowAction(context, action, company),
      ),
    ];
  }

  Future<void> _handleRowAction(
    BuildContext context,
    RowAction action,
    CompanySummary company,
  ) async {
    final code = switch (action) {
      RowAction.edit => PermissionCodes.facEdit,
      RowAction.delete => PermissionCodes.facDelete,
      _ => null,
    };
    if (code != null &&
        (!await ensurePermission(context, code) || !context.mounted)) {
      return;
    }
    switch (action) {
      case RowAction.viewPo:
      case RowAction.repeatOrder:
      case RowAction.addPo:
        break;
      case RowAction.edit:
        final result = await showAddCompanyDialog(
          context,
          initial: AddCompanyResult(
            companyName: company.companyName,
            shortName: company.shortName,
            address: company.address,
          ),
        );
        if (result == null) return;
        try {
          await notifier.updateCompany(
            id: company.id,
            companyName: result.companyName,
            shortName: result.shortName,
            address: result.address,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Company updated successfully')),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update company: $e')),
            );
          }
        }
      case RowAction.delete:
        // A factory allocated to an order book or a cost sheet can't be
        // deleted — tell the user what is holding it instead of offering
        // the confirmation.
        final FactoryUsage usage;
        try {
          usage = await notifier.fetchFactoryUsage(
            shortName: company.shortName,
            companyName: company.companyName,
          );
        } catch (e) {
          if (context.mounted) {
            await showMessagePopup(
              context,
              title: 'Unable to Delete',
              message:
                  "Couldn't check whether ${company.companyName} is "
                  'allocated to any cost sheet or order book, so the factory '
                  'was not deleted. Please try again.\n\n$e',
            );
          }
          return;
        }
        if (usage.isInUse) {
          if (context.mounted) {
            await showMessagePopup(
              context,
              title: 'Cannot Delete Factory',
              message: _factoryInUseMessage(company, usage),
            );
          }
          return;
        }

        if (!context.mounted) return;
        final confirmed = await showConfirmationPopup(
          context,
          message: 'Delete factory ${company.companyName}?',
        );
        if (confirmed != true) return;
        try {
          await notifier.deleteCompany(company.id);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Company deleted successfully')),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to delete company: $e')),
            );
          }
        }
    }
  }

  /// Spells out what is holding the factory, naming a few of the orders so
  /// the user can go and reallocate them.
  String _factoryInUseMessage(CompanySummary company, FactoryUsage usage) {
    final held = <String>[
      if (usage.costSheetCount > 0)
        '${usage.costSheetCount} cost '
            '${usage.costSheetCount == 1 ? 'sheet' : 'sheets'}',
      if (usage.orderCount > 0)
        '${usage.orderCount} order book '
            '${usage.orderCount == 1 ? 'entry' : 'entries'}',
    ];

    final buffer = StringBuffer()
      ..write('${company.companyName} is allocated to ')
      ..write(held.join(' and '))
      ..write(', so it cannot be deleted.');

    if (usage.orderCount > 0) {
      const maxListed = 5;
      final listed = usage.orderLabels.take(maxListed).join(', ');
      final remaining = usage.orderCount - maxListed;
      buffer
        ..write('\n\nAllocated to: $listed')
        ..write(remaining > 0 ? ' and $remaining more.' : '.');
    }

    buffer.write(
      '\n\nReallocate or remove those records first, then delete the '
      'factory.',
    );
    return buffer.toString();
  }
}

class _TopBar extends StatelessWidget {
  final CompanyListNotifier notifier;

  const _TopBar({required this.notifier});

  Future<void> _openAddCompany(BuildContext context) async {
    if (!await ensurePermission(context, PermissionCodes.facCreate) ||
        !context.mounted) {
      return;
    }
    final result = await showAddCompanyDialog(context);
    if (result == null) return;

    try {
      await notifier.addCompany(
        companyName: result.companyName,
        shortName: result.shortName,
        address: result.address,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Company added successfully')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to add company: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final buttonHeight = isLaptop ? 36.0 : 46.0;
    final buttonFontSize = isLaptop ? 12.0 : 16.0;
    final buttonRadius = isLaptop ? 4.0 : 6.0;
    final buttonIconSize = isLaptop ? 14.0 : 16.0;
    final buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Factory List'),
              SizedBox(height: 4),
              Breadcrumb(crumbs: ['Dashboard', 'Factory List'], routes: ['/dev/dashboard', null],
),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                width: Responsive.isMobile(context)
                    ? 220
                    : (isLaptop ? 280 : 320),
              ),
              PrimaryButton(
                label: 'Add Factory',
                icon: Icons.add_business,
                iconLeading: true,
                height: buttonHeight,
                fontSize: buttonFontSize,
                borderRadius: buttonRadius,
                iconSize: buttonIconSize,
                padding: buttonPadding,
                onPressed: () => _openAddCompany(context),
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
