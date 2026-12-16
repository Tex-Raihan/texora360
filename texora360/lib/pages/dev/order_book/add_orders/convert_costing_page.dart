import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../model/buyer/buyer.dart';
import '../../../../model/company/factory_model.dart';
import '../../../../widgets/factory_approval_warning.dart';
import '../../../../model/order_book/order_book_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../widgets/duplicate_po_check.dart';
import '../../../../services/version_conflict.dart';
import '../../../../widgets/version_conflict_popup.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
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

/// The "Dev to convert costing" form: same shape as [RepeatOrderPage] — a
/// "DN ID" picker pre-fills the buyer/brand/style/factory/breakdown fields
/// from an existing order-book row, but only the ones still awaiting
/// costing ([orderAwaitingCostingStatuses]) are offered. Unlike Repeat
/// Order, the PO table is never copied over — it's always started fresh
/// here, and submitting creates a brand-new order-book row tagged
/// [convertCostingCreatedStatus] rather than reusing the source order's
/// PO rows.
class ConvertCostingPage extends StatefulWidget {
  final int? orderId;

  const ConvertCostingPage({super.key, this.orderId});

  @override
  State<ConvertCostingPage> createState() => _ConvertCostingPageState();
}

class _ConvertCostingPageState extends State<ConvertCostingPage> {
  final _styleNumberController = TextEditingController();
  final _plannedLineController = TextEditingController(text: '1');
  final _breakdownColorController = TextEditingController();
  // Keeps the "Color" field focused after Enter clears it, so the user can
  // keep typing the next colour without having to click back into the box.
  final _breakdownColorFocusNode = FocusNode();

  final _fetchApi = FetchApi();

  String? _dnId;
  String? _brand;
  // The picked brand's row id (BuyerSummary.brandOptions), sent with the
  // name. Taken from the loaded order until another brand is picked.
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
  List<ImageProvider?> _styleImageThumbnails = [];
  List<String> _styleImages = [];
  List<String> _styleImageThumbnailUrls = [];

  /// True while a style image upload is in flight - the field's title
  /// shows "Uploading..." and further picks are ignored until it lands.
  bool _uploadingStyleImage = false;

  /// Set by dispose() when it had to leave the client open for an upload
  /// still in flight; _pickAndUploadStyleImage closes it on the way out.
  bool _closeApiAfterUpload = false;

  // DN ID options are existing order-book rows still awaiting costing —
  // [orderAwaitingCostingStatuses]. An order already converted
  // ([convertCostingCreatedStatus]) or still a draft (any of
  // [orderBookDraftStatuses]) doesn't show up here.
  List<String> _dnIdOptions = [];
  bool _loadingDnIds = true;

  // The buyerId behind the selected DN ID — OrderBook.buyerId is required
  // by the server, and this form has no buyer picker of its own once a DN
  // ID is selected, so it's carried over from whichever order was picked.
  int? _selectedBuyerId;
  String? _buyerName;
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

  /// The buyer of the order being converted, from [_buyers].
  BuyerSummary? get _selectedBuyer {
    final id = _selectedBuyerId;
    if (id == null) return null;
    for (final buyer in _buyers) {
      if (buyer.id == id) return buyer;
    }
    return null;
  }

  /// True when that buyer may not be booked against (not Active, or its
  /// setup is incomplete): saving is disabled and a banner explains why,
  /// since the backend would refuse it (422 buyer_not_selectable).
  bool get _buyerNotBookable {
    final buyer = _selectedBuyer;
    return buyer != null && !buyer.selectable;
  }

  /// The Brand dropdown's choices: the buyer's own brands (what the backend
  /// accepts), plus the order's current brand so it still shows.
  List<String> get _brandOptions {
    final brands = [...?_selectedBuyer?.brands];
    final current = _brand;
    if (current != null &&
        current.isNotEmpty &&
        !brands.any((b) => b.toLowerCase() == current.toLowerCase())) {
      brands.add(current);
    }
    return brands;
  }

