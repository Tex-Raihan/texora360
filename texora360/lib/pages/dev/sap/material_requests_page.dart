import 'dart:async';

import 'package:flutter/material.dart';

import '../../../model/cost_sheet/material_master_list.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/sap/sap_models.dart';
import '../../../model/status/statusmap.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';

/// Material Requests: requests to add a material to the SAP Material Master
/// (backend2 /material-requests) — the SAP team's texora_accsap Requested
/// Materials page, brought into texora360. Approving one fills in the
/// Material Master form and adds that material; rejecting one records why.
class MaterialRequestsPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const MaterialRequestsPage({super.key, this.api});

  @override
  State<MaterialRequestsPage> createState() => _MaterialRequestsPageState();
}

class _MaterialRequestsPageState extends State<MaterialRequestsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();

  /// The status chip: null shows every request.
  String? _status;
  String _search = '';
  Timer? _searchDebounce;

  bool _loading = false;
  String? _error;
  List<MaterialRequest>? _requests;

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
      final requests = await _api.fetchMaterialRequests(
        status: _status,
        search: _search,
      );
      if (mounted) setState(() => _requests = requests);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      _search = value;
      _load();
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _newRequest() async {
    final created = await showDialog<MaterialRequest>(
      context: context,
      builder: (_) => NewMaterialRequestDialog(api: _api),
    );
    if (created != null && mounted) {
      _snack('Request for ${created.material} added');
      _load();
    }
  }

  Future<void> _approve(MaterialRequest request) async {
    final approved = await showDialog<MaterialRequest>(
      context: context,
      builder: (_) => request.isTrimCategory
          ? ApproveTrimCategoryDialog(api: _api, request: request)
          : ApproveMaterialRequestDialog(api: _api, request: request),
    );
    if (approved != null && mounted) {
      _snack(
        approved.isTrimCategory
            ? '${approved.category} approved and added to the trims master list'
            : '${approved.material} approved and added to the Material Master',
      );
      _load();
    }
  }

  Future<void> _reject(MaterialRequest request) async {
    final rejected = await showDialog<MaterialRequest>(
      context: context,
      builder: (_) => RejectMaterialRequestDialog(api: _api, request: request),
    );
    if (rejected != null && mounted) {
      _snack('${rejected.material} rejected');
      _load();
    }
  }

  void _details(MaterialRequest request) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Request #${request.id}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, value) in [
                ('Type', MaterialRequestKind.label(request.kind)),
                if (request.isTrimCategory) ...[
                  ('Category', request.category),
                  ('Trim type', request.type),
                  ('Construction', request.construction),
                  ('Note', request.materialDescription),
                ] else ...[
                  ('Material', request.material),
                  ('Description', request.materialDescription),
                  ('Quantity', '${request.quantity}'),
                ],
                ('Requested by', request.requestedBy),
                ('Request date', request.requestDate),
                ('Status', MaterialRequestStatus.label(request.status)),
                if (request.decidedByName.isNotEmpty)
                  ('Decided by', request.decidedByName),
                if (request.decidedAt != null)
                  ('Decided at', _date(request.decidedAt!)),
                if (request.decisionNote.isNotEmpty)
                  ('Reason', request.decisionNote),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(
                          label,
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          value.isEmpty ? '—' : value,
                          style: AppTextStyles.tableData,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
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

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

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
              _statusChips(),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _body(),
                ),
              ),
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
              HeaderTitle(title: 'Material Requests'),
              SizedBox(height: 4),
              Breadcrumb(crumbs: ['Dashboard', 'Materials Master', 'Material Requests'], routes: ['/dev/dashboard', null],
),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                hintText: 'Search material, description, requester',
                width: Responsive.isMobile(context)
                    ? 220
                    : (isLaptop ? 280 : 320),
                onChanged: _onSearch,
              ),
              // if (_can(PermissionCodes.sapCreateRequest))
              //   PrimaryButton(
              //     label: 'New Request',
              //     icon: Icons.add,
              //     iconLeading: true,
              //     height: isLaptop ? 36 : 46,
              //     onPressed: _newRequest,
              //   ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChips() {
    const statuses = <String?>[
      null,
      MaterialRequestStatus.pending,
      MaterialRequestStatus.approved,
      MaterialRequestStatus.rejected,
    ];
    return Wrap(
      spacing: 8,
      children: [
        for (final status in statuses)
          ChoiceChip(
            label: Text(
              status == null ? 'All' : MaterialRequestStatus.label(status),
            ),
            selected: _status == status,
            onSelected: (_) {
              setState(() => _status = status);
              _load();
            },
          ),
      ],
    );
  }

  Widget _body() {
    final requests = _requests;
    if (_loading && requests == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && requests == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Failed to load material requests',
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
    if (requests == null || requests.isEmpty) {
      return Center(
        child: Text(
          'No material requests',
          style: AppTextStyles.tableData.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      );
    }
    final canDecide = _can(PermissionCodes.sapDecideRequest);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: ForecastTableWidget(
            pinHeader: true,
            showBottomBorder: true,
            columns: const [
              ForecastTableColumn(label: '#', flex: 5, minWidth: 50),
              ForecastTableColumn(label: 'Type', flex: 10, minWidth: 100),
              ForecastTableColumn(label: 'Material', flex: 12, minWidth: 110),
              ForecastTableColumn(
                label: 'Description',
                flex: 20,
                minWidth: 180,
              ),
              ForecastTableColumn(label: 'Quantity', flex: 8, minWidth: 80),
              ForecastTableColumn(
                label: 'Requested By',
                flex: 12,
                minWidth: 120,
              ),
              ForecastTableColumn(label: 'Date', flex: 9, minWidth: 100),
              ForecastTableColumn(label: 'Status', flex: 9, minWidth: 100),
              ForecastTableColumn(label: 'Action', flex: 18, minWidth: 200),
            ],
            rows: [
              for (var i = 0; i < requests.length; i++)
                _row(i, requests[i], canDecide),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _row(int index, MaterialRequest r, bool canDecide) {
    Widget text(String value) => Text(
      value,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.tableData.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w500,
      ),
    );
    return [
      text('${index + 1}'),
      text(
        r.isTrimCategory && r.section.isNotEmpty
            ? '${MaterialRequestKind.label(r.kind)} · ${materialSectionLabel(r.section)}'
            : MaterialRequestKind.label(r.kind),
      ),
      // A trim-category request's Material is its Category; its Type and
      // Construction stand in for the description.
      text(r.material),
      text(
        r.isTrimCategory
            ? [
                r.type,
                r.construction,
                r.materialDescription,
              ].where((s) => s.isNotEmpty).join(' / ')
            : r.materialDescription,
      ),
      text(r.isTrimCategory ? '-' : '${r.quantity}'),
      text(r.requestedBy),
      text(r.requestDate),
      Center(child: _StatusPill(status: r.status)),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          TextButton(onPressed: () => _details(r), child: const Text('View')),
          if (canDecide && r.isPending) ...[
            TextButton(
              onPressed: () => _approve(r),
              child: const Text('Approve'),
            ),
            TextButton(
              onPressed: () => _reject(r),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
              ),
              child: const Text('Reject'),
            ),
          ],
        ],
      ),
    ];
  }
}

