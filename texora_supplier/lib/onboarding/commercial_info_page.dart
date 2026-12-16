import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:go_router/go_router.dart';
import 'package:web/web.dart' as web;
import 'package:flutter/services.dart';
import 'package:texora360/data/supplier_business_options.dart';
import 'package:texora360/model/cost_sheet/material_master_list.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/supplier/supplier_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/utility/file_download.dart' show remoteFileNameFrom;
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/widgets/calendar_widget.dart';
import 'package:texora360/widgets/filter_dropdown_widget.dart';
import 'package:texora360/widgets/file_upload_widget.dart';
import 'package:texora360/widgets/input_form_fields.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_form_rows.dart';
import 'package:texora360/data/buyer_form_options.dart'
    show buyerPaymentMethods;

/// Commercial information registration form.
///
/// Matches the Figma design: white card with logo, page title, and section
/// cards outlined in blue. Sections: Business Configuration, Certification,
/// Payment Information, Bank Information, Nomination Configuration, Supplier Docs.
class CommercialInfoPage extends StatefulWidget {
  const CommercialInfoPage({super.key});

  @override
  State<CommercialInfoPage> createState() => _CommercialInfoPageState();
}

class _CommercialInfoPageState extends State<CommercialInfoPage> {
  // ── Payment Information ───────────────────────────────────────────────────
  final _paymentType = TextEditingController();
  final _paymentCurrency = TextEditingController(text: 'USD');
  final _creditDays = TextEditingController();
  final _creditLimit = TextEditingController();

  // ── Bank Information ──────────────────────────────────────────────────────
  final _bankName = TextEditingController();
  final _branchName = TextEditingController();
  final _accountHolder = TextEditingController();
  final _accountNumber = TextEditingController();
  final _swiftCode = TextEditingController();
  final _bankCountry = TextEditingController();
  final _bankCurrency = TextEditingController(text: 'USD');

  // ── Grid rows and uploads ─────────────────────────────────────────────────
  final _fetchApi = FetchApi();
  final _businessRows = [SupplierBusinessRow(), SupplierBusinessRow()];
  final _certRows = [SupplierCertificationRow(), SupplierCertificationRow()];
  final _nominationRows = [SupplierNominationRow(), SupplierNominationRow()];
  final _documents = {
    for (final slot in _documentLabels.keys) slot: SupplierUploadSlot(),
  };
  bool _isSubmitting = false;

  /// The nine document slots this step asks for, with the label it shows.
  /// The business profile was already uploaded on General Information.
  static const _documentLabels = {
    SupplierDocumentSlot.tradeLicense: 'Trade License',
    SupplierDocumentSlot.tinCertificate: 'TIN Certificate',
    SupplierDocumentSlot.binVatCertificate: 'BIN/VAT Registration Certificate',
    SupplierDocumentSlot.ircCertificate: 'ERC Certificate',
    SupplierDocumentSlot.generalBondLicense:
        'General Bond License (if applicable)',
    SupplierDocumentSlot.itemCatalog: 'Item List & Catalog',
    SupplierDocumentSlot.bankCertificate: 'Bank Certificate',
    SupplierDocumentSlot.agreement: 'Agreement',
    SupplierDocumentSlot.factoryAudit: 'Factory Audit',
  };

  /// The material master lists behind the trim sections' sub-categories,
  /// keyed by section; a section that failed to load just offers none.
  final Map<String, TrimMasterList> _masters = {};

  /// The item names cost sheets already use in Other
  /// Charge, keyed by section: those sections' sub-category suggestions.
  final Map<String, List<String>> _usedNames = {};

  @override
  void initState() {
    super.initState();
    _checkApplication();
    _loadMasterLists();
    _loadUsedNames();
  }

  Future<void> _loadUsedNames() async {
    for (final section in supplierNamedSections) {
      try {
        final names = await _fetchApi.fetchBusinessItemNames(
          section,
          portal: true,
        );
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
        final master = await _fetchApi.fetchPortalMaterialMasterList(section);
        if (!mounted) return;
        setState(() => _masters[section] = master);
      } catch (_) {
        // The sub-category list for that section stays empty.
      }
    }
  }

