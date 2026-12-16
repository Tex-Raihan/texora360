import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import '../../../../data/mock_order_form_options.dart';
import '../../../../model/client/client.dart';
import '../../../../widgets/buyer_order_context_panel.dart';
import '../../../../widgets/factory_approval_warning.dart';
import '../../../../model/order_book/order_book_model.dart';
import '../../../../model/order_book/order_book_summary_model.dart';
import '../../../../model/po_order_book/po_order_book_model.dart';
import '../../../../model/po_order_book/po_order_book_summary_model.dart';
import '../../../../services/fetchapi.dart';
import '../../../../widgets/duplicate_po_check.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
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

/// The "Add PO" form: an "Order ID" picker (when not pre-selected from an
/// existing order's row action) plus that order's own fields shown as
/// read-only context, ending with the "Style Image" upload field and the
/// PO number/destination/dates/breakdown table ([AddPoSection]).
///
/// Reached three ways:
///  - Row action on an existing order (`orderId` set): adds a new PO to it.
///  - Top-bar "Add PO" button (`orderId`/`editingPo` both null): the user
///    picks the target order from a live dropdown first.
///  - A PO's Edit icon on the Details page (`editingPo` set): preloads that
///    PO into [AddPoSection] so saving PATCHes it instead of creating a new
///    one (AddPoSectionState.buildPoOrderBooks routes on `existingPoId`).
class AddPoPage extends StatefulWidget {
  final int? orderId;
  final PoOrderBookSummary? editingPo;

  const AddPoPage({super.key, this.orderId, this.editingPo});

  @override
  State<AddPoPage> createState() => _AddPoPageState();
}

class _AddPoPageState extends State<AddPoPage> {
  final _fetchApi = FetchApi();

  final _sizeFieldKey = GlobalKey();

  final _breakdownColorController = TextEditingController();
  final List<String> _colours = [];
  String? _breakdownDepartment;
  Set<String> _breakdownSize = {};

  List<ImageProvider?> _styleImageThumbnails = [];
  List<String> _styleImageUrls = [];
  List<String> _styleImageThumbnailUrls = [];
  bool _uploadingStyleImage = false;

  int? _selectedOrderId;
  OrderBook? _order;
  bool _isLoadingOrder = false;

  List<OrderBookSummary> _orders = [];
  bool _isLoadingOrders = false;

  // The order's buyer, from GET /buyers/:id/order-context (#1850): its
  // shipping destinations (what the PO card's Destination dropdown offers),
  // their consignees, and the primary PO and Shipping contacts.
  ClientOrderContext? _orderContext;
  String? _orderContextError;
  bool _loadingOrderContext = false;
  List<String> _buyerDestinations = [];
  Map<String, String> _consignees = {};
  bool _isSubmitting = false;

  GlobalKey<AddPoSectionState> _addPoSectionKey =
      GlobalKey<AddPoSectionState>();

  bool get _orderIsFixed => widget.orderId != null || widget.editingPo != null;

  @override
  void initState() {
    super.initState();
    _selectedOrderId = widget.editingPo?.orderBookId ?? widget.orderId;
    if (_selectedOrderId != null) {
      _loadOrder(_selectedOrderId!);
    } else {
      _loadOrders();
    }
  }

  @override
  void dispose() {
    _breakdownColorController.dispose();
    _fetchApi.close();
    super.dispose();
  }

  // The SEE COLOR list drives the PO table's colour dropdown, as on New
  // Order: deleting a colour drops just its rows, renaming follows through.
  void _removeColourAt(int index) {
    final removed = _colours[index];
    setState(() => _colours.removeAt(index));
    _addPoSectionKey.currentState?.removeColour(removed);
  }