class _StatusPill extends StatelessWidget {
  final String status;

  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (status) {
      MaterialRequestStatus.approved => (
        const Color(0xFF15803D),
        const Color(0xFFDCFCE7),
      ),
      MaterialRequestStatus.rejected => (
        const Color(0xFFDC2626),
        const Color(0xFFFEE2E2),
      ),
      _ => (const Color(0xFFB45309), const Color(0xFFFEF3C7)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        MaterialRequestStatus.label(status),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}

/// A labelled text field for the request dialogs.
class _Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool required;
  final bool number;

  const _Field(
    this.label,
    this.controller, {
    this.required = false,
    this.number = false,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final v = value?.trim() ?? '';
        if (required && v.isEmpty) return '$label is required';
        if (number && v.isNotEmpty && double.tryParse(v) == null) {
          return '$label must be a number';
        }
        return null;
      },
    );
  }
}

/// Shared shell for the request dialogs: a form, an error line, and a
/// submit button that runs [submit] and pops what it returns.
class _RequestDialog<T> extends StatefulWidget {
  final String title;
  final String submitLabel;
  final List<Widget> Function() fields;
  final Future<T> Function() submit;
  final double width;

  const _RequestDialog({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.submit,
    this.width = 440,
  });

  @override
  State<_RequestDialog<T>> createState() => _RequestDialogState<T>();
}

