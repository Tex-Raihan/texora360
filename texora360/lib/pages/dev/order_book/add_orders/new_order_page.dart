import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../../data/size_groups.dart';
import '../../../../model/buyer/buyer.dart';
import '../../../../model/client/client.dart';
import '../../../../model/company/factory_model.dart';
import '../../../../widgets/factory_approval_warning.dart';
import '../../../../model/order_book/order_book_model.dart';
import '../../../../model/order_book/po_auto_extract_model.dart';
import '../../../../model/po_order_book/po_order_book_model.dart';
import '../../../../model/po_order_book/po_order_book_summary_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../providers/app_state_provider.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/permission_service.dart';
import '../../../../widgets/duplicate_po_check.dart';
import '../../../../services/version_conflict.dart';
import '../../../../widgets/version_conflict_popup.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../utility/order_costing_checks.dart';
import '../../../../utility/size_order.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buyer_order_context_panel.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/input_form_fields.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/see_color_button.dart';
import '../../../../widgets/size_selector_menu.dart';
import '../../../../model/po_order_book/po_change_request_model.dart'
    show DuplicatePoInfo;
import '../../../../widgets/po_workflow_widgets.dart'
    show showDuplicatePosDialog;

/// The "New Order" / "Add Order" form: buyer/style/factory/costing fields
/// in a single row (matching [AddPoPage]'s layout) ending with the "Style
/// Image" upload field, the dynamic "Add PO" table, and Save as Draft /
/// Add Now actions.
class NewOrderPage extends StatefulWidget {
  final int? orderId;
  const NewOrderPage({super.key, this.orderId});
  @override
  State<NewOrderPage> createState() => _NewOrderPageState();
}

class _NewOrderPageState extends State<NewOrderPage> {
  final _styleNumberController = TextEditingController();
  final _smvController = TextEditingController();
  final _fobController = TextEditingController();
  final _cmController = TextEditingController();
  final _plannedLineController = TextEditingController(text: '1');
  final _breakdownColorController = TextEditingController();
  // Keeps the "Color" field focused after Enter clears it, so the user can
  // keep typing the next colour without having to click back into the box.
  final _breakdownColorFocusNode = FocusNode();
  final _fetchApi = FetchApi();
  // String? _orderId;
  String? _brand;
  // The picked brand's row id (BuyerSummary.brandOptions), sent with the
  // name so the order keeps the brand itself. An order being edited keeps
  // its stored id until another brand is picked.
  int? _brandId;
  String? _allocatedFactory;
  String? _breakdownDepartment;
  String? _breakdownProductCategory;
  // A style can be booked in multiple sizes/colours (OrderBook.Size/Colour
  // are jsonb arrays — backend2/models/orderbook.go), so both accumulate
  // into chip lists rather than holding a single value: the dropdown/text
  // field picks one at a time via _addBreakdownSize/_addBreakdownColour
  // below, shown as removable chips underneath.
  final List<String> _breakdownSizes = [];
  final List<String> _breakdownColours = [];
  // "Add size later" (OrderBook.sizeLater): the order is booked with PO +
  // colour-wise Order Qty only and _breakdownSizes stays empty; the Add PO
  // tables drop their size columns, and the order shows as an "Order
  // Breakdown" task on the Merchandising Dashboard until it's saved again
  // with sizes.
  bool _sizeLater = false;
  bool _aiExtracted = false;
  // When the user uploaded the PO sheet(s) for the first Auto Extract that
  // filled this form — sent as OrderBook.aiExtractedAt.
  DateTime? _aiExtractedAt;
  String _fobCurrency = 'USD';
  String _cmCurrency = 'USD';
  // Style images: capped at 2 (StyleImageUploadField.onUpload below refuses
  // a 3rd). _styleImageThumbnails is only the local preview shown in the
  // upload box (a MemoryImage of whatever was just picked); the actual
  // values OrderBook needs are _styleImageUrls/_styleImageThumbnailUrls,
  // filled in by uploadOrderBookStyleImage (POST
  // /upload/orderbook-style-image — backend2/fileuploader/
  // orderbook_style_image.go converts each to WebP and makes its
  // thumbnail). All three lists are kept the same length/order.
  List<ImageProvider?> _styleImageThumbnails = [];
  List<String> _styleImageUrls = [];
  List<String> _styleImageThumbnailUrls = [];
  bool _uploadingStyleImage = false;

  /// Set by dispose() when it had to leave the client open for an upload
  /// still in flight; _pickAndUploadStyleImage closes it on the way out.
  bool _closeApiAfterUpload = false;
  // Buyer Name is a real lookup against backend2's buyers table (GET
  // /buyers/summary), not a mock list — OrderBook.buyerId is what actually
  // gets posted; _selectedBuyerName is only kept to show the dropdown's
  // current selection.
  //
  // Only selectable buyers (Active and set up) are listed: the backend
  // refuses an order for any other (422 buyer_not_selectable). An edited
  // order whose buyer has since become Inactive still gets its own buyer
  // added to the list, so the form shows it (see _loadOrderForEditing).
  List<BuyerSummary> _buyers = [];
  bool _loadingBuyers = true;
  int? _selectedBuyerId;
  String? _selectedBuyerName;
  // The selected buyer's order context (GET /buyers/:id/order-context):
  // legal, bill-to and payer entities, the payer's terms and credit
  // exposure, currencies and primary PO contact — shown in
  // BuyerOrderContextPanel. _orderContextRequest drops a stale response when
  // the buyer is changed again before it arrives.
  ClientOrderContext? _orderContext;
  bool _loadingOrderContext = false;
  String? _orderContextError;
  int _orderContextRequest = 0;
  // Factory is a real lookup against backend2's /factories table (GET
  // /factories) — the dropdown offers each factory's short name
  // (Factory.shortName, backend2/models/factory.go), not a mock list.
  List<Factory> _factories = [];
  bool _loadingFactories = true;
  // Brand is one buyer -> many brands (BuyerBrand, backend2/models/buyer.go)
  // — a buyer can have several, carried on BuyerSummary.brands (see
  // dto.BuyerSummaryDTO.Brands) so it comes for free with the buyer list,
  // no extra request needed. _brand is deliberately left unset even when
  // there's only one option, so the field always requires an explicit pick
  // rather than silently defaulting to it.
  List<String> _buyerBrands = [];
  // Same as _buyerBrands, but for the Add PO card's Destination dropdown —
  // one buyer -> many shipping destinations (BuyerShippingDestination,
  // backend2/models/buyer.go), carried on BuyerSummary.shippingDestinations
  // (dto.BuyerSummaryDTO.ShippingDestinations). Passed down into
  // AddPoSection instead of the old static mockPoDestinations list.
  List<String> _buyerDestinations = [];
  // Same again for the Department dropdown — the departments the buyer's
  // own Size List rows are filed under (BuyerSizeList.department,
  // backend2/models/buyer.go), carried on BuyerSummary.departments
  // (dto.BuyerSummaryDTO.Departments) so the field only ever offers the
  // selected buyer's departments instead of the static mockPoDepartments
  // list.
  List<String> _buyerDepartments = [];
  // The buyer's Size List rows (BuyerSummary.sizeList) — the rows of the
  // picked department supply the Product Category dropdown's options, and
  // the picked row's sizeType decides which halves of the size popup are
  // offered (see _alphaSizeOptions/_numericSizeOptions).
  List<BuyerSizeList> _buyerSizeList = const [];
  bool _isSubmitting = false;
  int? _editingOrderId;

  /// The order's version as loaded for editing; sent with the update so a
  /// change someone else saved meanwhile is detected, not overwritten.
  int? _editingOrderVersion;
  // Populated by _validateForm() right before submit; each key present here
  // means that field is empty/unset, and its error text is shown under the
  // field (and the field's border turns red) until the user fixes it and
  // resubmits.
  final Map<String, String> _fieldErrors = {};
  bool _validateCostingFields = true;
  // One key per open "Add PO" table: none are shown when the page opens, the
  // first is added when "Add PO Breakdown" is first clicked, and every later
  // click appends another so several blank tables can be open at once. Each
  // key serves two ends: as its AddPoSection's \`key:\` (a fresh GlobalKey
  // forces Flutter to discard the old State and build a new one whenever
  // sizes/colours change, same as the ValueKey this replaced), and as the
  // handle _submitOrder uses to pull AddPoSectionState.buildPoOrderBooks()
  // out of it once the OrderBook these PO tables belong to has been created.
  final List<GlobalKey<AddPoSectionState>> _addPoSectionKeys = [];
  // Same length/order as _addPoSectionKeys: the POs "Auto Extract" read out
  // of a PO sheet for that table (empty for a table opened by hand). Kept
  // here rather than handed over once, because _resetAddPoSectionKey
  // rebuilds the tables and they re-seed from initialPurchaseOrders.
  final List<List<PoOrderBook>> _extractedPurchaseOrders = [];
  bool get _showAddPo => _addPoSectionKeys.isNotEmpty;
  List<PoOrderBook> _existingPurchaseOrders = const [];
  bool _autoExtracting = false;

  // Unsaved-changes guard: the sidebar/breadcrumb navigate with
  // context.go(), which never triggers a PopScope, so the page registers
  // [_confirmLeave] on AppStateProvider.unsavedChangesGuard as well.
  AppStateProvider? _appState;
  // The form as it was when opened (or once an edited order finished
  // loading); anything different is unsaved work.
  String _cleanSignature = '';
  // Set once the order is saved, so leaving afterwards doesn't ask.
  bool _allowLeave = false;
  // Last value of [_hasUnsavedChanges] the PopScope was built with — text
  // fields don't call setState, so it is refreshed only when this flips.
  bool _lastDirty = false;

  @override
  void initState() {
    super.initState();
    _editingOrderId = widget.orderId;
    for (final controller in [
      _styleNumberController,
      _plannedLineController,
      _fobController,
      _smvController,
      _cmController,
      _breakdownColorController,
    ]) {
      controller.addListener(_onFormTextChanged);
    }
    _cleanSignature = _formSignature();
    _loadBuyers();
    _loadFactories();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _appState = context.read<AppStateProvider>();
    _appState!.unsavedChangesGuard = _confirmLeave;
  }

  /// Everything the user can enter on the form, as one comparable string.
  /// The open Add PO tables count too: opening one is unsaved work.
  String _formSignature() => jsonEncode([
    _selectedBuyerId,
    _brand,
    _allocatedFactory,
    _breakdownDepartment,
    _breakdownProductCategory,
    _breakdownSizes,
    _breakdownColours,
    _sizeLater,
    _styleNumberController.text.trim(),
    _plannedLineController.text.trim(),
    _fobController.text.trim(),
    _smvController.text.trim(),
    _cmController.text.trim(),
    _breakdownColorController.text.trim(),
    _fobCurrency,
    _cmCurrency,
    _styleImageUrls,
    _addPoSectionKeys.length,
  ]);

