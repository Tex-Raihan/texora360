import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../../../model/cost_sheet/material_master_list.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/sap/sap_models.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';

/// A picked Excel file: its bytes and name.
typedef PickedSapFile = ({List<int> bytes, String name});

/// Opens the file picker for an .xlsx; null when the user cancels.
typedef SapFilePicker = Future<PickedSapFile?> Function();

/// Saves a downloaded .xlsx under [name] (without the extension).
typedef SapFileSaver = Future<void> Function(Uint8List bytes, String name);

Future<void> _saveXlsx(Uint8List bytes, String name) =>
    FileSaver.instance.saveFile(
      name: name,
      bytes: bytes,
      fileExtension: 'xlsx',
      includeExtension: true,
      mimeType: MimeType.microsoftExcel,
    );

Future<PickedSapFile?> _pickXlsx() async {
  final picked = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['xlsx'],
  );
  if (picked == null) return null;
  return (bytes: await picked.readAsBytes(), name: picked.name);
}

/// MM List (sidebar: Materials Master → MM List, route /dev/sap/data): the
/// Bill of Materials imported from SAP's Excel export (backend2 /sap/bom),
/// and the Material List — the material master list of trims and Value
/// Addition items (backend2 /sap/material-master-list), the catalogue
/// behind Add Stitching Trim's categories. Browse with search, column
/// filters and paging; export the filtered Material List; upload an Excel
/// sheet (a Material List upload adds new codes); delete rows;
/// clear the BOM.
class SapDataPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi], the platform
  /// file picker and the platform file saver.
  final FetchApi? api;
  final SapFilePicker? pickFile;
  final SapFileSaver? saveFile;

  const SapDataPage({super.key, this.api, this.pickFile, this.saveFile});

  @override
  State<SapDataPage> createState() => _SapDataPageState();
}

