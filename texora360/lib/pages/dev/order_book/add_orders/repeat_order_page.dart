import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../calculations/cost_sheet_calculation.dart';
import '../../../../data/size_groups.dart';
import '../../../../model/buyer/buyer.dart';
import '../../../../model/cost_sheet/cost_sheet_model.dart';
import '../../../../model/company/factory_model.dart';
import '../../../../widgets/factory_approval_warning.dart';
import '../../../../model/order_book/order_book_model.dart';
import '../../../../model/order_book/po_auto_extract_model.dart';
import '../../../../model/po_order_book/po_order_book_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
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

/// Route `extra` payload for `/dev/order-book/repeat-order`, distinguishing
/// [RepeatOrderPage]'s two entry points — see [RepeatOrderPage.orderId] vs
/// [RepeatOrderPage.sourceOrderId].
class RepeatOrderRouteArgs {
  final int? orderId;
  final int? sourceOrderId;

  const RepeatOrderRouteArgs({this.orderId, this.sourceOrderId});
}

/// The "Repeat Order" form: same shape as [AddPoPage] — an "Order ID"
/// picker plus the buyer/style/factory/costing fields in a single row,
/// ending with the "Style Image" upload field on the far right.
class RepeatOrderPage extends StatefulWidget {
  /// A status-25 (Repeat Order) draft being edited in place — reopened from
  /// the Draft List's "Edit" action. Pre-fills every field (including
  /// colour) and PATCHes that same order-book row on submit.
  final int? orderId;

  /// The order being repeated — passed from the Order Book list's "Repeat
  /// Order" action. Pre-fills fields the same way selecting it from the
  /// "Order ID" dropdown would, but submitting always creates a new
  /// order-book row rather than editing this one.
  final int? sourceOrderId;

  const RepeatOrderPage({super.key, this.orderId, this.sourceOrderId});

  @override
  State<RepeatOrderPage> createState() => _RepeatOrderPageState();
}

class _RepeatOrderPageState extends State<RepeatOrderPage> {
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

  String? _orderId;
  String? _brand;
  // The picked brand's row id (BuyerSummary.brandOptions), sent with the
  // name. Taken from the order being repeated until another brand is picked.
  int? _brandId;
  String? _allocatedFactory;
  String? _breakdownDepartment;
  String? _breakdownProductCategory;
  // A style can be booked in multiple sizes (OrderBook.size is a jsonb
  // array — backend2/models/orderbook.go), so selecting a size adds it to
  // this list rather than replacing a single value; see _addBreakdownSize.
  final List<String> _breakdownSizes = [];
  // Same for colours — the typed value is added on Enter (see
  // _addBreakdownColour) and the running list lives in the "SEE COLOR"
  // popup, not the text field itself.
  final List<String> _breakdownColours = [];
  String _fobCurrency = 'USD';
  String _cmCurrency = 'USD';
  List<ImageProvider?> _styleImageThumbnails = [];
  List<String> _styleImages = [];
  List<String> _styleImageThumbnailUrls = [];

  /// True while a style image upload is in flight - the field's title
  /// shows "Uploading..." and further picks are ignored until it lands.
  bool _uploadingStyleImage = false;

  /// Set by dispose() when it had to leave the client open for an upload
  /// still in flight; _pickAndUploadStyleImage closes it on the way out.
  bool _closeApiAfterUpload = false;

  // Order ID options are real order-book rows created via "New Order" ->
  // "Add Now" (status [orderCreatedStatus]) — draft orders (any of
  // [orderBookDraftStatuses]) aren't repeatable yet, so they're filtered
  // out.
  List<String> _orderIdOptions = [];
  bool _loadingOrderIds = true;

  // The buyerId behind the selected Order ID — OrderBook.buyerId is
  // required by the server, and this form has no buyer picker of its own,
  // so it's carried over from whichever order was picked to repeat.
  int? _selectedBuyerId;
  // The picked order's buyer name, shown in the read-only "Buyer Name"
  // field beside "Order ID" — filled together with _selectedBuyerId.
  String? _selectedBuyerName;
  bool _isSubmitting = false;
  int? _editingOrderId;

  /// The order's version as loaded for editing; sent with the update so a
  /// change someone else saved meanwhile is detected, not overwritten.
  int? _editingOrderVersion;

  // Buyer summaries are only fetched to look up the selected order's buyer
  // -> shipping destinations (BuyerSummary.shippingDestinations) for the
  // Add PO table's Destination dropdown — same source new_order_page.dart
  // uses, just looked up by id instead of picked directly on this page.
  List<BuyerSummary> _buyers = [];
  List<String> _buyerDestinations = [];
  // The buyer's Size List rows — the picked department's rows supply the
  // Product Category dropdown's options (same as new_order_page.dart).
  List<BuyerSizeList> _buyerSizeList = const [];

  List<String> get _productCategoryOptions {
    final seen = <String>{};
    return [
      for (final row in _buyerSizeList)
        if (row.department == _breakdownDepartment &&
            row.productCategory.isNotEmpty &&
            seen.add(row.productCategory))
          row.productCategory,
    ];
  }

  // "Add size later" (OrderBook.sizeLater): booked with PO + colour-wise
  // Order Qty only, the size breakdown filled in later. Same as
  // new_order_page.dart.
  bool _sizeLater = false;

  // Auto Extract (same as new_order_page.dart): set once a PO sheet read by
  // AI has filled the form, and saved as OrderBook.aiExtracted /
  // aiExtractedAt — the server records the logged-in user who ran it.
  bool _aiExtracted = false;
  // When the user uploaded the PO sheet(s) for the first Auto Extract.
  DateTime? _aiExtractedAt;
  bool _autoExtracting = false;

