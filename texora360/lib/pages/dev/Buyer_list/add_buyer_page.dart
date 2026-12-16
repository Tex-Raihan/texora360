import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import '../../../data/buyer_form_options.dart';
import '../../../data/world_countries.dart';
import '../../../model/buyer/buyer.dart';
import '../../../model/client/client.dart';
import '../../../model/status/statusmap.dart';
import '../../../services/fetchapi.dart';
import '../../../services/version_conflict.dart';
import '../../../widgets/version_conflict_popup.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/calendar_widget.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/file_upload_widget.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import 'add_buyer_new_page.dart';
/// Shared fixed height for the Buyer Information card's Row 3 boxes
/// (Headquarters Address, Buyer certificate required, Brand) so the three
/// tall boxes always line up evenly.
const double _row3FieldHeight = 112;
const Color _buyerDropdownIconColor = Color(0xFF2F2F2F);

const double _buyerDropdownIconSize = 10;

/// The single dropdown chevron used everywhere on this page. Painted as a
/// vector triangle in a fixed box (rather than downscaling the
/// below_icon.png raster) so every dropdown shows the same size on every
/// device, and the icon no longer shimmers/resizes while the page scrolls.
Widget _buyerChevron() => const SizedBox(
  width: _buyerDropdownIconSize,
  height: _buyerDropdownIconSize,
  child: CustomPaint(painter: _BuyerChevronPainter()),
);

class _BuyerChevronPainter extends CustomPainter {
  const _BuyerChevronPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Downward triangle matching below_icon.png's proportions (2:1).
    final triHeight = size.width / 2;
    final top = (size.height - triHeight) / 2;
    final path = Path()
      ..moveTo(0, top)
      ..lineTo(size.width, top)
      ..lineTo(size.width / 2, top + triHeight)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = _buyerDropdownIconColor
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _BuyerChevronPainter oldDelegate) => false;
}

final _newPageKey = GlobalKey<AddBuyerNewPageState>();
/// The "Add Buyer" form: buyer profile, documents, the business/bank/
/// shipping/sample/audit/size/materials tables, commercial terms and vendor
/// information — one [SingleChildScrollView] holding every numbered section
/// card, matching the rest of the order-book/cost-sheet forms' layout.
class AddBuyerPage extends StatefulWidget {
  final int? buyerId;
// 
  const AddBuyerPage({super.key, this.buyerId});

  @override
  State<AddBuyerPage> createState() => _AddBuyerPageState();
}

class _AddBuyerPageState extends State<AddBuyerPage> {
  final _fetchApi = FetchApi();
  bool _isSaving = false;
  bool _isLoadingBuyer = false;
  String? _loadError;
  Buyer? _editingBuyer;

  /// The buyer being edited, as the new form's [Client]: it fills the form
  /// and carries the id and version the update is checked against.
  Client? _editingClient;

  bool get _isEditing => widget.buyerId != null;