  bool get _hasUnsavedChanges =>
      !_allowLeave && _formSignature() != _cleanSignature;

  /// Rebuilds only when it matters: a shown field error may now be fixed,
  /// or the form just became (or stopped being) unsaved.
  void _onFormTextChanged() {
    final dirty = _hasUnsavedChanges;
    if (_fieldErrors.isEmpty && dirty == _lastDirty) return;
    setState(() => _lastDirty = dirty);
  }

  /// Asks before leaving a form with unsaved data. True: go ahead.
  Future<bool> _confirmLeave() async {
    if (!_hasUnsavedChanges || !mounted) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text(
          'This order has unsaved changes. If you leave now, they will be '
          'lost.',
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
    if (leave == true) _allowLeave = true;
    return leave == true;
  }

  /// In-page links (the header breadcrumb) go through the same guard as
  /// the sidebar.
  Future<void> _goGuarded(String route) async {
    if (!await _confirmLeave() || !mounted) return;
    context.go(route);
  }

  Future<void> _loadFactories() async {
    try {
      final factories = await _fetchApi.fetchFactories();
      if (!mounted) return;
      setState(() {
        _factories = factories;
        _loadingFactories = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingFactories = false);
      _toast('Failed to load factories');
    }
  }

  Future<void> _loadBuyers() async {
    try {
      final buyers = await _fetchApi.fetchSummaries(selectable: true);
      if (!mounted) return;
      setState(() {
        _buyers = buyers;
        _loadingBuyers = false;
      });
      if (_editingOrderId != null) await _loadOrderForEditing();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingBuyers = false);
      _toast('Failed to load buyers');
    }
  }

  /// True while editing an order whose FOB may not be changed: only the
  /// merchant can edit it, and only while the cost sheet is a draft or has
  /// been sent back. From Submit onwards (with IE, Audit, CEO, approved) it
  /// is read-only for everyone until IE sends the sheet back.
  bool _fobLocked = false;

  Future<void> _loadFobLock() async {
    var locked = false;
    final merchant =
        PermissionService.maybeOf(context, listen: false)?.canAny(const [
          PermissionCodes.csUpdateMine,
          PermissionCodes.csUpdateAny,
          PermissionCodes.csPatchLess,
          PermissionCodes.csPatchAll,
        ]) ??
        true;
    try {
      final sheet = (await _fetchApi.fetchOrderCostSheet(
        _editingOrderId!,
      )).costSheet;
      // No cost sheet yet → nothing has been submitted, keep it editable.
      locked = sheet != null && (!sheet.isEditable || !merchant);
    } catch (_) {
      // Could not tell; leave the field as it was.
    }
    if (mounted && locked != _fobLocked) setState(() => _fobLocked = locked);
  }

  Future<void> _loadOrderForEditing() async {
    _loadFobLock();
    try {
      final results = await Future.wait([
        _fetchApi.fetchOrderBook(_editingOrderId!),
        _fetchApi.fetchPoOrderBookSummaries(
          orderBookId: _editingOrderId,
          pageSize: 100,
        ),
      ]);
      final order = results[0] as OrderBook;
      _editingOrderVersion = order.meta.version;
      final poSummaries = results[1] as List<PoOrderBookSummary>;
      if (!mounted) return;
      var buyer = _buyers.firstWhere(
        (item) => item.id == order.buyerId,
        orElse: () => const BuyerSummary(id: 0),
      );
      if (buyer.id == 0) {
        // The order's buyer is no longer selectable (e.g. now Inactive):
        // the order stays editable, so add its buyer to the list to show it.
        // The backend still refuses switching to a non-selectable buyer.
        buyer = await _findAnyBuyer(order.buyerId);
        if (!mounted) return;
      }
      setState(() {
        if (buyer.id != 0 && !_buyers.any((b) => b.id == buyer.id)) {
          _buyers = [..._buyers, buyer];
        }
        _selectedBuyerId = order.buyerId;
        _selectedBuyerName = order.buyerName;
        _buyerBrands = buyer.brands;
        _buyerDestinations = buyer.shippingDestinations;
        _buyerDepartments = buyer.departments;
        _buyerSizeList = buyer.sizeList;
        _brand = order.brand.isEmpty ? null : order.brand;
        _brandId = order.brandId;
        _allocatedFactory = order.factory.isEmpty ? null : order.factory;
        _breakdownDepartment = order.department.isEmpty
            ? null
            : order.department;
        _breakdownProductCategory = order.productCategory.isEmpty
            ? null
            : order.productCategory;
        _breakdownSizes
          ..clear()
          ..addAll(order.size);
        _breakdownColours
          ..clear()
          ..addAll(order.colour);
        _sizeLater = order.sizeLater;
        _styleNumberController.text = order.styleNum;
        _plannedLineController.text =
            '${order.planedLine == 0 ? 1 : order.planedLine}';
        _fobController.text = order.fob == 0 ? '' : '${order.fob}';
        _fobCurrency = order.fobCurrency;
        _cmCurrency = order.cmCurrency;
        _smvController.text = order.smv == 0 ? '' : '${order.smv}';
        _cmController.text = order.cm == 0 ? '' : '${order.cm}';
        // Keep existing hosted image URLs when an order is edited. The form
        // previews images picked during this session by default, so restore
        // hosted thumbnails too; otherwise uploaded pictures disappear when
        // the Edit Order page is opened.
        _styleImageUrls = List.of(order.styleImages);
        _styleImageThumbnailUrls = List.of(order.styleImageThumbnails);
        final previewUrls = order.styleImageThumbnails.isNotEmpty
            ? order.styleImageThumbnails
            : order.styleImages;
        _styleImageThumbnails = previewUrls
            .where((url) => url.isNotEmpty)
            .map<ImageProvider?>((url) => NetworkImage(url))
            .toList();
        // Carries each PO's status, PO FOB and AI Extract source too, so the
        // form knows which fields an approved PO may still change.
        // Superseded / cancelled POs aren't part of the order any more.
        _existingPurchaseOrders = poSummaries
            .where((po) => !PoStatus.isInactive(po.status))
            .map((po) => po.toPoOrderBook())
            .toList();
        // An order being edited opens with one table holding its saved POs;
        // further "Add PO Breakdown" clicks add blank tables after it.
        if (_existingPurchaseOrders.isNotEmpty && _addPoSectionKeys.isEmpty) {
          _addPoSection();
        }
        // The loaded order is the saved state, not unsaved work.
        _cleanSignature = _formSignature();
        _lastDirty = false;
      });
      // Show the context, but keep the order's own currencies.
      _loadOrderContext(order.buyerId);
    } catch (e) {
      if (mounted) _toast('Failed to load draft: $e');
    }
  }

  /// Consignee per destination country, from the selected buyer's order
  /// context, for the PO cards (#1850). Empty until the context is loaded.
  Map<String, String> get _consignees {
    final out = <String, String>{};
    for (final d
        in _orderContext?.shippingDestinations ??
            const <ClientShippingDestination>[]) {
      final country = d.destinationCountry.trim();
      if (country.isNotEmpty && d.consignee.trim().isNotEmpty) {
        out.putIfAbsent(country, () => d.consignee.trim());
      }
    }
    return out;
  }

  /// The loaded summary of buyer [id], or null.
  BuyerSummary? _buyerFor(int? id) {
    if (id == null) return null;
    for (final b in _buyers) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// [id]'s summary from the unfiltered buyer list, or BuyerSummary(id: 0).
  Future<BuyerSummary> _findAnyBuyer(int id) async {
    try {
      final all = await _fetchApi.fetchSummaries();
      return all.firstWhere(
        (b) => b.id == id,
        orElse: () => const BuyerSummary(id: 0),
      );
    } catch (_) {
      return const BuyerSummary(id: 0);
    }
  }

  /// Loads the order context of [buyerId] for BuyerOrderContextPanel. With
  /// [applyDefaults] (a buyer picked on a new order), the FOB and CM
  /// currencies default to the buyer's first currency, or USD when it has
  /// none.
  Future<void> _loadOrderContext(
    int buyerId, {
    bool applyDefaults = false,
  }) async {
    final request = ++_orderContextRequest;
    setState(() {
      _orderContext = null;
      _orderContextError = null;
      _loadingOrderContext = true;
    });
    try {
      final ctx = await _fetchApi.fetchOrderContext(buyerId);
      if (!mounted || request != _orderContextRequest) return;
      setState(() {
        _orderContext = ctx;
        _loadingOrderContext = false;
        if (applyDefaults) {
          final first = ctx.currencies
              .map((c) => c.currency.trim().toUpperCase())
              .firstWhere((c) => c.isNotEmpty, orElse: () => 'USD');
          _fobCurrency = first;
          _cmCurrency = first;
        }
      });
    } catch (e) {
      if (!mounted || request != _orderContextRequest) return;
      setState(() {
        _loadingOrderContext = false;
        _orderContextError = e is BuyerApiException ? e.message : '$e';
      });
    }
  }

  void _clearOrderContext() {
    _orderContextRequest++;
    _orderContext = null;
    _orderContextError = null;
    _loadingOrderContext = false;
  }


  @override
  void dispose() {
    if (_appState?.unsavedChangesGuard == _confirmLeave) {
      _appState!.unsavedChangesGuard = null;
    }
    _styleNumberController.dispose();
    _smvController.dispose();
    _fobController.dispose();
    _cmController.dispose();
    _plannedLineController.dispose();
    _breakdownColorController.dispose();
    _breakdownColorFocusNode.dispose();
    // Closing the client aborts every request still in flight, and a style
    // image upload takes a few seconds server-side (WebP conversion plus two
    // Firebase uploads) — closing here would cancel it mid-flight and the
    // image would never be stored. _pickAndUploadStyleImage closes the
    // client itself when the request settles in that case.
    if (_uploadingStyleImage) {
      _closeApiAfterUpload = true;
    } else {
      _fetchApi.close();
    }
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  // Every mutator below also swaps in a fresh _addPoSectionKey — its new
  // identity is what forces the AddPoSection rebuild described on that
  // field's doc comment; without it the old key (and the size/colour set
  // it was built from) would stick around unchanged.
  void _resetAddPoSectionKey() {
    for (var i = 0; i < _addPoSectionKeys.length; i++) {
      _addPoSectionKeys[i] = GlobalKey<AddPoSectionState>();
    }
  }

  /// Whether two Department/Product Category values name the same thing,
  /// ignoring surrounding spaces and case.
  ///
  /// Plain `==` is too strict here. When the form is filled from scratch
  /// these strings come from the buyer's own rows and always match, but
  /// editing a saved order fills Department/Product Category from the
  /// *order* record instead — and a stored 'T-Shirts ' or 't-shirts'
  /// matches no row, which empties the size popup down to the Alpha and
  /// Numeric fallback. The option lists themselves carry stray spaces too
  /// (see 'Crew Neck ' in sizeListProductTypes).
  static bool _sameOption(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  /// The buyer's Size List rows narrowed to what's picked so far: the
  /// selected department, and the selected product category once there is
  /// one. With nothing picked yet this is every row, so the size popup
  /// starts out offering both halves.
  Iterable<BuyerSizeList> get _matchingSizeListRows => _buyerSizeList.where(
    (row) =>
        (_breakdownDepartment == null ||
            _sameOption(row.department, _breakdownDepartment!)) &&
        (_breakdownProductCategory == null ||
            _sameOption(row.productCategory, _breakdownProductCategory!)),
  );

  /// The Product Category dropdown's options — the distinct categories the
  /// selected department's Size List rows are filed under.
  List<String> get _productCategoryOptions {
    final seen = <String>{};
    return [
      for (final row in _buyerSizeList)
        if (_breakdownDepartment != null &&
            _sameOption(row.department, _breakdownDepartment!) &&
            row.productCategory.isNotEmpty &&
            seen.add(row.productCategory))
          row.productCategory,
    ];
  }

  /// The size group [type] names, or null when it names none. Matched
  /// ignoring spaces and case, so a row saved as 'alpha' or 'Alpha '
  /// still finds the 'Alpha' group rather than silently offering nothing.
  static String? _sizeGroupKeyFor(String type) {
    if (sizeGroups.containsKey(type)) return type;
    for (final key in sizeGroups.keys) {
      if (_sameOption(key, type)) return key;
    }
    return null;
  }

  /// The size sections the popup offers: one per size group of the picked
  /// Size List rows.
  ///
  /// A row's Size Type may still carry the legacy 'All' from when it was a
  /// single 'Alpha'/'Numeric'/'All' value rather than today's multi-select
  /// over [sizeGroups] (which offers no 'All' at all). 'All' names no size
  /// group, so [_sizeGroupKeyFor] skips it and the groups listed beside it
  /// are what the popup shows — an 'All,Age number,Alpha,…' row offers Age
  /// number and Alpha, not the Alpha/Numeric fallback it used to collapse
  /// to. Only a row naming no real group at all (empty, or a bare legacy
  /// 'All') still falls back to Alpha and Numeric, there being nothing
  /// else to offer.
  Map<String, List<String>> get _sizeSections {
    final sections = <String, List<String>>{};
    for (final type in _sizeTypesInScope) {
      final key = _sizeGroupKeyFor(type);
      if (key != null) sections[key] = sizeGroups[key]!;
    }
    if (sections.isNotEmpty) return sections;
    return {
      'Alpha': sizeGroups['Alpha'] ?? defaultAlphaSizes,
      'Numeric': sizeGroups['Numeric'] ?? defaultNumericSizes,
    };
  }

  /// Every size on offer, de-duplicated, in section order.
  List<String> get _sizeOptions =>
      {for (final sizes in _sizeSections.values) ...sizes}.toList();

  /// The size groups the picked Size List rows are filed under. A row's
  /// Size Type is a multi-select stored comma-joined (see the buyer page's
  /// Size List table), so 'Alpha, Numeric' is two groups, not one — each is
  /// split out here or [_sizeSections] would look none of them up.
  Set<String> get _sizeTypesInScope => {
    for (final row in _matchingSizeListRows)
      for (final type in row.sizeType.split(','))
        if (type.trim().isNotEmpty) type.trim(),
  };

  /// Drops any already-picked size the new department/category can't offer
  /// (e.g. 'M' still selected after switching to a Numeric-only category),
  /// so what the field shows always matches the popup.
  void _pruneSizesForSizeType() {
    final allowed = _sizeOptions.toSet();
    // A size that already holds PO quantities is kept, so changing
    // Department / Product Category never empties a PO's size breakdown.
    // The PO tables follow the new size list in place (no key reset), so
    // the POs added or auto-extracted so far stay as they are.
    final inUse = {
      for (final key in _addPoSectionKeys) ...?key.currentState?.sizesWithQty,
    };
    _breakdownSizes.retainWhere(
      (s) => allowed.contains(s) || inUse.contains(s),
    );
  }

  Future<void> _showSizeSelector(BuildContext context) async {
    final fieldBox = context.findRenderObject() as RenderBox;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    final bottomLeft = fieldBox.localToGlobal(
      Offset(0, fieldBox.size.height),
      ancestor: overlayBox,
    );
    final bottomRight = fieldBox.localToGlobal(
      fieldBox.size.bottomRight(Offset.zero),
      ancestor: overlayBox,
    );
    await showMenu<void>(
      context: context,
      position: RelativeRect.fromLTRB(
        bottomLeft.dx,
        bottomLeft.dy,
        overlayBox.size.width - bottomRight.dx,
        0,
      ),
      constraints: const BoxConstraints(minWidth: 0, maxWidth: 1000),
      color: Colors.transparent,
      elevation: 0,
      items: [
        PopupMenuItem<void>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: SizeSelectorMenuContent(
            maxHeight: (overlayBox.size.height - bottomLeft.dy - 12).clamp(
              220.0,
              double.infinity,
            ),
            sections: _sizeSections,
            initialSelected: _breakdownSizes.toSet(),
            initialSizeLater: _sizeLater,
            onSizeLaterChanged: (sizeLater) {
              if (sizeLater == _sizeLater) return;
              // The Add PO tables switch between colour-only and size-wise
              // columns; AddPoSection switches them in place, keeping the
              // POs already entered.
              setState(() => _sizeLater = sizeLater);
            },
            onSave: (selected) {
              final orderedSizes = _sizeOptions.where(selected.contains);
              setState(() {
                _breakdownSizes
                  ..clear()
                  ..addAll(orderedSizes);
                // AddPoSection updates its size columns in place, keeping
                // the POs and quantities already entered.
              });
            },
          ),
        ),
      ],
    );
  }

  void _addBreakdownColour() {
    final value = _breakdownColorController.text.trim();
    if (value.isEmpty || _breakdownColours.contains(value)) return;
    setState(() {
      _breakdownColours.add(value);
      _breakdownColorController.clear();
      // The PO tables read the colour list live, so the new colour shows up
      // in their dropdowns without a rebuild — rebuilding wiped every row
      // already filled in.
    });
    // Re-request focus after the rebuild triggered by setState above,
    // which can otherwise leave the field unfocused after Enter.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _breakdownColorFocusNode.requestFocus();
    });
  }

  void _removeBreakdownColourAt(int index) {
    final removed = _breakdownColours[index];
    setState(() => _breakdownColours.removeAt(index));
    // Drop just this colour's rows (colour, sizes, order qty) from the PO
    // tables — resetting them would rebuild from the saved POs and bring the
    // deleted colour straight back.
    for (final key in _addPoSectionKeys) {
      key.currentState?.removeColour(removed);
    }
    // Keep the saved-PO seed in step too, so a later table rebuild (adding a
    // colour, changing buyer) doesn't resurrect the removed colour.
    _existingPurchaseOrders = [
      for (final po in _existingPurchaseOrders)
        po.copyWith(
          matrix: [
            for (final entry in po.matrix)
              if (entry.colour != removed) entry,
          ],
        ),
    ];
  }

  void _renameBreakdownColour(int index, String newName) {
    final oldName = _breakdownColours[index];
    setState(() => _breakdownColours[index] = newName);
    for (final key in _addPoSectionKeys) {
      key.currentState?.renameColour(oldName, newName);
    }
  }

  void _onBuyerSelected(String name) {
    final buyer = _buyers.firstWhere(
      (b) => b.buyerName == name,
      orElse: () => const BuyerSummary(id: 0),
    );
    setState(() {
      _selectedBuyerName = name;
      _selectedBuyerId = buyer.id == 0 ? null : buyer.id;
      // Brand is never carried over/auto-picked from the previous buyer —
      // always requires an explicit pick from the new buyer's own list,
      // even when that list has exactly one entry.
      _brand = null;
      _brandId = null;
      _buyerBrands = buyer.id == 0 ? [] : buyer.brands;
      _buyerDestinations = buyer.id == 0 ? [] : buyer.shippingDestinations;
      // Department belongs to the buyer just like Brand does, so a
      // department picked for the previous buyer is dropped rather than
      // carried over to one whose list may not contain it.
      _breakdownDepartment = null;
      _breakdownProductCategory = null;
      _buyerDepartments = buyer.id == 0 ? [] : buyer.departments;
      _buyerSizeList = buyer.id == 0 ? const [] : buyer.sizeList;
      // The Add PO table only reads sizes/colours/destinations once, in
      // initState (see AddPoSection's doc comment) — swap in a fresh key so
      // switching buyers rebuilds it with the new buyer's destination list
      // instead of leaving the previous buyer's stale one in place.
      _resetAddPoSectionKey();
      if (buyer.id == 0) _clearOrderContext();
    });
    if (buyer.id != 0) {
      _loadOrderContext(buyer.id, applyDefaults: _editingOrderId == null);
    }
  }

  /// "Save as Draft" — same POST /orderbook as "Add Now", but tagged with
  /// the New Order draft status code ([newOrderDraftStatus]) instead of the
  /// created code.
  Future<void> _saveDraft() => _submitOrder(newOrderDraftStatus);

  /// "Add Now" — actually creates the row via POST /orderbook
  /// (backend2/controllers/registry.go's generic OrderBook controller).
  /// buyerName is deliberately not sent from here: the server always
  /// derives it from buyerId against the buyers table (see
  /// OrderBook.BeforeCreate in backend2/models/orderbook.go).
  ///
  /// [status] is [newOrderDraftStatus] for Save as Draft or
  /// [orderCreatedStatus] for Add Now/Update — both from
  /// lib/model/status/statusmap.dart, which holds every status code.
  /// Validates the required fields (Buyer Name, Brand, Style Number,
  /// Factory, Planned Line, FOB, SMV, CM, Style Image, Department, Size,
  /// Colour), populating [_fieldErrors] with every one that's still empty
  /// so they are all highlighted at once. Returns true when everything
  /// required is filled in. Drafts may omit costing values; live submissions
  /// must satisfy the costing rules.
  bool _validateForm({required bool validateCosting}) {
    _validateCostingFields = validateCosting;
    final failures = {
      for (final entry in _requiredFieldChecks(
        validateCosting: validateCosting,
      ).entries)
        if (entry.value.$1) entry.key: entry.value.$2,
    };
    setState(() {
      _fieldErrors
        ..clear()
        ..addAll(failures);
    });
    return failures.isEmpty;
  }

  /// The error shown under required field [key]: only while that field is
  /// still empty, so it disappears as soon as the user fills it in.
  String? _errorFor(String key) {
    final error = _fieldErrors[key];
    if (error == null) return null;
    final check = _requiredFieldChecks(
      validateCosting: _validateCostingFields,
    )[key];
    if (check == null) return error;
    // The current message: FOB / SMV / CM can fail for a different reason
    // than when the form was submitted (e.g. filled in, but 0).
    return check.$1 ? check.$2 : null;
  }

  /// Each required field's key -> (is it still empty?, its error text).
  Map<String, (bool, String)> _requiredFieldChecks({
    bool validateCosting = true,
  }) {
    return <String, (bool, String)>{
      'buyer': (_selectedBuyerId == null, 'Please select a buyer'),
      'brand': (_brand == null || _brand!.isEmpty, 'Please select a brand'),
      'styleNumber': (
        _styleNumberController.text.trim().isEmpty,
        'Please enter a style number',
      ),
      'factory': (
        _allocatedFactory == null || _allocatedFactory!.isEmpty,
        'Please select a factory',
      ),
      'plannedLine': (
        _plannedLineController.text.trim().isEmpty,
        'Please enter a planned line',
      ),
      // Filled in, and making sense together (see order_costing_checks).
      'fob': validateCosting ? orderFobCheck(_fobController.text) : (false, ''),
      'smv': validateCosting ? orderSmvCheck(_smvController.text) : (false, ''),
      'cm': validateCosting
          ? orderCmCheck(_cmController.text, _fobController.text)
          : (false, ''),
      'styleImage': (_styleImageUrls.isEmpty, 'Please upload a style image'),
      'department': (
        _breakdownDepartment == null || _breakdownDepartment!.isEmpty,
        'Please select a department',
      ),
      'productCategory': (
        _breakdownProductCategory == null || _breakdownProductCategory!.isEmpty,
        'Please select a product category',
      ),
      // Size stays required unless "Add size later" was chosen explicitly.
      'size': (
        !_sizeLater && _breakdownSizes.isEmpty,
        'Please add at least one size, or choose "Add size later"',
      ),
      'colour': (
        _breakdownColours.isEmpty &&
            _breakdownColorController.text.trim().isEmpty,
        'Please add at least one colour',
      ),
    };
  }

  Future<void> _submitOrder([String? status]) async {
    status ??= orderCreatedStatus;
    final isDraft = status == newOrderDraftStatus;
    // A style image upload still in flight would be cancelled by the client
    // close in dispose() once this submit pops the page, so the order would
    // save with no style image. Make the user wait the moment out instead.
    if (_uploadingStyleImage) {
      _toast('Please wait for the style image upload to finish');
      return;
    }
    if (!_validateForm(validateCosting: !isDraft)) {
      _toast('Please fill in all required fields');
      return;
    }
    // Every table is validated (not just up to the first bad one) so all of
    // them paint their field errors in one go.
    final poTableResults = [
      for (final key in _addPoSectionKeys) key.currentState?.validate() ?? true,
    ];
    if (poTableResults.contains(false)) {
      _toast('Please fill in all required PO fields');
      return;
    }
    // A Ship Date / PCD before today is asked about, not refused: a PO can
    // be entered late. Drafts aren't asked.
    if (status != newOrderDraftStatus &&
        !await confirmPastPoDates(context, _addPoSectionKeys)) {
      return;
    }
    if (!mounted) return;
    final order = OrderBook(
      buyerId: _selectedBuyerId!,
      brand: _brand ?? '',
      brandId: _brandId,
      styleNum: _styleNumberController.text.trim(),
      factory: _allocatedFactory ?? '',
      planedLine: int.tryParse(_plannedLineController.text) ?? 0,
      fob: double.tryParse(_fobController.text) ?? 0,
      fobCurrency: _fobCurrency,
      cmCurrency: _cmCurrency,
      smv: double.tryParse(_smvController.text) ?? 0,
      cm: double.tryParse(_cmController.text) ?? 0,
      department: _breakdownDepartment ?? '',
      productCategory: _breakdownProductCategory ?? '',
      status: status,
      size: _sizeLater ? const [] : _breakdownSizes,
      sizeLater: _sizeLater,
      aiExtracted: _aiExtracted,
      aiExtractedAt: _aiExtractedAt,
      colour: [
        ..._breakdownColours,
        // Include whatever's still typed but not yet added via the "+"
        // button, so a user isn't forced to click add before submitting.
        if (_breakdownColorController.text.trim().isNotEmpty &&
            !_breakdownColours.contains(_breakdownColorController.text.trim()))
          _breakdownColorController.text.trim(),
      ],
      styleImages: _styleImageUrls,
      styleImageThumbnails: _styleImageThumbnailUrls,
    );
    setState(() => _isSubmitting = true);
    try {
      // Checked before the order is created so a duplicate PO leaves nothing
      // half-saved.
      if (_showAddPo &&
          !await ensureNoDuplicatePoNumbers(context, _fetchApi, [
            for (final key in _addPoSectionKeys)
              ...?key.currentState?.buildPoOrderBooks(
                orderBookId: _editingOrderId ?? 0,
                buyerId: order.buyerId,
              ),
          ])) {
        return;
      }
      // Do not send OrderBook.toJson() for an edit: a newly constructed
      // form model has meta.id == 0, and including that in a PATCH payload
      // allows the API to treat the request as a new row. The URL already
      // identifies the record, so PATCH carries editable fields only.
      final orderChanges = <String, dynamic>{
        'buyerId': order.buyerId,
        'brand': order.brand,
        'brandId': order.brandId,
        'styleNum': order.styleNum,
        'factory': order.factory,
        'planedLine': order.planedLine,
        'fob': order.fob,
        'fobCurrency': order.fobCurrency,
        'cmCurrency': order.cmCurrency,
        'smv': order.smv,
        'cm': order.cm,
        'department': order.department,
        'productCategory': order.productCategory,
        'status': order.status,
        'size': order.size,
        'sizeLater': order.sizeLater,
        'colour': order.colour,
        'styleImages': order.styleImages,
        'styleImageThumbnails': order.styleImageThumbnails,
        if (_aiExtracted) 'aiExtracted': true,
        if (_aiExtracted && _aiExtractedAt != null)
          'aiExtractedAt': _aiExtractedAt!
              .toUtc()
              .toIso8601String(), // Only when Auto Extract was used
      };
      final savedOrder = _editingOrderId == null
          ? await _fetchApi.createOrderBook(order)
          : await _fetchApi.patchOrderBook(
              _editingOrderId!,
              orderChanges,
              version: _editingOrderVersion,
            );
      final poWarning = await _submitPoOrderBooks(savedOrder);
      if (!mounted) return;
      // Only auto-leave when there's nothing the user needs to read first
      // — a PO warning/failure toast would otherwise get hidden almost
      // instantly by _leavePage() tearing down this page's SnackBars.
      if (poWarning == null) {
        _toast(
          isDraft
              ? 'Order saved as draft'
              : _editingOrderId == null
              ? 'Order added'
              : 'Order updated',
        );
        _leavePage();
      } else {
        // The order itself is saved; only what's still unsaved should warn.
        setState(() => _cleanSignature = _formSignature());
        _toast(poWarning);
      }
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      await showVersionConflictPopup(context, e);
      if (!mounted) return;
      // Replace the form with what is stored now.
      await _loadOrderForEditing();
    } on OrderBookApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast(isDraft ? 'Failed to save draft' : 'Failed to add order');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Pulls the PO rows entered in the "Add PO" table (if it's open) out of
  /// [_addPoSectionKey]'s AddPoSectionState.buildPoOrderBooks, and POSTs
  /// each one via /po-orderbook now that [order]'s id/buyerId exist for
  /// them to reference. A single PO failing to save doesn't abort the ones
  /// after it — each is reported on its own via _toast — so one bad row
  /// can't hide the rest silently failing too.
  ///
  /// Returns a toast message if anything needs the user's attention before
  /// _submitOrder auto-navigates away (no PO to save when one was
  /// expected, or one/more POs failing), or null when there's nothing to
  /// show beyond the normal "Order added".
  Future<String?> _submitPoOrderBooks(OrderBook order) async {
    if (!_showAddPo) return null;
    // Every open Add PO table contributes its own PO rows, all saved
    // against the one order created above.
    final poOrderBooks = [
      for (final key in _addPoSectionKeys)
        ...?key.currentState?.buildPoOrderBooks(
          orderBookId: order.id,
          buyerId: order.buyerId,
        ),
    ];
    // The Add PO table was open but every group was skipped — either no PO
    // Number was entered, or no colour row had both a colour and a
    // quantity/order-qty. buildPoOrderBooks skips those silently (they're
    // the normal "left blank" case), but from here — right after the user
    // clicked Add Now expecting the PO to be saved — silence would just
    // look like nothing happened. Surface it instead of guessing.
    if (poOrderBooks.isEmpty) {
      return 'Order added, but no PO was saved — check PO Number and at '
          'least one colour/quantity are filled in';
    }
    var savedCount = 0;
    final failures = <String>[];
    for (final po in poOrderBooks) {
      try {
        // By the PO's status: approved POs only take their logistics /
        // attachment changes here; a PO awaiting Audit isn't touched.
        if (await _fetchApi.savePoOrderBookFromForm(po) != null) savedCount++;
      } on PoOrderBookApiException catch (e) {
        failures.add('${po.poNumber}: ${e.message}');
      } catch (_) {
        failures.add('${po.poNumber}: failed to save');
      }
    }
    if (failures.isEmpty) {
      _toast('Order added — $savedCount PO${savedCount == 1 ? '' : 's'} saved');
      return null;
    }
    return 'Order added, $savedCount PO${savedCount == 1 ? '' : 's'} saved, '
        'but failed: ${failures.join('; ')}';
  }

  void _leavePage() {
    // Only called once the order is saved — nothing left to warn about.
    _allowLeave = true;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/dev/order-book');
    }
  }

  /// Picks a file via the native file picker and uploads it through the
  /// generic POST /upload/firebase endpoint (backend2/fileuploader/
  /// fileuploader.go) — backs both of [AddPoSection]'s "PO Sheet"/"Sales
  /// Contract" upload slots via its onPickFile callback. Returns null on a
  /// cancelled pick or a failed upload (toasted here, since AddPoSection
  /// has no error channel of its own for this).
  Future<PoFileUploadResult?> _pickAndUploadPoFile() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      return PoFileUploadResult(
        url: url,
        fileName: picked.name,
        sizeLabel: _formatFileSize(bytes.length),
      );
    } catch (_) {
      if (mounted) _toast('Failed to upload file');
      return null;
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kilobytes = bytes / 1024;
    if (kilobytes < 1024) {
      final value = kilobytes >= 10
          ? kilobytes.toStringAsFixed(0)
          : kilobytes.toStringAsFixed(1);
      return '$value KB';
    }
    final megabytes = kilobytes / 1024;
    final value = megabytes >= 10
        ? megabytes.toStringAsFixed(0)
        : megabytes.toStringAsFixed(1);
    return '$value MB';
  }

  /// Opens the native file picker (same [FilePicker.pickFile] call as
  /// add_buyer_page.dart's document uploads) restricted to images, then
  /// uploads the picked file via POST /upload/orderbook-style-image
  /// (backend2/fileuploader/orderbook_style_image.go), which converts it
  /// (and a thumbnail) to WebP server-side. Refuses a 3rd image — OrderBook
  /// only ever stores up to 2 (backend2/models/orderbook.go).
  Future<void> _pickAndUploadStyleImage() async {
    if (_uploadingStyleImage || _styleImageThumbnails.length >= 2) return;
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    final Uint8List bytes = await picked.readAsBytes();
    setState(() => _uploadingStyleImage = true);
    try {
      final upload = await _fetchApi.uploadOrderBookStyleImage(
        bytes,
        picked.name,
      );
      if (!mounted) return;
      setState(() {
        _styleImageThumbnails = [..._styleImageThumbnails, MemoryImage(bytes)];
        _styleImageUrls = [..._styleImageUrls, upload.url];
        _styleImageThumbnailUrls = [
          ..._styleImageThumbnailUrls,
          upload.thumbnailUrl,
        ];
      });
    } on OrderBookApiException catch (e) {
      _toast('Failed to upload style image: ${e.message}');
    } catch (_) {
      _toast('Failed to upload style image');
    } finally {
      if (mounted) {
        setState(() => _uploadingStyleImage = false);
      } else {
        _uploadingStyleImage = false;
        if (_closeApiAfterUpload) _fetchApi.close();
      }
    }
  }

  void _removeStyleImage(int index) {
    setState(() {
      _styleImageThumbnails = [..._styleImageThumbnails]..removeAt(index);
      _styleImageUrls = [..._styleImageUrls]..removeAt(index);
      _styleImageThumbnailUrls = [..._styleImageThumbnailUrls]..removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;
    // Laptop uses the same side-by-side layout as desktop. Only mobile and
    // tablet stack.
    final isStacked =
        deviceType == DeviceType.mobile || deviceType == DeviceType.tablet;
    _lastDirty = _hasUnsavedChanges;
    return PopScope(
      canPop: !_lastDirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && mounted) _leavePage();
      },
      child: PageLayout(
        content: SelectableFieldLabels(
          child: SafeArea(
            child: Padding(
              // Laptop uses the same padding as the order book page.
              // Desktop, tablet and mobile keep Responsive.pagePadding.
              padding: isLaptop
                  ? const EdgeInsets.only(
                      left: 10,
                      right: 10,
                      top: 12,
                      bottom: 12,
                    )
                  : Responsive.pagePadding(context),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 20),
                    _buildTopForm(isStacked),
                    // #1854: a factory the buyer doesn't approve (or no
                    // longer does) for the brand is warned about; the order
                    // still saves.
                    FactoryApprovalWarning(
                      api: _fetchApi,
                      buyerId: _selectedBuyerId,
                      factory: _allocatedFactory,
                      brand: _brand,
                    ),
                    if (_selectedBuyerId != null) ...[
                      SizedBox(height: isLaptop ? 8 : 20),
                      // BuyerOrderContextPanel(
                      //   orderContext: _orderContext,
                      //   loading: _loadingOrderContext,
                      //   error: _orderContextError,
                      //   onRetry: () => _loadOrderContext(_selectedBuyerId!),
                      // ),
                    ],
                    SizedBox(height: isLaptop ? 8 : 20),
                    _buildPoBreakdownBar(isStacked),
                    // One AddPoSection per "Add PO Breakdown" click. Only the
                    // first carries an edited order's saved POs; every table
                    // added after it starts blank.
                    for (var i = 0; i < _addPoSectionKeys.length; i++) ...[
                      const SizedBox(height: 24),
                      AddPoSection(
                        key: _addPoSectionKeys[i],
                        sizes: List.of(_breakdownSizes),
                        sizeLater: _sizeLater,
                        colours: List.of(_breakdownColours),
                        destinations: List.of(_buyerDestinations),
                        consignees: _consignees,
                        initialPurchaseOrders:
                            i == 0 && _existingPurchaseOrders.isNotEmpty
                            ? _existingPurchaseOrders
                            : _extractedPurchaseOrders[i],
                        // Auto Extract POs show only their own sizes, so a
                        // sheet with several POs doesn't give every PO card
                        // the other POs' size columns too.
                        sizesPerPo:
                            !(i == 0 && _existingPurchaseOrders.isNotEmpty) &&
                            _extractedPurchaseOrders[i].isNotEmpty,
                        onPickFile: _pickAndUploadPoFile,
                        onDeleteSection: () => _removeAddPoSection(i),
                        onDeleteSavedPo: _deleteSavedPoOrderBook,
                      ),
                    ],
                    const SizedBox(height: 24),
                    Center(
                      child: SaveDraftAndAddNowButtons(
                        onSaveDraft: _isSubmitting ? null : _saveDraft,
                        onAddNow: _isSubmitting ? null : _submitOrder,
                        primaryLabel: _editingOrderId == null
                            ? 'Add Now'
                            : 'Update',
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Title + breadcrumb on the left, Save as Draft / Add Now actions plus
  /// the notification/chat icons on the right — all in one top bar row.
  ///
  /// Laptop mirrors the order book header: 16/w600 title and a 10px
  /// breadcrumb. Desktop, tablet and mobile keep the original sizes.
  Widget _buildHeader() {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final isEditing = _editingOrderId != null;
    final pageLabel = isEditing ? 'Edit Order' : 'New Order';
    final crumbStyle = AppTextStyles.breadcrumb.copyWith(fontSize: 10);
    final sepStyle = crumbStyle.copyWith(color: AppColors.textSecondary);
    final Widget titleBlock = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableOverflowText(
                pageLabel,
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 2,
                children: [
                  Text('Dashboard', style: crumbStyle),
                  Text('›', style: sepStyle),
                  InkWell(
                    onTap: () => _goGuarded('/dev/order-book'),
                    child: Text('Order Book', style: crumbStyle),
                  ),
                  Text('›', style: sepStyle),
                  Text(
                    pageLabel,
                    style: AppTextStyles.breadcrumbActive.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: pageLabel, selectable: true),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Order Book', pageLabel],
                routes: [null, '/dev/order-book'],
              ),
            ],
          );
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          titleBlock,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SaveDraftAndAddNowButtons(
                onSaveDraft: _isSubmitting ? null : _saveDraft,
                onAddNow: _isSubmitting ? null : _submitOrder,
                primaryLabel: _editingOrderId == null ? 'Add Now' : 'Update',
              ),
              NotificationIconButton(onTap: () => _toast('Notifications')),
              ChatIconButton(onTap: () => _toast('Chat')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopForm(bool isStacked) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final double fieldHeight = isLaptop ? 34 : 50;
    const fieldBg = AppColors.inputSectionBg;
    final hintStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF9F9F9F),
    );
    final laptopLabelStyle = AppTextStyles.fieldLabel.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final laptopValueStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w400,
    );
    final fields = [
      _LabeledFilterDropdown(
        label: 'Buyer Name',
        hintText: _loadingBuyers ? 'Loading buyers...' : 'Select a buyer',
        value: _selectedBuyerName,
        options: _buyers.map((b) => b.buyerName).toList(),
        onChanged: _onBuyerSelected,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
        isRequired: true,
        errorText: _errorFor('buyer'),
        searchable: true,
      ),
      _LabeledFilterDropdown(
        label: 'Brand',
        hintText: _selectedBuyerId == null
            ? 'Select a buyer first'
            : _buyerBrands.isEmpty
            ? 'No brands set for this buyer'
            : 'Select a brand',
        value: _brand,
        options: _buyerBrands,
        onChanged: (v) => setState(() {
          _brand = v;
          _brandId = _buyerFor(_selectedBuyerId)?.brandIdFor(v);
        }),
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
        isRequired: true,
        errorText: _errorFor('brand'),
        searchable: true,
      ),
      LabeledTextField(
        label: 'Style Number',
        hintText: 'Enter a style number',
        controller: _styleNumberController,
        height: fieldHeight,
        backgroundColor: fieldBg,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        contentPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        isRequired: true,
        errorText: _errorFor('styleNumber'),
      ),
      _LabeledFilterDropdown(
        label: 'Factory',
        hintText: _loadingFactories ? 'Loading factories...' : 'Select factory',
        value: _allocatedFactory,
        options: _factories.map((f) => f.shortName).toList(),
        onChanged: (v) => setState(() => _allocatedFactory = v),
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
        isRequired: true,
        errorText: _errorFor('factory'),
        searchable: true,
      ),
      LabeledTextField(
        label: 'Planned Line',
        hintText: 'Enter planned line',
        controller: _plannedLineController,
        keyboardType: TextInputType.number,

        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,

        contentPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 13),

        suffixPadding: EdgeInsets.only(right: isLaptop ? 6 : 10),

        suffix: PlannedLineStepper(
          onIncrement: () => _changePlannedLine(1),
          onDecrement: () => _changePlannedLine(-1),
        ),

        isRequired: true,
        errorText: _errorFor('plannedLine'),
      ),

      LabeledTextField(
        label: 'FOB',
        hintText: 'Enter FOB',
        controller: _fobController,
        readOnly: _fobLocked,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInputFormatters,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,

        contentPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.only(left: 10, right: 0, top: 13, bottom: 13),

        suffixPadding: EdgeInsets.only(right: isLaptop ? 6 : 8),

        suffix: CurrencySuffix(
          currency: _fobCurrency,
          onChanged: (v) => setState(() => _fobCurrency = v),
        ),

        isRequired: true,
        errorText: _errorFor('fob'),
      ),

      LabeledTextField(
        label: 'SMV',
        hintText: 'Enter SMV',
        controller: _smvController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInputFormatters,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,

        contentPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null,

        isRequired: true,
        errorText: _errorFor('smv'),
      ),

      LabeledTextField(
        label: 'CM',
        hintText: 'Enter CM',
        controller: _cmController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInputFormatters,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,

        contentPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.only(left: 10, right: 0, top: 13, bottom: 13),

        suffixPadding: EdgeInsets.only(right: isLaptop ? 6 : 8),

        suffix: CurrencySuffix(
          currency: _cmCurrency,
          onChanged: (v) => setState(() => _cmCurrency = v),
        ),

        isRequired: true,
        errorText: _errorFor('cm'),
      ),
    ];
    final styleImageField = StyleImageUploadField(
      title: _uploadingStyleImage ? 'Uploading...' : 'Upload style image',
      uploadAsset: 'assets/icons/uploaded.png',
      thumbnails: _styleImageThumbnails,
      boxSize: isLaptop ? 34 : 50,
      uploadIconSize: isLaptop ? 14 : 16,
      uploadIconColor: AppColors.textPrimary,
      titleStyle: AppTextStyles.dropdownLabel.copyWith(
        fontSize: isLaptop ? 11 : 14,
        fontWeight: FontWeight.w500,
      ),
      subtitleStyle: AppTextStyles.subText.copyWith(
        fontSize: isLaptop ? 9 : 10,
        fontWeight: FontWeight.w400,
        color: AppColors.textSecondary,
      ),
      labelStyle: isLaptop ? laptopLabelStyle : null,
      labelGap: isLaptop ? 6 : 8,
      onUpload: _pickAndUploadStyleImage,
      onRemoveThumbnail: _removeStyleImage,
      isRequired: true,
      errorText: _errorFor('styleImage'),
    );
    // Keep every top-form label at its intended font size. The previous
    // allocation gave Planned Line too little width, so _FieldLabel's
    // FittedBox scaled just that label down and made the row look misaligned.
    // These proportions also reserve enough room for the currency pills and
    // the style-image upload control.
    const flexes = [182, 205, 203, 162, 240, 150, 230];
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isLaptop ? 10 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: isStacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final field in fields) ...[
                  field,
                  const SizedBox(height: 16),
                ],
                styleImageField,
              ],
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                // The fields [from, to) with their design widths as flexes.
                List<Widget> cells(int from, int to) => [
                  for (var i = from; i < to; i++) ...[
                    if (i > from) const SizedBox(width: 8),
                    if (i == 0)
                      SizedBox(width: isLaptop ? 120 : 175, child: fields[i])
                    else
                      Expanded(flex: flexes[i - 1], child: fields[i]),
                  ],
                ];
                final image = [
                  const SizedBox(width: 8),
                  Expanded(flex: 330, child: styleImageField),
                ];
                Row row(List<Widget> children) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                );
                if (constraints.maxWidth >= 1350) {
                  return row([...cells(0, fields.length), ...image]);
                }
                // Too narrow for one line: FOB and CM would be no wider than
                // their currency pill. FOB, SMV, CM and the image move down.
                final split = fields.length - 3;
                return Column(
                  children: [
                    row(cells(0, split)),
                    const SizedBox(height: 12),
                    row([...cells(split, fields.length), ...image]),
                  ],
                );
              },
            ),
    );
  }

  void _changePlannedLine(int delta) {
    final current = int.tryParse(_plannedLineController.text) ?? 0;
    _plannedLineController.text = (current + delta).clamp(1, 999).toString();
  }

  // "Add PO Breakdown" opens a new, blank Add PO table on every click — they
  // stack up rather than replacing each other — but only once at least one
  // Size (or "Add size later") and one Colour have been added.
  void _onAddPoBreakdownPressed() {
    if (_breakdownSizes.isEmpty && !_sizeLater) {
      _toast('Please add at least one size, or choose "Add size later"');
      return;
    }
    if (_breakdownColours.isEmpty) {
      _toast('Please add at least one color');
      return;
    }
    setState(_addPoSection);
  }

  /// Opens one more Add PO table, pre-filled with [purchaseOrders] (the
  /// Auto Extract result) or blank. Callers wrap this in setState.
  void _addPoSection([List<PoOrderBook> purchaseOrders = const []]) {
    _addPoSectionKeys.add(GlobalKey<AddPoSectionState>());
    _extractedPurchaseOrders.add(purchaseOrders);
  }

  /// Drops a whole Add PO table once its last PO card has been deleted.
  /// With no tables left _showAddPo turns false again, so the page goes back
  /// to the state it had before "Add PO Breakdown" was first clicked.
  void _removeAddPoSection(int index) {
    if (index < 0 || index >= _addPoSectionKeys.length) return;
    setState(() {
      _addPoSectionKeys.removeAt(index);
      _extractedPurchaseOrders.removeAt(index);
    });
  }

  /// "Auto Extract": picks one or more buyer PO sheets (PDF, Excel, CSV or
  /// image), has the server read each with Gemini (POST
  /// /orderbook/auto-extract, one file per request), and fills the form
  /// from every file that belongs to the selected buyer — see
  /// [_applyAutoExtract]. Files that fail or belong to another buyer are
  /// skipped and listed afterwards. Nothing is saved; the user reviews the
  /// filled form and saves as usual.
  Future<void> _autoExtract() async {
    if (_autoExtracting) return;
    // The file is checked against the selected buyer, and the buyer's
    // shipping destinations are what the Destination column offers, so a
    // buyer has to be picked first.
    final buyerName = _selectedBuyerName;
    if (_selectedBuyerId == null || buyerName == null) {
      setState(() => _fieldErrors['buyer'] = 'Please select a buyer');
      await _showAutoExtractDialog(
        title: 'Select buyer first',
        message:
            'Please select the Buyer Name before Auto Extract. The PO file '
            'is checked against the selected buyer.',
      );
      return;
    }
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Select PO sheets',
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'xlsx',
        'xlsm',
        'csv',
        'png',
        'jpg',
        'jpeg',
        'webp',
      ],
    );
    if (picked.isEmpty || !mounted) return;
    // The moment the user uploaded the sheet(s) — saved with the order as
    // when Auto Extract was run (see _applyAutoExtract).
    final uploadedAt = DateTime.now();

    final progress = _AutoExtractProgress();
    setState(() => _autoExtracting = true);
    _showAutoExtractProgress(progress);
    final results = <(String, PoAutoExtractResult)>[];
    final failed = <(String, String)>[];
    try {
      final count = picked.length;
      for (var i = 0; i < count; i++) {
        final file = picked[i];
        // Each file gets an equal share of the bar.
        double at(double fraction) => (i + fraction) / count;
        progress.file = count == 1
            ? file.name
            : 'File ${i + 1} of $count: ${file.name}';
        try {
          final result = await _extractOneFile(
            file,
            buyerName,
            onStep: (fraction, step) => progress.set(at(fraction), step),
            onWaiting: () => progress.easeTowards(at(0.95)),
          );
          // Keep the source file with every PO it yielded (uploaded and
          // stored on the saved PO). A failed upload doesn't lose the
          // extraction; the POs just carry no source link.
          String sourceUrl = '';
          try {
            progress.set(at(0.97), 'Saving source file...');
            sourceUrl = await _fetchApi.uploadFile(
              await file.readAsBytes(),
              file.name,
            );
          } catch (_) {}
          results.add((
            file.name,
            PoAutoExtractResult(
              buyerName: result.buyerName,
              buyerMatchStatus: result.buyerMatchStatus,
              sizes: result.sizes,
              colours: result.colours,
              duplicates: result.duplicates,
              purchaseOrders: [
                for (final po in result.purchaseOrders)
                  po.withSource(file.name, sourceUrl),
              ],
            ),
          ));
        } on _AutoExtractFileError catch (e) {
          failed.add((file.name, e.message));
        } on OrderBookApiException catch (e) {
          failed.add((file.name, e.message));
        } catch (_) {
          failed.add((file.name, 'Auto Extract failed — please try again'));
        }
      }
      progress.set(1, 'Done');
      // Long enough to see 100% before the popup closes.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    } finally {
      // Only stopped, not disposed: the closing popup still listens to it.
      progress.stop();
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        setState(() => _autoExtracting = false);
      }
    }
    if (!mounted) return;

    if (failed.isNotEmpty) {
      await _showAutoExtractDialog(
        title: failed.length == 1 && picked.length == 1
            ? 'Auto Extract failed'
            : 'Some files could not be read',
        message: _fileList(failed),
      );
      if (!mounted) return;
    }
    final accepted = await _acceptAutoExtractBuyer(results, buyerName);
    if (!mounted || accepted.isEmpty) return;

    // Duplicate PO check, run by the server right after each file was read
    // (same buyer + PO number rule as a save): a PO number the buyer
    // already holds never reaches the form. Two files carrying the same PO
    // number are caught here too.
    final duplicates = <String, DuplicatePoInfo>{
      for (final r in accepted) ...r.duplicates,
    };
    final seenNumbers = <String>{};
    final purchaseOrders = <PoAutoExtractPurchaseOrder>[];
    final repeated = <String>[];
    for (final po in [for (final r in accepted) ...r.purchaseOrders]) {
      final key = po.poNumber.trim().toLowerCase();
      if (key.isNotEmpty &&
          duplicates.keys.any((d) => d.trim().toLowerCase() == key)) {
        continue;
      }
      if (key.isNotEmpty && !seenNumbers.add(key)) {
        repeated.add(po.poNumber);
        continue;
      }
      purchaseOrders.add(po);
    }
    if (duplicates.isNotEmpty) {
      await showDuplicatePosDialog(context, duplicates);
      if (!mounted) return;
    }
    if (repeated.isNotEmpty) {
      _toast(
        'Skipped repeated PO number${repeated.length == 1 ? '' : 's'}: ${repeated.join(', ')}',
      );
    }
    if (purchaseOrders.isEmpty && duplicates.isNotEmpty) return;
    _applyAutoExtract(
      PoAutoExtractResult(
        sizes: [for (final r in accepted) ...r.sizes],
        colours: [for (final r in accepted) ...r.colours],
        purchaseOrders: purchaseOrders,
      ),
      uploadedAt: uploadedAt,
    );
  }

  /// Reads, converts (Excel to CSV) and extracts one picked file, reporting
  /// its steps as a 0–1 fraction of this file's own work. [onWaiting] is
  /// called once the request is sent, since the server's single answer
  /// gives no progress of its own. Throws [_AutoExtractFileError] for a
  /// file that can't be sent, and [OrderBookApiException] from the server.
  Future<PoAutoExtractResult> _extractOneFile(
    PlatformFile picked,
    String buyerName, {
    required void Function(double fraction, String step) onStep,
    required VoidCallback onWaiting,
  }) async {
    onStep(0.05, 'Reading file...');
    var bytes = await picked.readAsBytes();
    var fileName = picked.name;
    final extension = fileName.split('.').last.toLowerCase();
    if (extension == 'xlsx' || extension == 'xlsm') {
      onStep(0.1, 'Converting Excel sheet...');
      try {
        bytes = Uint8List.fromList(utf8.encode(_excelToCsv(bytes)));
        fileName = '${fileName.substring(0, fileName.lastIndexOf('.'))}.csv';
      } catch (_) {
        throw const _AutoExtractFileError('Could not read this Excel file');
      }
    }
    if (bytes.length > 15 * 1024 * 1024) {
      throw const _AutoExtractFileError(
        'File is too large for Auto Extract (max 15 MB)',
      );
    }
    onStep(0.15, 'Uploading and extracting PO data...');
    onWaiting();
    return _fetchApi.autoExtractPoSheet(
      bytes,
      fileName,
      sizes: _sizeOptions,
      destinations: _buyerDestinations,
      buyerName: buyerName,
      buyerBrands: _buyerBrands,
      // Runs the duplicate-PO check on every extracted PO number; the
      // order's own saved POs don't count against themselves.
      buyerId: _selectedBuyerId,
      excludePoIds: [for (final po in _existingPurchaseOrders) po.id],
    );
  }

  /// "• name: reason" lines for a warning popup.
  String _fileList(List<(String, String)> reasons) =>
      [for (final (name, reason) in reasons) '• $name: $reason'].join('\n');

  /// The modal shown while Auto Extract reads, uploads and extracts the
  /// files — the current file, a progress bar with its percentage over all
  /// files, and the current step. It can't be dismissed; [_autoExtract]
  /// closes it when it finishes.
  void _showAutoExtractProgress(_AutoExtractProgress progress) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Auto Extract', style: AppTextStyles.pageTitle),
          content: SizedBox(
            width: 360,
            child: ListenableBuilder(
              listenable: progress,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    progress.file,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.subText,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          progress.label,
                          style: AppTextStyles.fieldLabel,
                        ),
                      ),
                      Text(
                        '${(progress.value * 100).round()}%',
                        style: AppTextStyles.fieldLabel,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress.value,
                      minHeight: 8,
                      color: AppColors.primary,
                      backgroundColor: AppColors.uploadBarBg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Checks each extracted file's buyer against [selectedBuyer] before the
  /// form is filled, and returns the results to use: files for a different
  /// buyer are refused (listed in one warning), and files that name no
  /// buyer are only used once the user confirms them.
  Future<List<PoAutoExtractResult>> _acceptAutoExtractBuyer(
    List<(String, PoAutoExtractResult)> results,
    String selectedBuyer,
  ) async {
    final accepted = <PoAutoExtractResult>[];
    final mismatched = <(String, String)>[];
    final unnamed = <(String, PoAutoExtractResult)>[];
    for (final (name, result) in results) {
      switch (result.buyerMatchStatus) {
        case PoAutoExtractResult.buyerMismatch:
          mismatched.add((
            name,
            result.buyerName.isEmpty
                ? 'for another buyer'
                : 'for buyer "${result.buyerName}"',
          ));
        case PoAutoExtractResult.buyerNotFound:
          unnamed.add((name, result));
        default:
          accepted.add(result);
      }
    }

    final single = results.length == 1;
    if (mismatched.isNotEmpty) {
      await _showAutoExtractDialog(
        title: 'Buyer does not match',
        message: single
            ? 'This PO file is ${mismatched.single.$2}, but the selected '
                  'buyer is "$selectedBuyer".\n\nSelect the correct buyer or '
                  'choose the correct PO file. Nothing was filled in.'
            : 'The selected buyer is "$selectedBuyer". These files are for '
                  'a different buyer and were skipped:\n\n'
                  '${_fileList(mismatched)}',
      );
      if (!mounted) return const [];
    }
    if (unnamed.isNotEmpty) {
      final fillAnyway = await _showAutoExtractDialog(
        title: 'Buyer name not found',
        message: single
            ? 'No buyer name was found in this PO file, so it could not be '
                  'checked against "$selectedBuyer".\n\nFill the form from '
                  'this file anyway?'
            : 'No buyer name was found in these files, so they could not be '
                  'checked against "$selectedBuyer":\n\n'
                  '${[for (final (name, _) in unnamed) '• $name'].join('\n')}'
                  '\n\nFill the form from them anyway?',
        confirmLabel: 'Fill anyway',
      );
      if (fillAnyway) accepted.addAll([for (final (_, r) in unnamed) r]);
    }
    return accepted;
  }

  /// A warning popup for Auto Extract. With [confirmLabel] it offers Cancel
  /// and that action and returns whether it was chosen; otherwise just OK.
  Future<bool> _showAutoExtractDialog({
    required String title,
    required String message,
    String? confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: AppColors.statusCriticalText,
          size: 36,
        ),
        title: Text(title, style: AppTextStyles.pageTitle),
        content: Text(message),
        actions: [
          if (confirmLabel != null)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel ?? 'OK'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// Merges an Auto Extract [result] into the form: its sizes/colours join
  /// the Size and Color fields (matched case-insensitively onto what's
  /// already there or offered, so "m" lands on "M"), and its POs open as a
  /// new Add PO table with PO Number, Destination, Ship Date, PCD (ship date
  /// minus one month, set server-side) and the colour x size quantities.
  ///
  /// [uploadedAt] is when the user uploaded the sheet(s); the first Auto
  /// Extract applied to this form is the one saved as the order's
  /// aiExtractedAt.
  void _applyAutoExtract(PoAutoExtractResult result, {DateTime? uploadedAt}) {
    if (result.isEmpty) {
      _toast('No sizes, colours or POs were found in this file');
      return;
    }

    final sizeOptions = _sizeOptions;
    String canonical(String value, Iterable<String> known) => known.firstWhere(
      (k) => k.toLowerCase() == value.toLowerCase(),
      orElse: () => value,
    );
    String canonicalSize(String size) => size.isEmpty
        ? size
        : canonical(size, [..._breakdownSizes, ...sizeOptions]);
    String canonicalColour(String colour) =>
        canonical(colour, _breakdownColours);

    final orderedSizes = mergeExtractedSizesInOrder(
      result.sizes.map(canonicalSize),
      _breakdownSizes,
    );
    // A sheet with colour totals only and no size split books as "Add size
    // later"; one with sizes switches it back off.
    final sizeLater = orderedSizes.isEmpty;

    PoOrderBook toFormPo(PoAutoExtractPurchaseOrder po) {
      final order = po.toPoOrderBook(sizeLater: sizeLater);
      final merged = <String, PoOrderBookMatrixEntry>{};
      final orderQtyByRow = <String, int>{};
      for (final entry in order.matrix) {
        final row = entry.copyWith(
          colour: canonicalColour(entry.colour),
          size: canonicalSize(entry.size),
        );
        final key = '${row.rowKey}\u0000${row.size}';
        final existing = merged[key];
        merged[key] = existing == null
            ? row
            : existing.copyWith(qty: existing.qty + row.qty);
        orderQtyByRow[row.rowKey] = (orderQtyByRow[row.rowKey] ?? 0) + row.qty;
      }
      return order.copyWith(
        matrix: [
          for (final entry in merged.values)
            entry.copyWith(orderQty: orderQtyByRow[entry.rowKey]),
        ],
      );
    }

    final purchaseOrders = result.purchaseOrders.map(toFormPo).toList();

    setState(() {
      // The order is now (at least partly) filled by AI — saved with it.
      _aiExtracted = true;
      _aiExtractedAt ??= uploadedAt ?? DateTime.now();
      _breakdownSizes
        ..clear()
        ..addAll(orderedSizes);
      _sizeLater = sizeLater;
      for (final colour in result.colours.map(canonicalColour)) {
        if (!_breakdownColours.contains(colour)) _breakdownColours.add(colour);
      }
      _fieldErrors
        ..remove('size')
        ..remove('colour');
      _resetAddPoSectionKey();
      if (purchaseOrders.isNotEmpty) _addPoSection(purchaseOrders);
    });

    final poCount = purchaseOrders.length;
    final missingShipDate = purchaseOrders.any((po) => po.shipDate.isEmpty);
    _toast(
      'Extracted $poCount PO${poCount == 1 ? '' : 's'}, '
      '${result.sizes.length} sizes, ${result.colours.length} colours'
      '${missingShipDate ? ' — ship date not found for some POs' : ''}. '
      'Please review before saving.',
    );
  }

  /// Every worksheet of an .xlsx/.xlsm as CSV text, one "### Sheet" block
  /// each, with trailing empty cells and empty rows dropped to keep the
  /// prompt small.
  String _excelToCsv(Uint8List bytes) {
    final book = xl.Excel.decodeBytes(bytes);
    final out = StringBuffer();
    for (final sheet in book.tables.entries) {
      out.writeln('### Sheet: ${sheet.key}');
      for (final row in sheet.value.rows) {
        final cells = row.map((cell) => _csvCell(cell?.value)).toList();
        while (cells.isNotEmpty && cells.last.isEmpty) {
          cells.removeLast();
        }
        if (cells.isNotEmpty) out.writeln(cells.join(','));
      }
    }
    return out.toString();
  }

  String _csvCell(xl.CellValue? value) {
    final text = switch (value) {
      null => '',
      xl.DoubleCellValue(:final value) when value == value.roundToDouble() =>
        value.toInt().toString(),
      xl.DateCellValue() => value.toString().substring(0, 10),
      xl.DateTimeCellValue(:final year, :final month, :final day) =>
        '$year-${'$month'.padLeft(2, '0')}-${'$day'.padLeft(2, '0')}',
      _ => value.toString(),
    }.trim();
    return text.contains(RegExp(r'[",\n\r]'))
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }

  /// Deletes an already-saved PO on the server when its card is removed
  /// while editing an order — the save path only creates and patches, so
  /// leaving the card out would otherwise keep the stored PO alive.
  Future<bool> _deleteSavedPoOrderBook(int poId) async {
    if (!await ensurePermission(context, PermissionCodes.obDeletePo)) {
      return false;
    }
    try {
      await _fetchApi.deletePoOrderBook(poId);
      _existingPurchaseOrders = _existingPurchaseOrders
          .where((po) => po.id != poId)
          .toList();
      return true;
    } on PoOrderBookApiException catch (e) {
      _toast('Failed to delete PO: ${e.message}');
      return false;
    } catch (_) {
      _toast('Failed to delete PO');
      return false;
    }
  }

  Widget _buildPoBreakdownBar(bool isStacked) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    // Laptop uses the same shorter field height as the top form.
    final double fieldHeight = isLaptop ? 34 : 50;
    const fieldBg = AppColors.inputSectionBg;
    final hintStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF9F9F9F),
    );
    final laptopLabelStyle = AppTextStyles.fieldLabel.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final laptopValueStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w400,
    );
    final departmentField = _LabeledFilterDropdown(
      label: 'Department',
      hintText: _selectedBuyerId == null
          ? 'Select a buyer first'
          : _buyerDepartments.isEmpty
          ? 'No departments set for this buyer'
          : 'Select a department',
      value: _breakdownDepartment,
      options: _buyerDepartments,
      onChanged: (value) => setState(() {
        _breakdownDepartment = value;
        // Product Category lists the new department's own categories, so
        // whatever was picked under the previous one no longer applies.
        _breakdownProductCategory = null;
        _pruneSizesForSizeType();
      }),
      backgroundColor: fieldBg,
      height: fieldHeight,
      hintStyle: hintStyle,
      labelStyle: isLaptop ? laptopLabelStyle : null,
      valueStyle: isLaptop ? laptopValueStyle : null,
      labelGap: isLaptop ? 6 : 8,
      padding: isLaptop
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
          : null,
      iconSize: isLaptop ? 8 : null,
      optionStyle: isLaptop ? laptopValueStyle : null,
      optionHeight: isLaptop ? 34 : null,
      isRequired: true,
      errorText: _errorFor('department'),
      searchable: true,
    );
    // Sits right after Department and is driven by it: the categories the
    // selected department's Size List rows are filed under.
    final productCategoryField = _LabeledFilterDropdown(
      label: 'Product Category',
      hintText: _breakdownDepartment == null
          ? 'Select a department first'
          : _productCategoryOptions.isEmpty
          ? 'No categories set for this department'
          : 'Select a product category',
      value: _breakdownProductCategory,
      options: _productCategoryOptions,
      onChanged: (value) => setState(() {
        _breakdownProductCategory = value;
        _pruneSizesForSizeType();
      }),
      backgroundColor: fieldBg,
      height: fieldHeight,
      hintStyle: hintStyle,
      labelStyle: isLaptop ? laptopLabelStyle : null,
      valueStyle: isLaptop ? laptopValueStyle : null,
      labelGap: isLaptop ? 6 : 8,
      padding: isLaptop
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
          : null,
      iconSize: isLaptop ? 8 : null,
      optionStyle: isLaptop ? laptopValueStyle : null,
      optionHeight: isLaptop ? 34 : null,
      isRequired: true,
      errorText: _errorFor('productCategory'),
      searchable: true,
    );
    final sizeField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: isLaptop ? 6 : 8),
          child: Row(
            children: [
              SelectableOverflowText(
                'Size',
                style: isLaptop ? laptopLabelStyle : AppTextStyles.fieldLabel,
              ),
              Text(
                ' *',
                style: (isLaptop ? laptopLabelStyle : AppTextStyles.fieldLabel)
                    .copyWith(color: Colors.red),
              ),
            ],
          ),
        ),
        Builder(
          builder: (fieldContext) => FilterDropdownWidget(
            label: _sizeLater
                ? 'Add size later'
                : _breakdownSizes.isEmpty
                ? 'Select size'
                : _breakdownSizes.join(', '),
            options: const [],
            onTap: () => _showSizeSelector(fieldContext),
            selectableLabel: true,
            width: double.infinity,
            backgroundColor: fieldBg,
            height: fieldHeight,
            padding: isLaptop
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 13.5),
            borderColor: _errorFor('size') != null
                ? Colors.red
                : AppColors.dropdownBorder,
            labelStyle: _breakdownSizes.isEmpty && !_sizeLater
                ? hintStyle
                : (isLaptop ? laptopValueStyle : null),
            trailingIconSize: isLaptop ? 8 : 12,
          ),
        ),
        if (_errorFor('size') != null) ...[
          const SizedBox(height: 4),
          Text(
            _errorFor('size')!,
            style: const TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
    // The typed colour is added on Enter (see _addBreakdownColour) and the
    // field is cleared — the running list of added colours then lives in
    // the "SEE COLOR" popup below, not as chips outside the field, and
    // that same list drives how many colour rows open in the Add PO table.
    final colorField = LabeledTextField(
      label: 'Color',
      hintText: 'Enter color name and press enter',
      controller: _breakdownColorController,
      focusNode: _breakdownColorFocusNode,
      height: fieldHeight,
      backgroundColor: fieldBg,
      hintStyle: hintStyle,
      onSubmitted: (_) => _addBreakdownColour(),

      contentPadding: isLaptop
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
          : null,

      suffixPadding: EdgeInsets.only(right: isLaptop ? 6 : 12),

      suffix: SeeColorButton(
        compact: isLaptop,
        colors: _breakdownColours,
        onDelete: _removeBreakdownColourAt,
        confirmDelete: true,
        onRename: _renameBreakdownColour,
      ),

      labelStyle: isLaptop ? laptopLabelStyle : null,
      labelGap: isLaptop ? 6 : 8,
      textStyle: isLaptop ? laptopValueStyle : null,
      isRequired: true,
      errorText: _errorFor('colour'),
    );
    final actions = Wrap(
      spacing: isLaptop ? 8 : 12,
      runSpacing: isLaptop ? 8 : 12,
      children: [
        PrimaryButton(
          label: 'Add PO Breakdown',
          icon: Icons.add,
          iconSize: isLaptop ? 14 : 18,
          fontSize: isLaptop ? 11 : null,

          // SAME AS INPUT
          height: isLaptop ? fieldHeight : null,

          borderRadius: isLaptop ? 4 : 8,
          padding: isLaptop
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          fontWeight: FontWeight.w500,
          onPressed: _onAddPoBreakdownPressed,
        ),

        PrimaryButton(
          label: _autoExtracting ? 'Extracting...' : 'Auto Extract',
          iconWidget: Image.asset(
            'assets/icons/file.png',
            width: isLaptop ? 12 : 16,
            height: isLaptop ? 12 : 16,
            color: Colors.white,
          ),
          fontSize: isLaptop ? 11 : null,

          // SAME AS INPUT
          height: isLaptop ? fieldHeight : null,

          borderRadius: isLaptop ? 4 : 8,
          padding: isLaptop
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          backgroundColor: AppColors.primary,
          fontWeight: FontWeight.w500,
          onPressed: _autoExtracting ? null : _autoExtract,
        ),
      ],
    );
    return Container(
      padding: EdgeInsets.all(isLaptop ? 10 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: const Border(
          top: BorderSide(color: AppColors.border),
          right: BorderSide(color: AppColors.border),
          left: BorderSide(color: AppColors.border),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: isStacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                departmentField,
                const SizedBox(height: 16),
                productCategoryField,
                const SizedBox(height: 16),
                sizeField,
                const SizedBox(height: 16),
                colorField,
                const SizedBox(height: 16),
                actions,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: departmentField),
                SizedBox(width: isLaptop ? 8 : 16),
                Expanded(child: productCategoryField),
                SizedBox(width: isLaptop ? 8 : 16),
                Expanded(child: sizeField),
                SizedBox(width: isLaptop ? 8 : 16),
                Expanded(child: colorField),
                SizedBox(width: isLaptop ? 8 : 16),
                Padding(
                  // Laptop: label (~16) + gap (6) + 34px control height.
                  // Desktop keeps the original 28px top gap.
                  padding: EdgeInsets.only(top: isLaptop ? 18 : 28),
                  child: actions,
                ),
              ],
            ),
    );
  }
}

