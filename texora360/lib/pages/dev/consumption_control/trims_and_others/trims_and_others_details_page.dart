import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../calculations/cost_sheet_calculation.dart';
import '../../../../model/consumption_control/trims_and_others_details_model.dart';
import '../../../../services/auth_storage.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import 'trims_query_response_dialog.dart';

/// Consumption Control -> Trims And Others -> Trims And Others Details.
class TrimsAndOthersDetailsPage extends StatefulWidget {
  final String csNumber;
  final int? costSheetId;
  final int? orderBookId;
  final bool fromSubmit;
  final FetchApi? api;

  const TrimsAndOthersDetailsPage({
    super.key,
    this.csNumber = '',
    this.costSheetId,
    this.orderBookId,
    this.fromSubmit = false,
    this.api,
  });

  @override
  State<TrimsAndOthersDetailsPage> createState() =>
      _TrimsAndOthersDetailsPageState();
}

class _TrimsAndOthersDetailsPageState extends State<TrimsAndOthersDetailsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  List<TrimsAndOthersDetailItem> _items = [];
  TrimsAndOthersDetails? _details;
  final Set<String> _selectedIds = {};
  final Map<int, Future<void>> _reviewSaves = {};
  final Map<String, String> _cctWasteInputs = {};
  TrimsCategory? _selectedCategory;
  bool _isCadUser = false;
  bool _isLoading = true;
  String? _error;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadCurrentRole();
    _loadDetails();
  }

  Future<void> _loadCurrentRole() async {
    final role = await AuthStorage.role;
    if (!mounted) return;
    setState(() => _isCadUser = role?.trim().toLowerCase() == 'cad');
  }

  bool get _canEditReview => _details?.canEdit == true || _isCadUser;

  Future<void> _loadDetails() async {
    final requestVersion = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final details = await _api.fetchTrimsAndOthersDetails(
        costSheetId: widget.costSheetId,
        orderBookId: widget.orderBookId,
      );
      final calculatedQuantities = await _calculatedRequiredQuantities(details);
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _details = details;
        _items = details.items
            .map(
              (line) => _toDetailItem(
                line,
                calculatedRequiredQty: calculatedQuantities[line.id],
              ),
            )
            .toList();
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  /// Reuses the Cost Sheet's order quantity and required-quantity formula.
  /// The Trims endpoint's stored totalReq can be empty for lines whose value
  /// is calculated by the Cost Sheet page, so match the same item ID and
  /// derive it with the shared CostSheetCalculation.
  Future<Map<int, double>> _calculatedRequiredQuantities(
    TrimsAndOthersDetails details,
  ) async {
    final orderBookId = details.orderBookId > 0
        ? details.orderBookId
        : widget.orderBookId ?? 0;
    if (orderBookId <= 0) return const {};

    try {
      final orderCostSheet = await _api.fetchOrderCostSheet(orderBookId);
      final sheet = orderCostSheet.costSheet;
      if (sheet == null || sheet.items.isEmpty) return const {};

      final costSheetLines = {for (final line in sheet.items) line.id: line};
      final calculation = CostSheetCalculation(
        orderQty: orderCostSheet.orderQty,
        fob: orderCostSheet.orderBook.fob,
        plannedLines: orderCostSheet.orderBook.planedLine,
        items: sheet.items,
        breakdown: const [],
      );
      return {
        for (final trimLine in details.items)
          if (costSheetLines[trimLine.id] case final costLine?)
            trimLine.id: calculation.requiredQty(costLine),
      };
    } catch (_) {
      // The Trims response remains the fallback if the companion Cost Sheet
      // read is unavailable for this order.
      return const {};
    }
  }

  TrimsAndOthersDetailItem _toDetailItem(
    TrimsAndOthersDetailLine line, {
    double? calculatedRequiredQty,
  }) {
    final category = switch (line.category) {
      'trim' => TrimsCategory.stitchingTrim,
      'packing' => TrimsCategory.packingTrims,
      'mis' => TrimsCategory.valueAddition,
      'other' => TrimsCategory.otherCharge,
      _ => TrimsCategory.otherCharge,
    };
    return TrimsAndOthersDetailItem(
      queryTitles: line.queryTitles,
      infoFields: _infoFields(
        line,
        requiredQty: calculatedRequiredQty ?? line.requiredQty,
      ),
      id: line.id.toString(),
      usn: line.usn,
      csNumber: _details?.csNumber ?? widget.csNumber,
      category: category,
      itemName: line.itemName.isNotEmpty ? line.itemName : line.itemType,
      budgetedConsumption: line.budgetedConsumption,
      requiredQty: calculatedRequiredQty ?? line.requiredQty,
      uom: line.uom,
      costedWaste: line.costedWaste,
      cctWaste: line.cctWaste,
      isApproved: line.approved,
      isSubmitted: line.submitted,
      hasResponse: line.hasResponse,
      hasUnreadResponse: line.hasUnreadResponse,
      responsePreview: line.responsePreview,
    );
  }

  /// The query dialog's item card for [line]: what the line records, from
  /// its costing columns and the category fields kept in its spec's extra.
  static List<TrimsInfoField> _infoFields(
    TrimsAndOthersDetailLine line, {
    required double requiredQty,
  }) {
    final extra = line.spec.extra is Map ? line.spec.extra as Map : const {};
    String text(Object? value) {
      if (value == null) return '';
      if (value is num) return value == 0 ? '' : _number(value.toDouble());
      if (value is List) return value.map((e) => e.toString()).join(', ');
      return value.toString().trim();
    }

    String firstOf(List<Object?> values) {
      for (final v in values) {
        final t = text(v);
        if (t.isNotEmpty) return t;
      }
      return '';
    }

    String withUnit(double value) =>
        value == 0 ? '' : '${_number(value)} ${line.uom}'.trim();
    String percent(double value) => value == 0 ? '' : '${_number(value)}%';

    final fields = <TrimsInfoField>[
      TrimsInfoField('Item Name', line.itemName),
      TrimsInfoField('Type', firstOf([line.itemType, extra['trimCategory']])),
      TrimsInfoField('Description', line.description),
      TrimsInfoField('Construction', text(extra['construction'])),
      TrimsInfoField(
        'Tex / Finish Type',
        firstOf([extra['texFinish'], line.spec.finishType]),
      ),
      TrimsInfoField('Height', text(extra['height'])),
      TrimsInfoField('Width', text(extra['width'])),
      TrimsInfoField('GSM', line.spec.gsm),
      TrimsInfoField('UOM', firstOf([line.uom, line.spec.um])),
      TrimsInfoField('Consumption', withUnit(line.budgetedConsumption)),
      TrimsInfoField('Required Qty', withUnit(requiredQty)),
      TrimsInfoField('Wastage%', percent(line.costedWaste)),
      TrimsInfoField('CCT Waste%', percent(line.cctWaste)),
      TrimsInfoField('Source', text(extra['source'])),
      TrimsInfoField(
        'Delivery Date',
        firstOf([extra['deliveryDate'], line.spec.deliveryDate]),
      ),
    ];
    return [
      for (final f in fields)
        TrimsInfoField(f.label, f.value.trim().isEmpty ? '-' : f.value),
    ];
  }

  static String _number(double value) {
    final fixed = value.toStringAsFixed(4);
    return fixed.contains('.')
        ? fixed.replaceFirst(RegExp(r'\.?0+$'), '')
        : fixed;
  }

  String _categoryCode(TrimsCategory category) => switch (category) {
    TrimsCategory.stitchingTrim => 'trim',
    TrimsCategory.packingTrims => 'packing',
    TrimsCategory.valueAddition => 'mis',
    TrimsCategory.otherCharge => 'other',
  };

  List<TrimsAndOthersDetailItem> get _filteredItems {
    if (_selectedCategory == null) return _items;
    return _items.where((e) => e.category == _selectedCategory).toList();
  }

  int _countFor(TrimsCategory? category) {
    final counts = _details?.counts;
    if (counts != null) {
      return counts[category == null ? 'all' : _categoryCode(category)] ?? 0;
    }
    if (category == null) return _items.length;
    return _items.where((e) => e.category == category).length;
  }

  bool get _allFilteredSelected {
    final visible = _filteredItems;
    return visible.isNotEmpty &&
        visible.every((item) => _selectedIds.contains(item.id));
  }

  void _toggleSelectAll(bool? checked) {
    setState(() {
      if (checked == true) {
        _selectedIds.addAll(_filteredItems.map((e) => e.id));
      } else {
        for (final item in _filteredItems) {
          _selectedIds.remove(item.id);
        }
      }
    });
  }

  void _toggleRowSelection(String id, bool? checked) {
    setState(() {
      if (checked == true) {
        _selectedIds.add(id);
      } else {
        _selectedIds.remove(id);
      }
    });
  }

  Future<void> _showActionPopup({
    required TrimsAndOthersDetailItem item,
    required bool isViewResponse,
  }) async {
    var dialogItem = item;
    final isBackendRow = _details != null;
    if (isBackendRow) {
      try {
        final queries = await _api.fetchTrimsItemQueries(
          int.tryParse(item.id) ?? 0,
        );
        if (!mounted) return;
        dialogItem = item.withQueries(
          queries.map(TrimsQueryItem.fromApi).toList(),
        );
      } catch (error) {
        if (mounted) _showMessage('Could not load item queries: $error');
        return;
      }
    }
    await TrimsQueryResponseDialog.show(
      context,
      item: dialogItem,
      csNumber: _details?.csNumber ?? widget.csNumber,
      openInRaiseQueryMode: !isViewResponse,
      useMockFallback: !isBackendRow,
      api: _api,
      backendMode: isBackendRow,
    );
    if (mounted && isBackendRow) await _loadDetails();
  }

  Future<void> _onSubmitAll() async {
    final details = _details;
    if (details == null) {
      _showMessage('Could not load these items. Please retry.');
      return;
    }
    if (!_canEditReview) {
      _showMessage('You do not have permission to submit these items.');
      return;
    }

    final selectedItems = _selectedIds.isEmpty
        ? _filteredItems
        : _items.where((item) => _selectedIds.contains(item.id)).toList();
    final pendingItems = selectedItems
        .where((item) => !item.isSubmitted)
        .toList();
    if (pendingItems.isEmpty) {
      _showMessage('There are no pending items to submit.');
      return;
    }

    final itemsToSubmit = <Map<String, dynamic>>[];
    for (final item in pendingItems) {
      final rawValue = _cctWasteInputs[item.id]?.trim() ?? '';
      if (rawValue.isEmpty) continue;
      final value = _submissionValue(item, rawValue);
      if (value == null) return;
      itemsToSubmit.add(value);
    }
    if (itemsToSubmit.isEmpty) {
      _showMessage('Enter CCT Waste for at least one USN before submitting.');
      return;
    }

    await _submitItems(details, itemsToSubmit, clearSelection: true);
  }

  Future<void> _submitSingleItem(TrimsAndOthersDetailItem item) async {
    final details = _details;
    if (details == null) {
      _showMessage('Could not load these items. Please retry.');
      return;
    }
    if (!_canEditReview) {
      _showMessage('You do not have permission to submit these items.');
      return;
    }
    if (item.isSubmitted) return;

    final rawValue = _cctWasteInputs[item.id]?.trim() ?? '';
    if (rawValue.isEmpty) {
      final usn = item.usn.trim().isEmpty ? item.id : item.usn;
      _showMessage('Enter CCT Waste for $usn before submitting.');
      return;
    }
    final value = _submissionValue(item, rawValue);
    if (value == null) return;

    await _submitItems(details, [value]);
  }

  Map<String, dynamic>? _submissionValue(
    TrimsAndOthersDetailItem item,
    String rawValue,
  ) {
    final cctWaste = double.tryParse(rawValue.trim());
    if (cctWaste == null ||
        !cctWaste.isFinite ||
        cctWaste < 0 ||
        cctWaste > 100) {
      final usn = item.usn.trim().isEmpty ? item.id : item.usn;
      _showMessage('Enter a valid CCT Waste between 0 and 100 for $usn.');
      return null;
    }
    return {
      'itemId': int.tryParse(item.id) ?? 0,
      'cctWaste': cctWaste,
      'approved': item.isApproved,
    };
  }

  Future<void> _submitItems(
    TrimsAndOthersDetails details,
    List<Map<String, dynamic>> items, {
    bool clearSelection = false,
  }) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      if (_reviewSaves.isNotEmpty) {
        await Future.wait(_reviewSaves.values.toList());
      }
      final result = await _api.submitTrimsAndOthers(
        costSheetId: details.costSheetId,
        orderBookId: details.orderBookId,
        itemIds: const [],
        items: items,
      );
      if (!mounted) return;
      final submitted = (result['submitted'] as num?)?.toInt() ?? 0;
      if (clearSelection) _selectedIds.clear();
      _showMessage('Submitted $submitted trim item(s) successfully.');
      await _loadDetails();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMessage('Could not submit items: $error');
    }
  }

  Future<void> _saveReviewItem(TrimsAndOthersDetailItem item) async {
    final details = _details;
    final itemId = int.tryParse(item.id) ?? 0;
    if (details == null || !_canEditReview || itemId <= 0 || item.isSubmitted) {
      return;
    }
    if (item.cctWaste < 0 || item.cctWaste > 100) {
      _showMessage('CCT waste must be between 0 and 100%.');
      await _loadDetails();
      return;
    }
    final previousSave = _reviewSaves[itemId];
    if (previousSave != null) await previousSave;
    final save = _api.patchTrimsReviewItem(
      itemId,
      cctWaste: item.cctWaste,
      approved: item.isApproved,
    );
    _reviewSaves[itemId] = save;
    try {
      await save;
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not save CCT review: $error');
      await _loadDetails();
    } finally {
      if (identical(_reviewSaves[itemId], save)) _reviewSaves.remove(itemId);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final isMobile = Responsive.isMobile(context);
    final visibleRows = _filteredItems;

    return PageLayout(
      content: SafeArea(
        child: AppSelectionArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: isMobile
                  ? const EdgeInsets.all(12)
                  : isLaptop
                  ? Responsive.pagePadding(context)
                  : const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TopBar(
                    csNumber: _details?.csNumber ?? widget.csNumber,
                    fromSubmit: widget.fromSubmit,
                  ),
                  const SizedBox(height: 16),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.all(48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Text(
                            'Could not load Trims And Others details. $_error',
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _loadDetails,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    _FilterAndActionBar(
                      selectedCategory: _selectedCategory,
                      allCount: _countFor(null),
                      countFor: (category) => _countFor(category),
                      onCategorySelected: (cat) {
                        setState(() => _selectedCategory = cat);
                      },
                      onSubmitAll: _onSubmitAll,
                    ),
                    const SizedBox(height: 12),
                    _TrimsDetailsTable(
                      rows: visibleRows,
                      cctWasteInputs: _cctWasteInputs,
                      selectedIds: _selectedIds,
                      allSelected: _allFilteredSelected,
                      isReadOnly: _details != null && !_canEditReview,
                      onToggleSelectAll: _toggleSelectAll,
                      onToggleRow: _toggleRowSelection,
                      onCctWasteChanged: (item, rawValue) {
                        final parsed = double.tryParse(rawValue.trim());
                        setState(() {
                          _cctWasteInputs[item.id] = rawValue;
                          if (parsed != null && parsed.isFinite) {
                            item.cctWaste = parsed;
                          }
                        });
                      },
                      onCctWasteCommit: _saveReviewItem,
                      onSubmitSingleItem: _submitSingleItem,
                      onViewResponse: (item) =>
                          _showActionPopup(item: item, isViewResponse: true),
                      onRaiseQuery: (item) =>
                          _showActionPopup(item: item, isViewResponse: false),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String csNumber;

  /// Opened from Trims And Others Submit: the approved list is the page above

  final bool fromSubmit;

  const _TopBar({required this.csNumber, this.fromSubmit = false});

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HeaderTitle(title: 'Trims And Others Details', selectable: true),
        Breadcrumb(
          crumbs: [
            'Dashboard',
            'Trims And Others',
            if (fromSubmit) 'Submit Details',
            'Trims And Others Details',
          ],
          routes: [
            '/dev/dashboard',
            '/dev/consumption-control/trims-and-others',
            if (fromSubmit) '/dev/consumption-control/trims-and-others/submit',
          ],
        ),
      ],
    );

    return Row(
      children: [
        Expanded(child: title),
        const SizedBox(width: 16),
        NotificationIconButton(onTap: () {}),
        const SizedBox(width: 8),
        ChatIconButton(onTap: () {}),
      ],
    );
  }
}

class _FilterAndActionBar extends StatelessWidget {
  final TrimsCategory? selectedCategory;
  final int allCount;
  final int Function(TrimsCategory) countFor;
  final ValueChanged<TrimsCategory?> onCategorySelected;
  final VoidCallback onSubmitAll;

  const _FilterAndActionBar({
    required this.selectedCategory,
    required this.allCount,
    required this.countFor,
    required this.onCategorySelected,
    required this.onSubmitAll,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = !Responsive.isDesktop(context);

    final tabs = Wrap(
      spacing: isCompact ? 6 : 8,
      runSpacing: isCompact ? 6 : 8,
      children: [
        _CategoryFilterTab(
          label: 'All',
          count: allCount,
          isSelected: selectedCategory == null,
          onTap: () => onCategorySelected(null),
        ),
        // The "Other Charge" tab is hidden from the filter bar; its rows still
        // appear under "All". Only the filter UI is affected, not the data.
        for (final category in TrimsCategory.values.where(
          (c) => c != TrimsCategory.otherCharge,
        ))
          _CategoryFilterTab(
            label: category.tabLabel,
            count: countFor(category),
            isSelected: selectedCategory == category,
            onTap: () => onCategorySelected(category),
          ),
      ],
    );

    final submitButton = PrimaryButton(
      label: 'Submit All',
      icon: Icons.check,
      iconLeading: true,
      backgroundColor: AppColors.statusGoodText,
      height: isCompact ? 34 : 42,
      borderRadius: isCompact ? 4 : 6,
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 12 : 16),
      fontSize: isCompact ? 12 : 14,
      fontWeight: FontWeight.w500,
      onPressed: onSubmitAll,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tabs,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: submitButton),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: tabs),
            const SizedBox(width: 12),
            submitButton,
          ],
        );
      },
    );
  }
}