  /// Completes once [_loadBuyers] has landed. Both the DN ID picker and the
  /// draft loader resolve their order's buyer out of [_buyers] for the Add
  /// PO table's Destination dropdown, so they wait on this first — without
  /// it they race that fetch, find no buyer, and leave the destinations
  /// empty.
  late final Future<void> _buyersLoaded;

  // Factory is a real lookup against backend2's /factories table (GET
  // /factories) — the dropdown offers each factory's short name
  // (Factory.shortName, backend2/models/factory.go), not a mock list.
  List<Factory> _factories = [];
  bool _loadingFactories = true;

  // One key per open "Add PO" table: the first is added when "Add PO
  // Breakdown" is first clicked, and every later click appends another, so
  // several blank tables can be open at once. None are ever copied over
  // from the source order — each starts fresh here. Each key serves two
  // ends: as its AddPoSection's `key:` (a fresh GlobalKey forces Flutter to
  // discard the old State and build a new one whenever sizes/colours
  // change), and as the handle _submitOrder uses to pull
  // AddPoSectionState.buildPoOrderBooks() out of it once the OrderBook
  // these PO tables belong to has been created.
  final List<GlobalKey<AddPoSectionState>> _addPoSectionKeys = [];

  bool get _showAddPo => _addPoSectionKeys.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _editingOrderId = widget.orderId;
    _loadDnIds();
    _buyersLoaded = _loadBuyers();
    _loadFactories();
    if (_editingOrderId != null) _loadOrderForEditing();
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