class _RequestDialogState<T> extends State<_RequestDialog<T>> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.submit();
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(widget.title),
      content: SizedBox(
        width: widget.width,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...widget.fields(),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFDC2626)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        PrimaryButton(
          label: _saving ? 'Saving…' : widget.submitLabel,
          onPressed: _saving ? null : _submit,
        ),
      ],
    );
  }
}

/// Adds a material request (SAP team only).
class NewMaterialRequestDialog extends StatefulWidget {
  final FetchApi api;

  const NewMaterialRequestDialog({super.key, required this.api});

  @override
  State<NewMaterialRequestDialog> createState() =>
      _NewMaterialRequestDialogState();
}

class _NewMaterialRequestDialogState extends State<NewMaterialRequestDialog> {
  final _material = TextEditingController();
  final _description = TextEditingController();
  final _quantity = TextEditingController();

  @override
  void dispose() {
    _material.dispose();
    _description.dispose();
    _quantity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _RequestDialog<MaterialRequest>(
      title: 'New Material Request',
      submitLabel: 'Add Request',
      fields: () => [
        _Field('Material Code', _material, required: true),
        const SizedBox(height: 12),
        _Field('Material Description', _description),
        const SizedBox(height: 12),
        _Field('Quantity', _quantity, number: true),
      ],
      submit: () => widget.api.createMaterialRequest(
        material: _material.text.trim(),
        materialDescription: _description.text.trim(),
        quantity: double.tryParse(_quantity.text.trim())?.round() ?? 0,
      ),
    );
  }
}

/// Approves a trim-category request: its Category, Type and Construction,
/// pre-filled and correctable, are added to the Trims Material Master —
/// after which Add Stitching Trim offers the Category.
class ApproveTrimCategoryDialog extends StatefulWidget {
  final FetchApi api;
  final MaterialRequest request;

  const ApproveTrimCategoryDialog({
    super.key,
    required this.api,
    required this.request,
  });

  @override
  State<ApproveTrimCategoryDialog> createState() =>
      _ApproveTrimCategoryDialogState();
}

class _ApproveTrimCategoryDialogState extends State<ApproveTrimCategoryDialog> {
  late final _category = TextEditingController(text: widget.request.category);
  late final _type = TextEditingController(text: widget.request.type);
  late final _construction = TextEditingController(
    text: widget.request.construction,
  );

  @override
  void dispose() {
    _category.dispose();
    _type.dispose();
    _construction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.request.materialDescription;
    return _RequestDialog<MaterialRequest>(
      title:
          'Approve & add to ${widget.request.section.isEmpty ? 'trims' : materialSectionLabel(widget.request.section)} master list',
      submitLabel: 'Add to Master List & Approve',
      fields: () => [
        if (note.isNotEmpty) ...[
          Text('Note: $note', style: AppTextStyles.tableData),
          const SizedBox(height: 12),
        ],
        _Field('Category', _category, required: true),
        const SizedBox(height: 12),
        _Field('Type', _type),
        const SizedBox(height: 12),
        _Field('Construction', _construction),
      ],
      submit: () => widget.api.approveTrimCategoryRequest(
        widget.request.id,
        category: _category.text.trim(),
        type: _type.text.trim(),
        construction: _construction.text.trim(),
      ),
    );
  }
}

/// Approves a request: the Material Master form (as in texora_accsap's
/// request page), code and description pre-filled from the request.
class ApproveMaterialRequestDialog extends StatefulWidget {
  final FetchApi api;
  final MaterialRequest request;

  const ApproveMaterialRequestDialog({
    super.key,
    required this.api,
    required this.request,
  });

