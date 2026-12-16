import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/data/buyer_form_options.dart';

import '../../../data/nomination_options.dart';
import '../../../data/supplier_business_options.dart';
import '../../../model/buyer/buyer_model.dart' show BuyerFieldError;
import '../../../model/buyer/buyer_record_meta_model.dart';
import '../../../model/buyer/buyer_summary_model.dart';
import '../../../model/cost_sheet/material_master_list.dart';
import '../../../model/status/statusmap.dart';
import '../../../model/supplier/supplier_buyer_nomination_model.dart';
import '../../../model/supplier/supplier_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/version_conflict.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/file_download.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/version_conflict_popup.dart';
import '../../../widgets/confirmation_popup.dart';
import 'supplier_form_rows.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/configuration_table_section.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/file_upload_widget.dart';
import '../../../widgets/form_section_card.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/nomination_type_pill.dart';
import '../../../widgets/page_layout.dart';

const _labelStyle = TextStyle(
  color: Color(0xFF2F2F2F),
  fontSize: 12,
  fontWeight: FontWeight.w500,
  height: 1.2,
);
const _hintStyle = TextStyle(
  color: Color(0xFF9F9F9F),
  fontSize: 12,
  fontWeight: FontWeight.w400,
);
const _valueStyle = TextStyle(
  color: Color(0xFF2F2F2F),
  fontSize: 12,
  fontWeight: FontWeight.w400,
);
const _fieldBackground = Color(0xFFF9FAFB);
const _fieldBorder = Color(0x1A000000);

const _countries = ['Bangladesh', 'China', 'India', 'Vietnam'];
const _factoryTypes = ['Woven', 'Knit', 'Accessories'];
// const _paymentTerms = ['LC 30', 'LC 60', 'LC 90', 'LC 120'];
const _currencies = ['USD', 'EUR', 'GBP', 'BDT'];
const _currencyFlags = {
  'USD': '🇺🇸',
  'EUR': '🇪🇺',
  'GBP': '🇬🇧',
  'BDT': '🇧🇩',
};
const _citiesByCountry = {
  'Bangladesh': ['Dhaka', 'Chattogram', 'Gazipur', 'Narayanganj'],
  'China': ['Shanghai', 'Guangzhou', 'Shenzhen', 'Hangzhou'],
  'India': ['Mumbai', 'Delhi', 'Tiruppur', 'Bengaluru'],
  'Vietnam': ['Ho Chi Minh City', 'Hanoi', 'Hai Phong'],
};

/// A nomination row's buyer + item + brand, as backend2 counts a buyer's
/// suppliers for single / multiple nomination.
String _nominationKey(int? buyerId, String? itemCategory, String? brand) =>
    '${buyerId ?? 0}|${nominationShareKey(itemCategory ?? '', brand ?? '')}';

/// Everything the Add Supplier form holds, shared by its section widgets.
class _SupplierForm {
  // General Information
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  String phoneCountryCode = 'BD';
  final website = TextEditingController();
  final employees = TextEditingController();
  String? country;
  String? city;
  String? factoryType;
  final yearEstablished = TextEditingController();
  final address = TextEditingController();

  // Payment Information
  String? paymentTerms;
  final creditDays = TextEditingController();
  final creditLimit = TextEditingController();
  String paymentCurrency = 'USD';

  // Bank Information
  final bankName = TextEditingController();
  final branchName = TextEditingController();
  final accountHolder = TextEditingController();
  final accountNumber = TextEditingController();
  final swiftCode = TextEditingController();
  String? bankCountry;
  String bankCurrency = 'USD';

  /// Required fields the last Submit / Save as Draft found missing; they are
  /// outlined in red.
  Set<String> missing = {};

  /// The name, email and phone number the server said another supplier
  /// already has, by JSON name: its message and the value it was said of.
  final taken = <String, ({String message, String value})>{};

  String takenValue(String field) => switch (field) {
    'supplierName' => name.text,
    'email' => email.text,
    _ => phone.text,
  };

  // Grids and uploads
  final businessRows = [SupplierBusinessRow(), SupplierBusinessRow()];
  final certificationRows = [
    SupplierCertificationRow(),
    SupplierCertificationRow(),
  ];
  final nominationRows = [SupplierBuyerNominationRow()];

  /// Whether the supplier is on the approved supplier list: only then is a
  /// row with a buyer the buyer's nomination; before, it is kept as a
  /// declared one, linked once the supplier is approved.
  bool approved = false;

  /// The buyer list (the nomination grid's Buyer dropdown) and the Material
  /// Master's categories (its Item / process options), once loaded.
  List<BuyerSummary> buyers = const [];
  List<String> mmCategories = const [];

  BuyerSummary? buyerById(int? id) =>
      id == null ? null : buyers.where((b) => b.id == id).firstOrNull;
  final documents = {
    for (final slot in SupplierDocumentSlot.values) slot: SupplierUploadSlot(),
  };

  bool get hasUploadInProgress =>
      documents.values.any((slot) => slot.uploading) ||
      certificationRows.any((row) => row.file.uploading) ||
      nominationRows.any((row) => row.letter.uploading);

  void dispose() {
    for (final controller in [
      name,
      email,
      phone,
      website,
      employees,
      yearEstablished,
      address,
      creditDays,
      creditLimit,
      bankName,
      branchName,
      accountHolder,
      accountNumber,
      swiftCode,
    ]) {
      controller.dispose();
    }
    for (final row in businessRows) {
      row.dispose();
    }
    for (final row in certificationRows) {
      row.dispose();
    }
  }
}

/// Add/edit page for a supplier — POST /suppliers via [FetchApi], or, when
/// [supplierId] is given, loads that supplier and saves with PUT.
class AddSupplierPage extends StatefulWidget {
  final int? supplierId;

  /// The API client; tests pass one with a mock HTTP client.
  final FetchApi? api;

  const AddSupplierPage({super.key, this.supplierId, this.api});

  @override
  State<AddSupplierPage> createState() => _AddSupplierPageState();
}

class _AddSupplierPageState extends State<AddSupplierPage> {
  late final _fetchApi = widget.api ?? FetchApi();
  final _form = _SupplierForm();
  bool _isSaving = false;
  bool _isLoading = false;
  String? _loadError;
  Supplier? _editing;

  bool get _isEditing => widget.supplierId != null;

  /// A supplier already past draft keeps its status when edited.
  bool get _editingNonDraft =>
      _editing != null && _editing!.status != supplierDraftStatus;

  /// The material master lists behind the trim sections' sub-categories,
  /// keyed by section; a section that failed to load just offers none.
  final Map<String, TrimMasterList> _masters = {};

  /// The item names cost sheets already use in Other
  /// Charge, keyed by section: those sections' sub-category suggestions.
  final Map<String, List<String>> _usedNames = {};

  @override
  void initState() {
    super.initState();
    for (final controller in [_form.name, _form.email, _form.phone]) {
      controller.addListener(_clearEditedTaken);
    }
    _loadMasterLists();
    _loadUsedNames();
    _loadNominationCategories();
    if (_isEditing) {
      _loadSupplier();
    } else {
      _loadBuyers();
    }
  }

  /// The buyer list behind the nomination grid's Buyer dropdown; none when
  /// it can't be read.
  late final Future<List<BuyerSummary>> _buyersFuture = _fetchApi
      .fetchSummaries()
      .then<List<BuyerSummary>>(
        (list) => list,
        onError: (_) => const <BuyerSummary>[],
      );