  Future<void> _loadDnIds() async {
    try {
      final orders = await _fetchApi.fetchOrderBookSummaries();
      if (!mounted) return;
      setState(() {
        _dnIdOptions = orders
            .where((o) => orderAwaitingCostingStatuses.contains(o.status))
            .map((o) => o.id.toString())
            .toList();
        _loadingDnIds = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingDnIds = false);
      _toast('Failed to load DN IDs');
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

  /// Loads a Dev-to-convert-costing draft ([convertCostingDraftStatus])
  /// being edited from the Draft List and pre-fills every field, same as
  /// [_onDnIdSelected]
  /// but reading [_editingOrderId] directly instead of a picked DN ID.
  Future<void> _loadOrderForEditing() async {
    try {
      await _buyersLoaded;
      final order = await _fetchApi.fetchOrderBook(_editingOrderId!);
      _editingOrderVersion = order.meta.version;
      if (!mounted) return;
      setState(() {
        _dnId = order.id.toString();
        _selectedBuyerId = order.buyerId == 0 ? null : order.buyerId;
        _buyerName = order.buyerName.isEmpty ? null : order.buyerName;
        final buyer = _buyers.firstWhere(
          (b) => b.id == order.buyerId,
          orElse: () => const BuyerSummary(id: 0),
        );
        _buyerDestinations = buyer.shippingDestinations;
        _brand = order.brand.isEmpty ? null : order.brand;
        _brandId = order.brandId;
        _styleNumberController.text = order.styleNum;
        _allocatedFactory = order.factory.isEmpty ? null : order.factory;
        _plannedLineController.text = order.planedLine > 0
            ? order.planedLine.toString()
            : '1';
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

  /// Selecting a "DN ID" pulls that order's saved fields in via GET
  /// /orderbook/:id and pre-fills the rest of the form with them (buyer,
  /// brand, style number, factory, planned line, department, size, colour
  /// and style images) — everything except the PO table, which is never
  /// copied over and always starts fresh here.
  Future<void> _onDnIdSelected(String id) async {
    setState(() => _dnId = id);
    final orderBookId = int.tryParse(id);
    if (orderBookId == null) return;

    try {
      await _buyersLoaded;
      final order = await _fetchApi.fetchOrderBook(orderBookId);
      if (!mounted) return;
      setState(() {
        _selectedBuyerId = order.buyerId == 0 ? null : order.buyerId;
        _buyerName = order.buyerName.isEmpty ? null : order.buyerName;
        final buyer = _buyers.firstWhere(
          (b) => b.id == order.buyerId,
          orElse: () => const BuyerSummary(id: 0),
        );
        _buyerDestinations = buyer.shippingDestinations;
        _brand = order.brand.isEmpty ? null : order.brand;
        _brandId = order.brandId;
        _styleNumberController.text = order.styleNum;
        _allocatedFactory = order.factory.isEmpty ? null : order.factory;
        _plannedLineController.text = order.planedLine > 0
            ? order.planedLine.toString()
            : '1';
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
        _breakdownColorController.clear();
        _styleImages = order.styleImages;
        _styleImageThumbnailUrls = order.styleImageThumbnails;
        _styleImageThumbnails = order.styleImageThumbnails
            .map<ImageProvider?>((url) => NetworkImage(url))
            .toList();
        // The Add PO table only reads sizes/colours/destinations once, in
        // initState — swap in a fresh key so it rebuilds from this order's
        // values instead of leaving a stale/previous table in place. Note
        // this never pre-fills the table's PO rows themselves — those are
        // deliberately left for the user to enter fresh.
        _resetAddPoSectionKey();
      });
    } on OrderBookApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Failed to load order details');
    }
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
            alphaSizes: defaultAlphaSizes,
            numericSizes: defaultNumericSizes,
            initialSelected: _breakdownSizes.toSet(),
            onSave: (selected) {
              final orderedSizes = [
                ...defaultAlphaSizes,
                ...defaultNumericSizes,
              ].where(selected.contains);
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

  void _removeBreakdownSize(String value) {
    setState(() {
      _breakdownSizes.remove(value);
    });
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
    setState(() {
      final removed = _breakdownColours.removeAt(index);
      // Only that colour's rows go; every other PO entry stays.
      for (final key in _addPoSectionKeys) {
        key.currentState?.removeColour(removed);
      }
    });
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
  /// but tagged with the Dev-to-convert-costing draft status code
  /// ([convertCostingDraftStatus]) instead of the convert-costing code.
  Future<void> _saveDraft() => _submitOrder(convertCostingDraftStatus);

  /// "Add Now"/"Update" — creates (or, when editing a draft, updates) an
  /// order-book row carrying this page's fields, tagged with the
  /// convert-costing status code ([convertCostingCreatedStatus]) so it's
  /// distinguishable from the source order it was created from.
  Future<void> _submitOrder([String? status]) async {
    status ??= convertCostingCreatedStatus;
    // A style image upload still in flight would be cancelled by the client
    // close in dispose() once this submit pops the page, so the order would
    // save with no style image. Make the user wait the moment out instead.
    if (_uploadingStyleImage) {
      _toast('Please wait for the style image upload to finish');
      return;
    }
    if (_selectedBuyerId == null) {
      _toast('Please select a DN ID to convert');
      return;
    }
    if (_buyerNotBookable) {
      _toast(
        'Buyer ${_selectedBuyer!.buyerName} must be activated in Buyer master '
        'before an order can be booked for it',
      );
      return;
    }
    if (_styleNumberController.text.trim().isEmpty) {
      _toast('Please enter a style number');
      return;
    }

    final order = OrderBook(
      buyerId: _selectedBuyerId!,
      brand: _brand ?? '',
      brandId: _brandId,
      styleNum: _styleNumberController.text.trim(),
      factory: _allocatedFactory ?? '',
      planedLine: int.tryParse(_plannedLineController.text) ?? 0,
      department: _breakdownDepartment ?? '',
      productCategory: _breakdownProductCategory ?? '',
      status: status,
      size: _breakdownSizes,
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

    final isDraft = status == convertCostingDraftStatus;
    // POs saved with a live order are approved with it, so they need a PO
    // FOB and a full size breakdown (backend2 leaves them Draft otherwise).
    if (!isDraft && _showAddPo) {
      final valid = [
        for (final key in _addPoSectionKeys)
          key.currentState?.validateForApproval() ?? true,
      ].every((ok) => ok);
      if (!valid) {
        _toast('Please fix the highlighted PO fields');
        return;
      }
    }
    // A Ship Date / PCD before today is asked about, not refused: a PO can
    // be entered late. Drafts aren't asked.
    if (!isDraft &&
        _showAddPo &&
        !await confirmPastPoDates(context, _addPoSectionKeys)) {
      return;
    }
    if (!mounted) return;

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
        'department': order.department,
        'productCategory': order.productCategory,
        'status': order.status,
        'size': order.size,
        'colour': order.colour,
        'styleImages': order.styleImages,
        'styleImageThumbnails': order.styleImageThumbnails,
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

  /// Pulls the PO rows entered fresh in the "Add PO" table (if it's open)
  /// out of [_addPoSectionKey]'s AddPoSectionState.buildPoOrderBooks, and
  /// POSTs each one via /po-orderbook now that [order]'s id/buyerId exist
  /// for them to reference — none of these PO rows come from the source
  /// (DN ID) order, they're always entered new here. A single PO failing
  /// to save doesn't abort the ones after it — each is reported on its own
  /// via _toast — so one bad row can't hide the rest silently failing too.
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
                    const SizedBox(height: 16),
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
                  // above (including selecting a new DN ID) swaps in fresh
                  // keys, which forces Flutter to rebuild the tables from
                  // scratch instead of leaving stale ones in place. The keys
                  // double as the handles _submitOrder uses to pull the
                  // entered PO rows out of each table once saved.
                  for (final key in _addPoSectionKeys) ...[
                    const SizedBox(height: 24),
                    AddPoSection(
                      key: key,
                      sizes: List.of(_breakdownSizes),
                      colours: List.of(_breakdownColours),
                      destinations: List.of(_buyerDestinations),
                      onPickFile: _pickAndUploadPoFile,
                      onDeleteSection: () => _removeAddPoSection(key),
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
    final pageLabel = isEditing
        ? 'Edit Dev to convert costing'
        : 'Dev to convert costing';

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
                  Text('Add Order', style: crumbStyle),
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
                crumbs: ['Dashboard', 'Order Book', 'Add Order', pageLabel],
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

    // Laptop uses a shorter field so the top form stays compact. Desktop,
    // tablet and mobile keep the original 50px height.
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

    final fields = [
      _LabeledFilterDropdown(
        label: 'DN ID',
        hintText: _loadingDnIds ? 'Loading...' : 'Select & enter ID',
        value: _dnId,
        options: _dnIdOptions,
        onChanged: _onDnIdSelected,
        backgroundColor: fieldBg,
        height: fieldHeight,
        hintStyle: hintStyle,
        searchable: true,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        valueStyle: isLaptop ? laptopValueStyle : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop ? laptopDropdownPadding : null,
        iconSize: isLaptop ? 8 : null,
        optionStyle: isLaptop ? laptopValueStyle : null,
        optionHeight: isLaptop ? 34 : null,
      ),
      _LabeledFilterDropdown(
        label: 'Buyer',
        hintText: 'Select a DN ID first',
        value: _buyerName,
        options: _buyerName == null ? const [] : [_buyerName!],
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
        options: _brandOptions,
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
        suffixPadding: EdgeInsets.only(right: isLaptop ? 10 : 16),
        suffix: PlannedLineStepper(
          onIncrement: () => _changePlannedLine(1),
          onDecrement: () => _changePlannedLine(-1),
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
    );

    // Relative widths for the fields after "DN ID" (which is fixed-width,
    // not Fill) — proportional to their design widths, so e.g. "Style
    // Number" stays wider than "Planned Line" instead of every field
    // splitting the row evenly.
    const flexes = [150, 142, 165, 163, 122];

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
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: isLaptop ? 120 : 175, child: fields.first),
                for (var i = 1; i < fields.length; i++) ...[
                  const SizedBox(width: 8),
                  Expanded(flex: flexes[i - 1], child: fields[i]),
                ],
                const SizedBox(width: 8),
                Expanded(flex: 330, child: styleImageField),
              ],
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
    if (_breakdownSizes.isEmpty) {
      _toast('Please add at least one size');
      return;
    }
    if (_breakdownColours.isEmpty) {
      _toast('Please add at least one color');
      return;
    }
    setState(() => _addPoSectionKeys.add(GlobalKey<AddPoSectionState>()));
  }

  /// Drops a whole Add PO table once its last PO card has been deleted.
  /// With no tables left _showAddPo turns false again, so the page goes back
  /// to the state it had before "Add PO Breakdown" was first clicked.
  void _removeAddPoSection(GlobalKey<AddPoSectionState> key) {
    setState(() => _addPoSectionKeys.remove(key));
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
      hintText: _dnId == null ? 'Select a DN ID first' : 'Select a department',
      value: _breakdownDepartment,
      // Department is pre-filled from the source (DN ID) order and shown
      // read-only here, same as Buyer above — the dropdown intentionally
      // does not open.
      options: const [],
      onChanged: (value) => setState(() {
        _breakdownDepartment = value;
        // Product Category lists the new department's own categories, so
        // whatever was picked under the previous one no longer applies.
        _breakdownProductCategory = null;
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
    );

    // Sits right after Department and, like it, carries the source order's
    // own category read-only rather than offering a picker.
    final productCategoryField = _LabeledFilterDropdown(
      label: 'Product Category',
      hintText: _dnId == null
          ? 'Select a DN ID first'
          : 'Select a product category',
      value: _breakdownProductCategory,
      options: const [],
      onChanged: (value) => setState(() => _breakdownProductCategory = value),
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
    );

    final sizeField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: isLaptop ? 6 : 8),
          child: SelectableOverflowText(
            'Size',
            style: isLaptop ? laptopLabelStyle : AppTextStyles.fieldLabel,
          ),
        ),
        Builder(
          builder: (fieldContext) => FilterDropdownWidget(
            label: _breakdownSizes.isEmpty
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
            labelStyle: _breakdownSizes.isEmpty
                ? hintStyle
                : (isLaptop ? laptopValueStyle : null),
            trailingIconSize: isLaptop ? 8 : 12,
          ),
        ),
        if (_breakdownSizes.isNotEmpty) ...[
          const SizedBox(height: 8),
          _ChipWrap(values: _breakdownSizes, onRemove: _removeBreakdownSize),
        ],
      ],
    );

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
          label: 'Auto Extract',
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
          onPressed: () => _toast('Auto Extract is not wired up yet'),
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

/// Removable chips for a multi-select list, e.g. the sizes added under the
/// "Size" dropdown.
class _ChipWrap extends StatelessWidget {
  final List<String> values;
  final ValueChanged<String> onRemove;

  const _ChipWrap({required this.values, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final value in values)
          Chip(
            label: Text(value),
            onDeleted: () => onRemove(value),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
      ],
    );
  }
}

/// A [FilterDropdownWidget] with a form-field label above it, e.g. "DN ID"
/// — pairs the app's existing dropdown chrome with the label-above pattern
/// the rest of this form uses.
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
          child: SelectableOverflowText(
            label,
            style: labelStyle ?? AppTextStyles.fieldLabel,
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
          labelStyle: value == null ? hintStyle : valueStyle,
          trailingIconSize: iconSize ?? 12,
          optionStyle: optionStyle,
          optionHeight: optionHeight,
          searchable: searchable,
        ),
      ],
    );
  }
}