/// A [FilterDropdownWidget] with a form-field label above it, e.g. "Buyer
/// Name" — pairs the app's existing dropdown chrome with the label-above
/// pattern the rest of this form uses.
class _LabeledFilterDropdown extends StatelessWidget {
  final String label;
  final String hintText;
  final String? value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final Color? backgroundColor;
  final double? height;
  final TextStyle? hintStyle;
  final bool isRequired;
  final String? errorText;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final double labelGap;
  final EdgeInsetsGeometry? padding;
  final double? iconSize;
  final TextStyle? optionStyle;
  final double? optionHeight;

  /// Opens the dropdown as the searchable menu (a search box above a short,
  /// scrolling option list) instead of a plain menu as tall as the option
  /// count — the Order Projection behaviour, for lists like Buyer Name.
  final bool searchable;
  const _LabeledFilterDropdown({
    required this.label,
    required this.hintText,
    required this.value,
    required this.options,
    required this.onChanged,
    this.backgroundColor,
    this.height,
    this.hintStyle,
    this.isRequired = false,
    this.errorText,
    this.labelStyle,
    this.valueStyle,
    this.labelGap = 8,
    this.padding,
    this.iconSize,
    this.optionStyle,
    this.optionHeight,
    this.searchable = false,
  });
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: labelGap),
          child: Row(
            children: [
              Flexible(
                child: SelectableOverflowText(
                  label,
                  style: labelStyle ?? AppTextStyles.fieldLabel,
                ),
              ),
              if (isRequired)
                Text(
                  ' *',
                  style: (labelStyle ?? AppTextStyles.fieldLabel).copyWith(
                    color: Colors.red,
                  ),
                ),
            ],
          ),
        ),
        FilterDropdownWidget(
          label: value ?? hintText,
          selectableLabel: true,
          options: options,
          onSelected: onChanged,
          width: double.infinity,
          height: height ?? 50,
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 10, vertical: 13.5),
          backgroundColor: backgroundColor ?? AppColors.dropdownBg,
          borderColor: errorText != null
              ? Colors.red
              : AppColors.dropdownBorder,
          labelStyle: value == null ? hintStyle : valueStyle,
          trailingIconSize: iconSize ?? 12,
          optionStyle: optionStyle,
          optionHeight: optionHeight,
          searchable: searchable,
          fitMenuToOptions: searchable,
        ),
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: const TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

/// Auto Extract's progress for its popup: a 0–1 [value] and the current
/// step's [label]. [set] jumps to a step; [easeTowards] keeps creeping
/// closer to a target while the server works, since its single answer
/// gives no progress of its own.
class _AutoExtractProgress extends ChangeNotifier {
  double value = 0;
  String label = 'Starting...';

  /// The file being worked on, shown above the bar.
  String file = '';
  Timer? _timer;

  void stop() => _timer?.cancel();

  void set(double to, String step) {
    stop();
    value = to;
    label = step;
    notifyListeners();
  }

  void easeTowards(double target) {
    stop();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      // Closes 3% of the remaining gap per tick: quick at first, then
      // slower, so it never reaches the target before the answer does.
      value += (target - value) * 0.03;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

/// A picked file Auto Extract can't send (unreadable Excel, too large).
class _AutoExtractFileError implements Exception {
  const _AutoExtractFileError(this.message);

  final String message;
}