class _SapDataPageState extends State<SapDataPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  static const _pageSize = 50;

  /// The Material List table's filterable columns: column index → the
  /// backend's filter parameter.
  static const _filterParams = {
    1: 'materialCode',
    2: 'section',
    3: 'group',
    4: 'category',
    5: 'type',
    7: 'uom',
    9: 'supplierCount',
  };

  SapDataKind _kind = SapDataKind.bom;
  int _page = 1;
  String _search = '';
  Timer? _searchDebounce;

  bool _loading = false;
  bool _exporting = false;
  String? _error;
  SapPage<SapBom>? _bom;
  SapPage<MaterialMasterRow>? _materialList;

  /// The Material List's column filters: column index → chosen values, as
  /// shown (Section by its name).
  Map<int, Set<String>> _activeFilters = {};

  /// Each filterable column's choices, by filter parameter; null until
  /// loaded.
  Map<String, List<String>>? _filterChoices;

  /// The Material List's sort: column index and direction; code order when
  /// null.
  int? _sortColumn;
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  bool _can(String code) =>
      PermissionService.maybeOf(context, listen: false)?.can(code) ?? true;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_kind == SapDataKind.bom) {
        final page = await _api.fetchSapBom(
          page: _page,
          pageSize: _pageSize,
          search: _search,
        );
        if (mounted) setState(() => _bom = page);
      } else {
        if (_filterChoices == null) unawaited(_loadFilterChoices());
        final page = await _api.fetchSapMaterialMasterList(
          page: _page,
          pageSize: _pageSize,
          search: _search,
          filters: _filterQuery(),
          sort: _filterParams[_sortColumn],
          ascending: _sortAscending,
        );
        if (mounted) setState(() => _materialList = page);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Loads the column filters' choices. A failure only leaves the filter
  /// icons off; the list itself still loads.
  Future<void> _loadFilterChoices() async {
    try {
      final choices = await _api.fetchSapMaterialMasterListFilterValues();
      if (mounted) setState(() => _filterChoices = choices);
    } catch (_) {}
  }

  /// [_activeFilters] as the backend's filter parameters, Section names
  /// turned back into their codes.
  Map<String, Set<String>> _filterQuery() {
    final query = <String, Set<String>>{};
    _activeFilters.forEach((column, values) {
      final param = _filterParams[column];
      if (param == null) return;
      query[param] = param == 'section'
          ? values.map(materialSectionCode).toSet()
          : values;
    });
    return query;
  }

  /// The table's filter choices: column index → values, as shown.
  Map<int, List<String>> _filterValues() {
    final choices = _filterChoices;
    if (choices == null) return const {};
    return {
      for (final e in _filterParams.entries)
        e.key: e.value == 'section'
            ? (choices['section'] ?? const [])
                  .map(materialSectionLabel)
                  .toList()
            : choices[e.value] ?? const [],
    };
  }

  bool get _hasFilters => _activeFilters.isNotEmpty;

  void _applyFilter(int column, Set<String> values) {
    // Every choice ticked is no filter at all (and keeps a ~1,250-code
    // Material Code list out of the URL).
    final all = _filterValues()[column] ?? const [];
    final everything = all.isNotEmpty && all.every(values.contains);
    setState(() {
      _activeFilters = values.isEmpty || everything
          ? ({..._activeFilters}..remove(column))
          : {..._activeFilters, column: values};
      _page = 1;
    });
    _load();
  }

  void _clearFilter(int column) {
    setState(() {
      _activeFilters = {..._activeFilters}..remove(column);
      _page = 1;
    });
    _load();
  }

  void _clearFilters() {
    setState(() {
      _activeFilters = {};
      _page = 1;
    });
    _load();
  }

  void _sort(int column, bool ascending) {
    setState(() {
      _sortColumn = column;
      _sortAscending = ascending;
      _page = 1;
    });
    _load();
  }

  /// Export Current List: every Material List row matching the search and
  /// filters (all pages), as an .xlsx in the upload's layout.
  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final bytes = await _api.downloadSapMaterialMasterListExcel(
        search: _search,
        filters: _filterQuery(),
        sort: _filterParams[_sortColumn],
        ascending: _sortAscending,
      );
      await (widget.saveFile ?? _saveXlsx)(bytes, 'MM_List');
    } catch (e) {
      _snack('Could not export the list: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _setKind(SapDataKind kind) {
    if (kind == _kind) return;
    setState(() {
      _kind = kind;
      _page = 1;
    });
    _load();
  }

  void _onSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      _search = value;
      _page = 1;
      _load();
    });
  }

  void _setPage(int page) {
    setState(() => _page = page);
    _load();
  }

  void _snack(String message) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openUpload() async {
    final result = await showDialog<SapImportResult>(
      context: context,
      builder: (_) => SapUploadDialog(
        api: _api,
        initialKind: _kind,
        pickFile: widget.pickFile ?? _pickXlsx,
      ),
    );
    if (result != null && mounted) {
      // The list changed, so the filters' choices may have too.
      _filterChoices = null;
      _load();
    }
  }

  Future<void> _editMaterial(MaterialMasterRow material) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SapMaterialEditDialog(material: material, api: _api),
    );
    if (saved != true || !mounted) return;
    _filterChoices = null;
    _snack('Material updated successfully');
    await _load();
  }

  void _showSuppliers(MaterialMasterRow material) {
    final suppliers = material.supplierDetails ?? const <MaterialSupplier>[];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Suppliers for ${material.materialCode}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (suppliers.isEmpty)
                  Text(
                    material.supplierCount == 0
                        ? 'No suppliers found for this material.'
                        : 'Supplier names are unavailable. Please refresh the list.',
                  ),
                for (final supplier in suppliers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.business_outlined),
                    title: Text(
                      supplier.name.isEmpty
                          ? 'Supplier #${supplier.id}'
                          : supplier.name,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(int id, String label) async {
    final ok = await showConfirmationPopup(context, message: 'Delete $label?');
    if (ok != true || !mounted) return;
    try {
      await _api.deleteSapRow(_kind, id);
      _snack('Deleted $label');
      if (_kind == SapDataKind.materialList) _filterChoices = null;
      await _load();
    } catch (e) {
      _snack('Could not delete: $e');
    }
  }

  Future<void> _clearAll() async {
    final ok = await showConfirmationPopup(
      context,
      message:
          'Delete every ${_kind.label} row? Upload the Excel file again to '
          'bring them back.',
    );
    if (ok != true || !mounted) return;
    try {
      final deleted = await _api.clearSapData(_kind);
      _snack('Deleted $deleted ${_kind.label} rows');
      _page = 1;
      await _load();
    } catch (e) {
      _snack('Could not clear: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _topBar(context),
              const SizedBox(height: 16),
              _kindToggle(),
              const SizedBox(height: 16),
              Expanded(child: _card(child: _body())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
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
              HeaderTitle(title: 'MM List'),
              SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Materials Master', 'MM List'],
                routes: ['/dev/dashboard'],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                hintText: _kind == SapDataKind.bom
                    ? 'Search material, plant, component'
                    : 'Search code, category, type',
                width: Responsive.isMobile(context)
                    ? 220
                    : (isLaptop ? 280 : 320),
                onChanged: _onSearch,
              ),
              if (_kind == SapDataKind.materialList && _hasFilters)
                ClearFiltersButton(
                  height: isLaptop ? 36 : 46,
                  onPressed: _clearFilters,
                ),
              if (_kind == SapDataKind.materialList)
                SecondaryButton(
                  label: _exporting ? 'Exporting…' : 'Export Current List',
                  icon: Icons.download_outlined,
                  iconLeading: true,
                  height: isLaptop ? 36 : 46,
                  onPressed: _exporting ? null : _export,
                ),
              // The Material List has no "delete all": emptying it would
              // leave Add Stitching Trim with no categories; an upload
              // adds new material codes instead.
              if (_kind == SapDataKind.bom &&
                  _can(PermissionCodes.sapDeleteData))
                SecondaryButton(
                  label: 'Clear all',
                  icon: Icons.delete_sweep_outlined,
                  iconLeading: true,
                  height: isLaptop ? 36 : 46,
                  onPressed: _clearAll,
                ),
              if (_can(PermissionCodes.sapUploadData))
                PrimaryButton(
                  label: 'Upload Excel',
                  icon: Icons.upload_file,
                  iconLeading: true,
                  height: isLaptop ? 36 : 46,
                  onPressed: _openUpload,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kindToggle() {
    final counts = {
      SapDataKind.bom: _bom?.totalCount,
      SapDataKind.materialList: _materialList?.totalCount,
    };
    return Wrap(
      spacing: 8,
      children: [
        for (final kind in SapDataKind.values)
          ChoiceChip(
            label: Text(
              counts[kind] == null
                  ? kind.label
                  : '${kind.label} (${counts[kind]})',
            ),
            selected: _kind == kind,
            onSelected: (_) => _setKind(kind),
          ),
      ],
    );
  }

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  Widget _body() {
    final page = _kind == SapDataKind.bom ? _bom : _materialList;
    if (_loading && page == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && page == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Failed to load ${_kind.label}',
              style: AppTextStyles.pageTitle,
            ),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            SecondaryButton(label: 'Retry', onPressed: _load),
          ],
        ),
      );
    }
    final filtered = _kind == SapDataKind.materialList && _hasFilters;
    if (page == null || page.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _search.isNotEmpty || filtered
                  ? 'No matches'
                  : _kind == SapDataKind.bom
                  ? 'No BOM data yet. Upload the SAP Excel export.'
                  : 'The material list is empty. Upload the material list Excel.',
              style: AppTextStyles.tableData.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (filtered) ...[
              const SizedBox(height: 8),
              ClearFiltersButton(onPressed: _clearFilters),
            ],
          ],
        ),
      );
    }
    final canDelete = _can(PermissionCodes.sapDeleteData);
    final table = _kind == SapDataKind.bom
        ? _bomTable(_bom!, canDelete)
        : _materialListTable(_materialList!, canDelete);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: table),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerRight,
            child: PaginationWidget(
              currentPage: _page,
              totalPages: page.pageCount,
              onPageChanged: _setPage,
            ),
          ),
        ),
      ],
    );
  }

  Widget _cell(String value) => Text(
    value,
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppTextStyles.tableData.copyWith(
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w500,
    ),
  );

  static String _number(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  }

  Widget _deleteButton(int id, String label) => IconButton(
    tooltip: 'Delete',
    icon: const Icon(Icons.delete_outline, size: 18),
    color: AppColors.textSecondary,
    onPressed: () => _delete(id, label),
  );

  Widget _bomTable(SapPage<SapBom> page, bool canDelete) {
    final offset = (_page - 1) * _pageSize;
    return ForecastTableWidget(
      pinHeader: true,
      showBottomBorder: true,
      columns: [
        const ForecastTableColumn(label: '#', flex: 5, minWidth: 50),
        const ForecastTableColumn(
          label: 'FG/SFG Material',
          flex: 16,
          minWidth: 140,
        ),
        const ForecastTableColumn(label: 'Plant', flex: 8, minWidth: 80),
        const ForecastTableColumn(label: 'BOM Usage', flex: 8, minWidth: 90),
        const ForecastTableColumn(label: 'Valid From', flex: 10, minWidth: 100),
        const ForecastTableColumn(label: 'Component', flex: 16, minWidth: 140),
        const ForecastTableColumn(
          label: 'Consumption Qty',
          flex: 11,
          minWidth: 120,
        ),
        const ForecastTableColumn(label: 'Wastage %', flex: 9, minWidth: 90),
        if (canDelete)
          const ForecastTableColumn(label: 'Action', flex: 6, minWidth: 64),
      ],
      rows: [
        for (var i = 0; i < page.items.length; i++)
          [
            _cell('${offset + i + 1}'),
            _cell(page.items[i].fgSfgMaterial),
            _cell(page.items[i].plant),
            _cell(page.items[i].bomUsage),
            _cell(page.items[i].validFrom),
            _cell(page.items[i].component),
            _cell(_number(page.items[i].consumptionQty)),
            _cell(_number(page.items[i].wastagePercent)),
            if (canDelete)
              _deleteButton(
                page.items[i].id,
                'BOM line ${page.items[i].fgSfgMaterial} / ${page.items[i].component}',
              ),
          ],
      ],
    );
  }

  Widget _materialListTable(SapPage<MaterialMasterRow> page, bool canDelete) {
    final offset = (_page - 1) * _pageSize;
    final canEdit = _can(PermissionCodes.sapUploadData);
    return ForecastTableWidget(
      pinHeader: true,
      showBottomBorder: true,
      filterValues: _filterValues(),
      activeFilters: _activeFilters,
      onFilterApply: _applyFilter,
      onFilterClear: _clearFilter,
      onSort: _sort,
      columns: [
        const ForecastTableColumn(label: '#', flex: 5, minWidth: 50),
        const ForecastTableColumn(
          label: 'Material Code',
          flex: 12,
          minWidth: 130,
        ),
        const ForecastTableColumn(label: 'Section', flex: 13, minWidth: 150),
        const ForecastTableColumn(label: 'Group', flex: 13, minWidth: 140),
        const ForecastTableColumn(label: 'Category', flex: 12, minWidth: 130),
        const ForecastTableColumn(label: 'Type', flex: 13, minWidth: 140),
        const ForecastTableColumn(
          label: 'Construction',
          flex: 13,
          minWidth: 140,
        ),
        const ForecastTableColumn(label: 'UoM', flex: 7, minWidth: 80),
        const ForecastTableColumn(
          label: 'Merged Codes',
          flex: 14,
          minWidth: 150,
        ),
        const ForecastTableColumn(
          label: 'Total count of Supplier',
          flex: 16,
          minWidth: 190,
        ),
        if (canEdit || canDelete)
          const ForecastTableColumn(label: 'Action', flex: 9, minWidth: 104),
      ],
      rows: [
        for (var i = 0; i < page.items.length; i++)
          [
            _cell('${offset + i + 1}'),
            _cell(page.items[i].materialCode),
            _cell(page.items[i].sectionLabel),
            _cell(page.items[i].groupName),
            _cell(page.items[i].category),
            _cell(page.items[i].type),
            _cell(page.items[i].construction),
            _cell(page.items[i].uom),
            _cell(page.items[i].mergedCodes),
            TextButton(
              onPressed: () => _showSuppliers(page.items[i]),
              child: Text('${page.items[i].supplierCount}'),
            ),
            if (canEdit || canDelete)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (canEdit)
                    IconButton(
                      tooltip: 'Edit material',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      color: AppColors.textSecondary,
                      onPressed: () => _editMaterial(page.items[i]),
                    ),
                  if (canDelete)
                    _deleteButton(
                      page.items[i].id,
                      'material ${page.items[i].materialCode} '
                      '(${page.items[i].category})',
                    ),
                ],
              ),
          ],
      ],
    );
  }
}