  static const TextStyle _buyerHintTextStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFF9CA3AF),
  );

  /// Measured height of the Buyer Information card, used to size the
  /// Document Management card to match it exactly (see [_measureBuyerInfoCard]).
  /// An [IntrinsicHeight]/stretch approach was tried first but produced
  /// wildly oversized cards — several of Buyer Information's fields (the
  /// multi-select chip box, plain [TextField]s in an [Expanded] row) don't
  /// report accurate intrinsic heights — so this measures the real rendered
  /// size after layout instead.
  final GlobalKey _buyerInfoCardKey = GlobalKey();
  double? _buyerInfoCardHeight;

  // Buyer Information
  final _buyerNameController = TextEditingController();
  final _contactPersonController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  String _phoneCountryCode = 'BD';
  static const _phoneDialingCodes = {
    'BD': '+880',
    'US': '+1',
    'CA': '+1',
    'GB': '+44',
    'DE': '+49',
    'FR': '+33',
    'IN': '+91',
    'CN': '+86',
    'AU': '+61',
    'AE': '+971',
  };
  static const _countryPhoneCodes = {
    'Bangladesh': 'BD',
    'United States': 'US',
    'Canada': 'CA',
    'United Kingdom': 'GB',
    'Germany': 'DE',
    'France': 'FR',
    'India': 'IN',
    'China': 'CN',
    'Australia': 'AU',
    'United Arab Emirates': 'AE',
  };
  final _websiteController = TextEditingController();
  final _addressController = TextEditingController();
  final _buyerGroupController = TextEditingController();
  final _countryController = TextEditingController();
  final _regionController = TextEditingController();
  final _certificatesController = TextEditingController();
  final _brandController = TextEditingController();
  // Buyer.label (dropdown, see buyerLabels) and
  // Buyer.settings.commercialFinance
  // (numeric input) — both plain top-level columns on the buyer, not part
  // of the Commercial Configuration block further down this form.
  final _labelController = TextEditingController();
  final _commercialFinanceController = TextEditingController();
  final List<String> _brandNames = [];
  String? _buyerPictureFileName;
  String _buyerPictureUrl = '';
  bool _isUploadingBuyerPicture = false;

  // Document Management — one slot per BuyerDocumentSlot (see
  // model/buyer/buyer_documents_model.dart), in the same order as
  // BuyerDocuments' six URL fields.
  final List<_DocSlot> _docSlots = [
    for (final slot in BuyerDocumentSlot.values) _DocSlot(slot),
  ];
  Set<BuyerDocumentSlot> _invalidDocumentSlots = {};

  // Commercial Configuration — field keys missing after the last validation
  // pass (see _validateRequiredFields), mirroring _invalidDocumentSlots.
  Set<String> _invalidCommercialFields = {};

  // TEMP (CEO, for now): keys of the three currently-required fields left
  // empty on the last Add Now — 'buyerName', 'commercialFinance',
  // 'commissionPercent'. See _validateCeoRequiredFields.
  Set<String> _invalidCeoFields = {};

  // Payment Term
  final _paymentMethodController = TextEditingController();
  final _tradeTermsController = TextEditingController();
  final _paymentCurrencyController = TextEditingController(text: 'USD');

  // Quality Configuration
  final _inspectionLevelController = TextEditingController();
  final _inspectionAuthorityController = TextEditingController();
  final _seasonalityController = TextEditingController();

  // Commercial Configuration
  final _insuranceCheckedByController = TextEditingController();
  final _insuranceLimitController = TextEditingController();
  final _commercialCurrencyController = TextEditingController(text: 'USD');
  DateTime? _effectiveDate;
  DateTime? _expireDate;
  final _creditDaysController = TextEditingController();
  final _paymentTermsController = TextEditingController();
  String _approvalDocumentUrl = '';
  String? _approvalDocumentFileName;
  bool _isUploadingApprovalDocument = false;

  // Business Commission %
  final _commissionPercentController = TextEditingController();
  final _buyingHouseController = TextEditingController();
  final _exportHouseController = TextEditingController();
  final _buyingSourcingController = TextEditingController();
  final _fobValueController = TextEditingController();

  // Vendor Information
  final _vendorIdController = TextEditingController();
  DateTime? _vendorExpiryDate;
  final _vendorAnnualCostController = TextEditingController();

  // Tables
  final List<_BusinessInfoRow> _businessRows = [_BusinessInfoRow()];
  final List<_BankInfoRow> _bankRows = [_BankInfoRow()];
  final List<_ShippingRow> _shippingRows = [_ShippingRow()];
  final List<_SampleDetailRow> _sampleRows = [_SampleDetailRow()];
  final List<_AuditRow> _auditRows = [_AuditRow()];
  final List<_SizeRow> _sizeRows = [_SizeRow()];
  final List<_MaterialRow> _materialRows = [_MaterialRow()];

  static const Map<String, String> _currencyFlags = {
    'USD': '🇺🇸',
    'EUR': '🇪🇺',
    'GBP': '🇬🇧',
    'JPY': '🇯🇵',
    'CNY': '🇨🇳',
    'HKD': '🇭🇰',
    'SGD': '🇸🇬',
    'AUD': '🇦🇺',
    'CAD': '🇨🇦',
    'NZD': '🇳🇿',
    'CHF': '🇨🇭',
    'INR': '🇮🇳',
    'BDT': '🇧🇩',
    'PKR': '🇵🇰',
    'LKR': '🇱🇰',
    'MYR': '🇲🇾',
    'THB': '🇹🇭',
    'IDR': '🇮🇩',
    'VND': '🇻🇳',
    'KRW': '🇰🇷',
    'AED': '🇦🇪',
    'SAR': '🇸🇦',
    'QAR': '🇶🇦',
    'KWD': '🇰🇼',
    'BHD': '🇧🇭',
    'OMR': '🇴🇲',
    'TRY': '🇹🇷',
    'RUB': '🇷🇺',
    'ZAR': '🇿🇦',
    'BRL': '🇧🇷',
    'MXN': '🇲🇽',
    'NOK': '🇳🇴',
    'SEK': '🇸🇪',
    'DKK': '🇩🇰',
  };

  @override
  void initState() {
    super.initState();
    if (_isEditing) _loadBuyerForEditing();
  }

  @override
  void dispose() {
    _buyerNameController.dispose();
    _contactPersonController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _websiteController.dispose();
    _addressController.dispose();
    _buyerGroupController.dispose();
    _countryController.dispose();
    _regionController.dispose();
    _certificatesController.dispose();
    _brandController.dispose();
    _labelController.dispose();
    _commercialFinanceController.dispose();
    _paymentMethodController.dispose();
    _tradeTermsController.dispose();
    _paymentCurrencyController.dispose();
    _inspectionLevelController.dispose();
    _inspectionAuthorityController.dispose();
    _seasonalityController.dispose();
    _insuranceCheckedByController.dispose();
    _commercialCurrencyController.dispose();
    _paymentTermsController.dispose();
    _creditDaysController.dispose();
    _insuranceLimitController.dispose();
    _commissionPercentController.dispose();
    _buyingHouseController.dispose();
    _exportHouseController.dispose();
    _buyingSourcingController.dispose();
    _fobValueController.dispose();
    _vendorIdController.dispose();
    _vendorAnnualCostController.dispose();
    for (final r in _businessRows) {
      r.dispose();
    }
    for (final r in _bankRows) {
      r.dispose();
    }
    for (final r in _shippingRows) {
      r.dispose();
    }
    for (final r in _sampleRows) {
      r.dispose();
    }
    for (final r in _auditRows) {
      r.dispose();
    }
    for (final r in _sizeRows) {
      r.dispose();
    }
    for (final r in _materialRows) {
      r.dispose();
    }
    _fetchApi.close();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  /// Pops back with `true` on a successful save so BuyerListPage (pushed
  /// from, via context.push) knows to refetch — requirement #6's
  /// invalidate-on-navigation. Falls back to a plain navigate if this page
  /// was somehow reached without being pushed (nothing left to pop to).
  void _goBack({bool saved = false}) {
    if (context.canPop()) {
      context.pop(saved);
    } else {
      context.go('/dev/buyer-list');
    }
  }

  String? _fileNameFromUrl(String url) {
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return 'Uploaded document';
    final decodedPath = Uri.decodeComponent(uri.pathSegments.last);
    final storedName = decodedPath.split('/').last;
    return storedName.replaceFirst(RegExp(r'^\d+_[0-9a-fA-F-]{36}_'), '');
  }

  Future<void> _loadBuyerForEditing() async {
    setState(() {
      _isLoadingBuyer = true;
      _loadError = null;
    });
    try {
      final id = widget.buyerId!;
      final (buyer, client) = await (
        _fetchApi.fetchBuyer(id),
        _fetchApi.fetchClient(id),
      ).wait;
      if (!mounted) return;
      setState(() {
        _editingBuyer = buyer;
        _editingClient = client;
        _populateForm(buyer);
        _isLoadingBuyer = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = '$e';
        _isLoadingBuyer = false;
      });
    }
  }

  void _populateForm(Buyer buyer) {
    _buyerNameController.text = buyer.buyerName;
    _contactPersonController.text = buyer.contactPersonName;
    _emailController.text = buyer.email;
    _setPhoneNumber(buyer.phoneNumber);
    _websiteController.text = buyer.website;
    _addressController.text = buyer.hqAddress;
    _buyerGroupController.text = buyer.buyerGroup;
    _countryController.text = canonicalCountryName(buyer.country);
    _phoneCountryCode = _countryPhoneCodes[_countryController.text] ?? _phoneCountryCode;
    _regionController.text = buyer.region;
    _certificatesController.text = buyer.requiredCertificates.join(',');
    _labelController.text = buyer.label;
    _brandController.clear();
    _buyerPictureUrl = buyer.buyerPictureUrl;
    _buyerPictureFileName = _fileNameFromUrl(_buyerPictureUrl);
    _brandNames
      ..clear()
      ..addAll(
        buyer.brands.isNotEmpty
            ? buyer.brands.map((brand) => brand.brandName)
            : buyer.brand
                  .split(',')
                  .map((brand) => brand.trim())
                  .where((brand) => brand.isNotEmpty),
      );

    for (final slot in _docSlots) {
      slot.url = buyer.documents.urlFor(slot.slot);
      slot.fileName = _fileNameFromUrl(slot.url);
    }

    final settings = buyer.settings;
    _paymentMethodController.text = settings.paymentSystem;
    _tradeTermsController.text = settings.creditTerms;
    _paymentCurrencyController.text = settings.currency;
    _inspectionLevelController.text = settings.inspectionLevel;
    _inspectionAuthorityController.text = settings.inspectionAuthority;
    _seasonalityController.text = settings.seasonality;

    // Trim the trailing ".0" so a whole number comes back as "1", matching
    // the way it was typed.
    _commercialFinanceController.text = settings.commercialFinance == 0
        ? ''
        : settings.commercialFinance.toString().replaceFirst(
            RegExp(r'\.0$'),
            '',
          );
    _insuranceCheckedByController.text = settings.insuranceCheckedBy;
    _insuranceLimitController.text = settings.insuranceLimit == 0
        ? ''
        : settings.insuranceLimit.toString();
    _commercialCurrencyController.text = settings.commercialCurrency;
    _effectiveDate = DateTime.tryParse(settings.effectiveDate);
    _expireDate = DateTime.tryParse(settings.expiryDate);
    _creditDaysController.text = settings.creditDays == 0
        ? ''
        : settings.creditDays.toString();
    _approvalDocumentUrl = settings.approvalDocumentUrl;
    _approvalDocumentFileName = _fileNameFromUrl(_approvalDocumentUrl);
    _paymentTermsController.text = settings.paymentTermsOption;
    _commissionPercentController.text = settings.commissionPercent == 0
        ? ''
        : settings.commissionPercent.toString();
    _buyingHouseController.text = settings.buyingHouse;
    _exportHouseController.text = settings.exportHouse;
    _buyingSourcingController.text = settings.buyingSourcing;
    _fobValueController.text = settings.fobValue == 0
        ? ''
        : settings.fobValue.toString();
    _vendorIdController.text = settings.vendorCode;
    _vendorExpiryDate = DateTime.tryParse(settings.vendorExpiryDate);
    _vendorAnnualCostController.text = settings.vendorAnnualCost == 0
        ? ''
        : settings.vendorAnnualCost.toString();

    for (final row in _businessRows) {
      row.dispose();
    }
    _businessRows
      ..clear()
      ..addAll([
        for (final item in buyer.businessInfo)
          _BusinessInfoRow()
            ..businessCategory.text = item.businessCategory
            ..productCategory.text = item.productCategory
            ..turnover.text = item.annualBusinessTurnover.toString()
            ..orderQuantity.text = item.annualOrderQuantity.toString(),
      ]);
    if (_businessRows.isEmpty) _businessRows.add(_BusinessInfoRow());

    for (final row in _bankRows) {
      row.dispose();
    }
    _bankRows
      ..clear()
      ..addAll([
        for (final item in buyer.bankInfo)
          _BankInfoRow()
            ..bankName.text = item.bankName
            ..branchName.text = item.branchName
            ..accountHolder.text = item.accountHolderName
            ..accountNumber.text = item.accountNumber
            ..swiftCode.text = item.swiftCode
            ..currency.text = item.currency,
      ]);
    if (_bankRows.isEmpty) _bankRows.add(_BankInfoRow());

    for (final row in _shippingRows) {
      row.dispose();
    }
    _shippingRows
      ..clear()
      ..addAll([
        for (final item in buyer.shippingDestinations)
          _ShippingRow()
            ..country.text = canonicalCountryName(item.destinationCountry)
            ..address.text = item.address
            ..portOfLoad.text = item.portOrigin
            ..portOfDischarge.text = item.portDestination,
      ]);
    if (_shippingRows.isEmpty) _shippingRows.add(_ShippingRow());

    for (final row in _sampleRows) {
      row.dispose();
    }
    _sampleRows
      ..clear()
      ..addAll([
        for (final item in buyer.sampleDetails)
          _SampleDetailRow()
            ..sampleType.text = item.sampleType
            ..reqQty.text = item.totalQty.toString(),
      ]);
    if (_sampleRows.isEmpty) _sampleRows.add(_SampleDetailRow());

    for (final row in _auditRows) {
      row.dispose();
    }
    _auditRows
      ..clear()
      ..addAll([
        for (final item in buyer.auditCompliance)
          _AuditRow()
            ..auditName.text = item.auditName
            ..expiryDate = DateTime.tryParse(item.expiryDate)
            ..annualCost.text = item.annualCost.toString(),
      ]);
    if (_auditRows.isEmpty) _auditRows.add(_AuditRow());

    for (final row in _sizeRows) {
      row.dispose();
    }
    _sizeRows
      ..clear()
      ..addAll([
        for (final item in buyer.sizeList)
          _SizeRow()
            ..department.text = item.department
            ..productCategory.text = item.productCategory
            ..productType.text = item.productType
            ..sizeType.text = item.sizeType,
      ]);
    if (_sizeRows.isEmpty) _sizeRows.add(_SizeRow());

    for (final row in _materialRows) {
      row.dispose();
    }
    _materialRows
      ..clear()
      ..addAll([
        for (final item in buyer.materials)
          _MaterialRow(original: item)
            ..department.text = item.department
            ..itemCategory.text = item.itemCategory
            ..subCategory.text = item.subCategory
            ..itemName.text = item.materialName
            ..refProductName.text = item.certificateOverrides.isEmpty
                ? ''
                : item.certificateOverrides.first
            ..testRequirementName.text = item.testRequirementOverrides.isEmpty
                ? ''
                : item.testRequirementOverrides.first
            ..supplier.text = item.supplierName,
      ]);
    if (_materialRows.isEmpty) _materialRows.add(_MaterialRow());
  }


// addBuyer

Future<void> _submit({required bool draft}) async {
  if (_isSaving) return;

  final form = _newPageKey.currentState;
  if (form == null) {
    _toast('Form is not ready');
    return;
  }

  if (_isUploadingBuyerPicture ||
      _docSlots.any((slot) => slot.uploading) ||
      form.isUploading) {
    _toast('Please wait for file uploads to finish');
    return;
  }

  setState(() => _isSaving = true);
  try {
    final client = form.buildClient(
      status: draft ? buyerDraftStatus : buyerAddStatus,
    );

    // DATA CHECK
    // debugPrint(const JsonEncoder.withIndent('  ').convert(client.toJson()));

    // Editing replaces the saved buyer (PUT, version-checked); the form
    // built [client] on top of it, so it carries the id and version.
    final saved = _isEditing
        ? await _fetchApi.updateClient(client)
        : await _fetchApi.createClient(client);
    debugPrint('SAVED id=${saved.id}');

    if (!mounted) return;
    _toast(
      _isEditing
          ? 'Buyer updated'
          : (draft ? 'Buyer saved as draft' : 'Buyer added'),
    );
    _goBack(saved: true);
  } on BuyerApiException catch (e) {
    if (!mounted) return;
    debugPrint('API ERROR: ${e.message} ${e.fieldErrors}');
    _toast(e.message);
  } catch (e) {
    if (!mounted) return;
    debugPrint('ERROR: $e');
    _toast('Failed to save buyer: $e');
  } finally {
    if (mounted) setState(() => _isSaving = false);
  }
}


  /// Picks a file for [_docSlots][index] and uploads it via POST
  /// /upload/firebase (backend2/fileuploader), storing the returned hosted
  /// URL on the slot so [_buildBuyer] can send it as one of
  /// Buyer.Documents' six URL fields on submit.
  Future<void> _pickAndUploadDocument(int index) async {
    if (!await ensurePermission(context, PermissionCodes.byUploadDocument) ||
        !mounted) {
      return;
    }
    final slot = _docSlots[index];
    if (slot.uploading) return;

    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    setState(() => slot.uploading = true);
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        slot.url = url;
        slot.fileName = picked.name;
        _invalidDocumentSlots = {..._invalidDocumentSlots}..remove(slot.slot);
      });
      _toast('${slot.label} uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload ${slot.label}: $e');
    } finally {
      if (mounted) setState(() => slot.uploading = false);
    }
  }

  Future<void> _pickBuyerPicture() async {
    if (_isUploadingBuyerPicture) return;
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    setState(() => _isUploadingBuyerPicture = true);
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        _buyerPictureUrl = url;
        _buyerPictureFileName = picked.name;
      });
      _toast('Buyer picture uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload buyer picture: $e');
    } finally {
      if (mounted) setState(() => _isUploadingBuyerPicture = false);
    }
  }

  Future<void> _pickAndUploadApprovalDocument() async {
    if (!await ensurePermission(context, PermissionCodes.byUploadDocument) ||
        !mounted) {
      return;
    }
    if (_isUploadingApprovalDocument) return;

    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    setState(() => _isUploadingApprovalDocument = true);
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (!mounted) return;
      setState(() {
        _approvalDocumentUrl = url;
        _approvalDocumentFileName = picked.name;
      });
      _toast('Approval document uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload approval document: $e');
    } finally {
      if (mounted) setState(() => _isUploadingApprovalDocument = false);
    }
  }

  double _num(TextEditingController c) =>
      double.tryParse(_numericValue(c.text)) ?? 0;
  int _int(TextEditingController c) =>
      (double.tryParse(_numericValue(c.text)) ?? 0).round();
  String _numericValue(String value) =>
      value.replaceAll(RegExp(r'[^0-9.\-]'), '');

  void _setPhoneNumber(String value) {
    final phone = value.replaceAll(RegExp(r'[^0-9+]'), '');
    final entries = _phoneDialingCodes.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    for (final entry in entries) {
      if (phone.startsWith(entry.value)) {
        _phoneCountryCode = entry.key;
        _phoneController.text = phone.substring(entry.value.length).trim();
        return;
      }
    }
    _phoneController.text = phone;
  }

  String get _phoneNumberForSave {
    final phone = _phoneController.text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (phone.isEmpty) return phone;
    if (phone.startsWith('+')) return phone;
    final nationalNumber = phone.replaceFirst(RegExp(r'^0+'), '');
    return '${_phoneDialingCodes[_phoneCountryCode] ?? '+880'}$nationalNumber';
  }

  String get _websiteForSave {
    final value = _websiteController.text.trim();
    if (value.isEmpty || value.contains('://')) return value;
    return 'https://$value';
  }

  /// TEMP (CEO, for now): the reduced required set — Buyer Name, Commercial
  /// and Finance and Commission %. The two numbers must be greater than 0,
  /// matching backend2's Buyer.validateCeoRequiredFields (an empty number
  /// is saved as 0, so 0 can't count as filled in).
  bool _validateCeoRequiredFields() {
    bool positive(TextEditingController c) =>
        (double.tryParse(c.text.trim()) ?? 0) > 0;
    final invalid = <String>{
      if (_buyerNameController.text.trim().isEmpty) 'buyerName',
      if (!positive(_commercialFinanceController)) 'commercialFinance',
      if (!positive(_commissionPercentController)) 'commissionPercent',
    };
    setState(() => _invalidCeoFields = invalid);
    if (invalid.isEmpty) return true;
    _toast(
      'Please fill the required fields: '
      '${[if (invalid.contains('buyerName')) 'Buyer Name', if (invalid.contains('commercialFinance')) 'Commercial and Finance', if (invalid.contains('commissionPercent')) 'Commission %'].join(', ')}',
    );
    return false;
  }

  /// Whether "Commercial and Finance" is above [buyerMaxCommercialFinance].
  bool get _commercialFinanceTooHigh =>
      (double.tryParse(_commercialFinanceController.text.trim()) ?? 0) >
      buyerMaxCommercialFinance;

  String get _maxCommercialFinanceText =>
      buyerMaxCommercialFinance.toStringAsFixed(0);

  /// Clears [key]'s required error once the user edits that field.
  void _clearCeoError(String key) {
    if (_invalidCeoFields.contains(key)) {
      setState(() => _invalidCeoFields = {..._invalidCeoFields}..remove(key));
    }
  }

  // Unused while the required-field check in _submit is commented out.
  // ignore: unused_element
  bool _validateRequiredFields() {
    final missing = <String>[];
    void require(String label, bool valid) {
      if (!valid) missing.add(label);
    }

    require('Buyer name', _buyerNameController.text.trim().length >= 2);
    require(
      'Contact person name',
      _contactPersonController.text.trim().isNotEmpty,
    );
    require(
      'Email',
      RegExp(
        r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
      ).hasMatch(_emailController.text.trim()),
    );
    require(
      'Phone number',
      RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(_phoneNumberForSave),
    );
    final website = Uri.tryParse(_websiteForSave);
    require(
      'Website',
      website != null && website.hasScheme && website.host.isNotEmpty,
    );
    require('Buyer group', _buyerGroupController.text.trim().isNotEmpty);
    require('Country', _countryController.text.trim().isNotEmpty);
    require('Region', _regionController.text.trim().isNotEmpty);
    require('Headquarters address', _addressController.text.trim().isNotEmpty);
    require('Buyer certificate', _certificateValues.isNotEmpty);
    require('Brand', _allBrandNames.isNotEmpty);
    final missingDocumentSlots = {
      for (final slot in _docSlots)
        if (slot.url.isEmpty) slot.slot,
    };
    setState(() => _invalidDocumentSlots = missingDocumentSlots);
    for (final slot in _docSlots) {
      require(slot.label, slot.url.isNotEmpty);
    }

    final invalidCommercialFields = <String>{
      if (_insuranceCheckedByController.text.trim().isEmpty)
        'insuranceCheckedBy',
      if (_insuranceLimitController.text.trim().isEmpty) 'insuranceLimit',
      if (_commercialCurrencyController.text.trim().isEmpty) 'currency',
      if (_effectiveDate == null) 'effectiveDate',
      if (_expireDate == null) 'expiryDate',
      if (_creditDaysController.text.trim().isEmpty) 'creditDays',
      if (_approvalDocumentUrl.isEmpty) 'approvalDocument',
      if (_paymentTermsController.text.trim().isEmpty) 'paymentTerms',
    };
    setState(() => _invalidCommercialFields = invalidCommercialFields);
    require(
      'Commercial configuration (fill all fields)',
      invalidCommercialFields.isEmpty,
    );

    var completeBusinessRows = 0;
    var hasPartialBusinessRow = false;
    for (final row in _businessRows) {
      final values = [
        row.businessCategory.text,
        row.productCategory.text,
        row.turnover.text,
        row.orderQuantity.text,
      ].map((value) => value.trim()).toList();
      final filled = values.where((value) => value.isNotEmpty).length;
      if (filled == values.length) completeBusinessRows++;
      if (filled > 0 && filled < values.length) hasPartialBusinessRow = true;
    }
    require(
      'Business information (complete all four fields)',
      completeBusinessRows > 0 && !hasPartialBusinessRow,
    );

    if (missing.isNotEmpty) {
      _toast('Required/invalid: ${missing.join(', ')}');
      return false;
    }
    return true;
  }

  String? _valueOf(TextEditingController controller) =>
      controller.text.trim().isEmpty ? null : controller.text.trim();
  List<String> get _certificateValues => _certificatesController.text
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  /// The selected labels. Buyer.label is a single string on the backend, so
  /// multiple picks are stored comma-separated — same split/join the
  /// certificate field does with requiredCertificates.
  List<String> get _labelValues => _labelController.text
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  List<String> get _allBrandNames {
    final names = <String>[..._brandNames];
    for (final value in _brandController.text.split(',')) {
      final name = value.trim();
      if (name.isNotEmpty &&
          !names.any(
            (existing) => existing.toLowerCase() == name.toLowerCase(),
          )) {
        names.add(name);
      }
    }
    return names;
  }

  void _addBrand(String value) {
    final additions = value
        .split(',')
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty);
    setState(() {
      for (final name in additions) {
        if (!_brandNames.any(
          (existing) => existing.toLowerCase() == name.toLowerCase(),
        )) {
          _brandNames.add(name);
        }
      }
      _brandController.clear();
    });
  }

  void _removeBrand(String name) {
    setState(() => _brandNames.remove(name));
  }

  /// ISO date-only (yyyy-MM-dd) as backend2's `isodate`-tagged fields expect.
  String _isoDate(DateTime? d) => d == null
      ? ''
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Builds the [Buyer] payload for POST /buyers from every wired-up section:
  /// Buyer Information, Document Management, Business/Bank/Shipping/Sample/
  /// Audit/Size/Materials tables, and the Payment Term/Quality Configuration/
  /// Commercial Configuration/Business Commission %/Vendor Information
  /// settings block. Materials List rows are sent as free text
  /// (materialName/department/itemCategory/subCategory/supplierName) since
  /// the grid has no catalog material/supplier picker yet — see
  /// BuyerMaterial's doc comment in backend2/models/buyer.go. A grid row
  /// still at its untouched blank default (nothing picked or typed) is left
  /// out, so a brand-new buyer with an empty table doesn't trip backend2's
  /// per-row `required` validation.
  Buyer _buildBuyer({required String status}) {
    var documents = const BuyerDocuments();
    for (final slot in _docSlots) {
      if (slot.url.isNotEmpty) {
        documents = documents.withUrl(slot.slot, slot.url);
      }
    }

    final brandNames = _allBrandNames;

    return Buyer(
      meta: _editingBuyer?.meta ?? const BuyerRecordMeta(),
      documents: documents,
      buyerName: _buyerNameController.text.trim(),
      contactPersonName: _contactPersonController.text.trim(),
      email: _emailController.text.trim(),
      phoneNumber: _phoneNumberForSave,
      website: _websiteForSave,
      buyerGroup: _buyerGroupController.text.trim(),
      country: _countryController.text.trim(),
      region: _regionController.text.trim(),
      hqAddress: _addressController.text.trim(),
      label: _labelController.text.trim(),
      buyerPictureUrl: _buyerPictureUrl,
      status: status,
      // Keep the legacy scalar populated while also sending the backend's
      // repeating brand rows.
      brand: brandNames.join(', '),
      brands: [for (final name in brandNames) BuyerBrand(brandName: name)],
      requiredCertificates: _certificatesController.text
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toList(),
      businessInfo: [
        // backend2 requires all four values on every row
        // (BuyerBusinessInfo.Validate). Untouched/incomplete draft rows are
        // omitted; active submissions are checked by _validateRequiredFields.
        for (final row in _businessRows)
          if (row.businessCategory.text.trim().isNotEmpty &&
              row.productCategory.text.trim().isNotEmpty &&
              row.turnover.text.trim().isNotEmpty &&
              row.orderQuantity.text.trim().isNotEmpty)
            BuyerBusinessInfo(
              businessCategory: row.businessCategory.text.trim(),
              productCategory: row.productCategory.text.trim(),
              annualBusinessTurnover: row.turnover.text.trim(),
              annualOrderQuantity: row.orderQuantity.text.trim(),
            ),
      ],
      bankInfo: [
        // backend2 requires bankName + accountHolderName + accountNumber +
        // currency on every row (BuyerBankInfo.Validate) — same reasoning
        // as businessInfo above.
        for (final row in _bankRows)
          if (row.bankName.text.trim().isNotEmpty &&
              row.accountHolder.text.trim().isNotEmpty &&
              row.accountNumber.text.trim().isNotEmpty &&
              row.currency.text.trim().isNotEmpty)
            BuyerBankInfo(
              bankName: row.bankName.text.trim(),
              branchName: row.branchName.text.trim(),
              accountHolderName: row.accountHolder.text.trim(),
              accountNumber: row.accountNumber.text.trim(),
              swiftCode: row.swiftCode.text.trim(),
              currency: row.currency.text.trim(),
            ),
      ],
      shippingDestinations: [
        // backend2 requires destinationCountry + address on every row
        // (BuyerShippingDestination.Validate).
        for (final row in _shippingRows)
          if (row.country.text.trim().isNotEmpty &&
              row.address.text.trim().isNotEmpty)
            BuyerShippingDestination(
              destinationCountry: row.country.text.trim(),
              address: row.address.text.trim(),
              portOrigin: row.portOfLoad.text.trim(),
              portDestination: row.portOfDischarge.text.trim(),
            ),
      ],
      settings: BuyerSettings(
        // Payment Term
        paymentSystem: _paymentMethodController.text.trim(),
        creditTerms: _tradeTermsController.text.trim(),
        currency: _paymentCurrencyController.text.trim(),
        // Quality Configuration
        inspectionLevel: _inspectionLevelController.text.trim(),
        inspectionAuthority: _inspectionAuthorityController.text.trim(),
        seasonality: _seasonalityController.text.trim(),
        // Commercial Configuration
        commercialFinance:
            double.tryParse(_commercialFinanceController.text.trim()) ?? 0,
        insuranceCheckedBy: _insuranceCheckedByController.text.trim(),
        insuranceLimit: _num(_insuranceLimitController),
        commercialCurrency: _commercialCurrencyController.text.trim(),
        effectiveDate: _isoDate(_effectiveDate),
        expiryDate: _isoDate(_expireDate),
        creditDays: _int(_creditDaysController),
        approvalDocumentUrl: _approvalDocumentUrl,
        paymentTermsOption: _paymentTermsController.text.trim(),
        // Business Commission %
        commissionPercent: _num(_commissionPercentController),
        buyingHouse: _buyingHouseController.text.trim(),
        exportHouse: _exportHouseController.text.trim(),
        buyingSourcing: _buyingSourcingController.text.trim(),
        fobValue: _num(_fobValueController),
        // Vendor Information
        vendorCode: _vendorIdController.text.trim(),
        vendorExpiryDate: _isoDate(_vendorExpiryDate),
        vendorAnnualCost: _num(_vendorAnnualCostController),
      ),
      sampleDetails: [
        // backend2 requires sampleType and totalQty >= 1 on every row
        // (BuyerSampleDetail.Validate: `required` / `gte=1`).
        for (final row in _sampleRows)
          if (row.sampleType.text.trim().isNotEmpty && _int(row.reqQty) >= 1)
            BuyerSampleDetail(
              sampleType: row.sampleType.text.trim(),
              totalQty: _int(row.reqQty),
            ),
      ],
      auditCompliance: [
        // backend2 requires auditName on every row
        // (BuyerAuditCompliance.Validate); expiryDate/annualCost are
        // optional there.
        for (final row in _auditRows)
          if (row.auditName.text.trim().isNotEmpty)
            BuyerAuditCompliance(
              auditName: row.auditName.text.trim(),
              expiryDate: _isoDate(row.expiryDate),
              annualCost: _num(row.annualCost),
            ),
      ],
      sizeList: [
        // backend2 requires department + productCategory + productType +
        // sizeType on every row (BuyerSizeList.Validate) — a row missing
        // any one of these would 422 and roll back the ENTIRE buyer save,
        // which is why Size List rows could appear to "not reach the
        // database" (the whole request failed, not just this grid).
        for (final row in _sizeRows)
          if (row.department.text.trim().isNotEmpty &&
              row.productCategory.text.trim().isNotEmpty &&
              row.productType.text.trim().isNotEmpty &&
              row.sizeType.text.trim().isNotEmpty)
            BuyerSizeList(
              department: row.department.text.trim(),
              productCategory: row.productCategory.text.trim(),
              productType: row.productType.text.trim(),
              sizeType: row.sizeType.text.trim(),
            ),
      ],
      materials: [
        // backend2 requires materialId or materialName on every row
        // (BuyerMaterial.Validate) — only include rows where an item name
        // was actually entered, same reasoning as the other grids above.
        for (final row in _materialRows)
          if (row.itemName.text.trim().isNotEmpty)
            BuyerMaterial(
              materialName: row.itemName.text.trim(),
              department: row.department.text.trim(),
              itemCategory: row.itemCategory.text.trim(),
              subCategory: row.subCategory.text.trim(),
              supplierName: row.supplier.text.trim(),
              certificateOverrides: row.refProductName.text.trim().isEmpty
                  ? const []
                  : [row.refProductName.text.trim()],
              testRequirementOverrides:
                  row.testRequirementName.text.trim().isEmpty
                  ? const []
                  : [row.testRequirementName.text.trim()],
            ),
      ],
    );
  }

  /// Reads the Buyer Information card's real rendered height after layout
  /// and stores it, triggering the one rebuild needed to size the Document
  /// Management card to match. A no-op once the measured value stabilizes.
  void _measureBuyerInfoCard() {
    if (!mounted) return;
    final height = _buyerInfoCardKey.currentContext?.size?.height;
    if (height != null && height != _buyerInfoCardHeight) {
      setState(() => _buyerInfoCardHeight = height);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingBuyer) {
      return const PageLayout(
        content: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null) {
      return PageLayout(
        content: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Failed to load buyer', style: AppTextStyles.pageTitle),
              const SizedBox(height: 8),
              Text(_loadError!, style: AppTextStyles.tableData),
              const SizedBox(height: 16),
              SecondaryButton(label: 'Retry', onPressed: _loadBuyerForEditing),
            ],
          ),
        ),
      );
    }

    // Laptop retains the desktop form composition. Only phone/tablet widths
    // collapse the form into one column.
    final device = Responsive.getDeviceType(context);
    final isLaptop = device == DeviceType.laptop;
    
    final sectionGap = isLaptop ? 12.0 : 20.0;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _measureBuyerInfoCard(),
    );

    return PageLayout(
      content: SelectableFieldLabels(
        child: SafeArea(
          child: Padding(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                SizedBox(height: sectionGap),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // _buildTopRow(isStacked),
                        // SizedBox(height: sectionGap),
                        // _buildBusinessInfoTable(),
                        // SizedBox(height: sectionGap),
                        // _buildBankInfoTable(),
                        // SizedBox(height: sectionGap),
                        // _buildShippingTable(),
                        // SizedBox(height: sectionGap),
                        // _buildPaymentQualityRow(isStacked),
                        // SizedBox(height: sectionGap),
                        // _buildCommercialConfigCard(isStacked),
                        // SizedBox(height: sectionGap),
                        // _buildBusinessCommissionCard(isStacked),
                        // SizedBox(height: sectionGap),
                        // _buildSampleDetailsTable(),
                        // SizedBox(height: sectionGap),
                        // _buildAuditTable(),
                        // SizedBox(height: sectionGap),
                        // _buildVendorInfoCard(isStacked),
                        // const SizedBox(height: 8),
                        // _buildSizeListTable(),
                        // SizedBox(height: sectionGap),
                        // _buildMaterialsTable(),
                        // SizedBox(height: sectionGap),
                        AddBuyerNewPage(
                          key: _newPageKey,
                          initialClient: _editingClient,
                        ), // NEW
                        SizedBox(height: sectionGap),
                      ],
                    ),         
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Title + breadcrumb on the left, "Save as Draft" (outlined) / "Add New"
  /// (solid black) actions plus the notification/chat icons on the right.
  Widget _buildHeader() {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // HeaderTitle's look, selectable and copyable.
              SelectableOverflowText(
                'Buyer List',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: Responsive.isLaptop(context)
                      ? 16
                      : Responsive.pageTitleStyle(context).fontSize,
                  fontWeight: Responsive.isLaptop(context)
                      ? FontWeight.w600
                      : Responsive.pageTitleStyle(context).fontWeight,
                ),
              ),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: [
                  'Dashboard',
                  'Buyer List',
                  _isEditing ? '' : 'Add Buyer',
                ],
                routes: const ['/dev/dashboard', '/dev/buyer-list'],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_isEditing) ...[
                SecondaryButton(label: 'Cancel', onPressed: () => _goBack()),
                PrimaryButton(
                  label: _isSaving ? 'Updating...' : 'Update Buyer',
                  onPressed: _isSaving ? null : () => _submit(draft: false),
                ),
              ] else
                SaveDraftAndAddNowButtons(
                  onSaveDraft: _isSaving ? null : () => _submit(draft: true),
                  onAddNow: _isSaving ? null : () => _submit(draft: false),
                ),
              NotificationIconButton(onTap: () => _toast('Notifications')),
              ChatIconButton(onTap: () => _toast('Chat')),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 1. Buyer Information  /  2. Document Management
  // ---------------------------------------------------------------------

  Widget _buildTopRow(bool isStacked) {
    final buyerInfo = _sectionCard(
      // Pass null to hide the blue number badge
      title: 'Buyer Information',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Builder(
            builder: (context) {
              final isLaptop = Responsive.isLaptop(context);
              return ImageUploadDropzone(
                title: _isUploadingBuyerPicture
                    ? 'Uploading Buyer Picture...'
                    : 'Upload Buyer Picture',
                fileName: _buyerPictureFileName,
                imageUrl: _buyerPictureUrl,
                isUploading: _isUploadingBuyerPicture,
                compact: isLaptop,
                height: isLaptop ? 136 : 168,
                onChooseFile: _pickBuyerPicture,
              );
            },
          ),
          const SizedBox(height: 16),
          // Row 1
          _fieldsRow([
            LabeledTextField(
              label: 'Buyer Name',
              hintText: 'Enter buyer name',
              controller: _buyerNameController,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
              onChanged: (_) => _clearCeoError('buyerName'),
              errorText: _invalidCeoFields.contains('buyerName')
                  ? 'Buyer Name is required'
                  : null,
            ),
            LabeledTextField(
              label: 'Contact Person Name',
              hintText: 'Enter contact person name',
              controller: _contactPersonController,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
            ),
            LabeledTextField(
              label: 'Email',
              hintText: 'Enter buyer email',
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
            ),
            LabeledTextField(
              label: 'Phone Number',
              hintText: 'Enter buyer phone number',
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
              prefix: _PhoneCountryCodeField(
                value: _phoneCountryCode,
                onChanged: (code) => setState(() => _phoneCountryCode = code),
              ),
            ),
          ], isStacked),
          const SizedBox(height: 16),
          // Row 2
          _fieldsRow([
            LabeledTextField(
              label: 'Website',
              hintText: 'Add buyer website link',
              controller: _websiteController,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
            ),
            _LabeledFilterDropdown(
              label: 'Buyer Group',
              hintText: 'Select your buyer group',
              value: _valueOf(_buyerGroupController),
              options: buyerGroups,
              onChanged: (v) => setState(() => _buyerGroupController.text = v),
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              valueTextStyle: _buyerHintTextStyle,
              fitMenuToOptions: true,
            ),
            _LabeledFilterDropdown(
              label: 'Country',
              hintText: 'Select buyer country',
              value: _valueOf(_countryController),
              options: buyerCountries,
              onChanged: (v) => setState(() {
                _countryController.text = v;
                _phoneCountryCode = _countryPhoneCodes[v] ?? _phoneCountryCode;
              }),
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              valueTextStyle: _buyerHintTextStyle,
            ),
            _LabeledFilterDropdown(
              label: 'Region',
              hintText: 'Select buyer region',
              value: _valueOf(_regionController),
              options: buyerRegions,
              onChanged: (v) => setState(() => _regionController.text = v),
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              valueTextStyle: _buyerHintTextStyle,
            ),
          ], isStacked),
          const SizedBox(height: 16),
          // Row 3
          _fieldsRow([
            LabeledTextField(
              label: 'Headquarters Address',
              hintText: 'Enter your address here...',
              controller: _addressController,
              backgroundColor: AppColors.inputSectionBg,
              height: _row3FieldHeight,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
              maxLines: 4,
              minLines: 4,
            ),
            _MultiSelectChipField(
              label: 'Buyer certificate required',
              hintText: 'Select required certificate',
              selected: _certificateValues,
              options: buyerCertificates,
              onChanged: (values) => setState(
                () => _certificatesController.text = values.join(','),
              ),
              backgroundColor: AppColors.inputSectionBg,
              height: _row3FieldHeight,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
            ),
            _MultiEntryTextField(
              label: 'Brand',
              hintText: 'Enter brand name',
              controller: _brandController,
              values: _brandNames,
              onAdd: _addBrand,
              onRemove: _removeBrand,
              backgroundColor: AppColors.inputSectionBg,
              height: _row3FieldHeight,
              isRequired: true,
              hintStyle: _buyerHintTextStyle,
            ),
            // Same multi-select box as "Buyer certificate required".
            _MultiSelectChipField(
              label: 'Label',
              hintText: 'Select buyer label',
              selected: _labelValues,
              options: buyerLabels,
              onChanged: (values) =>
                  setState(() => _labelController.text = values.join(',')),
              backgroundColor: AppColors.inputSectionBg,
              height: _row3FieldHeight,
              hintStyle: _buyerHintTextStyle,
            ),
          ], isStacked),
        ],
      ),
    );

    final matchHeight = isStacked ? null : _buyerInfoCardHeight;
    final documentManagement = _buildDocumentManagementCard(
      isStacked,
      matchHeight,
    );

    return _fieldsRow(
      [
        SizedBox(
          width: double.infinity,
          child: KeyedSubtree(key: _buyerInfoCardKey, child: buyerInfo),
        ),
        SizedBox(width: double.infinity, child: documentManagement),
      ],
      isStacked,
      gap: 20,
      flexes: const [2, 1],
    );
  }

  /// Document Management card — at least [matchHeight] (the measured
  /// height of the Buyer Information card) when given, with its row gaps
  /// (`spaceBetween`) stretching evenly to fill that height instead of
  /// leaving one block of empty space at the bottom. When the six upload
  /// fields need more room than that (e.g. desktop's taller 50px fields),
  /// the card grows to fit them rather than overflowing.
  Widget _buildDocumentManagementCard(bool isStacked, double? matchHeight) {
    final distribute = matchHeight != null;
    return Builder(
      builder: (context) {
        final isLaptop = Responsive.isLaptop(context);
        final card = Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: matchHeight ?? 0),
          padding: EdgeInsets.all(isLaptop ? 12 : 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(isLaptop ? 6 : 8),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _selectableLabel(
                'Document Management',
                AppTextStyles.pageTitle.copyWith(
                  fontSize: isLaptop ? 14 : 18,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
                isRequired: true,
              ),
              SizedBox(height: isLaptop ? 12 : 16),
              if (_invalidDocumentSlots.isNotEmpty) ...[
                Text(
                  'Please upload all required documents.',
                  style: AppTextStyles.subText.copyWith(color: Colors.red),
                ),
                const SizedBox(height: 8),
              ],
              if (distribute)
                Expanded(child: _uploadGrid(distribute: true))
              else
                _uploadGrid(),
            ],
          ),
        );
        // IntrinsicHeight resolves to max(content height, matchHeight), giving
        // the Column a bounded height for its Expanded/spaceBetween grid.
        return distribute ? IntrinsicHeight(child: card) : card;
      },
    );
  }

  /// One-column list of [_DragDropUploadField]s for the six buyer documents.
  /// When [distribute] is
  /// true (the card is pinned to Buyer Information's measured height), the
  /// row gaps use `spaceBetween` to stretch evenly across the available
  /// height instead of the fixed 16px gap.
  Widget _uploadGrid({bool distribute = false}) {
    final fields = [
      for (var i = 0; i < _docSlots.length; i++)
        _DragDropUploadField(
          label: _docSlots[i].label,
          fileName: _docSlots[i].fileName,
          uploading: _docSlots[i].uploading,
          hasError: _invalidDocumentSlots.contains(_docSlots[i].slot),
          compact: true,
          onTap: () => _pickAndUploadDocument(i),
        ),
    ];

    if (distribute) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [for (final field in fields) field],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < fields.length; i++) ...[
          fields[i],
          if (i != fields.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------
  // 3. Business Information
  // ---------------------------------------------------------------------

  Widget _buildBusinessInfoTable() {
    return _sectionCard(
      title: 'Business Information',
      isRequired: true,
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _businessRows.add(_BusinessInfoRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Business Category', minWidth: 170, isRequired: true),
          _TableColumn('Product Category', minWidth: 170, isRequired: true),
          _TableColumn(
            'Annual Business Turnover',
            minWidth: 200,
            isRequired: true,
          ),
          _TableColumn(
            'Annual Order Quantity',
            minWidth: 190,
            isRequired: true,
          ),
        ],
        rows: [
          for (final row in _businessRows)
            [
              _tableDropdownCell(
                value: _valueOf(row.businessCategory),
                hint: 'Select buyer business category',
                options: buyerCategories,
                onChanged: (v) => setState(() => row.businessCategory.text = v),
              ),
              _tableDropdownCell(
                value: _valueOf(row.productCategory),
                hint: 'Select buyer product category',
                options: buyerProductCategories,
                onChanged: (v) => setState(() => row.productCategory.text = v),
                searchable: true,
              ),
              _tableTextCell(row.turnover, 'Enter annual business turnover'),
              _tableTextCell(row.orderQuantity, 'Enter annual order quantity'),
            ],
        ],
        onDeleteRow: _businessRows.length <= 1
            ? null
            : (i) => setState(() {
                _businessRows[i].dispose();
                _businessRows.removeAt(i);
              }),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 4. Bank Information
  // ---------------------------------------------------------------------

  Widget _buildBankInfoTable() {
    return _sectionCard(
      title: 'Bank Information',
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _bankRows.add(_BankInfoRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Bank Name', minWidth: 160),
          _TableColumn('Branch Name', minWidth: 160),
          _TableColumn('Account Holder Name', minWidth: 190),
          _TableColumn('Account Number', minWidth: 170),
          _TableColumn('SWIFT Code', minWidth: 140),
          _TableColumn('Currency', minWidth: 130),
        ],
        rows: [
          for (final row in _bankRows)
            [
              _tableTextCell(row.bankName, 'Enter bank name'),
              _tableTextCell(row.branchName, 'Enter branch name'),
              _tableTextCell(row.accountHolder, 'Enter account holder'),
              _tableTextCell(
                row.accountNumber,
                'Enter account number',
                keyboardType: TextInputType.number,
              ),
              _tableTextCell(row.swiftCode, 'Enter SWIFT code'),
              _tableDropdownCell(
                value: _valueOf(row.currency),
                hint: 'Select',
                options: buyerCurrencies,
                onChanged: (v) => setState(() => row.currency.text = v),
                leading: _valueOf(row.currency) == null
                    ? null
                    : Text(
                        _currencyFlags[row.currency.text] ?? '🏳️',
                        style: const TextStyle(fontSize: 12),
                      ),
              ),
            ],
        ],
        onDeleteRow: _bankRows.length <= 1
            ? null
            : (i) => setState(() {
                _bankRows[i].dispose();
                _bankRows.removeAt(i);
              }),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 5. Shipping Destination
  // ---------------------------------------------------------------------

  Widget _buildShippingTable() {
    return _sectionCard(
      title: 'Shipping Destination',
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _shippingRows.add(_ShippingRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Destination Country', minWidth: 180),
          _TableColumn('Address', minWidth: 220),
          _TableColumn('Port (Origin)', minWidth: 170),
          _TableColumn('Port (Destination)', minWidth: 170),
        ],
        rows: [
          for (final row in _shippingRows)
            [
              _tableDropdownCell(
                value: _valueOf(row.country),
                hint: 'Select country',
                options: buyerCountries,
                onChanged: (v) => setState(() => row.country.text = v),
              ),
              _tableTextCell(row.address, 'Enter address'),
              _tableDropdownCell(
                value: _valueOf(row.portOfLoad),
                hint: 'Select port',
                options: buyerPorts,
                onChanged: (v) => setState(() => row.portOfLoad.text = v),
              ),
              _tableDropdownCell(
                value: _valueOf(row.portOfDischarge),
                hint: 'Select port',
                options: buyerPorts,
                onChanged: (v) => setState(() => row.portOfDischarge.text = v),
              ),
            ],
        ],
        onDeleteRow: _shippingRows.length <= 1
            ? null
            : (i) => setState(() {
                _shippingRows[i].dispose();
                _shippingRows.removeAt(i);
              }),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 6. Payment Term   /  7. Quality Configuration
  // ---------------------------------------------------------------------

  Widget _buildPaymentQualityRow(bool isStacked) {
    final paymentTerm = _sectionCard(
      title: 'Payment Term',
      child: _fieldsRow([
        _LabeledFilterDropdown(
          label: 'Payment Method',
          hintText: 'Select method',
          value: _valueOf(_paymentMethodController),
          options: buyerPaymentMethods,
          onChanged: (v) => setState(() => _paymentMethodController.text = v),
          backgroundColor: AppColors.inputSectionBg,
        ),
        _LabeledFilterDropdown(
          label: 'Trade Terms',
          hintText: 'Select trade terms',
          value: _valueOf(_tradeTermsController),
          options: buyerTradeTerms,
          onChanged: (v) => setState(() => _tradeTermsController.text = v),
          backgroundColor: AppColors.inputSectionBg,
        ),
        _LabeledFilterDropdown(
          label: 'Currency',
          hintText: 'Select currency',
          value: _valueOf(_paymentCurrencyController),
          options: buyerCurrencies,
          onChanged: (v) => setState(() => _paymentCurrencyController.text = v),
          backgroundColor: AppColors.inputSectionBg,
          leading: Text(
            _currencyFlags[_paymentCurrencyController.text] ?? '🏳️',
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ], isStacked),
    );

    final qualityConfig = _sectionCard(
      title: 'Quality Configuration',
      child: _fieldsRow([
        _LabeledFilterDropdown(
          label: 'Inspection Level',
          hintText: 'Select level',
          value: _valueOf(_inspectionLevelController),
          options: buyerInspectionLevels,
          onChanged: (v) => setState(() => _inspectionLevelController.text = v),
          backgroundColor: AppColors.inputSectionBg,
        ),
        _LabeledFilterDropdown(
          label: 'Inspection Authority',
          hintText: 'Select authority',
          value: _valueOf(_inspectionAuthorityController),
          options: inspectionAuthorities,
          onChanged: (v) =>
              setState(() => _inspectionAuthorityController.text = v),
          backgroundColor: AppColors.inputSectionBg,
        ),
        _LabeledFilterDropdown(
          label: 'Season',
          hintText: 'Select season',
          value: _valueOf(_seasonalityController),
          options: buyerSeasons,
          onChanged: (v) => setState(() => _seasonalityController.text = v),
          backgroundColor: AppColors.inputSectionBg,
        ),
      ], isStacked),
    );

    return _fieldsRow([paymentTerm, qualityConfig], isStacked, gap: 20);
  }

  // ---------------------------------------------------------------------
  // 8. Commercial Configuration
  // ---------------------------------------------------------------------

  Widget _buildCommercialConfigCard(bool isStacked) {
    return _sectionCard(
      title: 'Commercial Configuration',
      isRequired: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_invalidCommercialFields.isNotEmpty) ...[
            Text(
              'Please fill all required commercial configuration fields.',
              style: AppTextStyles.subText.copyWith(color: Colors.red),
            ),
            const SizedBox(height: 8),
          ],
          _fieldsRow([
            _LabeledFilterDropdown(
              label: 'Insurance Checked By',
              hintText: 'Select insurance company name',
              value: _valueOf(_insuranceCheckedByController),
              options: insuranceCompanies,
              onChanged: (v) =>
                  setState(() => _insuranceCheckedByController.text = v),
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hasError: _invalidCommercialFields.contains('insuranceCheckedBy'),
            ),
            LabeledTextField(
              label: 'Insurance Limit',
              hintText: 'Enter insurance limit',
              controller: _insuranceLimitController,
              keyboardType: TextInputType.number,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              errorText: _invalidCommercialFields.contains('insuranceLimit')
                  ? ''
                  : null,
            ),
            _LabeledFilterDropdown(
              label: 'Currency',
              hintText: 'Select currency',
              value: _valueOf(_commercialCurrencyController),
              options: buyerCurrencies,
              onChanged: (v) =>
                  setState(() => _commercialCurrencyController.text = v),
              backgroundColor: AppColors.inputSectionBg,
              leading: Text(
                _currencyFlags[_commercialCurrencyController.text] ?? '🏳️',
                style: const TextStyle(fontSize: 14),
              ),
              isRequired: true,
              hasError: _invalidCommercialFields.contains('currency'),
            ),
            LabeledDateField(
              label: 'Effective Date',
              hintText: 'Select effective date',
              value: _effectiveDate,
              onChanged: (d) => setState(() => _effectiveDate = d),
              backgroundColor: AppColors.inputSectionBg,
              borderColor: AppColors.inputFieldBorder,
              height: 50,
              isRequired: true,
              errorText: _invalidCommercialFields.contains('effectiveDate')
                  ? ''
                  : null,
            ),
          ], isStacked),
          const SizedBox(height: 16),
          _fieldsRow([
            LabeledDateField(
              label: 'Expiry Date',
              hintText: 'Select expiry date',
              value: _expireDate,
              onChanged: (d) => setState(() => _expireDate = d),
              backgroundColor: AppColors.inputSectionBg,
              borderColor: AppColors.inputFieldBorder,
              height: 50,
              isRequired: true,
              errorText: _invalidCommercialFields.contains('expiryDate')
                  ? ''
                  : null,
            ),
            LabeledTextField(
              label: 'Credit Days',
              hintText: 'Enter credit days',
              controller: _creditDaysController,
              keyboardType: TextInputType.number,
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              errorText: _invalidCommercialFields.contains('creditDays')
                  ? ''
                  : null,
            ),
            _DragDropUploadField(
              label: 'Approval Document',
              fileName: _approvalDocumentFileName,
              uploading: _isUploadingApprovalDocument,
              hasError: _invalidCommercialFields.contains('approvalDocument'),
              onTap: _pickAndUploadApprovalDocument,
              isRequired: true,
            ),
            _LabeledFilterDropdown(
              label: 'Payment Terms',
              hintText: 'Select payment terms',
              value: _valueOf(_paymentTermsController),
              options: buyerPaymentMethods,
              onChanged: (v) =>
                  setState(() => _paymentTermsController.text = v),
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              hasError: _invalidCommercialFields.contains('paymentTerms'),
            ),
            // Commercial and Finance — saved as a number on
            // BuyerSettings.commercialFinance.
            LabeledTextField(
              label: 'Commercial and Finance',
              hintText: 'Enter commercial and finance',
              controller: _commercialFinanceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: decimalInputFormatters,
              // Display-only '%' marker; the saved value stays a plain number.
              suffix: Text(
                '%',
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              backgroundColor: AppColors.inputSectionBg,
              isRequired: true,
              onChanged: (_) {
                _clearCeoError('commercialFinance');
                _clearCeoError('commercialFinanceMax');
              },
              errorText: _invalidCeoFields.contains('commercialFinance')
                  ? 'Commercial and Finance is required'
                  : _invalidCeoFields.contains('commercialFinanceMax')
                  ? 'Must be at most $_maxCommercialFinanceText%'
                  : null,
            ),
          ], isStacked),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 9. Business Commission %
  // ---------------------------------------------------------------------

  Widget _buildBusinessCommissionCard(bool isStacked) {
    return _sectionCard(
      title: 'Business Commission %',
      child: _fieldsRow([
        LabeledTextField(
          label: 'Commission %',
          hintText: 'Enter %',
          controller: _commissionPercentController,
          keyboardType: TextInputType.number,
          backgroundColor: AppColors.inputSectionBg,
          isRequired: true,
          onChanged: (_) => _clearCeoError('commissionPercent'),
          errorText: _invalidCeoFields.contains('commissionPercent')
              ? 'Commission % is required'
              : null,
        ),
        LabeledTextField(
          label: 'Buying House',
          hintText: 'Enter buying house',
          controller: _buyingHouseController,
          backgroundColor: AppColors.inputSectionBg,
        ),
        LabeledTextField(
          label: 'Export House',
          hintText: 'Enter export house',
          controller: _exportHouseController,
          backgroundColor: AppColors.inputSectionBg,
        ),
        LabeledTextField(
          label: 'Buying / Sourcing',
          hintText: 'Enter buying / sourcing',
          controller: _buyingSourcingController,
          backgroundColor: AppColors.inputSectionBg,
        ),
        LabeledTextField(
          label: 'FOB Value',
          hintText: 'Enter FOB value',
          controller: _fobValueController,
          keyboardType: TextInputType.number,
          backgroundColor: AppColors.inputSectionBg,
        ),
      ], isStacked),
    );
  }

  // ---------------------------------------------------------------------
  // 10. Sample Details
  // ---------------------------------------------------------------------

  Widget _buildSampleDetailsTable() {
    final total = _sampleRows.fold<double>(
      0,
      (sum, row) => sum + (double.tryParse(row.reqQty.text) ?? 0),
    );

    return _sectionCard(
      title: 'Sample Details',
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _sampleRows.add(_SampleDetailRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Sample Type', minWidth: 200),
          _TableColumn('Req Qty', minWidth: 150),
        ],
        rows: [
          for (final row in _sampleRows)
            [
              _tableDropdownCell(
                value: _valueOf(row.sampleType),
                hint: 'Select type',
                options: buyerSampleTypes,
                onChanged: (v) => setState(() => row.sampleType.text = v),
              ),
              _tableTextCell(
                row.reqQty,
                'Enter qty',
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
              ),
            ],
        ],
        onDeleteRow: _sampleRows.length <= 1
            ? null
            : (i) => setState(() {
                _sampleRows[i].dispose();
                _sampleRows.removeAt(i);
              }),
        footerCells: [
          Text(
            'Total',
            style: AppTextStyles.tableHeader.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            total == total.roundToDouble()
                ? total.toStringAsFixed(0)
                : total.toStringAsFixed(2),
            style: AppTextStyles.tableHeader.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 11. Audit & Compliance List
  // ---------------------------------------------------------------------

  Widget _buildAuditTable() {
    return _sectionCard(
      title: 'Audit & Compliance List',
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _auditRows.add(_AuditRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Audit Name', minWidth: 190),
          _TableColumn('Expiry Date', minWidth: 160),
          _TableColumn('Annual Cost', minWidth: 160),
        ],
        rows: [
          for (final row in _auditRows)
            [
              _tableTextCell(row.auditName, 'Enter audit name'),
              _TableDateCell(
                value: row.expiryDate,
                onChanged: (d) => setState(() => row.expiryDate = d),
              ),
              _tableTextCell(
                row.annualCost,
                'Enter annual cost',
                keyboardType: TextInputType.number,
              ),
            ],
        ],
        onDeleteRow: _auditRows.length <= 1
            ? null
            : (i) => setState(() {
                _auditRows[i].dispose();
                _auditRows.removeAt(i);
              }),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 12. Size List
  // ---------------------------------------------------------------------

  Widget _buildSizeListTable() {
    return _sectionCard(
      title: 'Size List',
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _sizeRows.add(_SizeRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Department', minWidth: 160),
          _TableColumn('Product Category', minWidth: 170),
          _TableColumn('Product Type', minWidth: 150),
          _TableColumn('Size Type', minWidth: 170),
        ],
        rows: [
          for (final row in _sizeRows)
            [
              _tableDropdownCell(
                value: _valueOf(row.department),
                hint: 'Select department',
                options: sizeListDepartments,
                onChanged: (v) => setState(() => row.department.text = v),
              ),
              _tableDropdownCell(
                value: _valueOf(row.productCategory),
                hint: 'Select category',
                options: buyerProductCategories,
                onChanged: (v) => setState(() => row.productCategory.text = v),
                searchable: true,
              ),
              _tableDropdownCell(
                value: _valueOf(row.productType),
                hint: 'Select type',
                options: sizeListProductTypes,
                onChanged: (v) => setState(() => row.productType.text = v),
              ),
              // Size Type accepts several types per row, so it is a
              // multi-select box (chips + checkbox menu) rather than a plain
              // single-pick dropdown; the picks are stored comma-joined, the
              // same way the Buyer Information multi-selects store theirs.
              _tableMultiSelectCell(
                controller: row.sizeType,
                hint: 'Select size type',
                options: sizeListSizeTypes,
              ),
            ],
        ],
        onDeleteRow: _sizeRows.length <= 1
            ? null
            : (i) => setState(() {
                _sizeRows[i].dispose();
                _sizeRows.removeAt(i);
              }),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 13. Materials List
  // ---------------------------------------------------------------------

  Widget _buildMaterialsTable() {
    return _sectionCard(
      title: 'Materials List',
      trailing: SmallAddCircleButton(
        size: 26,
        onTap: () => setState(() => _materialRows.add(_MaterialRow())),
      ),
      child: _EditableTable(
        columns: const [
          _TableColumn('Department', minWidth: 150),
          _TableColumn('Item Category', minWidth: 160),
          _TableColumn('Sub Category', minWidth: 150),
          _TableColumn('Item Name', minWidth: 160),
          _TableColumn('Certificate Name', minWidth: 170),
          _TableColumn('Test Requirement Name', minWidth: 170),
          _TableColumn('Nominated Supplier', minWidth: 180),
        ],
        rows: [
          for (final row in _materialRows)
            [
              _tableTextCell(row.department, 'Enter department'),
              _tableDropdownCell(
                value: _valueOf(row.itemCategory),
                hint: 'Select category',
                options: materialItemCategories,
                onChanged: (v) => setState(() => row.itemCategory.text = v),
              ),
              _tableTextCell(row.subCategory, 'Enter sub category'),
              _tableTextCell(row.itemName, 'Enter item'),
              _tableTextCell(row.refProductName, 'Enter certificate name'),
              _tableTextCell(
                row.testRequirementName,
                'Enter test requirement name',
              ),
              _tableTextCell(row.supplier, 'Enter nominated supplier'),
            ],
        ],
        onDeleteRow: _materialRows.length <= 1
            ? null
            : (i) => setState(() {
                _materialRows[i].dispose();
                _materialRows.removeAt(i);
              }),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 14. Vendor Information
  // ---------------------------------------------------------------------

  Widget _buildVendorInfoCard(bool isStacked) {
    return _sectionCard(
      title: 'Vendor Information',
      child: _fieldsRow([
        LabeledTextField(
          label: 'Vendor ID',
          hintText: 'Enter vendor ID',
          controller: _vendorIdController,
          backgroundColor: AppColors.inputSectionBg,
        ),
        LabeledDateField(
          label: 'Expiry Date',
          hintText: '',
          value: _vendorExpiryDate,
          onChanged: (d) => setState(() => _vendorExpiryDate = d),
          backgroundColor: AppColors.inputSectionBg,
          borderColor: AppColors.inputFieldBorder,
          height: 50,
        ),
        LabeledTextField(
          label: 'Annual Cost',
          hintText: 'Enter annual cost',
          controller: _vendorAnnualCostController,
          keyboardType: TextInputType.number,
          backgroundColor: AppColors.inputSectionBg,
        ),
      ], isStacked),
    );
  }

  // ---------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------

  /// Section card wrapping every form/table section, e.g. "Buyer
  /// Information" — matches the bordered [AppColors.surface] card chrome
  /// the rest of the app's forms use.
  Widget _sectionCard({
    required String title,
    required Widget child,
    Widget? trailing,
    bool isRequired = false,
  }) {
    return Builder(
      builder: (context) {
        final isLaptop = Responsive.isLaptop(context);
        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(isLaptop ? 12 : 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(isLaptop ? 6 : 8),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: _selectableLabel(
                      title,
                      AppTextStyles.pageTitle.copyWith(
                        fontSize: isLaptop ? 14 : 18,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                      isRequired: isRequired,
                    ),
                  ),
                  if (trailing != null) ...[
                    SizedBox(width: isLaptop ? 8 : 10),
                    trailing,
                  ],
                ],
              ),
              SizedBox(height: isLaptop ? 12 : 16),
              child,
            ],
          ),
        );
      },
    );
  }

  /// Lays [fields] out in a [Row] (proportioned via [flexes] when given,
  /// otherwise split evenly) that collapses into a stacked [Column] once
  /// [isStacked] — matches the responsive field-row pattern used across the
  /// order-book/cost-sheet forms.
  Widget _fieldsRow(
    List<Widget> fields,
    bool isStacked, {
    double gap = 16,
    List<int>? flexes,
  }) {
    return Builder(
      builder: (context) {
        final effectiveGap = Responsive.isLaptop(context) ? gap * .75 : gap;
        if (isStacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < fields.length; i++) ...[
                fields[i],
                if (i != fields.length - 1) SizedBox(height: effectiveGap),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < fields.length; i++) ...[
              Expanded(flex: flexes == null ? 1 : flexes[i], child: fields[i]),
              if (i != fields.length - 1) SizedBox(width: effectiveGap),
            ],
          ],
        );
      },
    );
  }

  Widget _tableTextCell(
    TextEditingController controller,
    String hint, {
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
  }) {
    // Regular/12px, matching the table's dropdown cells — built directly on
    // TextField (rather than the shared TableTextField, which renders at
    // 16px/w500) so cell text stays visually consistent across this table.
    return Builder(
      builder: (context) {
        final isLaptop = Responsive.isLaptop(context);
        final cellTextStyle = AppTextStyles.dropdownLabel.copyWith(
          fontSize: isLaptop ? 10 : 12,
          fontWeight: FontWeight.w400,
          height: 1.2,
        );
        return Container(
          decoration: BoxDecoration(
            color: AppColors.inputSectionBg,
            border: Border.all(color: AppColors.border),
          ),
          child: SizedBox(
            height: isLaptop ? 34 : 40,
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              keyboardType: keyboardType,
              style: cellTextStyle,
              cursorColor: AppColors.primary,
              decoration: InputDecoration(
                isDense: true,
                hintText: hint,
                hintStyle: cellTextStyle.copyWith(
                  color: AppColors.textSecondary,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: isLaptop ? 8 : 12,
                  vertical: isLaptop ? 7 : 10,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Multi-select variant of [_tableDropdownCell]: the cell shows one chip per
  /// pick and opens a menu whose rows stay open, so several options can be
  /// ticked in one visit. The picks live in [controller] as a comma-joined
  /// string.
  Widget _tableMultiSelectCell({
    required TextEditingController controller,
    required String hint,
    required List<String> options,
  }) {
    final selected = controller.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    // Reuses the plain dropdown cell's chrome and searchable, open-below menu;
    // `selectedValues` is what turns that menu into a checkbox multi-select.
    return _tableDropdownCell(
      value: selected.isEmpty ? null : selected.join(', '),
      hint: hint,
      options: options,
      onChanged: (_) {},
      selectedValues: selected,
      onSelectionChanged: (values) =>
          setState(() => controller.text = values.join(',')),
    );
  }

  Widget _tableDropdownCell({
    required String? value,
    required String hint,
    required List<String> options,
    required ValueChanged<String> onChanged,
    Widget? leading,
    bool searchable = true,
    List<String>? selectedValues,
    ValueChanged<List<String>>? onSelectionChanged,
  }) {
    return Builder(
      builder: (context) {
        final isLaptop = Responsive.isLaptop(context);
        return DecoratedBox(
          // FilterDropdownWidget's own `borderColor` paints all four sides
          // alike; this adds the extra, distinctly-toned left edge on top.
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: Color(0x0A000000))),
          ),
          child: FilterDropdownWidget(
            label: value ?? hint,
            options: options,
            onSelected: onChanged,
            width: double.infinity,
            height: isLaptop ? 34 : 40,
            borderRadius: 0,
            // The default padding (13.5/16) is sized for the taller 50px form
            // fields; at this cell's 40px height it left the box's visible edge
            // and content far inset from the actual column boundary.
            padding: EdgeInsets.symmetric(
              horizontal: isLaptop ? 8 : 12,
              vertical: isLaptop ? 7 : 9,
            ),
            leading: leading,
            backgroundColor: AppColors.inputSectionBg,
            // AppColors.inputFieldBorder is only ~10% opacity — practically
            // invisible against inputSectionBg, so the box read as edgeless. Use
            // the same visible grey as the table's own grid lines instead.
            borderColor: AppColors.border,
            labelStyle: AppTextStyles.dropdownLabel.copyWith(
              fontSize: isLaptop ? 10 : 12,
              fontWeight: FontWeight.w400,
              height: 1.2,
              color: value == null
                  ? AppColors.textSecondary
                  : AppColors.textLabel,
            ),
            searchable: searchable,
            selectedValues: selectedValues,
            onSelectionChanged: onSelectionChanged,
            trailing: _buyerChevron(),
            // Inside a table an upward menu hides the row being edited and the
            // column headers; keep it dropping down from the cell.
            forceOpenBelow: true,
          ),
        );
      },
    );
  }
}

Widget _requiredFieldLabel(String label, bool isRequired) => Builder(
  builder: (context) {
    final isLaptop = Responsive.isLaptop(context);
    final style = AppTextStyles.fieldLabel.copyWith(
      fontSize: isLaptop ? 12 : null,
      fontWeight: isLaptop ? FontWeight.w500 : null,
      height: 1.2,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _selectableLabel(label, style, isRequired: isRequired),
    );
  },
);

/// A title or label that can be selected and copied in full
/// ([SelectableOverflowText]), with the red " *" after it when required.
Widget _selectableLabel(
  String text,
  TextStyle style, {
  bool isRequired = false,
}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Flexible(child: SelectableOverflowText(text, style: style)),
    if (isRequired) Text(' *', style: style.copyWith(color: Colors.red)),
  ],
);

/// A [FilterDropdownWidget] with a form-field label above it, e.g. "Country"
/// — pairs the app's existing dropdown chrome with the label-above pattern
/// the rest of this form uses (mirrors [AddPoPage]'s private helper).
class _LabeledFilterDropdown extends StatelessWidget {
  final String label;
  final String hintText;
  final String? value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final Color? backgroundColor;
  final double? height;
  final Widget? leading;
  final bool isRequired;
  final TextStyle? valueTextStyle;
  final bool hasError;

  /// Widens the open menu to fit the longest option, so long names read in
  /// full instead of ending in "…".
  final bool fitMenuToOptions;

  const _LabeledFilterDropdown({
    required this.label,
    required this.hintText,
    required this.value,
    required this.options,
    required this.onChanged,
    this.backgroundColor,
    this.height,
    this.leading,
    this.isRequired = false,
    this.valueTextStyle,
    this.hasError = false,
    this.fitMenuToOptions = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final baseTextStyle = valueTextStyle ?? AppTextStyles.dropdownLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _requiredFieldLabel(label, isRequired),
        FilterDropdownWidget(
          label: value ?? hintText,
          options: options,
          onSelected: onChanged,
          width: double.infinity,
          height: height ?? 50,
          leading: leading,
          backgroundColor: backgroundColor ?? AppColors.dropdownBg,
          borderColor: hasError ? Colors.red : AppColors.dropdownBorder,
          labelStyle: baseTextStyle.copyWith(
            fontSize: isLaptop ? 10 : baseTextStyle.fontSize,
            fontWeight: isLaptop ? FontWeight.w400 : baseTextStyle.fontWeight,
            height: 1.2,
            color: value == null
                ? AppColors.textSecondary
                : AppColors.textLabel,
          ),
          trailing: _buyerChevron(),
          searchable: true,
          fitMenuToOptions: fitMenuToOptions,
        ),
      ],
    );
  }
}

/// Free-text multi-entry field used for buyer brands. Pressing Enter turns
/// the current text into a removable chip.
class _MultiEntryTextField extends StatelessWidget {
  final String label;
  final String hintText;
  final TextEditingController controller;
  final List<String> values;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;
  final Color? backgroundColor;
  final double height;
  final bool isRequired;
  final TextStyle? hintStyle;

  const _MultiEntryTextField({
    required this.label,
    required this.hintText,
    required this.controller,
    required this.values,
    required this.onAdd,
    required this.onRemove,
    this.backgroundColor,
    this.height = 50,
    this.isRequired = false,
    this.hintStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _requiredFieldLabel(label, isRequired),
        Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: backgroundColor ?? AppColors.inputSectionBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.inputFieldBorder),
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (values.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final value in values)
                        _CertificateChip(
                          label: value,
                          onRemove: () => onRemove(value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                ],
                SizedBox(
                  height: 40,
                  child: TextField(
                    controller: controller,
                    textInputAction: TextInputAction.done,
                    onSubmitted: onAdd,
                    style: AppTextStyles.dropdownLabel.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    cursorColor: AppColors.primary,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: hintText,
                      hintStyle:
                          hintStyle ??
                          AppTextStyles.dropdownLabel.copyWith(
                            color: AppColors.textSecondary,
                          ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Multi-select field for "Buyer certificate required": an [InputDecorator]-
/// styled box showing the selected options as removable grey [Chip]s (red
/// "x" to remove); tapping the box opens a menu of the remaining options to
/// add one at a time.
class _MultiSelectChipField extends StatelessWidget {
  final String label;
  final String hintText;
  final List<String> selected;
  final List<String> options;
  final ValueChanged<List<String>> onChanged;
  final Color? backgroundColor;
  final double height;
  final bool isRequired;
  final TextStyle? hintStyle;

  const _MultiSelectChipField({
    required this.label,
    required this.hintText,
    required this.selected,
    required this.options,
    required this.onChanged,
    this.backgroundColor,
    this.height = 50,
    this.isRequired = false,
    this.hintStyle,
  });

  Future<void> _pickMore(BuildContext context) async {
    final available = options.where((o) => !selected.contains(o)).toList();
    if (available.isEmpty) return;

    final box = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(Offset(0, box.size.height), ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );

    final picked = await showMenu<String>(
      context: context,
      position: position,
      items: [
        for (final o in available)
          PopupMenuItem<String>(value: o, child: Text(o)),
      ],
    );
    if (picked != null) onChanged([...selected, picked]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _requiredFieldLabel(label, isRequired),
        Builder(
          builder: (context) => InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => _pickMore(context),
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: backgroundColor ?? AppColors.inputSectionBg,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.inputFieldBorder),
              ),
              // `start` (rather than `center`) keeps the dropdown chevron
              // pinned to the box's first row even when [height] is grown to
              // match a taller sibling field (e.g. a multiline address).
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    // Chips + hint wrap normally within this reserved width —
                    // they never run under the chevron icon (it sits outside
                    // this Expanded, in its own fixed-width slot). Once a
                    // word/chip would reach that icon, it wraps to the next
                    // line below instead of overlapping it.
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final cert in selected)
                            _CertificateChip(
                              label: cert,
                              onRemove: () => onChanged(
                                selected.where((c) => c != cert).toList(),
                              ),
                            ),
                          Text(
                            hintText,
                            style:
                                hintStyle ??
                                AppTextStyles.dropdownLabel.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buyerChevron(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One selected pill for [_MultiSelectChipField], e.g. "BSCI ✕" — 20px tall,
/// fully rounded, [AppColors.flagBg] grey fill, with a small red "x" to
/// remove it.
class _CertificateChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _CertificateChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.only(top: 2, right: 8, bottom: 2, left: 8),
      decoration: const BoxDecoration(
        color: AppColors.flagBg,
        borderRadius: BorderRadius.all(Radius.circular(999)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: AppTextStyles.badgeText.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onRemove,
            child: const Icon(Icons.close, size: 12, color: Colors.red),
          ),
        ],
      ),
    );
  }
}

/// One column definition for [_EditableTable]: its header label and the
/// minimum width it needs before the table falls back to horizontal scroll.
class _TableColumn {
  final String label;
  final double minWidth;
  final bool isRequired;

  const _TableColumn(
    this.label, {
    this.minWidth = 150,
    this.isRequired = false,
  });
}

/// Compact editable data table shared by every table-shaped section on this
/// form (Business Information, Bank Information, Shipping Destination,
/// Sample Details, Audit & Compliance List, Size List, Materials List).
/// Always renders a leading "#" serial-number column and a trailing "Action"
/// (delete) column around the caller's [columns]/[rows]. Flexes its columns
/// to fill the card width when there's room, matching [AddPoSection]'s mini
/// table; falls back to a fixed-width horizontal scroll otherwise so cells
/// never get squeezed unreadably narrow. Pass [footerCells] (one widget per
/// column) for a trailing totals row, e.g. Sample Details' "Total".
class _EditableTable extends StatelessWidget {
  final List<_TableColumn> columns;
  final List<List<Widget>> rows;
  final ValueChanged<int>? onDeleteRow;
  final List<Widget>? footerCells;
  final double actionWidth;
  final double indexWidth;

  const _EditableTable({
    required this.columns,
    required this.rows,
    this.onDeleteRow,
    this.footerCells,
    this.actionWidth = 64,
    this.indexWidth = 44,
  });

  double _scaleWidth(BuildContext context, double width) =>
      Responsive.isLaptop(context) ? width * .72 : width;

  double _minWidth(BuildContext context) =>
      _scaleWidth(context, indexWidth) +
      columns.fold<double>(
        0,
        (sum, c) => sum + _scaleWidth(context, c.minWidth),
      ) +
      _scaleWidth(context, actionWidth);

  TextStyle _headerTextStyle(BuildContext context) =>
      AppTextStyles.tableHeader.copyWith(
        fontSize: Responsive.isLaptop(context) ? 10 : 14,
        fontWeight: FontWeight.w500,
        height: 1.2,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      // clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minWidth = _minWidth(context);
          final fitsFlex = constraints.maxWidth >= minWidth;
          final table = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, fitsFlex),
              for (var i = 0; i < rows.length; i++)
                _row(
                  context,
                  rows[i],
                  i,
                  fitsFlex,
                  isLast: i == rows.length - 1 && footerCells == null,
                ),
              if (footerCells != null) _footer(context, fitsFlex),
            ],
          );
          return fitsFlex
              ? table
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: minWidth, child: table),
                );
        },
      ),
    );
  }

  /// Wraps a cell's content in a right-hand divider (skipped on the row's
  /// last cell, since the table's own outer border already closes it off)
  /// so every column reads as a distinct boxed cell — vertical grid lines to
  /// go with the horizontal ones between rows.
  Widget _cellSlot(
    double width,
    bool fitsFlex,
    Widget child, {
    bool showDivider = true,
  }) {
    final content = showDivider
        ? DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: child,
          )
        : child;
    return fitsFlex
        ? Expanded(flex: width.round(), child: content)
        : SizedBox(width: width, child: content);
  }

  Widget _header(BuildContext context, bool fitsFlex) {
    final isLaptop = Responsive.isLaptop(context);
    final cellHeight = isLaptop ? 34.0 : 44.0;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(
          left: BorderSide(color: Color(0x0A000000)),
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        children: [
          _cellSlot(
            _scaleWidth(context, indexWidth),
            fitsFlex,
            Container(
              height: cellHeight,
              alignment: Alignment.center,
              child: _selectableLabel('#', _headerTextStyle(context)),
            ),
          ),
          for (final col in columns)
            _cellSlot(
              _scaleWidth(context, col.minWidth),
              fitsFlex,
              Container(
                height: cellHeight,
                padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 12),
                alignment: Alignment.center,
                child: _selectableLabel(
                  col.label,
                  _headerTextStyle(context),
                  isRequired: col.isRequired,
                ),
              ),
            ),
          _cellSlot(
            _scaleWidth(context, actionWidth),
            fitsFlex,
            Container(
              height: cellHeight,
              alignment: Alignment.center,
              child: _selectableLabel('Action', _headerTextStyle(context)),
            ),
            showDivider: false,
          ),
        ],
      ),
    );
  }

  // Data cells are a 40px field, filling the cell edge-to-edge (no padding)
  // so the field's own box is flush with the column dividers and row lines
  // rather than floating with a gap around it. The "#" and Action cells
  // carry no such field, so they're given this same explicit height to stay
  // aligned with the rest of the row.
  Widget _row(
    BuildContext context,
    List<Widget> cells,
    int index,
    bool fitsFlex, {
    required bool isLast,
  }) {
    final isLaptop = Responsive.isLaptop(context);
    final rowContentHeight = isLaptop ? 34.0 : 40.0;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0x0A000000),
        border: Border(
          bottom: isLast
              ? BorderSide.none
              : const BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _cellSlot(
            _scaleWidth(context, indexWidth),
            fitsFlex,
            SizedBox(
              height: rowContentHeight,
              child: Center(
                child: Text(
                  '${index + 1}',
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: isLaptop ? 10 : null,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          for (var i = 0; i < cells.length; i++)
            _cellSlot(
              _scaleWidth(context, columns[i].minWidth),
              fitsFlex,
              cells[i],
            ),
          _cellSlot(
            _scaleWidth(context, actionWidth),
            fitsFlex,
            SizedBox(
              height: rowContentHeight,
              child: Center(
                child: DeleteIconButton(
                  onTap: onDeleteRow == null ? null : () => onDeleteRow!(index),
                ),
              ),
            ),
            showDivider: false,
          ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context, bool fitsFlex) {
    final cells = footerCells!;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _cellSlot(
            _scaleWidth(context, indexWidth),
            fitsFlex,
            const SizedBox(height: 44),
          ),
          for (var i = 0; i < cells.length; i++)
            _cellSlot(
              _scaleWidth(context, columns[i].minWidth),
              fitsFlex,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: cells[i],
              ),
            ),
          _cellSlot(
            _scaleWidth(context, actionWidth),
            fitsFlex,
            const SizedBox(height: 44),
            showDivider: false,
          ),
        ],
      ),
    );
  }
}

/// Compact date-picker cell for [_EditableTable] rows, e.g. Audit &
/// Compliance List's "Expiry Date" column.
class _TableDateCell extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  const _TableDateCell({required this.value, required this.onChanged});

  String _formatDate(DateTime d) {
    const months = [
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
    return '${d.day} ${months[d.month - 1]}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    return InkWell(
      onTap: () async {
        final picked = await showDialog<DateTime>(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              child: CalendarWidget(
                initialDate: value ?? DateTime.now(),
                onDateChanged: (d) => Navigator.of(context).pop(d),
              ),
            ),
          ),
        );
        if (picked != null) onChanged(picked);
      },
      child: Container(
        height: isLaptop ? 34 : 40,
        padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 12),
        decoration: BoxDecoration(
          color: AppColors.inputSectionBg,
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value == null ? '' : _formatDate(value!),
                style: AppTextStyles.dropdownLabel.copyWith(
                  fontSize: isLaptop ? 10 : 12,
                  color: value == null
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Image.asset(
              'assets/icons/calander.png',
              width: isLaptop ? 14 : 24,
              height: isLaptop ? 14 : 24,
              color: const Color.fromARGB(255, 0, 0, 0),
            ),
          ],
        ),
      ),
    );
  }
}

/// A [_EditableTable] cell rendered as a clickable link (blue, underlined
/// text) rather than a plain input — e.g. Materials List's "Ref Product
/// Name", which references another record instead of taking free text.
class _TableLinkTextCell extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final VoidCallback onTap;

  const _TableLinkTextCell({
    required this.controller,
    required this.hint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.inputSectionBg,
          border: Border.all(color: AppColors.border),
        ),
        alignment: Alignment.centerLeft,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final hasValue = value.text.isNotEmpty;
            return Text(
              hasValue ? value.text : hint,
              style: hasValue
                  ? AppTextStyles.tableLink.copyWith(
                      fontSize: 12,
                      decoration: TextDecoration.underline,
                    )
                  : AppTextStyles.dropdownLabel.copyWith(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
          },
        ),
      ),
    );
  }
}

/// One buyer-document upload slot for the Document Management grid —
/// [slot] is which of Buyer.Documents' six URL fields this maps onto.
class _DocSlot {
  final BuyerDocumentSlot slot;
  String? fileName;
  String url = '';
  bool uploading = false;

  _DocSlot(this.slot);

  String get label => slot.label;
}

// ---------------------------------------------------------------------
// Row models — one editable-controller bundle per table row.
// ---------------------------------------------------------------------

class _BusinessInfoRow {
  final businessCategory = TextEditingController();
  final productCategory = TextEditingController();
  final turnover = TextEditingController();
  final orderQuantity = TextEditingController();

  void dispose() {
    businessCategory.dispose();
    productCategory.dispose();
    turnover.dispose();
    orderQuantity.dispose();
  }
}

class _BankInfoRow {
  final bankName = TextEditingController();
  final branchName = TextEditingController();
  final accountHolder = TextEditingController();
  final accountNumber = TextEditingController();
  final swiftCode = TextEditingController();
  final currency = TextEditingController();

  void dispose() {
    bankName.dispose();
    branchName.dispose();
    accountHolder.dispose();
    accountNumber.dispose();
    swiftCode.dispose();
    currency.dispose();
  }
}

class _ShippingRow {
  final country = TextEditingController();
  final address = TextEditingController();
  final portOfLoad = TextEditingController();
  final portOfDischarge = TextEditingController();

  void dispose() {
    country.dispose();
    address.dispose();
    portOfLoad.dispose();
    portOfDischarge.dispose();
  }
}

class _SampleDetailRow {
  final sampleType = TextEditingController();
  final reqQty = TextEditingController();

  void dispose() {
    sampleType.dispose();
    reqQty.dispose();
  }
}

class _AuditRow {
  final auditName = TextEditingController();
  DateTime? expiryDate;
  final annualCost = TextEditingController();

  void dispose() {
    auditName.dispose();
    annualCost.dispose();
  }
}

class _SizeRow {
  final department = TextEditingController();
  final productCategory = TextEditingController();
  final productType = TextEditingController();
  final sizeType = TextEditingController();

  void dispose() {
    department.dispose();
    productCategory.dispose();
    productType.dispose();
    sizeType.dispose();
  }
}

class _MaterialRow {
  final BuyerMaterial? original;
  final department = TextEditingController();
  final itemCategory = TextEditingController();
  final subCategory = TextEditingController();
  final itemName = TextEditingController();
  final refProductName = TextEditingController();
  final testRequirementName = TextEditingController();
  final supplier = TextEditingController();

  _MaterialRow({this.original});

  bool get hasValue =>
      original != null ||
      [
        department,
        itemCategory,
        subCategory,
        itemName,
        refProductName,
        supplier,
      ].any((controller) => controller.text.trim().isNotEmpty);

  void dispose() {
    department.dispose();
    itemCategory.dispose();
    subCategory.dispose();
    itemName.dispose();
    refProductName.dispose();
    testRequirementName.dispose();
    supplier.dispose();
  }
}

class _PhoneCountryCodeField extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _PhoneCountryCodeField({required this.value, required this.onChanged});

  static const _countries = <String, (String flag, String code)>{
    'BD': ('🇧🇩', '+880'),
    'US': ('🇺🇸', '+1'),
    'CA': ('🇨🇦', '+1'),
    'GB': ('🇬🇧', '+44'),
    'DE': ('🇩🇪', '+49'),
    'FR': ('🇫🇷', '+33'),
    'IN': ('🇮🇳', '+91'),
    'CN': ('🇨🇳', '+86'),
    'AU': ('🇦🇺', '+61'),
    'AE': ('🇦🇪', '+971'),
  };

  @override
  Widget build(BuildContext context) {
    final country = _countries[value] ?? _countries['BD']!;
    return PopupMenuButton<String>(
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final entry in _countries.entries)
          PopupMenuItem(
            value: entry.key,
            child: Text('${entry.value.$1} ${entry.key} (${entry.value.$2})'),
          ),
      ],
      child: Container(
        height: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: const BoxDecoration(
          color: Color(0xFFE9E9E9),
          border: Border(right: BorderSide(color: AppColors.border)),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(6),
            bottomLeft: Radius.circular(6),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(country.$1, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191919),
              ),
            ),
            const SizedBox(width: 4),
            _buyerChevron(),
          ],
        ),
      ),
    );
  }
}

