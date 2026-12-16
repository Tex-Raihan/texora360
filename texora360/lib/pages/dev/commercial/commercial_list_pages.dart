import 'package:flutter/material.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/pages/dev/commercial/supplier_pi_dialog.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Materials Booking (backend2 GET /materials-bookings/list): every
/// supplier's material bookings — the approved quotations' allocations.
class MaterialsBookingListPage extends StatelessWidget {
  final FetchApi? api;

  const MaterialsBookingListPage({super.key, this.api});

  @override
  Widget build(BuildContext context) => _ServerListScreen(
    api: api,
    title: 'Materials Booking',
    pageKey: 'materials_booking',
    path: '/materials-bookings/list',
    columns: const [
      _Col('Booking ID', 'bookingId', 9),
      _Col('Supplier', 'supplierName', 11),
      _Col('Reference Bid ID', 'bidId', 9),
      _Col('Buyer', 'buyer', 9),
      _Col('Category', 'category', 8),
      _Col('Item Name', 'itemName', 12),
      _Col('Factory', 'factory', 7),
      _Col('Booking Date', 'bookingDate', 8, kind: _Kind.date),
      _Col('Booking Qty', 'quantity', 8, kind: _Kind.number, unitKey: 'unit'),
      _Col('Unit Price', 'unitPrice', 7, kind: _Kind.number),
      _Col('Required Date', 'requiredDate', 8, kind: _Kind.date),
    ],
  );
}

/// PI Management (backend2 GET /pis/list): every PI record with the cost
/// sheet line it is for. A PI a supplier submitted opens on a tap.
class PiManagementListPage extends StatelessWidget {
  final FetchApi? api;

  const PiManagementListPage({super.key, this.api});

  @override
  Widget build(BuildContext context) => _ServerListScreen(
    api: api,
    title: 'PI Management',
    pageKey: 'pi_management',
    path: '/pis/list',
    action: PrimaryButton(
      label: 'Add PI',
      icon: Icons.add,
      iconLeading: true,
      backgroundColor: const Color(0xFF171717),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 5,
      fontSize: 12,
      onPressed: () => context.go('/dev/pi-management/add'),
    ),
    onRowTap: (context, api, row) async =>
        switch (row['supplierPiId']) {
          final num id => await showSupplierPiDialog(context, api, id.toInt()),
          _ => false,
        },
    columns: const [
      _Col('PI Number', 'piNumber', 9),
      _Col('Supplier', 'supplierName', 11),
      _Col('USN', 'usn', 9),
      _Col('Item Name', 'itemName', 12),
      _Col('Category', 'category', 8),
      _Col('Buyer', 'buyer', 9),
      _Col('CS Number', 'csNumber', 8),
      _Col('PI Qty', 'qty', 8, kind: _Kind.number, unitKey: 'unit'),
      _Col('Currency', 'currency', 6),
      _Col('PI Value', 'value', 8, kind: _Kind.number),
      _Col('Submit Date', 'submitDate', 8, kind: _Kind.date),
      _Col('Approve Date', 'approveDate', 8, kind: _Kind.date),
      _Col('Status', 'status', 11),
    ],
  );
}

enum _Kind { text, number, date }

/// One column: its header, its key on the server (the row's JSON field),
/// its flex, and how its value is shown.
class _Col {
  final String label;
  final String key;
  final int flex;
  final _Kind kind;

  /// A number column's unit, read from this JSON field (e.g. "MTR").
  final String? unitKey;

  const _Col(
    this.label,
    this.key,
    this.flex, {
    this.kind = _Kind.text,
    this.unitKey,
  });
}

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

String _show(Map<String, dynamic> row, _Col col) {
  final raw = row[col.key];
  switch (col.kind) {
    case _Kind.date:
      final d = DateTime.tryParse('${raw ?? ''}')?.toLocal();
      return d == null
          ? '-'
          : '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';
    case _Kind.number:
      if (raw is! num) return '-';
      final text = raw == raw.roundToDouble()
          ? raw.round().toString()
          : raw.toStringAsFixed(2);
      final grouped = text.replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
      final unit = col.unitKey == null ? '' : '${row[col.unitKey] ?? ''}';
      return unit.trim().isEmpty ? grouped : '$grouped ${unit.trim()}';
    case _Kind.text:
      final text = '${raw ?? ''}'.trim();
      return text.isEmpty ? '-' : text;
  }
}

/// A list page on the shared server-side table: title, search box, and
/// the table (Excel-style filters, sort, paging, chips, Clear filters and
/// Export all from the server over every row).
class _ServerListScreen extends StatefulWidget {
  final FetchApi? api;
  final String title;
  final String pageKey;
  final String path;
  final List<_Col> columns;
  /// Answers true when the list is to be loaded again.
  final Future<bool> Function(BuildContext, FetchApi, Map<String, dynamic>)?
  onRowTap;

  /// A button next to the search box.
  final Widget? action;

  const _ServerListScreen({
    required this.api,
    required this.title,
    required this.pageKey,
    required this.path,
    required this.columns,
    this.onRowTap,
    this.action,
  });

  @override
  State<_ServerListScreen> createState() => _ServerListScreenState();
}

class _ServerListScreenState extends State<_ServerListScreen> {
  static const _pageSize = 20;
  int _reload = 0;

  late final FetchApi _api = widget.api ?? FetchApi();
  late final _source = ServerListSource<Map<String, dynamic>>.fetchApi(
    _api,
    widget.path,
    (json) => json,
  );

  /// Kept when the user opens a row and comes Back.
  late String _search = ServerListStore.savedSearch(widget.pageKey);
  late final _searchController = TextEditingController(text: _search);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final crumbs = ['Dashboard', widget.title];
    final cellStyle = AppTextStyles.tableData.copyWith(
      color: const Color(0xFF2F2F2F),
    );

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HeaderTitle(title: widget.title),
                      Breadcrumb(crumbs: crumbs),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SearchWidget(
                          hintText: 'Search now',
                          controller: _searchController,
                          onChanged: (v) => setState(() => _search = v),
                        ),
                        ?widget.action,
                        NotificationIconButton(onTap: () {}),
                        ChatIconButton(onTap: () {}),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: UniversalTableWidget<Map<String, dynamic>>(
                    pageKey: widget.pageKey,
                    rows: const [],
                    pinHeader: true,
                    server: _source,
                    serverSearch: _search,
                    serverPageSize: _pageSize,
                    serverReloadToken: _reload,
                    exportName: widget.title,
                    onRowTap: widget.onRowTap == null
                        ? null
                        : (row) async {
                            if (await widget.onRowTap!(context, _api, row) &&
                                mounted) {
                              setState(() => _reload++);
                            }
                          },
                    // "Clear filters" empties the search box too.
                    onClearAllFilters: () {
                      _searchController.clear();
                      setState(() => _search = '');
                    },
                    columns: [
                      // The table numbers the rows: across pages, and from
                      // 01 for a filtered result.
                      UniversalListColumn<Map<String, dynamic>>.serial(flex: 4),
                      for (final col in widget.columns)
                        UniversalListColumn<Map<String, dynamic>>(
                          label: col.label,
                          flex: col.flex,
                          filterKey: col.key,
                          valueOf: (row) => _show(row, col),
                          cellBuilder: (context, row) => Text(
                            _show(row, col),
                            style: cellStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