  /// The buyer of the order being repeated — this page has no buyer picker
  /// of its own. Auto Extract checks PO sheets against it.
  BuyerSummary? get _selectedBuyer {
    final id = _selectedBuyerId;
    if (id == null) return null;
    for (final buyer in _buyers) {
      if (buyer.id == id) return buyer;
    }
    return null;
  }

  /// True when the order's buyer may not be booked against (not Active, or
  /// its setup is incomplete): saving is disabled and a banner explains
  /// why, since the backend would refuse it (422 buyer_not_selectable).
  bool get _buyerNotBookable {
    final buyer = _selectedBuyer;
    return buyer != null && !buyer.selectable;
  }

  int _currencyRequest = 0;

  /// Defaults FOB and CM to [buyerId]'s first currency (USD when it has
  /// none), as on New Order.
  Future<void> _applyBuyerCurrencyDefault(int buyerId) async {
    final request = ++_currencyRequest;
    try {
      final ctx = await _fetchApi.fetchOrderContext(buyerId);
      if (!mounted || request != _currencyRequest) return;
      final codes = [
        for (final c in ctx.currencies)
          if (c.currency.trim().isNotEmpty) c.currency.trim().toUpperCase(),
      ];
      setState(() {
        _fobCurrency = codes.isEmpty ? 'USD' : codes.first;
        _cmCurrency = _fobCurrency;
      });
    } catch (_) {
      // Keep the current pick; the backend still checks it.
    }
  }