/// Exact visual match for the "Drop files here" upload component — shows the
/// picked/uploaded [fileName] once one exists, or an upload spinner while
/// [uploading] is true.
class _DragDropUploadField extends StatelessWidget {
  final String label;
  final String? fileName;
  final bool uploading;
  final bool hasError;
  final bool isRequired;
  final bool compact;
  final VoidCallback onTap;

  const _DragDropUploadField({
    required this.label,
    required this.onTap,
    this.fileName,
    this.uploading = false,
    this.hasError = false,
    this.isRequired = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final useCompactLayout = isLaptop && compact;
    final hasFile = fileName != null && fileName!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _requiredFieldLabel(label, isRequired),
        InkWell(
          onTap: uploading ? null : onTap,
          borderRadius: BorderRadius.circular(useCompactLayout ? 4 : 6),
          child: Container(
            height: useCompactLayout ? 34 : 50,
            padding: EdgeInsets.symmetric(
              horizontal: useCompactLayout ? 10 : 16,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF), // Very light blue background
              borderRadius: BorderRadius.circular(useCompactLayout ? 4 : 6),
              border: Border.all(
                color: hasError ? Colors.red : const Color(0xFFD0E1FF),
              ), // Light blue border
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: useCompactLayout ? 6 : 8,
                    vertical: useCompactLayout ? 2 : 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFB0CBFF)),
                  ),
                  child: Text(
                    uploading ? 'Uploading...' : 'Select file...',
                    style: TextStyle(
                      color: Color(0xFF3B82F6),
                      fontSize: useCompactLayout ? 10 : 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                SizedBox(width: useCompactLayout ? 6 : 8),
                if (uploading)
                  SizedBox(
                    width: useCompactLayout ? 12 : 14,
                    height: useCompactLayout ? 12 : 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Expanded(
                    child: Text(
                      hasFile ? fileName! : 'Drop files here',
                      style: TextStyle(
                        color: Color(0xFF3B82F6),
                        fontSize: useCompactLayout ? 10 : 12,
                      ),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