  @override
  void dispose() {
    _fetchApi.close();
    for (final row in _businessRows) {
      row.dispose();
    }
    for (final row in _certRows) {
      row.dispose();
    }
    for (final row in _nominationRows) {
      row.dispose();
    }
    for (final c in [
      _paymentType,
      _paymentCurrency,
      _creditDays,
      _creditLimit,
      _bankName,
      _branchName,
      _accountHolder,
      _accountNumber,
      _swiftCode,
      _bankCountry,
      _bankCurrency,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// An application already in review or active has nothing left to fill in.
  Future<void> _checkApplication() async {
    try {
      final supplier = await _fetchApi.fetchMySupplier();
      if (!mounted) return;
      if (supplier.status == supplierAddStatus ||
          supplier.status == supplierSentForApprovalStatus ||
          supplier.status == supplierActiveStatus) {
        context.go(SupplierPaths.commercialInformationSubmitted);
        return;
      }
      setState(() => _populate(supplier));
      if (supplier.status == supplierRejectedStatus &&
          supplier.rejectionReason.isNotEmpty) {
        _toast('Application sent back: ${supplier.rejectionReason}');
      }
    } catch (_) {
      // Not signed in as a supplier: the form still renders, and saving
      // reports the problem.
    }
  }

  /// Fills the form with what was saved earlier (a draft, or an application
  /// that was sent back), so the supplier edits it instead of starting over.
  void _populate(Supplier s) {
    String? option(String value) => value.isEmpty ? null : value;
    String number(num value) =>
        value == 0 ? '' : value.toString().replaceFirst(RegExp(r'\.0$'), '');
    SupplierUploadSlot uploaded(String url) => SupplierUploadSlot()
      ..url = url
      ..fileName = url.isEmpty ? null : remoteFileNameFrom(url);

    _paymentType.text = s.payment.paymentTerms;
    _creditDays.text = number(s.payment.creditDays);
    _creditLimit.text = number(s.payment.creditLimit);
    if (s.payment.currency.isNotEmpty) {
      _paymentCurrency.text = s.payment.currency;
    }

    _bankName.text = s.bank.bankName;
    _branchName.text = s.bank.branchName;
    _accountHolder.text = s.bank.accountHolderName;
    _accountNumber.text = s.bank.accountNumber;
    _swiftCode.text = s.bank.swiftCode;
    _bankCountry.text = s.bank.bankCountry;
    if (s.bank.currency.isNotEmpty) _bankCurrency.text = s.bank.currency;

    for (final slot in _documents.keys) {
      _documents[slot] = uploaded(s.documents.urlFor(slot));
    }

    for (final row in _businessRows) {
      row.dispose();
    }
    _businessRows
      ..clear()
      ..addAll([
        for (final item in s.businessConfigs)
          SupplierBusinessRow.fromConfig(item, number(item.monthlyCapacityQty)),
      ]);
    if (_businessRows.isEmpty) _businessRows.add(SupplierBusinessRow());

    for (final row in _certRows) {
      row.dispose();
    }
    _certRows
      ..clear()
      ..addAll([
        for (final item in s.certifications)
          SupplierCertificationRow()
            ..name.text = item.certificateName
            ..expiry = DateTime.tryParse(item.expiryDate)
            ..file.url = item.certificateFileUrl
            ..file.fileName = item.certificateFileUrl.isEmpty
                ? null
                : remoteFileNameFrom(item.certificateFileUrl),
      ]);
    if (_certRows.isEmpty) _certRows.add(SupplierCertificationRow());

    for (final row in _nominationRows) {
      row.dispose();
    }
    _nominationRows
      ..clear()
      ..addAll([
        for (final item in s.nominations)
          SupplierNominationRow()
            ..productCategory = option(item.productCategory)
            ..productSubCategory = option(item.productSubCategory)
            ..buyerName.text = item.buyerName
            ..brand.text = item.brand
            ..letter.url = item.nominationLetterUrl
            ..letter.fileName = item.nominationLetterUrl.isEmpty
                ? null
                : remoteFileNameFrom(item.nominationLetterUrl)
            ..validity = DateTime.tryParse(item.nominationValidityDate),
      ]);
    if (_nominationRows.isEmpty) _nominationRows.add(SupplierNominationRow());
  }

  /// Picks a file and uploads it through POST /supplier-portal/upload,
  /// storing the hosted URL on [slot] for the PUT.
  Future<void> _pickInto(SupplierUploadSlot slot, String label) async {
    if (slot.uploading) return;
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();

    setState(() => slot.uploading = true);
    try {
      final url = await _fetchApi.uploadFile(
        bytes,
        picked.name,
        path: '/supplier-portal/upload',
      );
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        slot.url = url;
        slot.fileName = picked.name;
      });
    } catch (e) {
      if (mounted) _toast('Failed to upload $label: $e');
    } finally {
      if (mounted) setState(() => slot.uploading = false);
    }
  }

  int _int(TextEditingController c) =>
      (double.tryParse(c.text.trim()) ?? 0).round();

  /// ISO date-only (yyyy-MM-dd) as backend2's `isodate`-tagged fields expect.
  String _isoDate(DateTime? d) => d == null
      ? ''
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool get _hasUploadInProgress =>
      _documents.values.any((slot) => slot.uploading) ||
      _certRows.any((row) => row.file.uploading) ||
      _nominationRows.any((row) => row.letter.uploading);

  /// Checks what backend2 will require on submit, so the supplier hears about
  /// it before the round trip.
  bool _validate() {
    final missing = <String>[];
    void require(String label, bool valid) {
      if (!valid) missing.add(label);
    }

    // Rows with nothing but an Item Category are dropped, not saved (one
    // empty row stays when there is nothing else).
    final placeholders = _businessRows.where((r) => r.isPlaceholder).toList();
    if (placeholders.isNotEmpty) {
      final keepOne = placeholders.length == _businessRows.length;
      setState(() {
        for (final row in keepOne ? placeholders.skip(1) : placeholders) {
          _businessRows.remove(row);
          row.dispose();
        }
      });
    }
    final businessProblem = supplierBusinessRowsProblem(_businessRows);
    if (businessProblem != null) missing.add(businessProblem);
    require(
      'Certification (name of certificate)',
      _certRows.any((r) => r.isComplete) &&
          !_certRows.any((r) => !r.isBlank && !r.isComplete),
    );
    require('Payment terms', _paymentType.text.trim().isNotEmpty);
    require('Bank name', _bankName.text.trim().isNotEmpty);
    require('Account holder name', _accountHolder.text.trim().isNotEmpty);
    require(
      'Account number (8-20 digits only)',
      RegExp(r'^\d{8,20}$').hasMatch(_accountNumber.text.trim()),
    );
    require(
      'SWIFT code (8 or 11 characters)',
      RegExp(
        r'^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?$',
      ).hasMatch(_swiftCode.text.trim().toUpperCase()),
    );
    require('Bank country', _bankCountry.text.trim().isNotEmpty);
    for (final entry in _documents.entries) {
      require(
        _documentLabels[entry.key]!,
        !entry.key.isRequired || entry.value.url.isNotEmpty,
      );
    }

    if (missing.isEmpty) return true;
    _toast('Required/invalid: ${missing.join(', ')}');
    return false;
  }

  /// Rows still at their blank default are left out, so an untouched row
  /// doesn't trip backend2's per-row `required` validation.
  Supplier _buildCommercial() => Supplier(
    payment: SupplierPayment(
      paymentTerms: _paymentType.text.trim(),
      creditDays: _int(_creditDays),
      creditLimit: double.tryParse(_creditLimit.text.trim()) ?? 0,
      currency: _paymentCurrency.text.trim(),
    ),
    bank: SupplierBank(
      bankName: _bankName.text.trim(),
      branchName: _branchName.text.trim(),
      accountHolderName: _accountHolder.text.trim(),
      accountNumber: _accountNumber.text.trim(),
      swiftCode: _swiftCode.text.trim().toUpperCase(),
      bankCountry: _bankCountry.text.trim(),
      currency: _bankCurrency.text.trim(),
    ),
    documents: SupplierDocuments({
      for (final entry in _documents.entries)
        if (entry.value.url.isNotEmpty) entry.key: entry.value.url,
    }),
    businessConfigs: [
      for (final row in _businessRows)
        if (row.isComplete) row.toConfig(_int(row.capacity)),
    ],
    certifications: [
      for (final row in _certRows)
        if (row.isComplete)
          SupplierCertification(
            certificateName: row.name.text.trim(),
            expiryDate: _isoDate(row.expiry),
            certificateFileUrl: row.file.url,
          ),
    ],
    nominations: [
      for (final row in _nominationRows)
        if (row.isComplete)
          SupplierNomination(
            productCategory: row.productCategory!,
            productSubCategory: row.productSubCategory ?? '',
            buyerName: row.buyerName.text.trim(),
            brand: row.brand.text.trim(),
            nominationLetterUrl: row.letter.url,
            nominationValidityDate: _isoDate(row.validity),
          ),
    ],
  );

  /// PUT /supplier-portal/me/commercial, then POST /supplier-portal/me/submit
  /// to send the whole application in for review.
  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_hasUploadInProgress) {
      _toast('Please wait for file uploads to finish');
      return;
    }
    if (!_validate()) return;

