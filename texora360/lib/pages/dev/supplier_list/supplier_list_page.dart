import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/permission/permission_codes.dart';
import '../../../model/status/statusmap.dart';
import '../../../model/supplier/supplier_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/table_filter_store.dart';
import '../../../services/version_conflict.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/server_table/server_list.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../widgets/version_conflict_popup.dart';

const _pageKey = 'supplier_list';

/// Supplier List backed by GET /suppliers/list and its values/export routes.
class SupplierListPage extends StatefulWidget {
  const SupplierListPage({super.key});

  @override
  State<SupplierListPage> createState() => _SupplierListPageState();
}

class _SupplierListPageState extends State<SupplierListPage> {
  final _api = FetchApi();
  late final _source = ServerListSource<SupplierSummary>.fetchApi(
    _api,
    FetchApi.supplierListPath,
    SupplierSummary.fromJson,
  );
  late String _query = ServerListStore.savedSearch(_pageKey);
  late final _searchController = TextEditingController(text: _query);
  int _reload = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _api.close();
    super.dispose();
  }

  void _reloadRows() {
    if (mounted) setState(() => _reload++);
  }

  Future<void> _openAddSupplier() async {
    if (!await ensurePermission(context, PermissionCodes.srcCreateSupplier)) {
      return;
    }
    if (!mounted) return;
    final added = await context.push<bool>('/dev/suppliers-list/add');
    if (added == true) _reloadRows();
  }

  Future<void> _openEditSupplier(SupplierSummary supplier) async {
    if (!await ensurePermission(context, PermissionCodes.srcEditSupplier)) {
      return;
    }
    if (!mounted) return;
    final updated = await context.push<bool>(
      '/dev/suppliers-list/edit/${supplier.id}',
    );
    if (updated == true) _reloadRows();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _deleteSupplier(SupplierSummary supplier) async {
    if (!await ensurePermission(context, PermissionCodes.srcDeleteSupplier)) {
      return;
    }
    if (!mounted) return;
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Delete supplier ${supplier.supplierName}?',
    );
    if (confirmed != true) return;
    try {
      await _api.deleteSupplier(supplier.id, version: supplier.version);
      if (!mounted) return;
      _toast('Supplier deleted successfully');
      _reloadRows();
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      await showVersionConflictPopup(context, e);
      if (mounted) _reloadRows();
    } on BuyerApiException catch (e) {
      if (!mounted) return;
      _toast(
        e.statusCode == 403
            ? 'Only admin can delete a supplier'
            : 'Failed to delete supplier: ${e.message}',
      );
    } catch (e) {
      if (mounted) _toast('Failed to delete supplier: $e');
    }
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() => _query = '');
    ServerListStore.clear(_pageKey);
    TableFilterStore.clearTable(_pageKey);
  }

  List<UniversalListColumn<SupplierSummary>> _columns(bool isLaptop) {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
    );

    UniversalListColumn<SupplierSummary> textColumn(
      String label,
      String key,
      int flex,
      String Function(SupplierSummary) value,
    ) => UniversalListColumn<SupplierSummary>(
      label: label,
      flex: flex,
      filterKey: key,
      valueOf: value,
      cellBuilder: (context, supplier) => Text(
        value(supplier),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );

    return [
      UniversalListColumn<SupplierSummary>.serial(flex: 4, format: (n) => '$n'),
      textColumn('Supplier Name', 'supplierName', 16, (s) => s.supplierName),
      textColumn(
        'Item Category',
        'itemCategories',
        18,
        (s) => s.itemCategories.join(', '),
      ),
      textColumn(
        'Sub Category',
        'itemSubCategories',
        18,
        (s) => s.itemSubCategories.join(', '),
      ),
      textColumn('Email', 'email', 17, (s) => s.email),
      textColumn('Phone Number', 'phoneNumber', 14, (s) => s.phoneNumber),
      textColumn(
        'Number of Employees',
        'employeeCount',
        15,
        (s) => '${s.employeeCount}',
      ),
      textColumn('Country', 'country', 17, (s) => s.country),
      textColumn('Factory Type', 'factoryType', 14, (s) => s.factoryType),
      UniversalListColumn<SupplierSummary>(
        label: 'Status',
        flex: 12,
        filterKey: 'status',
        valueOf: (s) => supplierStatusLabel(s.status, isExternal: s.isExternal),
        cellBuilder: (context, supplier) =>
            _SupplierStatusBadge(supplier: supplier, style: style),
      ),
      UniversalListColumn<SupplierSummary>(
        label: 'Action',
        flex: 7,
        valueOf: (_) => '',
        cellBuilder: (context, supplier) => RowActionMenuButton(
          showAddPo: false,
          onSelected: (action) {
            switch (action) {
              case RowAction.edit:
                _openEditSupplier(supplier);
              case RowAction.delete:
                _deleteSupplier(supplier);
              case RowAction.viewPo:
              case RowAction.addPo:
              case RowAction.repeatOrder:
                break;
            }
          },
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final controlHeight = isLaptop ? 36.0 : 46.0;
    final controlRadius = isLaptop ? 4.0 : 6.0;
    final controlFontSize = isLaptop ? 12.0 : 16.0;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final identity = const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HeaderTitle(title: 'Supplier List'),
                      SizedBox(height: 4),
                      Breadcrumb(
                        crumbs: ['Dashboard', 'Supplier List'],
                        routes: ['/dev/dashboard', null],
                      ),
                    ],
                  );
                  final controls = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SearchWidget(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        width: Responsive.isMobile(context) ? 220 : 280,
                      ),
                      ClearFiltersButton(onPressed: _clearFilters),
                      if (canDo(context, PermissionCodes.srcCreateSupplier))
                        PrimaryButton(
                          label: 'Add Supplier',
                          icon: Icons.person_add_alt_1,
                          iconLeading: true,
                          height: controlHeight,
                          fontSize: controlFontSize,
                          borderRadius: controlRadius,
                          iconSize: isLaptop ? 14 : 16,
                          padding: EdgeInsets.symmetric(
                            horizontal: isLaptop ? 12 : 16,
                            vertical: isLaptop ? 8 : 12,
                          ),
                          expandForText: true,
                          onPressed: _openAddSupplier,
                        ),
                      const NotificationIconButton(),
                      const ChatIconButton(),
                    ],
                  );

                  if (constraints.maxWidth < 860) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        identity,
                        const SizedBox(height: 12),
                        controls,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      identity,
                      const Spacer(),
                      Flexible(child: controls),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: UniversalTableWidget<SupplierSummary>(
                    pageKey: _pageKey,
                    rows: const [],
                    server: _source,
                    serverSearch: _query,
                    serverPageSize: isLaptop ? 27 : 15,
                    serverReloadToken: _reload,
                    onClearAllFilters: _clearFilters,
                    exportName: 'Supplier List',
                    pinHeader: true,
                    rowHeight: isLaptop ? 34 : 44,
                    headerHeight: 44,
                    autoRowHeight: true,
                    autoAlign: false,
                    onRowTap: (supplier) => context.go(
                      '/dev/suppliers-list/details/${supplier.id}',
                    ),
                    columns: _columns(isLaptop),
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

class _SupplierStatusBadge extends StatelessWidget {
  const _SupplierStatusBadge({required this.supplier, required this.style});

  final SupplierSummary supplier;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final color = switch (supplier.status) {
      supplierActiveStatus => const Color(0xFF2084FF),
      supplierSentForApprovalStatus => const Color(0xFF8B5CF6),
      supplierSourceVerifiedStatus => const Color(0xFF0D9488),
      supplierDraftStatus => const Color(0xFF6B7280),
      supplierRejectedStatus => const Color(0xFFEF4444),
      _ => const Color(0xFFF59E0B),
    };
    return Center(
      child: Container(
        width: 92,
        height: 22,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            supplierStatusLabel(
              supplier.status,
              isExternal: supplier.isExternal,
            ),
            style: style.copyWith(color: color, fontSize: 10),
          ),
        ),
      ),
    );
  }
}