/// Edits one material row and closes only after a successful update.
class SapMaterialEditDialog extends StatefulWidget {
  final MaterialMasterRow material;
  final FetchApi api;

  const SapMaterialEditDialog({
    super.key,
    required this.material,
    required this.api,
  });

  @override
  State<SapMaterialEditDialog> createState() => _SapMaterialEditDialogState();
}

class _SapMaterialEditDialogState extends State<SapMaterialEditDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;
  late final Map<String, TextEditingController> _fields = {
    'Material Code': TextEditingController(text: widget.material.materialCode),
    'Group': TextEditingController(text: widget.material.groupName),
    'Category': TextEditingController(text: widget.material.category),
    'Type': TextEditingController(text: widget.material.type),
    'Construction': TextEditingController(text: widget.material.construction),
    'UoM': TextEditingController(text: widget.material.uom),
    'Merged Codes': TextEditingController(text: widget.material.mergedCodes),
  };
  late String _section = widget.material.section;

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String value(String field) => _fields[field]!.text.trim();
    try {
      await widget.api.updateSapMaterialMasterRow(
        MaterialMasterRow(
          id: widget.material.id,
          materialCode: value('Material Code'),
          section: _section,
          groupName: value('Group'),
          category: value('Category'),
          type: value('Type'),
          construction: value('Construction'),
          uom: value('UoM'),
          mergedCodes: value('Merged Codes'),
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not update material: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sections = {
      ...materialSectionLabels,
      if (!materialSectionLabels.containsKey(_section))
        _section: _section.isEmpty ? 'Not assigned' : _section,
    };
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Update Material'),
        content: SizedBox(
          width: 640,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth >= 520
                      ? (constraints.maxWidth - 16) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final entry in _fields.entries) ...[
                        SizedBox(
                          width: width,
                          child: TextFormField(
                            enabled: !_saving,
                            controller: entry.value,
                            validator: (value) {
                              if ((entry.key == 'Material Code' ||
                                      entry.key == 'Category') &&
                                  (value == null || value.trim().isEmpty)) {
                                return '${entry.key} is required';
                              }
                              final limit = switch (entry.key) {
                                'Material Code' => 40,
                                'Group' || 'Category' => 150,
                                'Type' || 'Construction' => 255,
                                'UoM' => 20,
                                _ => null,
                              };
                              if (limit != null &&
                                  (value?.trim().length ?? 0) > limit) {
                                return 'Maximum $limit characters';
                              }
                              return null;
                            },
                            decoration: InputDecoration(
                              labelText: entry.key,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        if (entry.key == 'Material Code')
                          SizedBox(
                            width: width,
                            child: DropdownButtonFormField<String>(
                              initialValue: _section,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Section',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final section in sections.entries)
                                  DropdownMenuItem(
                                    value: section.key,
                                    child: Text(section.value),
                                  ),
                              ],
                              validator: (value) =>
                                  materialSectionLabels.containsKey(value)
                                  ? null
                                  : 'Select a section',
                              onChanged: _saving
                                  ? null
                                  : (value) {
                                      if (value != null) {
                                        setState(() => _section = value);
                                      }
                                    },
                            ),
                          ),
                      ],
                      if (_error != null)
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        actions: [
          SecondaryButton(
            label: 'Cancel',
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
          ),
          PrimaryButton(
            label: _saving ? 'Updating…' : 'Update Material',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// Upload one SAP Excel export: pick BOM or Material Master, pick the
/// .xlsx, then see what the import did. Pops the result once something was
/// imported, so the page reloads.
class SapUploadDialog extends StatefulWidget {
  final FetchApi api;
  final SapDataKind initialKind;
  final SapFilePicker pickFile;

  const SapUploadDialog({
    super.key,
    required this.api,
    required this.initialKind,
    required this.pickFile,
  });

  @override
  State<SapUploadDialog> createState() => _SapUploadDialogState();
}

class _SapUploadDialogState extends State<SapUploadDialog> {
  late SapDataKind _kind = widget.initialKind;
  PickedSapFile? _file;
  bool _uploading = false;
  String? _error;
  SapImportResult? _result;
  SapImportResult? _preview;

  Future<void> _pick() async {
    final file = await widget.pickFile();
    if (file == null || !mounted) return;
    setState(() {
      _file = file;
      _error = null;
      _result = null;
      _preview = null;
    });
  }

  Future<void> _upload({bool preview = false}) async {
    final file = _file;
    if (file == null || _uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final result = await widget.api.uploadSapExcel(
        _kind,
        file.bytes,
        file.name,
        preview: preview,
      );
      if (mounted) {
        setState(() {
          if (preview) {
            _preview = result;
          } else {
            _result = result;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final report = result ?? _preview;
    return PopScope(
      canPop: !_uploading,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Upload SAP Excel'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final kind in SapDataKind.values)
                      ChoiceChip(
                        label: Text(kind.label),
                        selected: _kind == kind,
                        onSelected: _uploading || result != null
                            ? null
                            : (_) => setState(() {
                                _kind = kind;
                                _preview = null;
                                _error = null;
                              }),
                      ),
                  ],
                ),
                if (_kind == SapDataKind.materialList) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Adds new Material Codes and preserves existing records. Duplicate '
                    'codes (ignoring case and surrounding spaces) and invalid rows '
                    'will not be imported. Columns: Material Code, '
                    'Section (Stitching Trims / Finishing & Packing Trims / '
                    'Value Addition), '
                    'Category — plus optional Group, Type, Construction, UoM, '
                    'Merged Codes.',
                    style: AppTextStyles.tableData.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    SecondaryButton(
                      label: _file == null
                          ? 'Choose .xlsx file'
                          : 'Change file',
                      icon: Icons.attach_file,
                      iconLeading: true,
                      onPressed: _uploading ? null : _pick,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _file?.name ?? 'No file chosen (max 10 MB)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.tableData.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_uploading) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFDC2626)),
                  ),
                ],
                if (report != null) ...[
                  const SizedBox(height: 16),
                  Text(report.message, style: AppTextStyles.tableData),
                  const SizedBox(height: 8),
                  Text(
                    'Rows: ${report.totalRecords} · Duplicates: ${report.duplicateCount} · '
                    'Inserted: ${report.inserted} · '
                    'Updated: ${report.updated} · Skipped: ${report.skipped} · '
                    'Failed: ${report.failed}',
                    style: AppTextStyles.tableData.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (report.errors.isNotEmpty ||
                      report.duplicates.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 140),
                      child: SingleChildScrollView(
                        child: Text(
                          [...report.duplicates, ...report.errors].join('\n'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _uploading
                ? null
                : () => Navigator.of(context).pop(result),
            child: Text(result == null ? 'Cancel' : 'Close'),
          ),
          if (result == null)
            PrimaryButton(
              label: _uploading
                  ? (_preview == null ? 'Checking…' : 'Importing…')
                  : _kind == SapDataKind.materialList
                  ? (_preview == null
                        ? 'Check file'
                        : 'Import ${_preview!.eligible} rows')
                  : 'Upload',
              onPressed:
                  _file == null ||
                      _uploading ||
                      (_kind == SapDataKind.materialList &&
                          _preview?.eligible == 0)
                  ? null
                  : () => _upload(
                      preview:
                          _kind == SapDataKind.materialList && _preview == null,
                    ),
            ),
        ],
      ),
    );
  }
}
