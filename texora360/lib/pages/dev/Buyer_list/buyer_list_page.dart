import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../model/buyer/buyer_summary_model.dart';
import '../../../providers/buyer_list_provider.dart';
import '../../../services/fetchapi.dart';
import '../../../services/version_conflict.dart';
import '../../../widgets/version_conflict_popup.dart';
import '../../../services/table_filter_store.dart';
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
import '../../../utility/table_values.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';

/// Keeps the desktop proportions while allowing the complete table to fit a
/// laptop content area beside the compact sidebar.
List<ForecastTableColumn> _buyerListColumns(bool isLaptop) {
  final scale = isLaptop ? .78 : 1.0;
  double width(double value) => value * scale;
  return [
    ForecastTableColumn(label: '#', flex: 6, minWidth: width(54)),
    ForecastTableColumn(label: 'Buyer ID', flex: 12, minWidth: width(96)),
    ForecastTableColumn(label: 'Buyer Name', flex: 15, minWidth: width(120)),
    ForecastTableColumn(
      label: 'Contact Person',
      flex: 17,
      minWidth: width(140),
    ),
    ForecastTableColumn(label: 'Email', flex: 22, minWidth: width(190)),
    ForecastTableColumn(label: 'Phone Number', flex: 16, minWidth: width(130)),
    ForecastTableColumn(label: 'Country', flex: 14, minWidth: width(120)),
    ForecastTableColumn(label: 'Region', flex: 14, minWidth: width(120)),
    ForecastTableColumn(label: 'Action', flex: 8, minWidth: width(64)),
  ];
}

/// The buyer index page — loads real data from backend2 (GET
/// /buyers/summary via [BuyerListNotifier]. Stateful so it owns the notifier's
/// lifecycle: fetches once on first build and again whenever adding a buyer
/// (a push to /dev/buyer-list/add) pops back with true — see
/// [_openAddBuyer]. This is requirement #6's "invalidate-on-navigation"
/// refresh: one extra GET when a mutating screen closes, no polling.
class BuyerListPage extends StatefulWidget {
  const BuyerListPage({super.key});

  @override
  State<BuyerListPage> createState() => _BuyerListPageState();
}

class _BuyerListPageState extends State<BuyerListPage> {
  static const int _pageSize = 14;
  static const _pageKey = 'buyer_list';

  late final BuyerListNotifier _notifier;
  String _searchQuery = '';
  int _currentPage = 1;
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumn;
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    _notifier = BuyerListNotifier()..fetch();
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

  Future<void> _openAddBuyer() async {
    if (!await ensurePermission(context, PermissionCodes.byCreate) ||
        !mounted) {
      return;
    }
    final added = await context.push<bool>('/dev/buyer-list/add');
    if (added == true) _notifier.fetch();
  }

  Future<void> _openEditBuyer(int buyerId) async {
    if (!await ensurePermission(context, PermissionCodes.byEdit) || !mounted) {
      return;
    }
    final updated = await context.push<bool>('/dev/buyer-list/edit/$buyerId');
    if (updated == true) _notifier.fetch();
  }

  Future<void> _openBuyerDetails(int buyerId) async {
    if (!await ensurePermission(context, PermissionCodes.byViewDetails) ||
        !mounted) {
      return;
    }
    await context.push('/dev/buyer-list/buyer-details/$buyerId');
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    if (query == _searchQuery) return;
    setState(() {
      _searchQuery = query;
      _currentPage = 1;
    });
  }