  static bool _sameOption(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  /// The buyer's Size List rows narrowed to the picked department (and
  /// product category once there is one) — same as new_order_page.dart.
  Iterable<BuyerSizeList> get _matchingSizeListRows => _buyerSizeList.where(
    (row) =>
        (_breakdownDepartment == null ||
            _sameOption(row.department, _breakdownDepartment!)) &&
        (_breakdownProductCategory == null ||
            _sameOption(row.productCategory, _breakdownProductCategory!)),
  );

  static String? _sizeGroupKeyFor(String type) {
    if (sizeGroups.containsKey(type)) return type;
    for (final key in sizeGroups.keys) {
      if (_sameOption(key, type)) return key;
    }
    return null;
  }

  Set<String> get _sizeTypesInScope => {
    for (final row in _matchingSizeListRows)
      for (final type in row.sizeType.split(','))
        if (type.trim().isNotEmpty) type.trim(),
  };

  /// The size sections the popup offers: one per size group of the buyer's
  /// Size List rows for the picked department / category.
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

  List<String> get _sizeOptions =>
      {for (final sizes in _sizeSections.values) ...sizes}.toList();

  /// Drops picked sizes the department / category can't offer, so the field
  /// always matches the popup. The source order's own sizes are kept as they
  /// are when the buyer's Size List has no row for them.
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

  /// Completes once [_loadBuyers] has landed. Both the Order ID picker and
  /// the draft loader resolve their order's buyer out of [_buyers] for the
  /// Add PO table's Destination dropdown, so they wait on this first —
  /// without it they race that fetch, find no buyer, and leave the
  /// destinations empty.
  late final Future<void> _buyersLoaded;

  // Factory is a real lookup against backend2's /factories table (GET
  // /factories) — the dropdown offers each factory's short name
  // (Factory.shortName, backend2/models/factory.go), not a mock list.
  List<Factory> _factories = [];
  bool _loadingFactories = true;

  // One key per open "Add PO" table: none are shown when the page opens, the
  // first is added when "Add PO Breakdown" is first clicked, and every later
  // click appends another so several blank tables can be open at once. Each
  // key serves two ends: as its AddPoSection's `key:` (a fresh GlobalKey
  // forces Flutter to discard the old State and build a new one whenever
  // sizes/colours change), and as the handle _submitOrder uses to pull
  // AddPoSectionState.buildPoOrderBooks() out of it once the OrderBook these
  // PO tables belong to has been created.
  final List<GlobalKey<AddPoSectionState>> _addPoSectionKeys = [];

  /// The PO cards each Add PO table opens with, index-aligned with
  /// [_addPoSectionKeys]: the repeated order's own POs (as unsaved copies)
  /// for the table opened by [_onOrderIdSelected], empty for one added via
  /// "Add PO Breakdown".
  final List<List<PoOrderBook>> _addPoSectionInitialPos = [];

  /// Index-aligned with [_addPoSectionKeys]: whether that table was opened
  /// by Auto Extract, whose POs then show only their own sizes
  /// (AddPoSection.sizesPerPo).
  final List<bool> _addPoSectionFromAi = [];

  /// The repeated order's cost sheet as loaded by [_onOrderIdSelected] —
  /// copied onto the new order on "Add Now" (see [_copySourceCostSheet]).
  /// Null when that order has no cost sheet or it couldn't be loaded.
  OrderCostSheet? _sourceCostSheet;

  /// Why [_sourceCostSheet] is null, when the reason is a failed read rather
  /// than the repeated order simply having no cost sheet. Reported on "Add
  /// Now" so a cost sheet that should have been copied and wasn't says so,
  /// instead of the copy silently not happening.
  String? _sourceCostSheetError;

  // Filled by _validateForm() on submit: a key means that field is empty, and
  // its error shows under the field (red border) until the next attempt.
  final Map<String, String> _fieldErrors = {};

  /// How many item lines the last [_copySourceCostSheet] wrote onto the new
  /// order — reported in the "Order added" toast so a copy that worked is
  /// visible, and its absence tells the user none happened.
  int _copiedCostSheetLines = 0;

  bool get _showAddPo => _addPoSectionKeys.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _editingOrderId = widget.orderId;
    _loadOrderIds();
    _buyersLoaded = _loadBuyers();
    _loadFactories();
    if (_editingOrderId != null) {
      _loadOrderForEditing();
    } else if (widget.sourceOrderId != null) {
      _onOrderIdSelected(widget.sourceOrderId!.toString());
    }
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

  Future<void> _loadOrderIds() async {
    try {
      final orders = await _fetchApi.fetchOrderBookSummaries();
      if (!mounted) return;
      setState(() {
        _orderIdOptions = orders
            .where((o) => o.status == orderCreatedStatus)
            .map((o) => o.id.toString())
            .toList();
        _loadingOrderIds = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingOrderIds = false);
      _toast('Failed to load order IDs');
    }
  }

  Future<void> _loadBuyers() async {
    try {
      final buyers = await _fetchApi.fetchSummaries();
      if (!mounted) return;
      setState(() => _buyers = buyers);
    } catch (_) {
      // Silent — only needed for the Add PO table's Destination dropdown,
      // which just falls back to an empty list on failure.
    }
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

  @override
  void dispose() {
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

  /// Loads a Repeat Order draft ([repeatOrderDraftStatus]) being edited from
  /// the Draft List and pre-fills every field, including colour — unlike
  /// [_onOrderIdSelected], which deliberately drops colour when repeating
  /// an already-created order, editing a draft restores it as-is.
  Future<void> _loadOrderForEditing() async {
    try {
      await _buyersLoaded;
      final order = await _fetchApi.fetchOrderBook(_editingOrderId!);
      _editingOrderVersion = order.meta.version;
      if (!mounted) return;
      setState(() {
        _orderId = order.id.toString();
        _selectedBuyerId = order.buyerId == 0 ? null : order.buyerId;
        _selectedBuyerName = order.buyerName.isEmpty ? null : order.buyerName;
        final buyer = _buyers.firstWhere(
          (b) => b.id == order.buyerId,
          orElse: () => const BuyerSummary(id: 0),
        );
        _buyerDestinations = buyer.shippingDestinations;
        _buyerSizeList = buyer.sizeList;
        _brand = order.brand.isEmpty ? null : order.brand;
        _brandId = order.brandId;
        _styleNumberController.text = order.styleNum;
        _allocatedFactory = order.factory.isEmpty ? null : order.factory;
        _plannedLineController.text = order.planedLine > 0
            ? order.planedLine.toString()
            : '1';
        _fobController.text = order.fob == 0 ? '' : order.fob.toString();
        _fobCurrency = order.fobCurrency;
        _cmCurrency = order.cmCurrency;
        _smvController.text = order.smv == 0 ? '' : order.smv.toString();
        _cmController.text = order.cm == 0 ? '' : order.cm.toString();
        _breakdownDepartment = order.department.isEmpty
            ? null
            : order.department;
        _breakdownProductCategory = order.productCategory.isEmpty
            ? null
            : order.productCategory;
        _breakdownSizes
          ..clear()
          ..addAll(order.size);
        _sizeLater = order.sizeLater;
        _breakdownColours
          ..clear()
          ..addAll(order.colour);
        _breakdownColorController.clear();
        _styleImages = order.styleImages;
        _styleImageThumbnailUrls = order.styleImageThumbnails;
        _styleImageThumbnails = order.styleImageThumbnails
            .map<ImageProvider?>((url) => NetworkImage(url))
            .toList();
        _resetAddPoSectionKey();
      });
    } on OrderBookApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Failed to load draft');
    }
  }

  /// Selecting an "Order ID" pulls that order's saved fields in via GET
  /// /orderbook/:id and pre-fills the rest of the form with them (brand,
  /// style number, factory, planned line, FOB, SMV, CM, department, size,
  /// colour and style images) so the user is "repeating" that order rather
  /// than starting from a blank form.
  Future<void> _onOrderIdSelected(String id) async {
    setState(() {
      _orderId = id;
      _sourceCostSheet = null;
      _sourceCostSheetError = null;
    });
    final orderBookId = int.tryParse(id);
    if (orderBookId == null) return;

    try {
      await _buyersLoaded;
      final order = await _fetchApi.fetchOrderBook(orderBookId);
      // The source order's cost sheet, when it has one: carried over to the
      // new order on "Add Now" (see [_copySourceCostSheet]) so a repeated
      // order starts with the same costed items. Loading it must not stop
      // the form pre-filling, so a failure leaves nothing to copy — but it
      // is remembered, so "Add Now" can say why nothing was copied.
      OrderCostSheet? sourceCostSheet;
      String? sourceCostSheetError;
      try {
        final loaded = await _fetchApi.fetchOrderCostSheet(orderBookId);
        if (loaded.costSheet != null) sourceCostSheet = loaded;
      } on CostSheetApiException catch (e) {
        sourceCostSheetError = e.message;
      } catch (e) {
        sourceCostSheetError = '$e';
      }
      // A different Order ID was picked while this was loading.
      if (!mounted || _orderId != id) return;
      // Repeat order keeps ONLY Buyer, Style, Brand, SMV and Department from
      // the source order; everything else is entered again by the user.
      setState(() {
        _sourceCostSheet = sourceCostSheet;
        _sourceCostSheetError = sourceCostSheetError;
        _selectedBuyerId = order.buyerId == 0 ? null : order.buyerId;
        _selectedBuyerName = order.buyerName.isEmpty ? null : order.buyerName;
        final buyer = _buyers.firstWhere(
          (b) => b.id == order.buyerId,
          orElse: () => const BuyerSummary(id: 0),
        );
        _buyerDestinations = buyer.shippingDestinations;
        _buyerSizeList = buyer.sizeList;
        _brand = order.brand.isEmpty ? null : order.brand;
        _brandId = order.brandId;
        _styleNumberController.text = order.styleNum;
        _allocatedFactory = null;
        _plannedLineController.text = '1';
        _fobController.clear();
        _smvController.text = order.smv == 0 ? '' : order.smv.toString();
        _cmController.clear();
        _breakdownDepartment = order.department.isEmpty
            ? null
            : order.department;
        _breakdownProductCategory = null;
        _breakdownSizes
          ..clear()
          ..addAll(order.size);
        _sizeLater = order.sizeLater;
        _breakdownColours.clear();
        _breakdownColorController.clear();
        _styleImages = [];
        _styleImageThumbnailUrls = [];
        _styleImageThumbnails = [];
        // The Add PO table only reads sizes/colours/destinations once, in
        // initState — swap in a fresh key so it rebuilds empty.
        _addPoSectionInitialPos.clear();
        _addPoSectionFromAi.clear();
        _resetAddPoSectionKey();
      });
      // FOB/CM are entered again, so their currency defaults to the
      // buyer's first currency, as on New Order.
      if (order.buyerId != 0) {
        _applyBuyerCurrencyDefault(order.buyerId);
      }
    } on OrderBookApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Failed to load order details');
    }
  }

  // ─── Size selector popup (mirrors new_order_page.dart) ────────────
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
    });
    // Re-request focus after the rebuild triggered by setState above,
    // which can otherwise leave the field unfocused after Enter.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _breakdownColorFocusNode.requestFocus();
    });
  }

  void _removeBreakdownColourAt(int index) {
    final name = _breakdownColours[index];
    setState(() => _breakdownColours.removeAt(index));
    // Only the rows of this colour go; everything else the user has typed in
    // the PO tables stays (the tables are not rebuilt).
    for (final key in _addPoSectionKeys) {
      key.currentState?.removeColour(name);
    }
  }

  void _renameBreakdownColour(int index, String newName) {
    final oldName = _breakdownColours[index];
    setState(() => _breakdownColours[index] = newName);
    for (final key in _addPoSectionKeys) {
      key.currentState?.renameColour(oldName, newName);
    }
  }

  /// Opens the image picker and uploads the picked file via
  /// POST /upload/orderbook-style-image (backend2/fileuploader/
  /// orderbook_style_image.go), which converts both the image and its
  /// thumbnail to WebP server-side. The returned URLs are what
  /// OrderBook.styleImages/styleImageThumbnails actually submit — appending
  /// a local preview alone would send an order with no style image at all.
  /// Capped at 2, same as OrderBook itself (backend2/models/orderbook.go).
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
        _styleImages = [..._styleImages, upload.url];
        _styleImageThumbnailUrls = [
          ..._styleImageThumbnailUrls,
          upload.thumbnailUrl,
        ];
      });
    } on OrderBookApiException catch (e) {
      if (mounted) _toast('Failed to upload style image: ${e.message}');
    } catch (_) {
      if (mounted) _toast('Failed to upload style image');
    } finally {
      if (mounted) {
        setState(() => _uploadingStyleImage = false);
      } else {
        _uploadingStyleImage = false;
        if (_closeApiAfterUpload) _fetchApi.close();
      }
    }
  }

  /// Drops one style image slot, keeping the preview list and the two URL
  /// lists in step (an index guard covers a slot whose upload never landed).
  void _removeStyleImage(int index) {
    setState(() {
      _styleImageThumbnails = [..._styleImageThumbnails]..removeAt(index);
      if (index < _styleImages.length) {
        _styleImages = [..._styleImages]..removeAt(index);
      }
      if (index < _styleImageThumbnailUrls.length) {
        _styleImageThumbnailUrls = [..._styleImageThumbnailUrls]
          ..removeAt(index);
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  /// "Save as Draft" — same POST/PATCH /orderbook as "Add Now"/"Update",
  /// but tagged with the Repeat Order draft status code
  /// ([repeatOrderDraftStatus]) instead of the repeat-order code.
  Future<void> _saveDraft() => _submitOrder(repeatOrderDraftStatus);

  bool _validateForm({required bool validateCosting}) {
    final checks = <String, (bool, String)>{
      'orderId': (_selectedBuyerId == null, 'Please select an Order ID'),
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
      'fob': validateCosting ? orderFobCheck(_fobController.text) : (false, ''),
      'smv': validateCosting ? orderSmvCheck(_smvController.text) : (false, ''),
      'cm': validateCosting
          ? orderCmCheck(_cmController.text, _fobController.text)
          : (false, ''),
      'styleImage': (_styleImages.isEmpty, 'Please upload a style image'),
      'productCategory': (
        _breakdownProductCategory == null || _breakdownProductCategory!.isEmpty,
        'Please select a product category',
      ),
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
    final failures = {
      for (final entry in checks.entries)
        if (entry.value.$1) entry.key: entry.value.$2,
    };
    setState(() {
      _fieldErrors
        ..clear()
        ..addAll(failures);
    });
    return failures.isEmpty;
  }

  /// "Add Now"/"Update" — creates (or, when editing a draft, updates) an
  /// order-book row carrying this page's fields, tagged with the
  /// repeat-order status code ([repeatOrderCreatedStatus]) rather than
  /// [orderCreatedStatus], so it's distinguishable from an order created
  /// via "New Order".
  Future<void> _submitOrder([String? status]) async {
    status ??= repeatOrderCreatedStatus;
    final isDraft = status == repeatOrderDraftStatus;
    if (_buyerNotBookable) {
      _toast(
        'Buyer ${_selectedBuyer!.buyerName} must be activated in Buyer master '
        'before an order can be booked for it',
      );
      return;
    }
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
    // Every PO table is validated so all of them paint their errors at once.
    if (_addPoSectionKeys
        .map((key) => key.currentState?.validate() ?? true)
        .toList()
        .contains(false)) {
      _toast('Please fill in all required PO fields');
      return;
    }
    // A Ship Date / PCD before today is asked about, not refused: a PO can
    // be entered late. Drafts aren't asked.
    if (status != repeatOrderDraftStatus &&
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
        // Include whatever's still typed but not yet added via Enter, so
        // the user isn't forced to add it before submitting.
        if (_breakdownColorController.text.trim().isNotEmpty &&
            !_breakdownColours.contains(_breakdownColorController.text.trim()))
          _breakdownColorController.text.trim(),
      ],
      styleImages: _styleImages,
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
        // Only when Auto Extract was used — the server keeps an existing
        // marker regardless, so a normal edit doesn't send it.
        if (_aiExtracted) 'aiExtracted': true,
        if (_aiExtracted && _aiExtractedAt != null)
          'aiExtractedAt': _aiExtractedAt!.toUtc().toIso8601String(),
      };
      final savedOrder = _editingOrderId == null
          ? await _fetchApi.createOrderBook(order)
          : await _fetchApi.patchOrderBook(
              _editingOrderId!,
              orderChanges,
              version: _editingOrderVersion,
            );
      final poWarning = await _submitPoOrderBooks(savedOrder);
      // Only a brand-new repeat order ("Add Now") gets the cost sheet
      // copied — after its POs, since the sheet's qty comes from them.
      _copiedCostSheetLines = 0;
      final costSheetWarning = _editingOrderId == null && !isDraft
          ? await _copySourceCostSheet(savedOrder)
          : null;
      if (!mounted) return;
      // Only auto-leave when there's nothing the user needs to read first
      // — a PO warning/failure toast would otherwise get hidden almost
      // instantly by _leavePage() tearing down this page's SnackBars.
      if (poWarning == null && costSheetWarning == null) {
        final copied = _copiedCostSheetLines;
        _toast(
          isDraft
              ? 'Order saved as draft'
              : _editingOrderId == null
              ? copied > 0
                    ? 'Order added — cost sheet copied with $copied item'
                          '${copied == 1 ? '' : 's'}'
                    : 'Order added'
              : 'Order updated',
        );
        _leavePage();
      } else {
        _toast([?poWarning, ?costSheetWarning].join(' — '));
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
        await _fetchApi.createPoOrderBook(po);
        savedCount++;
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

  Future<String?> _copySourceCostSheet(OrderBook order) async {
    final source = _sourceCostSheet;
    final sheet = source?.costSheet;
    if (source == null || sheet == null) {
      // The repeated order's cost sheet could not be read, so whether it had
      // one is unknown — say so rather than quietly creating an order with no
      // cost sheet when one was expected.
      final error = _sourceCostSheetError;
      if (error != null) {
        return 'Order added, but the repeated order\'s cost sheet could not '
            'be read, so nothing was copied: $error';
      }
      return null;
    }

    // Revision Log lines are the source order's change history, and a
    // "Change Existing Item" one points at a usn of the source sheet, which
    // the new sheet (minting its own usns) does not have — the server
    // rejects it. They are not carried over.
    final lines = [
      for (final line in sheet.items)
        if (!line.inRevisionLog) line,
    ];

    // Line totals are derived from the order's own qty / FOB / planned
    // lines, and a repeat order is booked afresh (its own POs, FOB and
    // planned line) — so they come from the new order, not the source. Its
    // qty lives in the POs just saved against it, which the cost-sheet
    // endpoint returns; falling back to the source's figures keeps the copy
    // going if that read fails.
    var orderQty = source.orderQty;
    try {
      orderQty = (await _fetchApi.fetchOrderCostSheet(order.id)).orderQty;
    } catch (_) {
      // Keep the source's qty.
    }
    final calc = CostSheetCalculation(
      orderQty: orderQty,
      fob: order.latestFob,
      plannedLines: order.planedLine,
      items: lines,
      breakdown: const [],
    );

    try {
      final saved = await _fetchApi.saveOrderCostSheet(
        order.id,
        status: costSheetCreatedStatus,
        season: sheet.season,
        payTeam: sheet.payTeam,
        label: sheet.label,
        pack: sheet.pack,
        summary: sheet.financials,
        itemSets: [
          for (final row in sheet.itemSets)
            {
              'department': row.department,
              'productType': row.productType,
              'itemName': row.itemName,
              'setSMV': row.smv,
              'setMC': row.mcPerLine,
              'helperPerLine': row.helperPerLine,
              'targetPercent': row.efficiencyPct,
              'target': row.target,
              'reqDays': row.reqDays,
              'epm': row.epm,
              'totalCm': row.totalCm,
              'revenuePerMc': row.revenuePerMc,
              'revision': row.revision,
              if (row.extra.isNotEmpty) 'extra': row.extra,
            },
        ],
        items: [
          for (final line in lines)
            {
              'category': line.category,
              'itemName': line.itemName,
              'itemType': line.itemType,
              'description': line.description,
              'source': line.source,
              'gsm': line.gsm,
              'um': line.um,
              'yy': line.consumption,
              'wastage': line.wastagePct,
              'price': line.price,
              'total': calc.requiredQty(line),
              'cost': calc.value(line),
              'perPcsValue': calc.perPiece(line),
              'yarnCount': line.yarnCount,
              'loopLength': line.loopLength,
              'gauge': line.gauge,
              'shrinkageLength': line.shrinkageLength,
              'shrinkageWidth': line.shrinkageWidth,
              'finishType': line.finishType,
              'developSupplier': line.developSupplier,
              'itemImage': line.itemImage,
              'extra': line.extra,
              'revision': line.revision,
              'materialsList': line.materialsList,
            },
        ],
      );
      // The sheet the server wrote back, not the rows sent: these lines are
      // the new sheet's own, each with the usn it just minted.
      _copiedCostSheetLines = saved.costSheet?.items.length ?? lines.length;
      return null;
    } catch (e) {
      return 'Order added, but the cost sheet could not be copied: $e';
    }
  }

  void _leavePage() {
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

  @override
  Widget build(BuildContext context) {
    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;
    // Laptop uses the same side-by-side layout as desktop. Only mobile and
    // tablet stack into a Column.
    final isStacked =
        deviceType == DeviceType.mobile || deviceType == DeviceType.tablet;

    return PageLayout(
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
                  // #1854: a factory the buyer doesn't approve (or no longer
                  // does) for the brand is warned about; the order still saves.
                  FactoryApprovalWarning(
                    api: _fetchApi,
                    buyerId: _selectedBuyerId,
                    factory: _allocatedFactory,
                    brand: _brand,
                  ),
                  if (_buyerNotBookable) ...[
                    SizedBox(height: isLaptop ? 8 : 20),
                    // BuyerNotBookableBanner(
                    //   buyerName: _selectedBuyer!.buyerName,
                    //   statusLabel: _selectedBuyer!.statusLabel,
                    // ),
                  ],
                  SizedBox(height: isLaptop ? 8 : 20),
                  _buildPoBreakdownBar(isStacked),
                  // One AddPoSection per "Add PO Breakdown" click. Each only
                  // reads sizes/colours/destinations once, in initState — they
                  // don't live-sync if those change later, so every mutator
                  // above (including selecting a new Order ID) swaps in fresh
                  // keys, which forces Flutter to rebuild the tables from
                  // scratch instead of leaving stale ones in place. The keys
                  // double as the handles _submitOrder uses to pull the
                  // entered PO rows out of each table once saved.
                  for (var i = 0; i < _addPoSectionKeys.length; i++) ...[
                    const SizedBox(height: 24),
                    AddPoSection(
                      key: _addPoSectionKeys[i],
                      sizes: List.of(_breakdownSizes),
                      sizeLater: _sizeLater,
                      colours: List.of(_breakdownColours),
                      destinations: List.of(_buyerDestinations),
                      initialPurchaseOrders: _addPoSectionInitialPos[i],
                      // Auto Extract POs show only their own sizes.
                      sizesPerPo:
                          i < _addPoSectionFromAi.length &&
                          _addPoSectionFromAi[i],
                      onPickFile: _pickAndUploadPoFile,
                      onDeleteSection: () =>
                          _removeAddPoSection(_addPoSectionKeys[i]),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Center(
                    child: SaveDraftAndAddNowButtons(
                      onSaveDraft: _isSubmitting || _buyerNotBookable
                          ? null
                          : _saveDraft,
                      onAddNow: _isSubmitting || _buyerNotBookable
                          ? null
                          : _submitOrder,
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
    final pageLabel = isEditing ? 'Edit Repeat Order' : 'Repeat Order';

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
                    onTap: () => context.go('/dev/order-book'),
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
                onSaveDraft: _isSubmitting || _buyerNotBookable
                    ? null
                    : _saveDraft,
                onAddNow: _isSubmitting || _buyerNotBookable
                    ? null
                    : _submitOrder,
                primaryLabel: isEditing ? 'Update' : 'Add Now',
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

    // Dropdowns and text inputs on this row share one fixed height/fill so
    // every field from "Order ID" to "CM" lines up. Laptop uses a shorter
    // 38px field; everything else keeps 50px.
    final double fieldHeight = isLaptop ? 38 : 50;
    const fieldBg = AppColors.inputSectionBg;
    final hintStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF9F9F9F),
    );

    // Laptop-only label/value styles. Desktop keeps the widget defaults.
    final laptopLabelStyle = AppTextStyles.fieldLabel.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final laptopValueStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w400,
    );

    // Shared laptop overrides for the dropdowns on this row.
    const laptopDropdownPadding = EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 8,
    );

    // Dropdown fields intentionally omit a fixed `width` here: the desktop
    // Row below sizes them via Expanded/SizedBox regardless, and leaving
    // width unset lets them stretch full-width like the text fields when
    // stacked into a Column on mobile/tablet.
    final fields = [
      _LabeledFilterDropdown(
        label: 'Order ID',
        hintText: _loadingOrderIds ? 'Loading...' : 'Select & enter ID',
        value: _orderId,
        options: _orderIdOptions,
        onChanged: _onOrderIdSelected,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        searchable: true,
        isRequired: true,
        errorText: _fieldErrors['orderId'],
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop ? laptopDropdownPadding : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
      ),
      _LabeledFilterDropdown(
        label: 'Buyer Name',
        hintText: 'Select an Order ID first',
        value: _selectedBuyerName,
        // The buyer comes from the order being repeated and is shown
        // read-only — a repeat order always belongs to that order's buyer,
        // so the dropdown intentionally does not open.
        options: const [],
        onChanged: (_) {},
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop ? laptopDropdownPadding : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
      ),
      _LabeledFilterDropdown(
        label: 'Brand',
        hintText: 'Select a brand',
        value: _brand,
        // Brand is pre-filled from the repeated order and shown read-only
        // here — the dropdown intentionally does not open.
        options: const [],
        onChanged: (v) => setState(() {
          _brand = v;
          _brandId = _selectedBuyer?.brandIdFor(v);
        }),
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop ? laptopDropdownPadding : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
      ),
      LabeledTextField(
        label: 'Style Number',
        isRequired: true,
        errorText: _fieldErrors['styleNumber'],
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
      ),
      _LabeledFilterDropdown(
        label: 'Factory',
        hintText: _loadingFactories ? 'Loading factories...' : 'Select factory',
        value: _allocatedFactory,
        options: _factories.map((f) => f.shortName).toList(),
        onChanged: (v) => setState(() => _allocatedFactory = v),
        isRequired: true,
        errorText: _fieldErrors['factory'],
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop ? laptopDropdownPadding : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
        searchable: true,
      ),
      LabeledTextField(
        label: 'Planned Line',
        isRequired: true,
        errorText: _fieldErrors['plannedLine'],
        hintText: 'Enter planned line',
        controller: _plannedLineController,
        keyboardType: TextInputType.number,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        suffixPadding: EdgeInsets.only(right: isLaptop ? 10 : 16),
        suffix: PlannedLineStepper(
          onIncrement: () => _changePlannedLine(1),
          onDecrement: () => _changePlannedLine(-1),
        ),
      ),
      LabeledTextField(
        label: 'FOB',
        isRequired: true,
        errorText: _fieldErrors['fob'],
        hintText: 'Enter FOB',
        controller: _fobController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInputFormatters,
        height: fieldHeight,
        backgroundColor: fieldBg,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        contentPadding: isLaptop
            ? const EdgeInsets.only(left: 10, right: 0, top: 8, bottom: 8)
            : const EdgeInsets.only(left: 10, right: 0, top: 13, bottom: 13),
        suffixPadding: EdgeInsets.only(right: isLaptop ? 6 : 8),
        // options not passed → CurrencySuffix default = USD / EUR / GBP / BDT
        suffix: CurrencySuffix(
          currency: _fobCurrency,
          onChanged: (v) => setState(() => _fobCurrency = v),
        ),
      ),
      LabeledTextField(
        label: 'SMV',
        isRequired: true,
        errorText: _fieldErrors['smv'],
        hintText: 'Enter SMV',
        controller: _smvController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInputFormatters,
        readOnly: true,
        height: fieldHeight,
        backgroundColor: fieldBg,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        contentPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null,
      ),
      LabeledTextField(
        label: 'CM',
        isRequired: true,
        errorText: _fieldErrors['cm'],
        hintText: 'Enter CM',
        controller: _cmController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInputFormatters,
        height: fieldHeight,
        backgroundColor: fieldBg,
        hintStyle: hintStyle,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        textStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        contentPadding: isLaptop
            ? const EdgeInsets.only(left: 10, right: 0, top: 8, bottom: 8)
            : const EdgeInsets.only(left: 10, right: 0, top: 13, bottom: 13),
        suffixPadding: EdgeInsets.only(right: isLaptop ? 6 : 8),
        // options not passed → CurrencySuffix default = USD / EUR / GBP / BDT
        suffix: CurrencySuffix(
          currency: _cmCurrency,
          onChanged: (v) => setState(() => _cmCurrency = v),
        ),
      ),
    ];

    final styleImageField = StyleImageUploadField(
      title: _uploadingStyleImage ? 'Uploading...' : 'Upload style image',
      uploadAsset: 'assets/icons/uploaded.png',
      thumbnails: _styleImageThumbnails,
      boxSize: isLaptop ? 38 : 50,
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
      errorText: _fieldErrors['styleImage'],
    );

    // Relative widths for the fields after "Order ID" (which is fixed-width,
    // not Fill) — proportional to their design widths, so e.g. "Style
    // Number" stays wider than "SMV" instead of every field splitting the
    // row evenly. FOB/CM get extra room beyond their design width so their
    // "Enter FOB"/"Enter CM" hint text isn't squeezed by the currency chip.
    // Buyer Name first (beside Order ID), then the rest as before.
    const flexes = [160, 142, 165, 163, 122, 240, 150, 230];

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
  // Size and one Colour have been added.
  void _onAddPoBreakdownPressed() {
    if (_breakdownSizes.isEmpty && !_sizeLater) {
      _toast('Please add at least one size');
      return;
    }
    if (_breakdownColours.isEmpty) {
      _toast('Please add at least one color');
      return;
    }
    setState(() => _addPoSection());
  }

  /// Opens one more Add PO table, pre-filled with [purchaseOrders] (an Auto
  /// Extract result, [fromAi] true) or blank. Callers wrap this in setState.
  void _addPoSection([
    List<PoOrderBook> purchaseOrders = const [],
    bool fromAi = false,
  ]) {
    _addPoSectionKeys.add(GlobalKey<AddPoSectionState>());
    _addPoSectionInitialPos.add(purchaseOrders);
    _addPoSectionFromAi.add(fromAi);
  }

  /// Drops a whole Add PO table once its last PO card has been deleted.
  /// With no tables left _showAddPo turns false again, so the page goes back
  /// to the state it had before "Add PO Breakdown" was first clicked.
  void _removeAddPoSection(GlobalKey<AddPoSectionState> key) {
    setState(() {
      final index = _addPoSectionKeys.indexOf(key);
      if (index < 0) return;
      _addPoSectionKeys.removeAt(index);
      _addPoSectionInitialPos.removeAt(index);
      if (index < _addPoSectionFromAi.length) {
        _addPoSectionFromAi.removeAt(index);
      }
    });
  }

  // ─── Auto Extract (same flow as new_order_page.dart) ─────────────

  /// "Auto Extract": picks one or more buyer PO sheets (PDF, Excel, CSV or
  /// image), has the server read each with AI (POST /orderbook/auto-extract,
  /// one file per request), and fills the form from every file that belongs
  /// to the repeated order's buyer — see [_applyAutoExtract]. Files that
  /// fail or belong to another buyer are skipped and listed afterwards.
  /// Nothing is saved; the user reviews the filled form and saves as usual.
  Future<void> _autoExtract() async {
    if (_autoExtracting) return;
    // This page has no buyer picker: the buyer is the picked order's. The
    // file is checked against it, and its shipping destinations are what
    // the Destination column offers, so an order has to be picked first.
    // The buyer shown in the "Buyer Name" field — looked up in the buyer
    // list for its brands, falling back to the picked order's buyer name if
    // that list hasn't loaded, so the check never waits on it.
    final buyer = _selectedBuyer;
    final buyerName = (buyer?.buyerName.isNotEmpty ?? false)
        ? buyer!.buyerName
        : (_selectedBuyerName ?? '');
    final buyerBrands = buyer?.brands ?? const <String>[];
    if (_selectedBuyerId == null || buyerName.isEmpty) {
      setState(() => _fieldErrors['orderId'] = 'Please select an Order ID');
      await _showAutoExtractDialog(
        title: 'Select Order ID first',
        message:
            'Please select the Order ID to repeat before Auto Extract. The PO '
            "file is checked against that order's buyer.",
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
            buyerBrands,
            onStep: (fraction, step) => progress.set(at(fraction), step),
            onWaiting: () => progress.easeTowards(at(0.95)),
          );
          results.add((file.name, result));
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
    _applyAutoExtract(
      PoAutoExtractResult(
        sizes: [for (final r in accepted) ...r.sizes],
        colours: [for (final r in accepted) ...r.colours],
        purchaseOrders: [for (final r in accepted) ...r.purchaseOrders],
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
    String buyerName,
    List<String> buyerBrands, {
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
      buyerBrands: buyerBrands,
      // The server takes the buyer's own brands and destinations from it,
      // and checks the extracted PO numbers for duplicates.
      buyerId: _selectedBuyerId,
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
            ? 'This PO file is ${mismatched.single.$2}, but the order being '
                  'repeated is for "$selectedBuyer".\n\nPick the correct '
                  'Order ID or choose the correct PO file. Nothing was '
                  'filled in.'
            : 'The order being repeated is for "$selectedBuyer". These '
                  'files are for a different buyer and were skipped:\n\n'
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
  /// minus one month, set server-side) and the colour x size quantities —
  /// each item row of the sheet its own colour row, even when two items
  /// share a colour (PoOrderBookMatrixEntry.item).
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
      // Each item row stays its own colour row (colour + item); only an
      // entry repeated for the same row and size is folded into one.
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
      if (purchaseOrders.isNotEmpty) _addPoSection(purchaseOrders, true);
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

  Widget _buildPoBreakdownBar(bool isStacked) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop uses the same shorter field height as the top form.
    final double fieldHeight = isLaptop ? 38 : 50;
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
      hintText: _orderId == null
          ? 'Select an Order ID first'
          : 'Select a department',
      value: _breakdownDepartment,
      // Department is pre-filled from the repeated order and shown read-only
      // here, same as Brand/Factory above — the dropdown intentionally does
      // not open.
      options: const [],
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
      errorText: _fieldErrors['department'],
    );

    // Sits right after Department and, like it, carries the repeated
    // order's own category read-only rather than offering a picker.
    final productCategoryField = _LabeledFilterDropdown(
      label: 'Product Category',
      hintText: _orderId == null
          ? 'Select an Order ID first'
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
      errorText: _fieldErrors['productCategory'],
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
            labelStyle: _breakdownSizes.isEmpty && !_sizeLater
                ? hintStyle
                : (isLaptop ? laptopValueStyle : null),
            borderColor: _fieldErrors['size'] != null
                ? Colors.red
                : AppColors.dropdownBorder,
            trailingIconSize: isLaptop ? 8 : 12,
          ),
        ),
        if (_fieldErrors['size'] != null) ...[
          const SizedBox(height: 4),
          Text(
            _fieldErrors['size']!,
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
      suffixPadding: EdgeInsets.only(right: isLaptop ? 8 : 12),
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
      errorText: _fieldErrors['colour'],
    );

    final actions = Wrap(
      spacing: isLaptop ? 8 : 12,
      runSpacing: isLaptop ? 8 : 12,
      children: [
        PrimaryButton(
          label: 'Add PO Breakdown',
          icon: Icons.add,
          iconSize: isLaptop ? 14 : 18,
          fontSize: isLaptop ? 12 : null,
          height: isLaptop ? 34 : null,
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
          fontSize: isLaptop ? 12 : null,
          height: isLaptop ? 34 : null,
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
                  // Laptop: label (~16) + gap (6) + (38 - 34) / 2 ≈ 24.
                  // Desktop keeps the original 28px top gap.
                  padding: EdgeInsets.only(top: isLaptop ? 24 : 28),
                  child: actions,
                ),
              ],
            ),
    );
  }
}

/// A [FilterDropdownWidget] with a form-field label above it, e.g. "Order
/// ID" — pairs the app's existing dropdown chrome with the label-above
/// pattern the rest of this form uses.
///
/// The optional style/size overrides are only supplied on laptop; when
/// null the original desktop/tablet/mobile look is kept.
class _LabeledFilterDropdown extends StatelessWidget {
  final String label;
  final String hintText;
  final String? value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final Color? backgroundColor;
  final double? height;
  final TextStyle? hintStyle;
  final bool searchable;
  final bool isRequired;
  final String? errorText;

  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final double labelGap;
  final EdgeInsetsGeometry? padding;
  final double? iconSize;
  final TextStyle? optionStyle;
  final double? optionHeight;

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
    this.searchable = false,
    this.labelStyle,
    this.valueStyle,
    this.labelGap = 8,
    this.padding,
    this.iconSize,
    this.optionStyle,
    this.optionHeight,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: labelGap),
          // Keep the label on one line: scale it down instead of wrapping
          // when the column is narrow.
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
          borderColor: errorText != null
              ? Colors.red
              : AppColors.dropdownBorder,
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
          labelStyle: value == null ? hintStyle : valueStyle,
          trailingIconSize: iconSize ?? 12,
          optionStyle: optionStyle,
          optionHeight: optionHeight,
          searchable: searchable,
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
/// gives no progress of its own. Same as new_order_page.dart's.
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