  Future<void> _loadBuyers() async {
    final buyers = await _buyersFuture;
    if (!mounted) return;
    setState(() => _form.buyers = buyers);
  }

  /// The Material Master's categories (every section): the nomination
  /// grid's specific Item / process options.
  Future<void> _loadNominationCategories() async {
    try {
      final list = await _fetchApi.fetchMaterialMasterList('');
      if (!mounted) return;
      setState(() => _form.mmCategories = list.categories);
    } catch (_) {
      // ALL, the groups and the fabric categories still show.
    }
  }

  /// An "already taken" message goes once its field is changed.
  void _clearEditedTaken() {
    final edited = [
      for (final entry in _form.taken.entries)
        if (_form.takenValue(entry.key) != entry.value.value) entry.key,
    ];
    if (edited.isEmpty) return;
    setState(() => edited.forEach(_form.taken.remove));
  }

  Future<void> _loadUsedNames() async {
    for (final section in supplierNamedSections) {
      try {
        final names = await _fetchApi.fetchBusinessItemNames(section);
        if (!mounted) return;
        setState(() => _usedNames[section] = names);
      } catch (_) {
        // No suggestions for that section; a name can still be typed.
      }
    }
  }

  Future<void> _loadMasterLists() async {
    for (final section in supplierMasterListSections) {
      try {
        final master = await _fetchApi.fetchMaterialMasterList(section);
        if (!mounted) return;
        setState(() => _masters[section] = master);
      } catch (_) {
        // The sub-category list for that section stays empty.
      }
    }
  }

  @override
  void dispose() {
    _form.dispose();
    // A client passed in belongs to the caller.
    if (widget.api == null) _fetchApi.close();
    super.dispose();
  }