  void _onPageChanged(int page) {
    if (page == _currentPage) return;
    setState(() => _currentPage = page);
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<BuyerListNotifier>.value(
      value: _notifier,
      child: Consumer<BuyerListNotifier>(
        builder: (context, notifier, _) => _BuyerListView(
          notifier: notifier,
          onAddBuyer: _openAddBuyer,
          onOpenBuyer: _openBuyerDetails,
          onEditBuyer: _openEditBuyer,
          searchQuery: _searchQuery,
          onSearchChanged: _onSearchChanged,
          activeFilters: _activeFilters,
          sortColumn: _sortColumn,
          sortAscending: _sortAscending,
          currentPage: _currentPage,
          pageSize: _pageSize,
          onPageChanged: _onPageChanged,
          onFilterApply: (column, values) {
            setState(() {
              _activeFilters = {..._activeFilters, column: values};
              _currentPage = 1;
            });
            TableFilterStore.setFilters(_pageKey, _activeFilters);
          },
          onFilterClear: (column) {
            setState(() {
              _activeFilters = {..._activeFilters}..remove(column);
              _currentPage = 1;
            });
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

class _BuyerListView extends StatelessWidget {
  final BuyerListNotifier notifier;
  final VoidCallback onAddBuyer;
  final ValueChanged<int> onOpenBuyer;
  final ValueChanged<int> onEditBuyer;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumn;
  final bool sortAscending;
  final int currentPage;
  final int pageSize;
  final ValueChanged<int> onPageChanged;
  final void Function(int columnIndex, Set<String> values) onFilterApply;
  final ValueChanged<int> onFilterClear;
  final void Function(int columnIndex, bool ascending) onSort;

  const _BuyerListView({
    required this.notifier,
    required this.onAddBuyer,
    required this.onOpenBuyer,
    required this.onEditBuyer,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.activeFilters,
    required this.sortColumn,
    required this.sortAscending,
    required this.currentPage,
    required this.pageSize,
    required this.onPageChanged,
    required this.onFilterApply,
    required this.onFilterClear,
    required this.onSort,
  });

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
          child: Padding(
            padding: Responsive.isLaptop(context)
                ? const EdgeInsets.all(16)
                : const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  onAddBuyer: onAddBuyer,
                  onSearchChanged: onSearchChanged,
                ),
                SizedBox(height: Responsive.isLaptop(context) ? 12 : 20),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(
                        Responsive.isLaptop(context) ? 6 : 8,
                      ),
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
                    child: _buildBody(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      
    );
  }

  Widget _buildBody(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    if (notifier.isLoading && notifier.buyers.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(48),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (notifier.error != null && notifier.buyers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Failed to load buyers', style: AppTextStyles.pageTitle),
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

    final filteredBuyers =
        notifier.buyers.where(_matchesSearch).where(_matchesFilters).toList()
          ..sort(_compareBuyers);
    final totalPages = filteredBuyers.isEmpty
        ? 1
        : (filteredBuyers.length + pageSize - 1) ~/ pageSize;
    final visiblePage = currentPage.clamp(1, totalPages);
    final pageStart = (visiblePage - 1) * pageSize;
    final pageEnd = (pageStart + pageSize).clamp(0, filteredBuyers.length);
    final visibleBuyers = filteredBuyers.sublist(pageStart, pageEnd);

    final filterValues = <int, List<String>>{
      for (var column = 1; column < 8; column++)
        column: _distinctColumnValues(notifier.buyers, column),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: ForecastTableWidget(
                  columns: _buyerListColumns(isLaptop),
                  rows: [
                    for (var i = 0; i < visibleBuyers.length; i++)
                      _buildRowCells(context, visibleBuyers[i], pageStart + i),
                  ],
                  onRowTap: (i) => onOpenBuyer(visibleBuyers[i].id),
                  showBottomBorder: true,
                  pinHeader: true,
                  headerHeight: isLaptop ? null : 46,
                  headerEdgePadding: isLaptop ? null : 16,
                  headerBackgroundColor: const Color(0xFFF9FAFB),
                  headerBottomBorderColor: const Color(0x0A000000),
                  headerTopRadius: 8,
                  filterValues: filterValues,
                  activeFilters: activeFilters,
                  onFilterApply: onFilterApply,
                  onFilterClear: onFilterClear,
                  onSort: onSort,
                  dataRowHeight: isLaptop ? 34 : null,
                  dataCellPadding: isLaptop
                      ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5)
                      : const EdgeInsets.only(
                          top: 10,
                          right: 4,
                          bottom: 10,
                          left: 4,
                        ),
                ),
              ),
              // A column filter that leaves nothing: the table (header and
              // filter icons) says so itself.
              if (filteredBuyers.isEmpty && activeFilters.isEmpty)
                Positioned.fill(
                  top: 48,
                  child: IgnorePointer(
                    child: Center(
                      child: Text(
                        searchQuery.isEmpty
                            ? 'No buyers available'
                            : 'No buyers match “$searchQuery”',
                        style: AppTextStyles.tableData.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (totalPages > 1)
          Padding(
            padding: EdgeInsets.all(isLaptop ? 8 : 16),
            child: Align(
              alignment: Alignment.centerRight,
              child: PaginationWidget(
                currentPage: visiblePage,
                totalPages: totalPages,
                onPageChanged: onPageChanged,
              ),
            ),
          ),
      ],
    );
  }

  bool _matchesSearch(BuyerSummary buyer) {
    if (searchQuery.isEmpty) return true;
    final normalizedQuery = searchQuery.toLowerCase();

    final searchableText = [
      buyer.id.toString(),
      'BU-${buyer.id}',
      buyer.buyerName,
      buyer.contactPersonName,
      buyer.email,
      buyer.phoneNumber,
      buyer.country,
      buyer.region,
      buyer.buyerGroup,
      buyer.brand,
      ...buyer.brands,
      ...buyer.shippingDestinations,
    ].join(' ').toLowerCase();
    final compactText = searchableText.replaceAll(RegExp(r'[^a-z0-9]'), '');

    return normalizedQuery.split(RegExp(r'\s+')).every((term) {
      if (searchableText.contains(term)) return true;
      final compactTerm = term.replaceAll(RegExp(r'[^a-z0-9]'), '');
      return compactTerm.isNotEmpty && compactText.contains(compactTerm);
    });
  }

  bool _matchesFilters(BuyerSummary buyer) {
    for (final entry in activeFilters.entries) {
      if (!entry.value.contains(_buyerColumnValue(buyer, entry.key))) {
        return false;
      }
    }
    return true;
  }

  int _compareBuyers(BuyerSummary a, BuyerSummary b) {
    final column = sortColumn;
    if (column == null) return a.id.compareTo(b.id);
    // Numbers and dates by value, text naturally.
    final comparison = compareTableValues(
      _buyerColumnValue(a, column),
      _buyerColumnValue(b, column),
    );
    return sortAscending ? comparison : -comparison;
  }

  /// Column [column]'s filter values: only what the search and the other
  /// column filters leave (cascading, like Excel).
  List<String> _distinctColumnValues(List<BuyerSummary> buyers, int column) =>
      cascadingValues<BuyerSummary>(
        rows: buyers.where(_matchesSearch),
        activeFilters: activeFilters,
        valueOf: _buyerColumnValue,
        column: column,
      );

  String _buyerColumnValue(BuyerSummary buyer, int column) {
    return switch (column) {
      0 => buyer.id.toString(),
      1 => 'BU-${buyer.id}',
      2 => buyer.buyerName,
      3 => buyer.contactPersonName,
      4 => buyer.email,
      5 => buyer.phoneNumber,
      6 => buyer.country,
      7 => buyer.region,
      _ => '',
    };
  }

  List<Widget> _buildRowCells(
    BuildContext context,
    BuyerSummary buyer,
    int index,
  ) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 14,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
    );

    // Plain text in the table's SelectionArea: a drag selects across cells
    // and rows (a cell dragged past its end copies its full text, even when
    // shown with "…"), and a click still opens the buyer (onRowTap).
    Widget text(String value) {
      return Text(
        value,
        textAlign: TextAlign.center,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return [
      text('${index + 1}'),
      text('BU-${buyer.id}'),
      text(buyer.buyerName),
      text(buyer.contactPersonName),
      text(buyer.email),
      text(buyer.phoneNumber),
      text(buyer.country),
      text(buyer.region),
      RowActionMenuButton(
        showAddPo: false,
        onSelected: (action) => _handleRowAction(context, action, buyer),
      ),
    ];
  }

  void _handleRowAction(
    BuildContext context,
    RowAction action,
    BuyerSummary buyer,
  ) async {
    switch (action) {
      case RowAction.viewPo:
      case RowAction.repeatOrder:
      case RowAction.addPo:
        break;
      case RowAction.edit:
        onEditBuyer(buyer.id);
      case RowAction.delete:
        if (!await ensurePermission(context, PermissionCodes.byDelete) ||
            !context.mounted) {
          return;
        }
        final confirmed = await showConfirmationPopup(
          context,
          message: 'Delete buyer ${buyer.buyerName}?',
        );
        if (confirmed != true) return;
        try {
          await FetchApi().deleteBuyer(buyer.id, version: buyer.version);
          notifier.fetch();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Buyer deleted successfully')),
            );
          }
        } on VersionConflictException catch (e) {
          if (!context.mounted) return;
          await showVersionConflictPopup(context, e);
          notifier.fetch();
        } on BuyerApiException catch (e) {
          if (!context.mounted) return;
          if (e.statusCode != 409) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to delete buyer: $e')),
            );
            return;
          }
          // Still Active, or still used by orders, POs, projections or
          // cost sheets (buyer_in_use): say why, so it can be deactivated.
          final reason = e.message.isEmpty
              ? 'This buyer is still in use.'
              : e.message[0].toUpperCase() + e.message.substring(1);
          await showMessagePopup(
            context,
            title: "Can't delete buyer",
            message: reason,
          );
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to delete buyer: $e')),
            );
          }
        }
        break;
    }
  }
}

class _TopBar extends StatelessWidget {
  final VoidCallback onAddBuyer;
  final ValueChanged<String> onSearchChanged;

  const _TopBar({required this.onAddBuyer, required this.onSearchChanged});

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
              HeaderTitle(title: 'Buyer List'),
              SizedBox(height: 4),
              Breadcrumb(crumbs: ['Dashboard', 'Buyer List'], routes: ['/dev/dashboard', null],),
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
                onChanged: onSearchChanged,
              ),
              PrimaryButton(
                label: 'Add Buyer',
                icon: Icons.person_add_alt_1,
                iconLeading: true,
                height: buttonHeight,
                fontSize: buttonFontSize,
                borderRadius: buttonRadius,
                iconSize: buttonIconSize,
                padding: buttonPadding,
                onPressed: onAddBuyer,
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