class _CategoryFilterTab extends StatelessWidget {
  final String label;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryFilterTab({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final radius = isLaptop ? 4.0 : 6.0;

    return Material(
      color: isSelected ? AppColors.primary : AppColors.surface,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isLaptop ? 10 : 12,
            vertical: isLaptop ? 6 : 7,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style:
                    Responsive.tableRowText(
                      context,
                      AppTextStyles.tableData.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ).copyWith(
                      color: isSelected ? Colors.white : AppColors.textPrimary,
                    ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isLaptop ? 5 : 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white
                      : AppColors.buttonSecondaryBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style:
                      Responsive.tableBadgeText(
                        context,
                        AppTextStyles.subText.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ).copyWith(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.textSecondary,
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

class _TrimsDetailsTable extends StatelessWidget {
  final List<TrimsAndOthersDetailItem> rows;
  final Map<String, String> cctWasteInputs;
  final Set<String> selectedIds;
  final bool allSelected;
  final bool isReadOnly;
  final ValueChanged<bool?> onToggleSelectAll;
  final void Function(String id, bool? checked) onToggleRow;
  final void Function(TrimsAndOthersDetailItem item, String rawValue)
  onCctWasteChanged;
  final ValueChanged<TrimsAndOthersDetailItem> onCctWasteCommit;
  final ValueChanged<TrimsAndOthersDetailItem> onSubmitSingleItem;
  final ValueChanged<TrimsAndOthersDetailItem> onViewResponse;
  final ValueChanged<TrimsAndOthersDetailItem> onRaiseQuery;

  const _TrimsDetailsTable({
    required this.rows,
    required this.cctWasteInputs,
    required this.selectedIds,
    required this.allSelected,
    required this.isReadOnly,
    required this.onToggleSelectAll,
    required this.onToggleRow,
    required this.onCctWasteChanged,
    required this.onCctWasteCommit,
    required this.onSubmitSingleItem,
    required this.onViewResponse,
    required this.onRaiseQuery,
  });

  static const double _minTableWidth = 1080;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tableWidth = constraints.maxWidth > _minTableWidth
              ? constraints.maxWidth
              : _minTableWidth;

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TableHeader(
                    allSelected: allSelected,
                    onToggleSelectAll: onToggleSelectAll,
                  ),
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'No items found for this category.',
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  else
                    for (var i = 0; i < rows.length; i++)
                      _TableRowItem(
                        item: rows[i],
                        initialCctWasteText: cctWasteInputs[rows[i].id],
                        isSelected: selectedIds.contains(rows[i].id),
                        isReadOnly: isReadOnly,
                        onToggleRow: (v) => onToggleRow(rows[i].id, v),
                        onCctWasteChanged: (v) => onCctWasteChanged(rows[i], v),
                        onCctWasteCommit: () => onCctWasteCommit(rows[i]),
                        onSubmitSingleItem: () => onSubmitSingleItem(rows[i]),
                        onViewResponse: () => onViewResponse(rows[i]),
                        onRaiseQuery: () => onRaiseQuery(rows[i]),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  final bool allSelected;
  final ValueChanged<bool?> onToggleSelectAll;

  const _TableHeader({
    required this.allSelected,
    required this.onToggleSelectAll,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final headerHeight = isLaptop ? 56.0 : 64.0;
    final topGroupHeight = isLaptop ? 25.0 : 28.0;
    final subHeaderHeight = headerHeight - topGroupHeight;
    final groupHeaderStyle = Responsive.tableHeaderText(
      context,
      AppTextStyles.tableHeader,
    );

    return Container(
      height: headerHeight,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 44,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Center(
              child: Checkbox(
                value: allSelected,
                onChanged: onToggleSelectAll,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                side: const BorderSide(color: AppColors.textSecondary),
              ),
            ),
          ),
          const Expanded(
            flex: 12,
            child: _SingleHeaderCell('USN', showRightBorder: true),
          ),
          const Expanded(
            flex: 12,
            child: _SingleHeaderCell('Category', showRightBorder: true),
          ),
          const Expanded(flex: 16, child: _SingleHeaderCell('Item Name')),
          // Budgeted group (4 columns)
          Expanded(
            flex: 38,
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.sizeSubHeaderBg,
                border: Border(
                  left: BorderSide(color: AppColors.border),
                  right: BorderSide(color: AppColors.border),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    height: topGroupHeight,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Text('Budgeted', style: groupHeaderStyle),
                  ),
                  SizedBox(
                    height: subHeaderHeight - 1,
                    child: Row(
                      children: const [
                        Expanded(
                          flex: 12,
                          child: _SubHeaderCell(
                            'Budgeted\nConsumption',
                            showRightBorder: true,
                          ),
                        ),
                        Expanded(
                          flex: 10,
                          child: _SubHeaderCell(
                            'Required qty',
                            showRightBorder: true,
                          ),
                        ),
                        Expanded(
                          flex: 7,
                          child: _SubHeaderCell('UOM', showRightBorder: true),
                        ),
                        Expanded(
                          flex: 9,
                          child: _SubHeaderCell('Costed waste'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Approved group (2 columns)
          Expanded(
            flex: 18,
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.sizeHeaderBg,
                border: Border(right: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                children: [
                  Container(
                    height: topGroupHeight,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Text('Approved', style: groupHeaderStyle),
                  ),
                  SizedBox(
                    height: subHeaderHeight - 1,
                    child: Row(
                      children: const [
                        Expanded(
                          child: _SubHeaderCell(
                            'CCT waste',
                            showRightBorder: true,
                          ),
                        ),
                        Expanded(child: _SubHeaderCell('vs costed')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(
            width: 170,
            child: Center(child: _SingleHeaderCell('Action', centered: true)),
          ),
        ],
      ),
    );
  }
}

class _SingleHeaderCell extends StatelessWidget {
  final String text;
  final bool centered;
  final bool showRightBorder;

  const _SingleHeaderCell(
    this.text, {
    this.centered = false,
    this.showRightBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: centered ? Alignment.center : Alignment.centerLeft,
      decoration: showRightBorder
          ? const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            )
          : null,
      child: Text(
        text,
        style: Responsive.tableHeaderText(context, AppTextStyles.tableHeader),
      ),
    );
  }
}

class _SubHeaderCell extends StatelessWidget {
  final String text;
  final bool showRightBorder;

  const _SubHeaderCell(this.text, {this.showRightBorder = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      decoration: showRightBorder
          ? const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            )
          : null,
      child: Text(
        text,
        style: Responsive.tableHeaderText(
          context,
          AppTextStyles.tableHeader.copyWith(fontSize: 11.5),
        ),
        maxLines: 2,
      ),
    );
  }
}

class _TableRowItem extends StatefulWidget {
  final TrimsAndOthersDetailItem item;
  final String? initialCctWasteText;
  final bool isSelected;
  final bool isReadOnly;
  final ValueChanged<bool?> onToggleRow;
  final ValueChanged<String> onCctWasteChanged;
  final VoidCallback onCctWasteCommit;
  final VoidCallback onSubmitSingleItem;
  final VoidCallback onViewResponse;
  final VoidCallback onRaiseQuery;

  const _TableRowItem({
    required this.item,
    this.initialCctWasteText,
    required this.isSelected,
    required this.isReadOnly,
    required this.onToggleRow,
    required this.onCctWasteChanged,
    required this.onCctWasteCommit,
    required this.onSubmitSingleItem,
    required this.onViewResponse,
    required this.onRaiseQuery,
  });

  @override
  State<_TableRowItem> createState() => _TableRowItemState();
}

class _TableRowItemState extends State<_TableRowItem> {
  late final TextEditingController _cctController;
  late final FocusNode _cctFocusNode;

  @override
  void initState() {
    super.initState();
    _cctController = TextEditingController(
      text: _initialCctText(widget.item, isReadOnly: widget.isReadOnly),
    );
    _cctFocusNode = FocusNode()..addListener(_onCctFocusChanged);
  }

  String _initialCctText(
    TrimsAndOthersDetailItem item, {
    required bool isReadOnly,
  }) =>
      (isReadOnly || item.isSubmitted)
          ? _formatNumber(item.cctWaste)
          : widget.initialCctWasteText ?? '';

  void _onCctFocusChanged() {
    if (!_cctFocusNode.hasFocus) widget.onCctWasteCommit();
  }

  @override
  void didUpdateWidget(covariant _TableRowItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _cctController.text = _initialCctText(
        widget.item,
        isReadOnly: widget.isReadOnly,
      );
    }
  }

  @override
  void dispose() {
    _cctController.dispose();
    _cctFocusNode.removeListener(_onCctFocusChanged);
    _cctFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final item = widget.item;
    final rowBg = widget.isSelected
        ? AppColors.uploadBarBg.withValues(alpha: 0.45)
        : AppColors.surface;

    final cellTextStyle = Responsive.tableRowText(
      context,
      AppTextStyles.tableData,
    );

    final vsCosted = item.vsCosted;
    final vsCostedText = '${vsCosted.toStringAsFixed(1)}%';
    final vsCostedColor = vsCosted < 0
        ? AppColors.statusAtRiskText
        : vsCosted > 0
        ? AppColors.statusGoodText
        : AppColors.textPrimary;

    return Container(
      height: isLaptop ? 40 : 44,
      decoration: BoxDecoration(
        color: rowBg,
        border: const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 44,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Center(
              child: Checkbox(
                value: widget.isSelected,
                onChanged: widget.onToggleRow,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                side: const BorderSide(color: AppColors.textSecondary),
              ),
            ),
          ),
          Expanded(
            flex: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                border: Border(right: BorderSide(color: AppColors.border)),
              ),
              alignment: Alignment.centerLeft,
              child: ClickNotDrag(
                onClick: widget.item.hasResponse
                    ? widget.onViewResponse
                    : widget.onRaiseQuery,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Text(
                    item.usn,
                    style:
                        Responsive.tableRowText(
                          context,
                          AppTextStyles.tableLink,
                        ).copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 12,
            child: _DataCell(item.category.label, showRightBorder: true),
          ),
          Expanded(
            flex: 16,
            child: _DataCell(item.itemName, showRightBorder: true),
          ),
          // Budgeted group cells
          Expanded(
            flex: 38,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 12,
                  child: _DataCell(
                    _formatQuantity(item.budgetedConsumption),
                    showRightBorder: true,
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: _DataCell(
                    _formatQuantity(item.requiredQty),
                    showRightBorder: true,
                  ),
                ),
                Expanded(
                  flex: 7,
                  child: _DataCell(item.uom, showRightBorder: true),
                ),
                Expanded(
                  flex: 9,
                  child: _DataCell(
                    '${_formatNumber(item.costedWaste)}%',
                    showRightBorder: true,
                  ),
                ),
              ],
            ),
          ),
          // Approved group cells
          Expanded(
            flex: 18,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        right: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Container(
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.sizeHeaderBg,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: TextField(
                        controller: _cctController,
                        focusNode: _cctFocusNode,
                        enabled: !widget.isReadOnly && !item.isSubmitted,
                        style: cellTextStyle,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                        ],
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          hintText: 'Enter here...',
                          hintStyle: TextStyle(color: AppColors.textSecondary),
                          suffixText: '%', // ← add this
                        ),
                        onChanged: (raw) {
                          widget.onCctWasteChanged(raw);
                        },
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: const BoxDecoration(
                      border: Border(
                        right: BorderSide(color: AppColors.border),
                      ),
                    ),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      vsCostedText,
                      style: cellTextStyle.copyWith(color: vsCostedColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Action column
          SizedBox(
            width: 170,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  InkWell(
                    onTap: widget.isReadOnly || item.isSubmitted
                        ? null
                        : widget.onSubmitSingleItem,
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: item.isSubmitted
                            ? AppColors.statusGoodText
                            : AppColors.buttonSecondaryBg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.check,
                        size: 16,
                        color: item.isSubmitted
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: item.hasResponse
                        ? _ActionButton(
                            label: 'View Response',
                            icon: Icons.visibility_outlined,
                            backgroundColor: AppColors.primary,
                            showDot: item.hasUnreadResponse,
                            onTap: widget.onViewResponse,
                          )
                        : _ActionButton(
                            label: 'Raise Query',
                            icon: Icons.add,
                            backgroundColor: AppColors.buttonBg,
                            showDot: false,
                            onTap: widget.onRaiseQuery,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DataCell extends StatelessWidget {
  final String text;
  final bool showRightBorder;

  const _DataCell(this.text, {this.showRightBorder = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.centerLeft,
      decoration: showRightBorder
          ? const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            )
          : null,
      child: Text(
        text,
        style: Responsive.tableRowText(context, AppTextStyles.tableData),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color backgroundColor;
  final bool showDot;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.showDot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final radius = isLaptop ? 3.0 : 4.0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(radius),
            child: Container(
              height: isLaptop ? 24 : 28,
              padding: EdgeInsets.symmetric(horizontal: isLaptop ? 6 : 8),
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: isLaptop ? 12 : 13, color: Colors.white),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      style:
                          Responsive.tableBadgeText(
                            context,
                            AppTextStyles.subText,
                          ).copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showDot)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: AppColors.notificationDot,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surface, width: 1),
              ),
            ),
          ),
      ],
    );
  }
}

/// Display-only quantity formatter: thousands separators, at most four
/// decimal places, trailing zeros dropped. Never used for calculations.
String _formatQuantity(num value) {
  final parts = value.toDouble().toStringAsFixed(4).split('.');
  final whole = parts.first;
  final isNegative = whole.startsWith('-');
  final digits = isNegative ? whole.substring(1) : whole;
  final grouped = StringBuffer(isNegative ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  var fraction = parts.length > 1 ? parts[1] : '';
  while (fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  return fraction.isEmpty ? grouped.toString() : '$grouped.$fraction';
}

String _formatNumber(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toString();
}