  Future<void> _loadSupplier() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final id = widget.supplierId!;
      final nominationsFuture = _fetchApi
          .fetchSupplierBuyerNominations(id)
          .then<SupplierBuyerNominations?>((n) => n, onError: (_) => null);
      final supplier = await _fetchApi.fetchSupplier(id);
      final nominations = await nominationsFuture;
      final buyers = await _buyersFuture;
      if (!mounted) return;
      setState(() {
        _editing = supplier;
        _form.buyers = buyers;
        _populate(supplier);
        _populateNominations(supplier, nominations);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = '$e';
        _isLoading = false;
      });
    }
  }

  String? _fileNameFromUrl(String url) {
    final name = remoteFileNameFrom(url);
    return name.isEmpty ? null : name;
  }

  SupplierUploadSlot _slotFor(String url) => SupplierUploadSlot()
    ..url = url
    ..fileName = _fileNameFromUrl(url);

  /// Fills the form from [s] — the reverse of [_buildSupplier].
  void _populate(Supplier s) {
    final f = _form;
    String? option(String value) => value.isEmpty ? null : value;
    String number(num value) =>
        value == 0 ? '' : value.toString().replaceFirst(RegExp(r'\.0$'), '');

    f.name.text = s.supplierName;
    f.email.text = s.email;
    f.phone.text = s.phoneNumber;
    if (s.phoneCountryCode.isNotEmpty) f.phoneCountryCode = s.phoneCountryCode;
    f.website.text = s.website;
    f.employees.text = number(s.employeeCount);
    f.country = option(s.country);
    f.city = option(s.city);
    f.factoryType = option(s.factoryType);
    f.yearEstablished.text = number(s.yearEstablished);
    f.address.text = s.address;

    f.paymentTerms = option(s.payment.paymentTerms);
    f.creditDays.text = number(s.payment.creditDays);
    f.creditLimit.text = number(s.payment.creditLimit);
    if (s.payment.currency.isNotEmpty) f.paymentCurrency = s.payment.currency;

    f.bankName.text = s.bank.bankName;
    f.branchName.text = s.bank.branchName;
    f.accountHolder.text = s.bank.accountHolderName;
    f.accountNumber.text = s.bank.accountNumber;
    f.swiftCode.text = s.bank.swiftCode;
    f.bankCountry = option(s.bank.bankCountry);
    if (s.bank.currency.isNotEmpty) f.bankCurrency = s.bank.currency;

    for (final slot in SupplierDocumentSlot.values) {
      f.documents[slot] = _slotFor(s.documents.urlFor(slot));
    }

    for (final row in f.businessRows) {
      row.dispose();
    }
    f.businessRows
      ..clear()
      ..addAll([
        for (final item in s.businessConfigs)
          SupplierBusinessRow.fromConfig(item, number(item.monthlyCapacityQty)),
      ]);
    if (f.businessRows.isEmpty) f.businessRows.add(SupplierBusinessRow());

    for (final row in f.certificationRows) {
      row.dispose();
    }
    f.certificationRows
      ..clear()
      ..addAll([
        for (final item in s.certifications)
          SupplierCertificationRow()
            ..name.text = item.certificateName
            ..expiry = DateTime.tryParse(item.expiryDate)
            ..file.url = item.certificateFileUrl
            ..file.fileName = _fileNameFromUrl(item.certificateFileUrl),
      ]);
    if (f.certificationRows.isEmpty) {
      f.certificationRows.add(SupplierCertificationRow());
    }

  }

  /// Fills the nomination grid: the buyers' rows naming the supplier
  /// ([nominations]; null when they couldn't be read), then the ones it
  /// declared itself. A declared row's buyer is picked when its Buyer Name
  /// is a buyer's name (ignoring case), and its brand when it is one of
  /// that buyer's; saved by an approved supplier, it becomes the buyer's.
  void _populateNominations(Supplier s, SupplierBuyerNominations? nominations) {
    final f = _form;
    f.approved = s.status == supplierActiveStatus;
    String? option(String value) => value.trim().isEmpty ? null : value.trim();

    f.nominationRows
      ..clear()
      ..addAll([
        for (final n
            in nominations?.nominations ??
                const <SupplierBuyerNomination>[])
          SupplierBuyerNominationRow()
            ..nominationId = n.nominationId
            ..buyerId = n.buyerId
            ..itemCategory = option(n.itemCategory)
            ..brand = option(n.brand)
            ..letter.url = n.evidenceUrl
            ..letter.fileName = _fileNameFromUrl(n.evidenceUrl)
            ..validity = DateTime.tryParse(n.validityDate)
            ..costPerUnit = n.costPerUnit
            ..currency = n.currency
            ..savedKey = _nominationKey(n.buyerId, n.itemCategory, n.brand)
            ..savedSupplierCount = n.supplierCount,
        for (final d in nominations?.declared ?? s.nominations)
          _declaredRow(d),
      ]);
    if (f.nominationRows.isEmpty) {
      f.nominationRows.add(SupplierBuyerNominationRow());
    }
  }

  SupplierBuyerNominationRow _declaredRow(SupplierNomination d) {
    final name = d.buyerName.trim().toLowerCase();
    final buyer = name.isEmpty
        ? null
        : _form.buyers
              .where((b) => b.buyerName.trim().toLowerCase() == name)
              .firstOrNull;
    final brand = d.brand.trim().toLowerCase();
    final scope = d.productCategory.trim().toLowerCase();
    return SupplierBuyerNominationRow()
      ..declared = d
      ..buyerId = buyer?.id
      ..brand = brand.isEmpty
          ? null
          : buyer?.brands
                .where((b) => b.trim().toLowerCase() == brand)
                .firstOrNull
      ..itemCategory = scope.isEmpty
          ? null
          : nominationScopeOptions(
              _form.mmCategories,
            ).where((o) => o.toLowerCase() == scope).firstOrNull
      ..letter.url = d.nominationLetterUrl
      ..letter.fileName = _fileNameFromUrl(d.nominationLetterUrl)
      ..validity = DateTime.tryParse(d.nominationValidityDate);
  }

  void _refresh() => setState(() {});

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  /// Pops back with `true` on a successful save, or falls back to the list
  /// when the page was reached with context.go (nothing to pop to).
  void _goBack({bool saved = false}) {
    if (context.canPop()) {
      context.pop(saved);
    } else {
      context.go('/dev/suppliers-list');
    }
  }

  /// Picks a file and uploads it via POST /upload/firebase, storing the
  /// returned hosted URL on [slot] for [_buildSupplier].
  Future<void> _pickInto(SupplierUploadSlot slot, String label) async {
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
      });
      _toast('$label uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload $label: $e');
    } finally {
      if (mounted) setState(() => slot.uploading = false);
    }
  }

  int _int(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;
  double _num(TextEditingController c) => double.tryParse(c.text.trim()) ?? 0;

  /// ISO date-only (yyyy-MM-dd) as backend2's `isodate`-tagged fields expect.
  String _isoDate(DateTime? d) => d == null
      ? ''
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String get _websiteForSave {
    final value = _form.website.text.trim();
    if (value.isEmpty || value.contains('://')) return value;
    return 'https://$value';
  }

  String get _swiftForSave => _form.swiftCode.text.trim().toUpperCase();

  Future<bool> _validate({required bool draft}) async {
    final f = _form;
    final missing = <String>[];
    void require(String label, bool valid) {
      if (!valid) missing.add(label);
    }

    require('Supplier name', f.name.text.trim().length >= 2);
    require(
      'Email',
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(f.email.text.trim()),
    );
    require('Phone number', f.phone.text.trim().isNotEmpty);
    final website = Uri.tryParse(_websiteForSave);
    require(
      'Website',
      website != null && website.hasScheme && website.host.isNotEmpty,
    );
    require('Number of employees', _int(f.employees) > 0);
    require('Country', f.country != null);
    require('City', f.city != null);
    require('Factory type', f.factoryType != null);
    final year = _int(f.yearEstablished);
    require('Year of established', year >= 1800 && year <= 2100);
    require('Address', f.address.text.trim().isNotEmpty);

    require('Payment terms', f.paymentTerms != null);
    require('Credit days', f.creditDays.text.trim().isNotEmpty);
    require('Credit limit', f.creditLimit.text.trim().isNotEmpty);

    require('Bank name', f.bankName.text.trim().isNotEmpty);
    require('Branch name', f.branchName.text.trim().isNotEmpty);
    require('Account holder name', f.accountHolder.text.trim().isNotEmpty);
    require(
      'Account number (8-20 digits only)',
      RegExp(r'^\d{8,20}$').hasMatch(f.accountNumber.text.trim()),
    );
    require(
      'SWIFT code (8 or 11 characters)',
      RegExp(
        r'^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?$',
      ).hasMatch(_swiftForSave),
    );
    require('Bank country', f.bankCountry != null);

    // Rows with nothing but an Item Category are dropped, not saved (one
    // empty row stays when there is nothing else).
    final placeholders = f.businessRows.where((r) => r.isPlaceholder).toList();
    final keepOne = placeholders.length == f.businessRows.length;
    for (final row in keepOne ? placeholders.skip(1) : placeholders) {
      f.businessRows.remove(row);
      row.dispose();
    }
    final businessProblem = supplierBusinessRowsProblem(f.businessRows);
    if (businessProblem != null) missing.add(businessProblem);
    require(
      'Certification (name and file)',
      f.certificationRows.any(
            (row) => row.isComplete && row.file.url.isNotEmpty,
          ) &&
          !f.certificationRows.any(
            (row) => !row.isBlank && (!row.isComplete || row.file.url.isEmpty),
          ),
    );
    // A nomination names a buyer and an Item / process; a declared one may
    // stay without a buyer.
    require(
      'Nomination (buyer and item / process)',
      !f.nominationRows.any((row) => row.isHalfFilled),
    );
    for (final entry in f.documents.entries) {
      require(
        entry.key.label,
        !entry.key.isRequired || entry.value.url.isNotEmpty,
      );
    }

    setState(() => f.missing = missing.toSet());
    if (missing.isEmpty) return true;

    // A draft may be saved incomplete, once the user confirms.
    if (draft) {
      final save = await showConfirmationPopup(
        context,
        message:
            'These required fields are missing: ${missing.join(', ')}.\n\n'
            'Save as draft anyway?',
      );
      return save == true;
    }

    // Submit needs every required field. They are outlined in red; no
    // snack bar.
    return false;
  }

  /// Builds the POST /suppliers payload. Grid rows still at their blank
  /// default are left out so an untouched row doesn't trip backend2's
  /// per-row `required` validation (SupplierBusinessConfig.Validate etc.) and
  /// roll back the whole save.
  Supplier _buildSupplier({required String status}) {
    final f = _form;
    return Supplier(
      // Keeps the loaded record's id and version for the PUT.
      meta: _editing?.meta ?? const BuyerRecordMeta(),
      supplierName: f.name.text.trim(),
      email: f.email.text.trim(),
      phoneCountryCode: f.phoneCountryCode,
      phoneNumber: f.phone.text.trim(),
      website: _websiteForSave,
      employeeCount: _int(f.employees),
      country: f.country ?? '',
      city: f.city ?? '',
      factoryType: f.factoryType ?? '',
      yearEstablished: _int(f.yearEstablished),
      address: f.address.text.trim(),
      status: status,
      payment: SupplierPayment(
        paymentTerms: f.paymentTerms ?? '',
        creditDays: _int(f.creditDays),
        creditLimit: _num(f.creditLimit),
        currency: f.paymentCurrency,
      ),
      bank: SupplierBank(
        bankName: f.bankName.text.trim(),
        branchName: f.branchName.text.trim(),
        accountHolderName: f.accountHolder.text.trim(),
        accountNumber: f.accountNumber.text.trim(),
        swiftCode: _swiftForSave,
        bankCountry: f.bankCountry ?? '',
        currency: f.bankCurrency,
      ),
      documents: SupplierDocuments({
        for (final entry in f.documents.entries)
          if (entry.value.url.isNotEmpty) entry.key: entry.value.url,
      }),
      businessConfigs: [
        for (final row in f.businessRows)
          if (row.isComplete) row.toConfig(_num(row.capacity).round()),
      ],
      certifications: [
        for (final row in f.certificationRows)
          if (row.isComplete)
            SupplierCertification(
              certificateName: row.name.text.trim(),
              expiryDate: _isoDate(row.expiry),
              certificateFileUrl: row.file.url,
            ),
      ],
      // The declared nominations (the buyers' own rows are saved by
      // _saveBuyerNominations).
      nominations: [
        for (final row in f.nominationRows)
          if (_staysDeclared(row)) _declaredNomination(row),
      ],
    );
  }

  /// Whether [row] is saved as a declared nomination: a supplier not yet
  /// approved can't be a buyer's nomination, so its rows (but the buyers'
  /// own, left as they are) stay declared; an approved one's only while no
  /// buyer is picked.
  bool _staysDeclared(SupplierBuyerNominationRow row) {
    if (row.isBlank || row.nominationId != 0) return false;
    return !_form.approved || !row.isComplete;
  }

  SupplierNomination _declaredNomination(SupplierBuyerNominationRow row) {
    final declared = row.declared;
    final buyer = _form.buyerById(row.buyerId);
    return SupplierNomination(
      productCategory: row.itemCategory ?? declared?.productCategory ?? '',
      productSubCategory: declared?.productSubCategory ?? '',
      buyerName: buyer?.buyerName ?? declared?.buyerName ?? '',
      brand: row.brand ?? (buyer == null ? declared?.brand ?? '' : ''),
      nominationLetterUrl: row.letter.url,
      nominationValidityDate: _isoDate(row.validity),
    );
  }

  /// An approved supplier's rows naming a buyer and an Item / process
  /// become the buyers' Nominated items (PUT
  /// /suppliers/:id/buyer-nominations); a declared row picked a buyer for is
  /// linked, leaving the declared ones. Saved before the supplier, so the
  /// supplier's save then keeps only the declared rows still unlinked.
  Future<void> _saveBuyerNominations() async {
    final id = widget.supplierId;
    if (id == null || !_form.approved) return;
    final saved = await _fetchApi.saveSupplierBuyerNominations(id, [
      for (final row in _form.nominationRows)
        if (row.isComplete)
          SupplierBuyerNominationInput(
            nominationId: row.nominationId,
            buyerId: row.buyerId!,
            itemCategory: row.itemCategory!,
            brand: row.brand ?? '',
            costPerUnit: row.costPerUnit,
            currency: row.currency,
            validityDate: _isoDate(row.validity),
            evidenceUrl: row.letter.url,
            declaredId: row.nominationId == 0 ? row.declared?.meta.id ?? 0 : 0,
          ),
    ]);
    if (!mounted) return;
    // A save of the supplier refused after this one doesn't add the rows
    // again: they now carry their ids.
    final unlinked = [
      for (final row in _form.nominationRows)
        if (_staysDeclared(row)) row,
    ];
    setState(() {
      _populateNominations(
        _editing!,
        SupplierBuyerNominations(nominations: saved.nominations),
      );
      _form.nominationRows
        ..removeWhere((row) => row.nominationId == 0)
        ..addAll(unlinked);
      if (_form.nominationRows.isEmpty) {
        _form.nominationRows.add(SupplierBuyerNominationRow());
      }
    });
  }

  /// Marks the name, email and phone number another supplier already has,
  /// and says whether there is any. Asked before [_validate], so the
  /// messages show however much of the form is still empty.
  Future<bool> _showTakenFields() async {
    final f = _form;
    final saved = _editing;
    // When editing, only what was changed is checked, as the server does.
    String changed(String value, String? before) =>
        value.trim() == before?.trim() ? '' : value.trim();
    final phoneChanged =
        f.phone.text.trim() != saved?.phoneNumber.trim() ||
        f.phoneCountryCode != saved?.phoneCountryCode;

    List<BuyerFieldError> errors;
    setState(() => _isSaving = true);
    try {
      errors = await _fetchApi.checkSupplierTaken(
        id: widget.supplierId ?? 0,
        supplierName: changed(f.name.text, saved?.supplierName),
        email: changed(f.email.text, saved?.email),
        phoneCountryCode: f.phoneCountryCode,
        phoneNumber: phoneChanged ? f.phone.text.trim() : '',
      );
    } catch (_) {
      // The save itself still refuses a taken value.
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return true;
    setState(() {
      f.taken.clear();
      for (final error in errors) {
        f.taken[error.field] = (
          message: error.message,
          value: f.takenValue(error.field),
        );
      }
    });
    // The messages are under the fields; no snack bar for them.
    return errors.isNotEmpty;
  }

  Future<void> _submit({required bool draft}) async {
    if (_isSaving) return;
    if (await _showTakenFields()) return;
    if (!mounted) return;
    if (!await _validate(draft: draft)) return;
    if (!mounted) return;
    if (_form.hasUploadInProgress) {
      _toast('Please wait for file uploads to finish');
      return;
    }

    setState(() {
      _isSaving = true;
      _form.taken.clear();
    });
    try {
      final status = draft
          ? supplierDraftStatus
          : (_editingNonDraft ? _editing!.status : supplierAddStatus);
      await _saveBuyerNominations();
      if (!mounted) return;
      final supplier = _buildSupplier(status: status);
      if (_isEditing) {
        await _fetchApi.updateSupplier(supplier);
      } else {
        await _fetchApi.createSupplier(supplier);
      }
      if (!mounted) return;
      _toast(
        _isEditing
            ? 'Supplier updated'
            : draft
            ? 'Supplier saved as draft'
            : 'Supplier added',
      );
      _goBack(saved: true);
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      await showVersionConflictPopup(context, e);
      if (!mounted) return;
      // Replace the form with the supplier as stored now.
      await _loadSupplier();
    } on BuyerApiException catch (e) {
      if (!mounted) return;
      final fieldErrors = e.fieldErrors;
      // A taken name, email or phone number shows under its field only.
      final taken = [
        for (final error in fieldErrors ?? const <BuyerFieldError>[])
          if (error.tag == 'taken') error,
      ];
      setState(() {
        for (final error in taken) {
          _form.taken[error.field] = (
            message: error.message,
            value: _form.takenValue(error.field),
          );
        }
      });
      if (taken.isNotEmpty) return;
      _toast(
        fieldErrors != null && fieldErrors.isNotEmpty
            ? fieldErrors.map((fe) => '${fe.field}: ${fe.message}').join(', ')
            : e.message,
      );
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to save supplier: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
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
              Text('Failed to load supplier', style: AppTextStyles.pageTitle),
              const SizedBox(height: 8),
              Text(_loadError!, style: AppTextStyles.tableData),
              const SizedBox(height: 16),
              SecondaryButton(label: 'Retry', onPressed: _loadSupplier),
            ],
          ),
        ),
      );
    }

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AddSupplierTopBar(isEditing: _isEditing),
              const SizedBox(height: 20),
              _GeneralInformationSection(
                form: _form,
                refresh: _refresh,
                toast: _toast,
              ),
              const SizedBox(height: 16),
              _BusinessConfigurationSection(
                form: _form,
                refresh: _refresh,
                masters: _masters,
                usedNames: _usedNames,
              ),
              const SizedBox(height: 16),
              _CertificationSection(
                form: _form,
                refresh: _refresh,
                onPickFile: _pickInto,
              ),
              const SizedBox(height: 16),
              _PaymentInformationSection(form: _form, refresh: _refresh),
              const SizedBox(height: 16),
              _BankInformationSection(form: _form, refresh: _refresh),
              const SizedBox(height: 16),
              _NominationConfigurationSection(
                form: _form,
                refresh: _refresh,
                onPickFile: _pickInto,
              ),
              const SizedBox(height: 16),
              _SupplierDocumentsSection(form: _form, onPickFile: _pickInto),
              const SizedBox(height: 56),
              _SupplierFormActions(
                isSaving: _isSaving,
                submitLabel: _isEditing ? 'Update' : 'Submit',
                // Only a new supplier: Update already keeps a draft a draft,
                // and saving a live supplier back to draft would demote it.
                showDraft: !_isEditing,
                onCancel: _goBack,
                // A draft is submitted from the details page, not from here.
                onSubmit: () => _submit(draft: _isEditing && !_editingNonDraft),
                onSaveDraft: () => _submit(draft: true),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _fieldLabel(String text, {bool isRequired = false}) => Text.rich(
  TextSpan(
    text: text,
    style: _labelStyle,
    children: [
      if (isRequired)
        const TextSpan(
          text: ' *',
          style: TextStyle(color: Colors.red),
        ),
    ],
  ),
);

/// A red outline round [child] while [show]; it takes no space.
Widget _redBox(bool show, Widget child) => Container(
  foregroundDecoration: show
      ? BoxDecoration(
          border: Border.all(color: Colors.red),
          borderRadius: BorderRadius.circular(8),
        )
      : null,
  child: child,
);

LabeledTextField _textInput(
  String label,
  String hint,
  TextEditingController controller, {
  bool isRequired = false,
  bool error = false,
  String? errorText,
  TextInputType? keyboardType,
  List<TextInputFormatter>? inputFormatters,
}) => LabeledTextField(
  errorText: errorText,
  label: label,
  hintText: hint,
  controller: controller,
  height: 46,
  labelGap: 8,
  isRequired: isRequired,
  keyboardType: keyboardType,
  inputFormatters: inputFormatters,
  backgroundColor: _fieldBackground,
  borderColor: error ? Colors.red : _fieldBorder,
  labelStyle: _labelStyle,
  hintStyle: _hintStyle,
  textStyle: const TextStyle(fontSize: 12),
  textAlignVertical: const TextAlignVertical(y: -0.2),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
);

final _digitsOnly = [FilteringTextInputFormatter.digitsOnly];

/// A label above a searchable [FilterDropdownWidget] showing [value], or
/// [hint] while nothing is selected. [onEmptyTap] fires when [options] is
/// empty (e.g. a city before a country is chosen).
class _LabeledDropdown extends StatelessWidget {
  final String label;
  final String hint;
  final String? value;
  final List<String> options;
  final ValueChanged<String> onSelected;
  final VoidCallback? onEmptyTap;
  final bool isRequired;
  final bool error;
  final Widget? leading;

  const _LabeledDropdown({
    required this.label,
    required this.hint,
    required this.value,
    required this.options,
    required this.onSelected,
    this.onEmptyTap,
    this.isRequired = false,
    this.error = false,
    this.leading,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      _fieldLabel(label, isRequired: isRequired),
      const SizedBox(height: 8),
      FilterDropdownWidget(
        label: value ?? hint,
        options: options,
        onSelected: onSelected,
        onTap: onEmptyTap,
        leading: leading,
        searchable: true,
        width: double.infinity,
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        backgroundColor: _fieldBackground,
        borderColor: error ? Colors.red : _fieldBorder,
        labelStyle: value == null ? _hintStyle : _valueStyle,
      ),
    ],
  );
}

LabeledTextField _phoneField(
  _SupplierForm form,
  VoidCallback refresh,
) => LabeledTextField(
  label: 'Phone Number',
  // The selected country's dial code, not always +1.
  hintText:
      '${PhoneCountryCodeField.dialCodeFor(form.phoneCountryCode)} 212-555-0173',
  controller: form.phone,
  height: 46,
  labelGap: 8,
  isRequired: true,
  errorText: form.taken['phoneNumber']?.message,
  keyboardType: TextInputType.phone,
  prefix: PhoneCountryCodeField(
    value: form.phoneCountryCode,
    onChanged: (code) {
      form.phoneCountryCode = code;
      form.taken.remove('phoneNumber');
      refresh();
    },
  ),
  backgroundColor: _fieldBackground,
  borderColor: form.missing.contains('Phone number')
      ? Colors.red
      : _fieldBorder,
  labelStyle: _labelStyle,
  hintStyle: _hintStyle,
  textStyle: const TextStyle(fontSize: 12),
  textAlignVertical: const TextAlignVertical(y: -0.2),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
);

/// Owns the General Information form content as supplier fields are added.
class _GeneralInformationSection extends StatelessWidget {
  final _SupplierForm form;
  final VoidCallback refresh;
  final ValueChanged<String> toast;

  const _GeneralInformationSection({
    required this.form,
    required this.refresh,
    required this.toast,
  });

  @override
  Widget build(BuildContext context) {
    final cities = _citiesByCountry[form.country] ?? const <String>[];

    return FormSectionCard(
      title: 'General Information',
      iconAsset: 'assets/icons/buyer_info.png',
      // Fits the 138px address input including its label and the card's
      // required 16px bottom padding.
      // 24 more while a field has an "already taken" message under it.
      height: form.taken.isEmpty ? 308 : 332,
      isRequired: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 3, 16, 0),
        child: Column(
          children: [
            SizedBox(
              height: form.taken.isEmpty ? 68 : 92,
              child: Row(
                // Keeps the three level when only some have a message.
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _textInput(
                      'Supplier Name',
                      'Enter supplier name',
                      form.name,
                      isRequired: true,
                      error: form.missing.contains('Supplier name'),
                      errorText: form.taken['supplierName']?.message,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _textInput(
                      'Email',
                      'Enter your email',
                      form.email,
                      isRequired: true,
                      error: form.missing.contains('Email'),
                      errorText: form.taken['email']?.message,
                      keyboardType: TextInputType.emailAddress,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: _phoneField(form, refresh)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        _textInput(
                          'Website',
                          'add a website link',
                          form.website,
                          isRequired: true,
                          error: form.missing.contains('Website'),
                          keyboardType: TextInputType.url,
                        ),
                        const SizedBox(height: 12),
                        _textInput(
                          'Number of Employees',
                          'Enter your employee numbers',
                          form.employees,
                          isRequired: true,
                          error: form.missing.contains('Number of employees'),
                          keyboardType: TextInputType.number,
                          inputFormatters: _digitsOnly,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        _LabeledDropdown(
                          label: 'Country',
                          hint: 'Select your country name',
                          value: form.country,
                          error: form.missing.contains('Country'),
                          options: _countries,
                          isRequired: true,
                          onSelected: (value) {
                            if (value != form.country) form.city = null;
                            form.country = value;
                            refresh();
                          },
                        ),
                        const SizedBox(height: 12),
                        _LabeledDropdown(
                          label: 'Factory Type',
                          hint: 'Select your factory type',
                          value: form.factoryType,
                          error: form.missing.contains('Factory type'),
                          options: _factoryTypes,
                          isRequired: true,
                          onSelected: (value) {
                            form.factoryType = value;
                            refresh();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        _LabeledDropdown(
                          label: 'City',
                          hint: 'Select your city name',
                          value: form.city,
                          error: form.missing.contains('City'),
                          options: cities,
                          isRequired: true,
                          onEmptyTap: () => toast('Select a country first'),
                          onSelected: (value) {
                            form.city = value;
                            refresh();
                          },
                        ),
                        const SizedBox(height: 12),
                        _textInput(
                          'Year of Established',
                          'Enter a year',
                          form.yearEstablished,
                          isRequired: true,
                          error: form.missing.contains('Year of established'),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: LabeledTextField(
                      label: 'Address',
                      hintText: 'Enter your address here...',
                      controller: form.address,
                      height: 138,
                      maxLines: 4,
                      minLines: 4,
                      labelGap: 8,
                      isRequired: true,
                      backgroundColor: _fieldBackground,
                      borderColor: form.missing.contains('Address')
                          ? Colors.red
                          : _fieldBorder,
                      labelStyle: _labelStyle,
                      hintStyle: _hintStyle,
                      textAlignVertical: TextAlignVertical.top,
                      contentPadding: const EdgeInsets.all(16),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Borderless searchable dropdown for a configuration-table cell. [value] is
/// the label shown for the current choice (null shows [hint]).
Widget _tableDropdown({
  required String hint,
  required String? value,
  required List<String> options,
  required ValueChanged<String> onSelected,
  bool allowTyped = false,
}) => FilterDropdownWidget(
  label: value ?? hint,
  options: options,
  onSelected: onSelected,
  searchable: true,
  allowTyped: allowTyped,
  // Opening upward would cover the rows and header being read.
  forceOpenBelow: true,
  width: double.infinity,
  height: 38,
  padding: const EdgeInsets.symmetric(horizontal: 12),
  backgroundColor: Colors.transparent,
  borderColor: Colors.transparent,
  labelStyle: value == null ? _hintStyle : _valueStyle,
  trailingGap: 0,
  trailing: SizedBox(
    width: 16,
    height: 16,
    child: Center(
      child: Image.asset(
        'assets/icons/below_icon.png',
        width: 10.67,
        height: 5.33,
        fit: BoxFit.fill,
      ),
    ),
  ),
);

Widget _removeRowButton({required bool enabled, required VoidCallback onTap}) =>
    IconButton(
      tooltip: 'Remove row',
      onPressed: enabled ? onTap : null,
      icon: Image.asset('assets/icons/delete.png', width: 18, height: 18),
      splashRadius: 18,
    );

/// Supplier capacity categories. Rows can be added or removed independently
/// while the common table-card presentation remains in its reusable widget.
class _BusinessConfigurationSection extends StatelessWidget {
  final _SupplierForm form;
  final VoidCallback refresh;

  /// Material master lists by section, for the trim sub-categories.
  final Map<String, TrimMasterList> masters;

  /// Item names cost sheets already use, by section, for the Value
  /// Addition / Other Charge sub-categories.
  final Map<String, List<String>> usedNames;

  const _BusinessConfigurationSection({
    required this.form,
    required this.refresh,
    required this.masters,
    required this.usedNames,
  });

  /// Item Sub-category: the family from the cost sheet's own lists, or —
  /// for Other Charge — the item name, suggested from the names cost
  /// sheets use and typed when new. A saved value no longer in the list
  /// (a Value Addition name typed before) is kept as a choice.
  /// What [row]'s dropdowns offer: the items other rows already hold are
  /// left out (#1795).
  SupplierBusinessRowChoices _choices(SupplierBusinessRow row) =>
      supplierBusinessRowChoices(
        row,
        supplierBusinessTakenBy(form.businessRows, row),
        masters,
        usedNames,
      );

  /// [cell] with a tooltip naming what its list leaves out, when anything.
  Widget _withTakenTooltip(String tooltip, Widget cell) =>
      tooltip.isEmpty ? cell : Tooltip(message: tooltip, child: cell);

  Widget _subCategoryCell(SupplierBusinessRow row) {
    final named = supplierSectionIsNamed(row.category);
    final choices = _choices(row);
    final options = choices.subCategories;
    return _withTakenTooltip(
      choices.subCategoryTooltip,
      _tableDropdown(
        hint: row.category == null
            ? 'Select item category first'
            : named
            ? 'Select or type item name'
            : options.isEmpty
            ? 'No sub-categories left'
            : 'Select item sub-category',
        value: row.subCategory,
        options: options,
        allowTyped: named,
        onSelected: (value) {
          if (value == row.subCategory) return;
          row
            ..subCategory = value
            ..itemType = null
            ..picked();
          refresh();
        },
      ),
    );
  }

  /// Item Type: one type of the sub-category, or "Any" for all of them —
  /// the only choice for Other Charge. Types other rows hold are left out,
  /// and "Any" once another row holds the sub-category.
  Widget _itemTypeCell(SupplierBusinessRow row) {
    final choices = _choices(row);
    return _withTakenTooltip(
      choices.typeTooltip,
      _tableDropdown(
        hint: choices.typeHint,
        value: choices.typeValue,
        options: choices.types,
        onSelected: (value) {
          row
            ..itemType = value == supplierAnyItemType ? null : value
            ..picked();
          refresh();
        },
      ),
    );
  }

  /// Unit of the Monthly Capacity QTY, from the cost sheet's unit list.
  Widget _unitCell(SupplierBusinessRow row) {
    return _tableDropdown(
      hint: 'Select unit',
      value: row.unit,
      options: supplierUnitOptions(row.category),
      onSelected: (value) {
        row.unit = value;
        refresh();
      },
    );
  }

  List<Widget> _row(int index) {
    final row = form.businessRows[index];
    // Item Category is a cost sheet section: its label is shown, its code
    // (fabric / trim / packing / mis / other) saved — the value a bid line
    // carries.
    return [
      _tableDropdown(
        hint: 'Select item category',
        value: row.category == null
            ? null
            : supplierItemCategoryLabel(row.category),
        options: supplierItemCategoryLabels,
        onSelected: (label) {
          final code = supplierItemCategoryCode(label);
          if (code == row.category) return;
          row
            ..category = code
            ..subCategory = null
            ..itemType = null
            ..keepUnitValidFor(code)
            ..picked();
          refresh();
        },
      ),
      _subCategoryCell(row),
      _itemTypeCell(row),
      TableTextField(
        hintText: 'Enter your capacity',
        controller: row.capacity,
        numericOnly: true,
        fontSize: 12,
        hintStyle: _hintStyle,
      ),
      _unitCell(row),
      _removeRowButton(
        enabled: form.businessRows.length > 1,
        onTap: () {
          form.businessRows.removeAt(index).dispose();
          refresh();
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => _redBox(
    form.missing.any((m) => m.startsWith('Business')),
    ConfigurationTableSection(
      title: 'Business Configuration',
      leading: Image.asset('assets/icons/business_config.png'),
      onAdd: () {
        form.businessRows.add(SupplierBusinessRow());
        refresh();
      },
      columns: const [
        ConfigurationTableColumn('Item Category', flex: 18),
        ConfigurationTableColumn('Item sub-category', flex: 22),
        ConfigurationTableColumn('Item Type', flex: 18),
        ConfigurationTableColumn('Monthly Capacity QTY', flex: 18),
        ConfigurationTableColumn('Unit', flex: 14),
        ConfigurationTableColumn('Action', flex: 6),
      ],
      rows: List.generate(form.businessRows.length, _row),
    ),
  );
}

Widget _dateCell(DateTime? value, ValueChanged<DateTime> onChanged) =>
    LabeledDateField(
      hintText: 'Select validity date',
      value: value,
      onChanged: onChanged,
      imgAsset: 'assets/icons/calander.png',
      calendarIconSize: 16,
      hintStyle: _hintStyle,
      compact: true,
    );

/// Supplier certificates are entered in the same reusable configuration-table
/// card, with its existing compact upload control and calendar asset.
class _CertificationSection extends StatelessWidget {
  final _SupplierForm form;
  final VoidCallback refresh;
  final Future<void> Function(SupplierUploadSlot slot, String label) onPickFile;

  const _CertificationSection({
    required this.form,
    required this.refresh,
    required this.onPickFile,
  });

  List<Widget> _row(int index) {
    final row = form.certificationRows[index];
    return [
      TableTextField(
        hintText: 'Enter name of certificate',
        controller: row.name,
        fontSize: 12,
        hintStyle: _hintStyle,
      ),
      _dateCell(row.expiry, (date) {
        row.expiry = date;
        refresh();
      }),
      FileUploadCell(
        fileName: row.file.label,
        onTap: () => onPickFile(row.file, 'Certificate file'),
        iconAsset: 'assets/icons/file.png',
        hintStyle: _hintStyle,
      ),
      _removeRowButton(
        enabled: form.certificationRows.length > 1,
        onTap: () {
          form.certificationRows.removeAt(index).dispose();
          refresh();
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => _redBox(
    form.missing.any((m) => m.startsWith('Certification')),
    ConfigurationTableSection(
      title: 'Certification',
      leading: Image.asset('assets/icons/certification.png'),
      onAdd: () {
        form.certificationRows.add(SupplierCertificationRow());
        refresh();
      },
      columns: const [
        ConfigurationTableColumn('Name of Certificate', flex: 28),
        ConfigurationTableColumn('Certificate Expire Date', flex: 27),
        ConfigurationTableColumn('Certificate File', flex: 44),
        ConfigurationTableColumn('Action', flex: 6),
      ],
      rows: List.generate(form.certificationRows.length, _row),
    ),
  );
}

/// Payment fields are kept in their own section class so later supplier
/// sections can be added to the page without growing the page widget itself.
class _PaymentInformationSection extends StatelessWidget {
  final _SupplierForm form;
  final VoidCallback refresh;

  const _PaymentInformationSection({required this.form, required this.refresh});

  @override
  Widget build(BuildContext context) => FormSectionCard(
    title: 'Payment Information',
    iconAsset: 'assets/icons/payment_info.png',
    iconHasBackground: true,
    isRequired: true,
    height: 132,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: _LabeledDropdown(
              label: 'Payment Terms',
              hint: 'Select a payment terms',
              value: form.paymentTerms,
              isRequired: true,
              error: form.missing.contains('Payment terms'),
              options: buyerPaymentMethods,
              onSelected: (value) {
                form.paymentTerms = value;
                refresh();
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _textInput(
              'Credit Days',
              'Enter credit days',
              form.creditDays,
              isRequired: true,
              error: form.missing.contains('Credit days'),
              keyboardType: TextInputType.number,
              inputFormatters: _digitsOnly,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _textInput(
              'Credit Limit',
              'Enter credit limit',
              form.creditLimit,
              isRequired: true,
              error: form.missing.contains('Credit limit'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: decimalInputFormatters,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _LabeledDropdown(
              label: 'Currency',
              hint: 'USD',
              value: form.paymentCurrency,
              isRequired: true,
              options: _currencies,
              leading: Text(
                _currencyFlags[form.paymentCurrency] ?? '🏳️',
                style: const TextStyle(fontSize: 14),
              ),
              onSelected: (value) {
                form.paymentCurrency = value;
                refresh();
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// Bank details remain separate from payment terms while sharing the common
/// supplier section card and the existing form controls.
class _BankInformationSection extends StatelessWidget {
  final _SupplierForm form;
  final VoidCallback refresh;

  const _BankInformationSection({required this.form, required this.refresh});

  @override
  Widget build(BuildContext context) => FormSectionCard(
    title: 'Bank Information',
    iconAsset: 'assets/icons/bank_info.png',
    iconHasBackground: true,
    isRequired: true,
    height: 212,
    // The two rows manage their own spacing; keeping this card's content
    // unpadded leaves enough room for both 46px controls.
    contentPadding: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Column(
        children: [
          SizedBox(
            height: 69,
            child: Row(
              children: [
                Expanded(
                  child: _textInput(
                    'Bank Name',
                    'Enter a bank Name',
                    form.bankName,
                    isRequired: true,
                    error: form.missing.contains('Bank name'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _textInput(
                    'Branch Name',
                    'Enter bank branch Name',
                    form.branchName,
                    isRequired: true,
                    error: form.missing.contains('Branch name'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _textInput(
                    'Account Holder Name',
                    'Enter bank account name',
                    form.accountHolder,
                    isRequired: true,
                    error: form.missing.contains('Account holder name'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 69,
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _textInput(
                    'Account Number',
                    'Enter bank account number (8-20 digits)',
                    form.accountNumber,
                    isRequired: true,
                    error: form.missing.contains(
                      'Account number (8-20 digits only)',
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(20),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: _textInput(
                    'SWIFT Code (Must be 8 or 11 character)',
                    'Enter swift Code',
                    form.swiftCode,
                    isRequired: true,
                    error: form.missing.contains(
                      'SWIFT code (8 or 11 characters)',
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                      LengthLimitingTextInputFormatter(11),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _LabeledDropdown(
                    label: 'Bank Country',
                    hint: 'Select your bank country',
                    value: form.bankCountry,
                    isRequired: true,
                    error: form.missing.contains('Bank country'),
                    options: _countries,
                    onSelected: (value) {
                      form.bankCountry = value;
                      refresh();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _LabeledDropdown(
                    label: 'Bank Account Currency',
                    hint: 'USD',
                    value: form.bankCurrency,
                    isRequired: true,
                    options: _currencies,
                    leading: Text(
                      _currencyFlags[form.bankCurrency] ?? '🏳️',
                      style: const TextStyle(fontSize: 14),
                    ),
                    onSelected: (value) {
                      form.bankCurrency = value;
                      refresh();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Nomination Configuration (#1853d): the buyers that nominate the supplier
/// for an Item / process, picked from the buyer list. An approved
/// supplier's rows are the buyers' own Nominated items rows (each buyer's
/// profile lists them); before approval they are kept as declared
/// nominations, and become the buyers' once the supplier is approved and
/// saved. Type says whether the buyer nominates only this supplier for the
/// item and brand (Single) or several (Multiple).
class _NominationConfigurationSection extends StatelessWidget {
  final _SupplierForm form;
  final VoidCallback refresh;
  final Future<void> Function(SupplierUploadSlot slot, String label) onPickFile;

  const _NominationConfigurationSection({
    required this.form,
    required this.refresh,
    required this.onPickFile,
  });

  static const _allBrands = 'All brands';

  /// The Buyer dropdown's label for [b]: its name, with its id when another
  /// buyer has the same name.
  String _buyerLabel(BuyerSummary b) {
    final name = b.buyerName.trim().toLowerCase();
    final same = form.buyers.where(
      (o) => o.buyerName.trim().toLowerCase() == name,
    );
    return same.length > 1 ? '${b.buyerName} (#${b.id})' : b.buyerName;
  }

  /// How many suppliers the row's buyer nominates for its item and brand,
  /// as last saved; 0 (a dash) for a row not saved as the buyer's yet, or
  /// changed since.
  int _supplierCount(SupplierBuyerNominationRow row) {
    if (!form.approved || row.nominationId == 0) return 0;
    final key = _nominationKey(row.buyerId, row.itemCategory, row.brand);
    return key == row.savedKey ? row.savedSupplierCount : 0;
  }

  List<Widget> _row(int index) {
    final row = form.nominationRows[index];
    final buyer = form.buyerById(row.buyerId);
    final declared = row.declared;
    final scopes = nominationScopeOptions(form.mmCategories);
    final item = row.itemCategory;
    if (item != null &&
        !scopes.any((s) => s.toLowerCase() == item.toLowerCase())) {
      scopes.add(item);
    }
    return [
      _tableDropdown(
        hint: declared != null && declared.buyerName.trim().isNotEmpty
            ? 'Declared: ${declared.buyerName.trim()}'
            : 'Select buyer',
        value: buyer == null ? null : _buyerLabel(buyer),
        options: [for (final b in form.buyers) _buyerLabel(b)],
        onSelected: (value) {
          final picked = form.buyers
              .where((b) => _buyerLabel(b) == value)
              .firstOrNull;
          if (picked == null) return;
          if (picked.id != row.buyerId) {
            row.buyerId = picked.id;
            // A brand is the buyer's own.
            row.brand = null;
          }
          refresh();
        },
      ),
      _tableDropdown(
        hint: declared != null && declared.productCategory.trim().isNotEmpty
            ? 'Declared: ${declared.productCategory.trim()}'
            : 'Select item / process',
        value: row.itemCategory,
        options: scopes,
        onSelected: (value) {
          row.itemCategory = value;
          refresh();
        },
      ),
      _tableDropdown(
        hint: buyer == null ? 'Select buyer first' : _allBrands,
        value: buyer == null ? null : row.brand ?? _allBrands,
        options: buyer == null ? const [] : [_allBrands, ...buyer.brands],
        onSelected: (value) {
          row.brand = value == _allBrands ? null : value;
          refresh();
        },
      ),
      FileUploadCell(
        fileName: row.letter.label,
        onTap: () => onPickFile(row.letter, 'Nomination letter'),
        iconAsset: 'assets/icons/file.png',
        hintStyle: _hintStyle,
      ),
      _dateCell(row.validity, (date) {
        row.validity = date;
        refresh();
      }),
      NominationTypePill(supplierCount: _supplierCount(row)),
      _removeRowButton(
        enabled: form.nominationRows.length > 1,
        onTap: () {
          form.nominationRows.removeAt(index);
          refresh();
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ConfigurationTableSection(
        title: 'Nomination Configuration',
        leading: Image.asset('assets/icons/nomination_config.png'),
        isRequired: false,
        onAdd: () {
          form.nominationRows.add(SupplierBuyerNominationRow());
          refresh();
        },
        columns: const [
          ConfigurationTableColumn('Buyer', flex: 16),
          ConfigurationTableColumn('Item / process', flex: 16),
          ConfigurationTableColumn('Brand', flex: 13),
          ConfigurationTableColumn('Nomination Letter', flex: 18),
          ConfigurationTableColumn('Nomination Validity', flex: 17),
          ConfigurationTableColumn('Type', flex: 12),
          ConfigurationTableColumn('Action', flex: 6),
        ],
        rows: List.generate(form.nominationRows.length, _row),
      ),
      const SizedBox(height: 8),
      Text(
        form.approved
            ? "Saved rows are the buyers' Nominated items: each buyer's "
                  'profile lists them, and the cost sheet picks the supplier '
                  'from them.'
            : 'The supplier becomes a buyer\'s nomination once it is on the '
                  'approved supplier list; until then these rows are kept as '
                  'declared, and are linked to the buyer when it is saved '
                  'after approval.',
        style: _hintStyle,
      ),
    ],
  );
}

/// Document uploads reuse the shared upload bar from the widget catalog.
class _SupplierDocumentsSection extends StatelessWidget {
  final _SupplierForm form;
  final Future<void> Function(SupplierUploadSlot slot, String label) onPickFile;

  const _SupplierDocumentsSection({
    required this.form,
    required this.onPickFile,
  });

  Widget _uploadField(SupplierDocumentSlot slot) {
    final upload = form.documents[slot]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(slot.label, isRequired: slot.isRequired),
        const SizedBox(height: 8),
        _redBox(
          form.missing.contains(slot.label),
          FileUploadBar(
            width: double.infinity,
            height: 53,
            padding: const EdgeInsets.all(12),
            selectPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 5,
            ),
            selectTextStyle: const TextStyle(
              color: Color(0xFF2084FF),
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
            hintTextStyle: const TextStyle(
              color: Color(0xFF2084FF),
              fontSize: 14,
              fontWeight: FontWeight.w400,
              height: 1.2,
            ),
            hintText: upload.label,
            onSelectFiles: () => onPickFile(upload, slot.label),
          ),
        ),
      ],
    );
  }

  Widget _uploadRow(List<SupplierDocumentSlot> slots) => SizedBox(
    height: 77,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < slots.length; index++) ...[
          Expanded(child: _uploadField(slots[index])),
          if (index < slots.length - 1) const SizedBox(width: 12),
        ],
        for (var index = slots.length; index < 3; index++) ...[
          const SizedBox(width: 12),
          const Expanded(child: SizedBox()),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    const slots = SupplierDocumentSlot.values;
    return FormSectionCard(
      title: 'Supplier Documents',
      iconAsset: 'assets/icons/supplier_doc.png',
      iconHasBackground: true,
      isRequired: true,
      height: 408,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Column(
          children: [
            _uploadRow(slots.sublist(0, 3)),
            const SizedBox(height: 12),
            _uploadRow(slots.sublist(3, 6)),
            const SizedBox(height: 12),
            _uploadRow(slots.sublist(6, 9)),
            const SizedBox(height: 12),
            _uploadRow(slots.sublist(9)),
          ],
        ),
      ),
    );
  }
}

/// Final actions use the shared primary/secondary button widgets so their
/// styling remains aligned with the rest of the application's forms.
class _SupplierFormActions extends StatelessWidget {
  final bool isSaving;
  final String submitLabel;
  final bool showDraft;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;
  final VoidCallback onSaveDraft;

  const _SupplierFormActions({
    required this.isSaving,
    required this.submitLabel,
    required this.showDraft,
    required this.onCancel,
    required this.onSubmit,
    required this.onSaveDraft,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          onPressed: isSaving ? null : onCancel,
          icon: const Icon(Icons.close, color: Color(0xFFFF3B30), size: 16),
          label: const Text(
            'Cancel',
            style: TextStyle(
              color: Color(0xFFFF3B30),
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            fixedSize: const Size(170, 46),
            alignment: Alignment.center,
          ),
        ),
        const SizedBox(width: 32),
        PrimaryButton(
          label: isSaving ? 'Saving...' : submitLabel,
          icon: Icons.check,
          iconLeading: true,
          width: 170,
          height: 46,
          borderRadius: 6,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          onPressed: isSaving ? null : onSubmit,
        ),
        if (showDraft) const SizedBox(width: 32),
        if (showDraft)
          SecondaryButton(
            label: 'Save as Draft',
            iconWidget: Image.asset(
              'assets/icons/save.png',
              width: 16,
              height: 16,
            ),
            iconLeading: true,
            outlined: true,
            width: 170,
            height: 46,
            borderRadius: 6,
            fontSize: 16,
            fontWeight: FontWeight.w500,
            onPressed: isSaving ? null : onSaveDraft,
          ),
      ],
    ),
  );
}

class _AddSupplierTopBar extends StatelessWidget {
  final bool isEditing;

  const _AddSupplierTopBar({required this.isEditing});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const HeaderTitle(title: 'Suppliers List'),
                const SizedBox(height: 4),
                Breadcrumb(
                  crumbs: [
                    'Dashboard',
                    'Suppliers List',
                    isEditing ? 'Edit Supplier' : 'Add Supplier',
                  ],
                  routes: const ['/dev/dashboard', '/dev/suppliers-list', null],
                ),
              ],
            ),
          ),
          const NotificationIconButton(),
          const SizedBox(width: 8),
          const ChatIconButton(),
        ],
      ),
    );
  }
}