  void _renameColourAt(int index, String newName) {
    final oldName = _colours[index];
    setState(() => _colours[index] = newName);
    _addPoSectionKey.currentState?.renameColour(oldName, newName);
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoadingOrders = true);
    try {
      final orders = await _fetchApi.fetchOrderBookSummaries();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _isLoadingOrders = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingOrders = false);
      _toast('Failed to load orders');
    }
  }

  void _onOrderSelected(int orderId) {
    setState(() => _selectedOrderId = orderId);
    _loadOrder(orderId);
  }

  Future<void> _loadOrder(int id) async {
    setState(() => _isLoadingOrder = true);
    try {
      final order = await _fetchApi.fetchOrderBook(id);
      if (!mounted) return;
      _loadOrderContext(order.buyerId);
      setState(() {
        _order = order;
        // What the SEE COLOR list shows, and what the PO table offers: the
        // colours set on the order, nothing else.
        _colours
          ..clear()
          ..addAll(order.colour);
        _styleImageUrls = List.of(order.styleImages);
        _styleImageThumbnailUrls = List.of(order.styleImageThumbnails);

        _styleFileNames = order.styleImages
            .map(
              (u) => Uri.decodeComponent(u.split('?').first.split('%2F').last),
            )
            .toList();

        _styleImageThumbnails = order.styleImages.map<ImageProvider?>((u) {
          final name = Uri.decodeComponent(u.split('?').first);
          return _isImageName(name) ? NetworkImage(u) : null;
        }).toList();
        _isLoadingOrder = false;
        _addPoSectionKey = GlobalKey<AddPoSectionState>();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingOrder = false);
      _toast('Failed to load order');
    }
  }

  int _orderContextRequest = 0;

  /// Loads the order's buyer context: destinations (de-duplicated, in the
  /// buyer's order), consignee per destination, and the primary contacts.
  /// The buyer comes from the order; a PO can't pick another one.
  Future<void> _loadOrderContext(int buyerId) async {
    final request = ++_orderContextRequest;
    setState(() {
      _loadingOrderContext = true;
      _orderContextError = null;
    });
    try {
      final ctx = await _fetchApi.fetchOrderContext(buyerId);
      if (!mounted || request != _orderContextRequest) return;
      final destinations = <String>[];
      final consignees = <String, String>{};
      for (final d in ctx.shippingDestinations) {
        final country = d.destinationCountry.trim();
        if (country.isEmpty) continue;
        if (!destinations.contains(country)) destinations.add(country);
        if (d.consignee.trim().isNotEmpty) {
          consignees.putIfAbsent(country, () => d.consignee.trim());
        }
      }
      setState(() {
        _orderContext = ctx;
        _buyerDestinations = destinations;
        _consignees = consignees;
        _loadingOrderContext = false;
      });
    } catch (e) {
      if (!mounted || request != _orderContextRequest) return;
      setState(() {
        _orderContext = null;
        _buyerDestinations = [];
        _consignees = {};
        _orderContextError = e.toString();
        _loadingOrderContext = false;
      });
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  void _leavePage() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/dev/order-book');
    }
  }

  /// Deletes an already-saved PO on the server when its card is removed —
  /// saving only creates and patches, so dropping the card alone would
  /// leave the stored PO behind.
  Future<bool> _deleteSavedPoOrderBook(int poId) async {
    if (!await ensurePermission(context, PermissionCodes.obDeletePo)) {
      return false;
    }
    try {
      await _fetchApi.deletePoOrderBook(poId);
      return true;
    } on PoOrderBookApiException catch (e) {
      _toast('Failed to delete PO: ${e.message}');
      return false;
    } catch (_) {
      _toast('Failed to delete PO');
      return false;
    }
  }

  static const int _maxStyleFiles = 2;
  // Same types the backend creates thumbnails for (isImageExtension in Go).
  static const _imageExt = {'jpg', 'jpeg', 'png', 'jfif'};

  // File names, in the same order as _styleImageUrls.
  List<String> _styleFileNames = [];

  bool _isImageName(String name) =>
      _imageExt.contains(name.split('.').last.toLowerCase());

  Future<void> _pickAndUploadStyleImage() async {
    if (_uploadingStyleImage) return;
    if (_styleImageUrls.length >= _maxStyleFiles) {
      _toast('You can upload up to $_maxStyleFiles files');
      return;
    }

    final picked = await FilePicker.pickFile(); // any file format
    if (picked == null) return;
    final Uint8List bytes = await picked.readAsBytes();

    setState(() => _uploadingStyleImage = true);
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;

      final isImage = _isImageName(picked.name);
      setState(() {
        _styleImageThumbnails = [
          ..._styleImageThumbnails,
          isImage ? MemoryImage(bytes) : null, // null = show file icon
        ];
        _styleImageUrls = [..._styleImageUrls, url];
        _styleImageThumbnailUrls = [
          ..._styleImageThumbnailUrls,
          isImage ? url : '',
        ];
        _styleFileNames = [..._styleFileNames, picked.name];
      });
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload ${picked.name}: $e');
    } finally {
      if (mounted) setState(() => _uploadingStyleImage = false);
    }
  }

  void _removeStyleImage(int index) {
    setState(() {
      _styleImageThumbnails = [..._styleImageThumbnails]..removeAt(index);
      _styleImageUrls = [..._styleImageUrls]..removeAt(index);
      _styleImageThumbnailUrls = [..._styleImageThumbnailUrls]..removeAt(index);
      _styleFileNames = [..._styleFileNames]..removeAt(index);
    });
  }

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

  Future<void> _submit({required bool draft}) async {
    final order = _order;
    if (order == null) {
      _toast('Please select an order first');
      return;
    }
    final sectionState = _addPoSectionKey.currentState;
    if (sectionState == null) return;
    // What Audit and the CEO need to approve it: a PO FOB and a full size
    // breakdown (a draft may still be incomplete).
    if (!draft && !sectionState.validateForApproval()) {
      _toast('Please fix the highlighted PO fields');
      return;
    }
    // A Ship Date / PCD before today is asked about, not refused: a PO can
    // be entered late. Drafts aren't asked.
    if (!draft && !await confirmPastPoDates(context, [_addPoSectionKey])) {
      return;
    }
    if (!mounted) return;

    final poOrderBooks = sectionState.buildPoOrderBooks(
      orderBookId: order.id,
      buyerId: order.buyerId,
    );
    if (poOrderBooks.isEmpty) {
      _toast(
        'No PO was saved — check PO Number and at least one colour/quantity '
        'are filled in',
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (!await ensureNoDuplicatePoNumbers(context, _fetchApi, poOrderBooks)) {
        return;
      }
      final imagesChanged =
          !_listEquals(_styleImageUrls, order.styleImages) ||
          !_listEquals(_styleImageThumbnailUrls, order.styleImageThumbnails);
      if (imagesChanged) {
        await _fetchApi.patchOrderBook(order.id, {
          'styleImages': _styleImageUrls,
          'styleImageThumbnails': _styleImageThumbnailUrls,
        });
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

      if (!mounted) return;
      if (failures.isEmpty) {
        _toast('$savedCount PO${savedCount == 1 ? '' : 's'} saved');
        _leavePage();
      } else {
        _toast(
          '$savedCount PO${savedCount == 1 ? '' : 's'} saved, but failed: '
          '${failures.join('; ')}',
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Carries the PO's status, PO FOB and AI Extract source too, so the form
  /// knows which fields an approved PO may still change.
  PoOrderBook _toPoOrderBook(PoOrderBookSummary po) => po.toPoOrderBook();

  @override
  Widget build(BuildContext context) {
    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;
    // Laptop uses the same side-by-side layout as desktop so the top form
    // and the breakdown bar stay on one row. Only mobile and tablet stack.
    final isStacked =
        deviceType == DeviceType.mobile || deviceType == DeviceType.tablet;
    final order = _order;
    final showLoading = _orderIsFixed && _isLoadingOrder && order == null;

    return PageLayout(
      content: SelectableFieldLabels(
        child: SafeArea(
          child: showLoading
              ? const Center(child: CircularProgressIndicator())
              : Padding(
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
                        // #1854: the order's factory, if the buyer doesn't
                        // approve it for the brand (or no longer does).
                        FactoryApprovalWarning(
                          api: _fetchApi,
                          buyerId: order?.buyerId,
                          factory: order?.factory,
                          brand: order?.brand,
                        ),
                        const SizedBox(height: 8),
                        _buildPoBreakdownBar(isStacked),
                        if (order != null) ...[
                          const SizedBox(height: 16),
                          // BuyerPoContactsCard(
                          //   orderContext: _orderContext,
                          //   loading: _loadingOrderContext,
                          //   error: _orderContextError,
                          //   onRetry: () => _loadOrderContext(order.buyerId),
                          // ),
                          const SizedBox(height: 24),
                          AddPoSection(
                            key: _addPoSectionKey,
                            sizes: List.of(order.size),
                            colours: List.of(_colours),
                            destinations: List.of(_buyerDestinations),
                            consignees: _consignees,
                            onPickFile: _pickAndUploadPoFile,
                            initialPurchaseOrders: widget.editingPo == null
                                ? const []
                                : [_toPoOrderBook(widget.editingPo!)],
                            onDeleteSection: _leavePage,
                            onDeleteSavedPo: _deleteSavedPoOrderBook,
                          ),
                        ],
                        const SizedBox(height: 24),
                        Center(
                          child: SaveDraftAndAddNowButtons(
                            onSaveDraft: _isSubmitting
                                ? null
                                : () => _submit(draft: true),
                            onAddNow: _isSubmitting
                                ? null
                                : () => _submit(draft: false),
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

  Widget _buildHeader() {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop mirrors the order book header: 16/w600 title and a 10px
    // breadcrumb. Desktop, tablet and mobile keep the original sizes.
    final Widget titleBlock = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableOverflowText(
                'Add PO',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              // Laptop breadcrumb with tappable segments. "Order Book"
              // navigates to the order book list; "Add Order" is kept as
              // plain text because it has no dedicated route yet.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 2,
                children: [
                  Text(
                    'Dashboard',
                    style: AppTextStyles.breadcrumb.copyWith(fontSize: 10),
                  ),
                  Text(
                    '›',
                    style: AppTextStyles.breadcrumb.copyWith(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  InkWell(
                    onTap: () => context.go('/dev/order-book'),
                    child: Text(
                      'Order Book',
                      style: AppTextStyles.breadcrumb.copyWith(fontSize: 10),
                    ),
                  ),
                  Text(
                    '›',
                    style: AppTextStyles.breadcrumb.copyWith(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    'Add Order',
                    style: AppTextStyles.breadcrumb.copyWith(fontSize: 10),
                  ),
                  Text(
                    '›',
                    style: AppTextStyles.breadcrumb.copyWith(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    'Add PO',
                    style: AppTextStyles.breadcrumbActive.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Add PO', selectable: true),
              SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Order Book', 'Add Order', 'Add PO'],
                routes: ['/dev/dashboard', '/dev/order-book'],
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
                onSaveDraft: _isSubmitting ? null : () => _submit(draft: true),
                onAddNow: _isSubmitting ? null : () => _submit(draft: false),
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

    final order = _order;

    // Laptop-only label/value styles. Desktop keeps the widget defaults.
    final laptopLabelStyle = AppTextStyles.fieldLabel.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final laptopValueStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w400,
    );
    //input field
    final orderIdField = _orderIsFixed
        ? _readOnlyField(
            'Order ID',
            order == null ? '' : 'OB-${order.id}',
            fieldHeight,
            fieldBg,
            hintStyle,
          )
        : _LabeledFilterDropdown(
            label: 'Order ID',
            hintText: _isLoadingOrders
                ? 'Loading orders...'
                : 'Select an order',
           value: _selectedOrderId == null ? null : 'OB-$_selectedOrderId',
          options: _orders.map((o) => 'OB-${o.id}').toList(),
            onChanged: (v) {
              final match = RegExp(r'^OB-(\d+)').firstMatch(v);
              final id = match == null ? null : int.tryParse(match.group(1)!);
              if (id != null) _onOrderSelected(id);
            },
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
            searchable: true,
          );

    final fields = [
      orderIdField,
      _readOnlyField(
        'Brand',
        order?.brand ?? '',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
      _readOnlyField(
        'Style Number',
        order?.styleNum ?? '',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
      _readOnlyField(
        'Factory',
        order?.factory ?? '',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
      _readOnlyField(
        'Planned Line',
        order == null || order.planedLine == 0 ? '' : '${order.planedLine}',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
      _readOnlyField(
        'FOB',
        order == null || order.fob == 0
            ? ''
            : '\$${order.fob.toStringAsFixed(2)}',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
      _readOnlyField(
        'SMV',
        order == null || order.smv == 0 ? '' : '${order.smv}',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
      _readOnlyField(
        'CM',
        order == null || order.cm == 0
            ? ''
            : '\$${order.cm.toStringAsFixed(2)}',
        fieldHeight,
        fieldBg,
        hintStyle,
      ),
    ];

    final styleImageField = StyleImageUploadField(
      title: _uploadingStyleImage ? 'Uploading...' : 'Upload style file',
      subtitle: '', // hides "Accepted file type: JPEG, PNG"
      fileNames: _styleFileNames,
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

    const flexes = [142, 165, 163, 122, 170, 115, 170];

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
                  // Laptop uses the same 8px gap as the breakdown row so
                  // both rows line up. Desktop keeps its original 8px.
                  const SizedBox(width: 8),
                  Expanded(flex: flexes[i - 1], child: fields[i]),
                ],
                const SizedBox(width: 8),
                Expanded(flex: 330, child: styleImageField),
              ],
            ),
    );
  }

  Widget _readOnlyField(
    String label,
    String value,
    double fieldHeight,
    Color fieldBg,
    TextStyle hintStyle,
  ) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop: compact label + value. Desktop/tablet/mobile keep the
    // original LabeledTextField.
    if (isLaptop) {
      return _LaptopReadOnlyField(
        label: label,
        value: value,
        height: fieldHeight,
        backgroundColor: fieldBg,
      );
    }

    return LabeledTextField(
      label: label,
      hintText: '—',
      controller: TextEditingController(text: value),
      readOnly: true,
      height: fieldHeight,
      backgroundColor: fieldBg,
      hintStyle: hintStyle,
    );
  }

  Future<void> _openSizeMenu(BuildContext context) async {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final box = _sizeFieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;

    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final bottomLeft = box.localToGlobal(
      Offset(0, box.size.height),
      ancestor: overlay,
    );
    final bottomRight = box.localToGlobal(
      box.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );

    final position = RelativeRect.fromLTRB(
      bottomLeft.dx,
      bottomLeft.dy,
      overlay.size.width - bottomRight.dx,
      0.0,
    );

    await showMenu<void>(
      context: context,
      position: position,
      constraints: const BoxConstraints(minWidth: 0, maxWidth: 1000),
      color: Colors.transparent,
      elevation: 0,
      items: [
        PopupMenuItem<void>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: _LaptopTextScale(
            enabled: isLaptop,
            child: SizeSelectorMenuContent(
              maxHeight: (overlay.size.height - bottomLeft.dy - 12).clamp(
                220.0,
                double.infinity,
              ),
              alphaSizes: const [
                'XXS',
                'XS',
                'S',
                'M',
                'L',
                'XL',
                'XXL',
                '3XL',
                '4XL',
                '5XL',
                '6XL',
              ],
              numericSizes: const [
                '28',
                '30',
                '32',
                '34',
                '36',
                '38',
                '40',
                '42',
                '44',
                '46',
                '48',
              ],
              initialSelected: _breakdownSize,
              onSave: (sizes) {
                setState(() => _breakdownSize = sizes);
              },
            ),
          ),
        ),
      ],
    );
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

    final departmentField = _LabeledFilterDropdown(
      label: 'Department',
      hintText: 'Select a department',
      value: _breakdownDepartment,
      options: mockPoDepartments,
      onChanged: (v) => setState(() => _breakdownDepartment = v),
      backgroundColor: fieldBg,
      hintStyle: hintStyle,
      height: fieldHeight,
      labelStyle: isLaptop
          ? AppTextStyles.fieldLabel.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w500,
            )
          : null,
      valueStyle: isLaptop
          ? AppTextStyles.dropdownLabel.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w400,
            )
          : null,
      labelGap: isLaptop ? 6 : 8,
      padding: isLaptop
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
          : null,
      iconSize: isLaptop ? 8 : null,
      optionStyle: isLaptop
          ? AppTextStyles.dropdownLabel.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w400,
            )
          : null,
      optionHeight: isLaptop ? 34 : null,
      searchable: true,
    );

    final sizeField = KeyedSubtree(
      key: _sizeFieldKey,
      child: _LabeledFilterDropdown(
        label: 'Size',
        hintText: 'Select size',
        value: _breakdownSize.isEmpty
            ? null
            : _breakdownSize.length <= 2
            ? _breakdownSize.join(', ')
            : '${_breakdownSize.length} sizes selected',
        options: const [],
        onChanged: (_) {},
        onTap: () => _openSizeMenu(context),
        backgroundColor: fieldBg,
        hintStyle: hintStyle,
        height: fieldHeight,
        labelStyle: isLaptop
            ? AppTextStyles.fieldLabel.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              )
            : null,
        valueStyle: isLaptop
            ? AppTextStyles.dropdownLabel.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w400,
              )
            : null,
        labelGap: isLaptop ? 6 : 8,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null,
        iconSize: isLaptop ? 8 : null,
      ),
    );

    final colorField = LabeledTextField(
      label: 'Color',
      hintText: 'Enter color name',
      controller: _breakdownColorController,
      height: fieldHeight,
      backgroundColor: fieldBg,
      hintStyle: hintStyle,
      suffixPadding: EdgeInsets.only(right: isLaptop ? 8 : 12),
      suffix: SeeColorButton(
        compact: isLaptop,
        colors: _colours,
        confirmDelete: true,
        onDelete: _removeColourAt,
        onRename: _renameColourAt,
      ),
      labelStyle: isLaptop
          ? AppTextStyles.fieldLabel.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w500,
            )
          : null,
      labelGap: isLaptop ? 6 : 8,
      // Laptop: typed colour text matches the dropdown values (11 / w400).
      textStyle: isLaptop
          ? AppTextStyles.dropdownLabel.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w400,
            )
          : null,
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
          onPressed: () => _toast('PO Breakdown is not wired up yet'),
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
                sizeField,
                const SizedBox(height: 16),
                colorField,
                const SizedBox(height: 16),
                actions,
              ],
            )
          : Row(
              // Laptop: bottom-align so the buttons line up with the input
              // boxes whatever the label height is. Others keep start.
              crossAxisAlignment: isLaptop
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Expanded(child: departmentField),
                // Laptop uses the same 8px gap as the top form row so both
                // rows read at the same rhythm. Desktop keeps 16px.
                SizedBox(width: isLaptop ? 8 : 16),
                Expanded(child: sizeField),
                SizedBox(width: isLaptop ? 8 : 16),
                Expanded(child: colorField),
                SizedBox(width: isLaptop ? 8 : 16),
                Padding(
                  // Laptop: centre the 34px buttons on the 38px input box
                  // (2px above and below). Desktop keeps the 28px top gap.
                  padding: isLaptop
                      ? EdgeInsets.only(bottom: (fieldHeight - 34) / 2)
                      : const EdgeInsets.only(top: 28),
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
class _LabeledFilterDropdown extends StatelessWidget {
  final String label;
  final String hintText;
  final String? value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final double? height;
  final TextStyle? hintStyle;

  /// Optional overrides used only on laptop. When null the original
  /// desktop/tablet/mobile look is kept.
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final double labelGap;
  final EdgeInsetsGeometry? padding;
  final double? iconSize;
  final TextStyle? optionStyle;
  final double? optionHeight;
  final bool searchable;
  const _LabeledFilterDropdown({
    required this.label,
    required this.hintText,
    required this.value,
    required this.options,
    required this.onChanged,
    this.onTap,
    this.backgroundColor,
    this.height,
    this.hintStyle,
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
          child: SelectableOverflowText(
            label,
            style: labelStyle ?? AppTextStyles.fieldLabel,
          ),
        ),
        FilterDropdownWidget(
          label: value ?? hintText,
          selectableLabel: true,
          options: onTap != null ? const [] : options,
          onSelected: onTap != null ? null : onChanged,
          onTap: onTap,
          width: double.infinity,
          height: height ?? 50,
          // Default keeps the original 50px-tall padding. Laptop passes its own.
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 10, vertical: 13.5),
          backgroundColor: backgroundColor ?? AppColors.dropdownBg,
          labelStyle: value == null ? hintStyle : valueStyle,
          // 12 is FilterDropdownWidget's own default, so desktop is unchanged.
          trailingIconSize: iconSize ?? 12,
          optionStyle: optionStyle,
          optionHeight: optionHeight,
          searchable: searchable,
          fitMenuToOptions: searchable,
        ),
      ],
    );
  }
}

/// Laptop-only read-only field: compact label above a compact value box.
/// Desktop, tablet and mobile keep using [LabeledTextField].
class _LaptopReadOnlyField extends StatelessWidget {
  final String label;
  final String value;
  final double height;
  final Color backgroundColor;

  const _LaptopReadOnlyField({
    required this.label,
    required this.value,
    required this.height,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SelectableOverflowText(
            label,
            style: AppTextStyles.fieldLabel.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Container(
          height: height,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.border),
          ),
          child: SelectableOverflowText(
            hasValue ? value : '—',
            style: AppTextStyles.dropdownLabel.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w400,
              color: hasValue ? AppColors.textPrimary : const Color(0xFF9F9F9F),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shrinks all text inside [child] on laptop only; a no-op everywhere else.
class _LaptopTextScale extends StatelessWidget {
  final bool enabled;
  final double factor;
  final Widget child;

  const _LaptopTextScale({
    required this.enabled,
    required this.child,
    this.factor = 0.85,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(factor)),
      child: child,
    );
  }
}