    setState(() => _isSubmitting = true);
    try {
      await _fetchApi.putMySupplierCommercial(_buildCommercial());
      await _fetchApi.submitMySupplier();
      if (!mounted) return;
      context.go(SupplierPaths.commercialInformationSubmitted);
    } on BuyerApiException catch (e) {
      if (!mounted) return;
      final fieldErrors = e.fieldErrors;
      _toast(
        fieldErrors != null && fieldErrors.isNotEmpty
            ? fieldErrors.map((fe) => fe.message).join(', ')
            : e.message,
      );
    } catch (e) {
      if (mounted) _toast('Failed to submit: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/login_bg.jpg', fit: BoxFit.cover),
            Container(color: Colors.white.withValues(alpha: 0.75)),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  vertical: 40,
                  horizontal: 16,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1588),
                  child: Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A000000),
                          offset: Offset(0, 4),
                          blurRadius: 10,
                          spreadRadius: 0,
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Logo
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Image.asset(
                            'assets/icons/texora_logo.png',
                            width: 160,
                            height: 40,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Page title
                        Text(
                          'Commercial Information',
                          style: AppTextStyles.pageTitle,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Enter the required information below to register.',
                          style: AppTextStyles.sectionTitle.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 24),
                        // Sections
                        _buildBusinessConfiguration(),
                        const SizedBox(height: 16),
                        _buildCertification(),
                        const SizedBox(height: 16),
                        _buildPaymentInformation(),
                        const SizedBox(height: 16),
                        _buildBankInformation(),
                        const SizedBox(height: 16),
                        _buildNominationConfiguration(),
                        const SizedBox(height: 16),
                        _buildSupplierDocuments(),
                        const SizedBox(height: 24),
                        // Submit
                        Center(
                          child: SizedBox(
                            width: 314,
                            height: 46,
                            child: ElevatedButton(
                              onPressed: _isSubmitting ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: EdgeInsets.zero,
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                _isSubmitting ? 'Submitting...' : 'Submit',
                                style: AppTextStyles.tableData.copyWith(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => web.window.location.assign(
                              SupplierPaths.loginAsset,
                            ),
                            child: Text.rich(
                              TextSpan(
                                style: AppTextStyles.tableData.copyWith(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                                children: [
                                  const TextSpan(
                                    text: 'Already have an account? ',
                                  ),
                                  TextSpan(
                                    text: 'Sign in',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Sections ──────────────────────────────────────────────────────────────

  Widget _buildBusinessConfiguration() {
    return _sectionCard(
      title: 'Business Configuration',
      icon: Icons.business_outlined,
      required: true,
      onAdd: () => setState(() => _businessRows.add(SupplierBusinessRow())),
      child: _dataTable(
        headers: const [
          'Item Category',
          'Item sub-category',
          'Item Type',
          'Monthly Capacity QTY',
          'Unit',
        ],
        rows: [
          for (final row in _businessRows)
            [
              // Item Category is a cost sheet section: its label is shown,
              // its code (fabric / trim / packing / mis / other) saved —
              // the value a bid line carries, so bids can invite this
              // supplier.
              _dropdownCell(
                'Select item category',
                value: row.category == null
                    ? null
                    : supplierItemCategoryLabel(row.category),
                options: supplierItemCategoryLabels,
                onSelected: (label) {
                  final code = supplierItemCategoryCode(label);
                  if (code == row.category) return;
                  // _dropdownCell rebuilds after this returns.
                  row
                    ..category = code
                    ..subCategory = null
                    ..itemType = null
                    ..keepUnitValidFor(code)
                    ..picked();
                },
              ),
              _subCategoryCell(row),
              _itemTypeCell(row),
              _cell(
                'Enter your capacity',
                controller: row.capacity,
                numeric: true,
              ),
              _unitCell(row),
            ],
        ],
        showIndex: false,
        onDeleteRow: (index) {
          if (_businessRows.length <= 1) return;
          setState(() => _businessRows.removeAt(index).dispose());
        },
      ),
    );
  }

  Widget _buildCertification() {
    return _sectionCard(
      title: 'Certification',
      icon: Icons.verified_outlined,
      onAdd: () => setState(() => _certRows.add(SupplierCertificationRow())),
      child: _dataTable(
        headers: const [
          'Name of Certificate',
          'Certificate Expire Date',
          'Certificate File',
        ],
        rows: [
          for (final row in _certRows)
            [
              _cell('Enter name of certificate', controller: row.name),
              _dateCell(
                'Select validity date',
                value: row.expiry,
                onChanged: (date) => row.expiry = date,
              ),
              _uploadCell(row.file, 'Certificate'),
            ],
        ],
        showIndex: false,
        onDeleteRow: (index) {
          if (_certRows.length <= 1) return;
          setState(() => _certRows.removeAt(index).dispose());
        },
      ),
    );
  }

  Widget _buildPaymentInformation() {
    return _sectionCard(
      title: 'Payment Information',
      icon: Icons.payments_outlined,
      required: true,
      child: _paymentFields(),
    );
  }

  Widget _buildBankInformation() {
    return _sectionCard(
      title: 'Bank Information',
      icon: Icons.account_balance_outlined,
      required: true,
      child: _bankFields(),
    );
  }

  Widget _buildNominationConfiguration() {
    return _sectionCard(
      title: 'Nomination Configuration',
      icon: Icons.person_outline,
      onAdd: () => setState(() => _nominationRows.add(SupplierNominationRow())),
      child: _dataTable(
        headers: const [
          'Product Category',
          'Product sub-category',
          'Buyer Name',
          'Brand',
          'Nomination Letter',
          'Nomination Validity',
        ],
        rows: [
          for (final row in _nominationRows)
            [
              _dropdownCell(
                'Select product category',
                value: row.productCategory,
                onSelected: (value) => row.productCategory = value,
              ),
              _dropdownCell(
                'Select product sub-category',
                value: row.productSubCategory,
                onSelected: (value) => row.productSubCategory = value,
              ),
              _cell('Enter Buyer name', controller: row.buyerName),
              _cell('Enter brand name', controller: row.brand),
              _uploadCell(row.letter, 'Nomination letter'),
              _dateCell(
                'Select validity date',
                value: row.validity,
                onChanged: (date) => row.validity = date,
              ),
            ],
        ],
        showIndex: false,
        onDeleteRow: (index) {
          if (_nominationRows.length <= 1) return;
          setState(() => _nominationRows.removeAt(index).dispose());
        },
      ),
    );
  }

  Widget _buildSupplierDocuments() {
    final slots = _documentLabels.keys.toList();
    final labels = _documentLabels.values.toList();
    return _sectionCard(
      title: 'Supplier Documents',
      icon: Icons.folder_open_outlined,
      required: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 800 ? 3 : 1;
          return GridView.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              // 16 px label + 4 px gap + 53 px upload control.
              mainAxisExtent: 73,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: labels.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemBuilder: (context, index) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 16,
                  child: Text(
                    labels[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.fieldLabel.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textLabel,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: FileUploadBar(
                    hintText: _documents[slots[index]]!.label,
                    onSelectFiles: () =>
                        _pickInto(_documents[slots[index]]!, labels[index]),
                    width: double.infinity,
                    height: 53,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    selectPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    selectTextStyle: AppTextStyles.tableData.copyWith(
                      fontSize: 12,
                      color: AppColors.primary,
                    ),
                    hintTextStyle: AppTextStyles.tableData.copyWith(
                      fontSize: 12,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Section card ──────────────────────────────────────────────────────────

  Widget _sectionCard({
    required String title,
    required Widget child,
    IconData? icon,
    bool required = false,
    VoidCallback? onAdd,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        // Figma spec: 1 px, #000000 at 5% opacity
        border: Border.all(color: Color(0x0D000000)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF1F3F5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 14, color: AppColors.textPrimary),
                ),
                const SizedBox(width: 12),
              ],
              Text.rich(
                TextSpan(
                  text: title,
                  children: [
                    if (required)
                      const TextSpan(
                        text: ' *',
                        style: TextStyle(color: Colors.red),
                      ),
                  ],
                ),
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  letterSpacing: 0,
                  color: const Color(0xFF3E3E3E),
                ),
              ),
              if (onAdd != null) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: onAdd,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add, size: 14, color: Colors.white),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  // ── Field layouts ─────────────────────────────────────────────────────────

  Widget _paymentFields() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 760;
        final fields = [
          _dropdownField(
            label: 'Payment Terms',
            hint: 'Select a payment terms',
            controller: _paymentType,
            options: buyerPaymentMethods,
          ),
          _labeledInput(
            label: 'Credit Days',
            hint: 'Enter credit days',
            controller: _creditDays,
            keyboardType: TextInputType.number,
          ),
          _labeledInput(
            label: 'Credit Limit',
            hint: 'Enter credit limit',
            controller: _creditLimit,
            keyboardType: TextInputType.number,
          ),
          _dropdownField(
            label: 'Currency',
            hint: 'USD',
            controller: _paymentCurrency,
            options: const ['USD', 'EUR', 'GBP', 'BDT'],
            isCurrency: true,
          ),
        ];
        if (isCompact) return _fieldGrid(fields);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: fields[0]),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: fields[1]),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: fields[2]),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: fields[3]),
          ],
        );
      },
    );
  }

  Widget _bankFields() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fields = [
          _labeledInput(
            label: 'Bank Name',
            hint: 'Enter a bank Names',
            controller: _bankName,
          ),
          _labeledInput(
            label: 'Branch Name',
            hint: 'Enter Bank branch Name',
            controller: _branchName,
          ),
          _labeledInput(
            label: 'Account Holder Name',
            hint: 'Enter bank account name',
            controller: _accountHolder,
          ),
          _labeledInput(
            label: 'Account Number',
            hint: 'Enter bank account number (8-20 digits)',
            controller: _accountNumber,
            // fixedPrefix: 'ACC-',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(20),
            ],
          ),
          _labeledInput(
            label: 'SWIFT Code (Must (4) 8-11 character)',
            hint: 'Enter swift Code',
            controller: _swiftCode,
          ),
          _dropdownField(
            label: 'Bank Country',
            hint: 'Select your bank country',
            controller: _bankCountry,
            options: const ['Bangladesh', 'India', 'China', 'United States'],
          ),
          _dropdownField(
            label: 'Bank Account Currency',
            hint: 'USD',
            controller: _bankCurrency,
            options: const ['USD', 'EUR', 'GBP', 'BDT'],
            isCurrency: true,
          ),
        ];
        if (constraints.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              fields[0],
              const SizedBox(height: 12),
              fields[1],
              const SizedBox(height: 12),
              fields[2],
              const SizedBox(height: 12),
              fields[5],
              const SizedBox(height: 12),
              fields[6],
              const SizedBox(height: 12),
              fields[3],
              const SizedBox(height: 12),
              fields[4],
            ],
          );
        }
        if (constraints.maxWidth < 760) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: fields[0]),
                  const SizedBox(width: 12),
                  Expanded(child: fields[1]),
                ],
              ),
              const SizedBox(height: 12),
              fields[2],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: fields[5]),
                  const SizedBox(width: 12),
                  Expanded(child: fields[6]),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: fields[3]),
                  const SizedBox(width: 12),
                  Expanded(child: fields[4]),
                ],
              ),
            ],
          );
        }
        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: fields[i]),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: fields[3]),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: fields[4]),
                const SizedBox(width: 12),
                Expanded(child: fields[5]),
                const SizedBox(width: 12),
                Expanded(child: fields[6]),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _fieldGrid(List<Widget> fields) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 4
            : constraints.maxWidth >= 480
            ? 2
            : 1;
        return GridView.count(
          crossAxisCount: columns,
          childAspectRatio: columns == 1 ? 5.5 : 2.8,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: fields,
        );
      },
    );
  }

  // ── Labeled input ────────────────────────────────────────────────────────

  Widget _labeledInput({
    required String label,
    required String hint,
    TextEditingController? controller,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? fixedPrefix,
  }) {
    return LabeledTextField(
      prefix: fixedPrefix == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                fixedPrefix,
                style: AppTextStyles.tableData.copyWith(fontSize: 12),
              ),
            ),
      label: label,
      hintText: hint,
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      height: 46,
      labelGap: 4,
      labelStyle: AppTextStyles.fieldLabel.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: AppColors.textLabel,
      ),
      textStyle: AppTextStyles.tableData.copyWith(fontSize: 12),
      hintStyle: AppTextStyles.tableData.copyWith(
        color: AppColors.textSecondary,
        fontSize: 12,
      ),
      textAlignVertical: TextAlignVertical.top,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
    );
  }

  // ── Labeled dropdown ──────────────────────────────────────────────────────

  Widget _dropdownField({
    required String label,
    required String hint,
    required List<String> options,
    TextEditingController? controller,
    bool isCurrency = false,
  }) {
    final selected = controller?.text.isEmpty == false
        ? controller!.text
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.fieldLabel.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.textLabel,
          ),
        ),
        const SizedBox(height: 4),
        FilterDropdownWidget(
          label: selected ?? hint,
          options: options,
          searchable: true,
          width: double.infinity,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: AppColors.tableHeaderBg,
          borderColor: AppColors.border,
          borderRadius: 6,
          labelStyle: AppTextStyles.tableData.copyWith(fontSize: 12),
          textColor: selected == null
              ? AppColors.textSecondary
              : AppColors.textPrimary,
          trailing: const Icon(Icons.arrow_drop_down, size: 18),
          leading: isCurrency
              ? _flagBadge(_flagForCurrency(selected ?? hint))
              : null,
          trailingGap: 6,
          onSelected: (value) {
            if (controller != null) {
              controller.text = value;
              setState(() {});
            }
          },
        ),
      ],
    );
  }

  // ── Data table ────────────────────────────────────────────────────────────

  Widget _dataTable({
    required List<String> headers,
    List<List<Widget>>? rows,
    bool showIndex = true,
    ValueChanged<int>? onDeleteRow,
  }) {
    final tableRows = rows ?? [];
    return LayoutBuilder(
      builder: (context, constraints) {
        const actionWidth = 70.0;
        final indexWidth = showIndex ? 36.0 : 0.0;
        final minimumWidth = headers.length * 140.0 + indexWidth + actionWidth;
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : minimumWidth;
        final tableWidth = availableWidth < minimumWidth
            ? minimumWidth
            : availableWidth;

        // Figma spec: 1px bottom border #000000 4%
        const rowBorder = Border(bottom: BorderSide(color: Color(0x0A000000)));

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0x0A000000)),
                borderRadius: BorderRadius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Header row (Figma: 48px, light gray bg, bottom border) ─
                  Container(
                    height: 48,
                    decoration: const BoxDecoration(
                      color: AppColors.tableHeaderBg,
                      border: rowBorder,
                    ),
                    child: Row(
                      children: [
                        if (showIndex) _fixedHeaderCell('#', width: indexWidth),
                        for (final h in headers)
                          Expanded(child: _expandedHeaderCell(h)),
                        _fixedHeaderCell('Action', width: actionWidth),
                      ],
                    ),
                  ),
                  // ── Data rows (Figma: 48px, white bg, 1px bottom border) ──
                  for (
                    var rowIndex = 0;
                    rowIndex < tableRows.length;
                    rowIndex++
                  )
                    Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: rowIndex < tableRows.length - 1
                            ? rowBorder
                            : null,
                      ),
                      child: Row(
                        children: [
                          if (showIndex)
                            _fixedDataCell(
                              Text(
                                '${rowIndex + 1}',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.tableData.copyWith(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              width: indexWidth,
                            ),
                          for (final cell in tableRows[rowIndex])
                            Expanded(child: _expandedDataCell(cell)),
                          _fixedDataCell(
                            InkWell(
                              onTap: onDeleteRow == null
                                  ? null
                                  : () => onDeleteRow(rowIndex),
                              child: Center(
                                child: Image.asset(
                                  'assets/icons/delete.png',
                                  width: 14,
                                  height: 17,
                                ),
                              ),
                            ),
                            width: actionWidth,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Fixed-width cells (index # and Action) ────────────────────────────────

  Widget _fixedHeaderCell(String text, {required double width}) {
    return SizedBox(
      width: width,
      height: 48,
      child: Center(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppTextStyles.tableHeader.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _fixedDataCell(Widget child, {required double width}) {
    return SizedBox(
      width: width,
      height: 48,
      child: Center(child: child),
    );
  }

  // ── Expanded cells (data columns — fill remaining width) ─────────────────

  Widget _expandedHeaderCell(String text) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: Color(0x0A000000))),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppTextStyles.tableHeader.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _expandedDataCell(Widget child) {
    return Container(
      height: 48,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: Color(0x0A000000))),
      ),
      child: child,
    );
  }

  // ── Business Configuration cells ─────────────────────────────────────────

  /// Item Sub-category: the family from the cost sheet's own lists, or —
  /// for Other Charge — the item name, suggested from the names cost
  /// sheets use and typed when new. A saved value no longer in the list
  /// (a Value Addition name typed before) is kept as a choice.
  ///
  /// Sub-categories other rows already hold are left out (#1795); the
  /// cell's tooltip names them and their rows.
  Widget _subCategoryCell(SupplierBusinessRow row) {
    final named = supplierSectionIsNamed(row.category);
    final choices = _choices(row);
    final options = choices.subCategories;
    return _withTakenTooltip(
      choices.subCategoryTooltip,
      _dropdownCell(
        row.category == null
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
      _dropdownCell(
        choices.typeHint,
        value: choices.typeValue,
        options: choices.types,
        onSelected: (value) {
          row
            ..itemType = value == supplierAnyItemType ? null : value
            ..picked();
        },
      ),
    );
  }

  /// What [row]'s dropdowns offer: the items other rows already hold are
  /// left out.
  SupplierBusinessRowChoices _choices(SupplierBusinessRow row) =>
      supplierBusinessRowChoices(
        row,
        supplierBusinessTakenBy(_businessRows, row),
        _masters,
        _usedNames,
      );

  /// [cell] with a tooltip naming what its list leaves out, when anything.
  Widget _withTakenTooltip(String tooltip, Widget cell) =>
      tooltip.isEmpty ? cell : Tooltip(message: tooltip, child: cell);

  /// Unit of the Monthly Capacity QTY, from the cost sheet's unit list.
  Widget _unitCell(SupplierBusinessRow row) {
    return _dropdownCell(
      'Select unit',
      value: row.unit,
      options: supplierUnitOptions(row.category),
      onSelected: (value) => row.unit = value,
    );
  }

  // ── Table cell widgets ────────────────────────────────────────────────────

  Widget _cell(
    String hint, {
    TextEditingController? controller,
    bool numeric = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      inputFormatters: numeric ? decimalInputFormatters : null,
      style: AppTextStyles.tableData.copyWith(
        fontSize: 12,
        color: AppColors.textPrimary,
      ),
      textAlign: TextAlign.center,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: AppTextStyles.tableData.copyWith(
          color: AppColors.textSecondary,
          fontSize: 12,
        ),
        border: InputBorder.none,
        filled: false,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }

  Widget _dropdownCell(
    String hint, {
    required String? value,
    required ValueChanged<String> onSelected,
    List<String> options = const [
      'Category One',
      'Category Two',
      'Category Three',
    ],
    bool allowTyped = false,
  }) {
    final selected = value;
    return FilterDropdownWidget(
      label: selected ?? hint,
      options: options,
      searchable: true,
      allowTyped: allowTyped,
      forceOpenBelow: true,
      width: double.infinity,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      labelStyle: AppTextStyles.tableData.copyWith(fontSize: 12),
      textColor: selected == null
          ? AppColors.textSecondary
          : AppColors.textPrimary,
      trailing: const Icon(
        Icons.arrow_drop_down,
        size: 18,
        color: AppColors.textSecondary,
      ),
      trailingGap: 4,
      onSelected: (picked) {
        onSelected(picked);
        setState(() {});
      },
    );
  }

  Widget _dateCell(
    String hint, {
    required DateTime? value,
    required ValueChanged<DateTime> onChanged,
  }) {
    final text = value == null
        ? ''
        : '${value.day.toString().padLeft(2, '0')}/'
              '${value.month.toString().padLeft(2, '0')}/${value.year}';
    return InkWell(
      onTap: () async {
        final date = await showDialog<DateTime>(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: Colors.transparent,
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              child: CalendarWidget(
                initialDate: DateTime.now(),
                onDateChanged: Navigator.of(context).pop,
              ),
            ),
          ),
        );
        if (date != null) {
          onChanged(date);
          setState(() {});
        }
      },
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.isNotEmpty ? text : hint,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.tableData.copyWith(
                color: text.isNotEmpty
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
          Image.asset(
            'assets/icons/calander.png',
            width: 16,
            height: 16,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _uploadCell(SupplierUploadSlot slot, String label) {
    return FileUploadCell(
      fileName: slot.label,
      onTap: () => _pickInto(slot, label),
      hintStyle: AppTextStyles.tableData.copyWith(
        fontSize: 12,
        color: AppColors.textSecondary,
      ),
    );
  }

  // ── Currency helpers ──────────────────────────────────────────────────────

  String _flagForCurrency(String? currency) {
    return switch (currency) {
      'EUR' => '🇪🇺',
      'GBP' => '🇬🇧',
      'BDT' => '🇧🇩',
      _ => '🇺🇸',
    };
  }

  Widget _flagBadge(String flag) {
    return Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFFF1F3F5),
        shape: BoxShape.circle,
      ),
      child: ClipOval(child: Text(flag, style: const TextStyle(fontSize: 11))),
    );
  }
}