  @override
  State<ApproveMaterialRequestDialog> createState() =>
      _ApproveMaterialRequestDialogState();
}

class _ApproveMaterialRequestDialogState
    extends State<ApproveMaterialRequestDialog> {
  late final _material = TextEditingController(text: widget.request.material);
  late final _description = TextEditingController(
    text: widget.request.materialDescription,
  );
  final _plant = TextEditingController();
  final _purchasingGroup = TextEditingController();
  final _mrpType = TextEditingController();
  final _materialGroup = TextEditingController();
  final _price = TextEditingController();
  final _materialType = TextEditingController();
  final _valuationClass = TextEditingController();
  final _priceControl = TextEditingController();
  final _priceUnit = TextEditingController();
  final _baseUnit = TextEditingController();
  final _currency = TextEditingController();
  final _valuationType = TextEditingController();
  final _abcIndicator = TextEditingController();

  List<TextEditingController> get _all => [
    _material,
    _description,
    _plant,
    _purchasingGroup,
    _mrpType,
    _materialGroup,
    _price,
    _materialType,
    _valuationClass,
    _priceControl,
    _priceUnit,
    _baseUnit,
    _currency,
    _valuationType,
    _abcIndicator,
  ];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  SapMaterial _build() => SapMaterial(
    material: _material.text.trim(),
    materialDescription: _description.text.trim(),
    plant: _plant.text.trim(),
    purchasingGroup: _purchasingGroup.text.trim(),
    mrpType: _mrpType.text.trim(),
    materialGroup: _materialGroup.text.trim(),
    price: double.tryParse(_price.text.trim()),
    materialType: _materialType.text.trim(),
    valuationClass: _valuationClass.text.trim(),
    priceControl: _priceControl.text.trim(),
    priceUnit: _priceUnit.text.trim(),
    baseUnitOfMeasure: _baseUnit.text.trim(),
    currency: _currency.text.trim(),
    valuationType: _valuationType.text.trim(),
    abcIndicator: _abcIndicator.text.trim(),
  );

  @override
  Widget build(BuildContext context) {
    Widget pair(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      ),
    );
    return _RequestDialog<MaterialRequest>(
      title: 'Approve & add to Material Master',
      submitLabel: 'Submit & Approve',
      width: 560,
      fields: () => [
        pair(
          _Field('Material Code', _material, required: true),
          _Field('Material Description', _description),
        ),
        pair(
          _Field('Plant', _plant),
          _Field('Purchasing Group', _purchasingGroup),
        ),
        pair(
          _Field('MRP Type', _mrpType),
          _Field('Material Group', _materialGroup),
        ),
        pair(
          _Field('Price', _price, number: true),
          _Field('Material Type', _materialType),
        ),
        pair(
          _Field('Valuation Class', _valuationClass),
          _Field('Price Control', _priceControl),
        ),
        pair(
          _Field('Price Unit', _priceUnit),
          _Field('Base Unit of Measure', _baseUnit),
        ),
        pair(
          _Field('Currency', _currency),
          _Field('Valuation Type', _valuationType),
        ),
        pair(_Field('ABC Indicator', _abcIndicator), const SizedBox()),
      ],
      submit: () =>
          widget.api.approveMaterialRequest(widget.request.id, _build()),
    );
  }
}

/// Rejects a request; the reason is required.
class RejectMaterialRequestDialog extends StatefulWidget {
  final FetchApi api;
  final MaterialRequest request;

  const RejectMaterialRequestDialog({
    super.key,
    required this.api,
    required this.request,
  });

  @override
  State<RejectMaterialRequestDialog> createState() =>
      _RejectMaterialRequestDialogState();
}

class _RejectMaterialRequestDialogState
    extends State<RejectMaterialRequestDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _RequestDialog<MaterialRequest>(
      title: 'Reject ${widget.request.material}',
      submitLabel: 'Reject',
      fields: () => [_Field('Reason', _reason, required: true)],
      submit: () => widget.api.rejectMaterialRequest(
        widget.request.id,
        _reason.text.trim(),
      ),
    );
  }
}
