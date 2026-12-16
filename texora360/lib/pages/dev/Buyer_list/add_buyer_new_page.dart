import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:texora360/model/client/client.dart';
import '../../../data/buyer_form_options.dart';
import '../../../data/world_countries.dart';
import '../../../data/nomination_options.dart';
import '../../../model/status/statusmap.dart';
import '../../../model/supplier/supplier_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/file_upload_widget.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/buyer_form_table_widget.dart';
import '../../../widgets/nomination_type_pill.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import 'package:flutter/services.dart';

/// New-design sections of the Add Buyer form.
/// It is only the content (no PageLayout), so AddBuyerPage can place it
/// under its old sections.
class AddBuyerNewPage extends StatefulWidget {
  const AddBuyerNewPage({super.key, this.initialClient});

  /// The saved buyer being edited (GET /buyers/:id), or null to add a new
  /// one. Every section starts filled from it and [AddBuyerNewPageState
  /// .buildClient] builds on top of it.
  final Client? initialClient;

  @override
  State<AddBuyerNewPage> createState() => AddBuyerNewPageState();
}

class AddBuyerNewPageState extends State<AddBuyerNewPage> {
  final _fetchApi = FetchApi();
  final client = Client(
    // Map the remaining fields and table rows here.
  );

  static const TextStyle _hintStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFF9CA3AF),
  );

  // ── Client identity ──
  final _clientTypeController = TextEditingController();
  final _clientLegalNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _labelController = TextEditingController();
  final _buyerGroupController = TextEditingController();
  final _countryController = TextEditingController();
  final _regionController = TextEditingController();
  final _registrationNoController = TextEditingController();
  final _taxIdController = TextEditingController();
  final _vendorCodeController = TextEditingController();
  final _managementTeamController = TextEditingController();
  final _websiteController = TextEditingController();
  final _registeredAddressController = TextEditingController();
  final _billingAddressController = TextEditingController();
  bool _sameAsRegistered = false;
  String? _pictureFileName;
  String _pictureUrl = '';
  bool _isUploadingPicture = false;

  // TEMP dummy options: replace with the real lists.
  static const _clientTypes = ['Brand', 'Retailer', 'Buying house', 'Agent'];
  static const _managementTeams = ['Merchandising', 'Sales', 'Compliance'];

  // ── Section 2: Brands Information ──
  // Starts with one row; the section is required, so the last row can't be
  // deleted.
  final List<_BrandRow> _brandRows = [_BrandRow()];

  // TEMP dummy options: replace with the real department list.
  static const _departments = ['Men', 'Women', 'Kids', 'Home'];

  // ── Section 3: Contacts information ──
  final List<_ContactRow> _contactRows = [_ContactRow()];

  // ── Section 4: Shipping Information's ──
  final List<_ShippingRow> _shippingRows = [_ShippingRow()];

  // TEMP dummy options: replace with the real port list.
  static const _ports = [
    'Chattogram',
    'Mongla',
    'Dhaka ICD',
    'Singapore',
    'Colombo',
    'Rotterdam',
  ];

  // ── Section 5: Manuals and documents ──
  final List<_DocumentRow> _documentRows = [_DocumentRow()];

  // TEMP dummy options: replace with the real lists.
  static const _documentTypes = [
    'Manual',
    'Guideline',
    'Code of conduct',
    'Specification',
  ];
  static const _documentSources = ['Buyer portal', 'Email', 'Meeting', 'Other'];
  // ── Section 6: Business information ──
  final List<_BusinessRow> _businessRows = [_BusinessRow()];
  // ── Section 7: Currency ──
  final List<_CurrencyRow> _currencyRows = [_CurrencyRow()];

  // TEMP dummy options: replace with the real factory list
  // (FetchApi.fetchFactories() already loads it).
  static const _factories = ['Factory 1', 'Factory 2', 'Factory 3'];

  // ── Section 8: Payment and delivery terms ──
  final List<_PaymentTermRow> _paymentTermRows = [_PaymentTermRow()];

  // ── Section 9: Other client-specific charges ──
  final List<_ChargeRow> _chargeRows = [_ChargeRow()];

  // ── Section 10: Commercial expenses — rolling six months ──
  final List<_ExpenseRow> _expenseRows = [_ExpenseRow()];

  // ── Section 11: Early payment discount ──
  final List<_EarlyDiscountRow> _earlyDiscountRows = [_EarlyDiscountRow()];

  // TEMP dummy options: replace with the real lists.
  static const _paymentTerms = [
    'Advance',
    'LC at sight',
    'LC 60 days',
    'TT 30 days',
    'TT 60 days',
    'TT 90 days',
  ];
  static const _countDaysFrom = [
    'Invoice date',
    'Shipment date',
    'B/L date',
    'Delivery date',
  ];
  static const _incoterms = ['EXW', 'FCA', 'FOB', 'CFR', 'CIF', 'DAP', 'DDP'];
  static const _incotermVersions = ['Incoterms 2010', 'Incoterms 2020'];
  static const _shippingModes = ['Sea', 'Air', 'Road', 'Rail', 'Courier'];
  static const _chargeTypes = [
    'Commission',
    'Handling fee',
    'Testing fee',
    'Inspection fee',
    'Other',
  ];
  static const _chargeBases = [
    'Per piece',
    'Per order',
    'Per shipment',
    '% of value',
  ];
  static const _expenseCategories = [
    'Sampling',
    'Testing',
    'Inspection',
    'Courier',
    'Commission',
    'Other',
  ];
  static const _yesNo = ['Yes', 'No'];
  static const _referenceEvents = [
    'Invoice date',
    'Shipment date',
    'Goods receipt',
    'Delivery date',
  ];

  // ── Section 12: Default funding ──
  final List<_DefaultFundingRow> _defaultFundingRows = [_DefaultFundingRow()];

  // ── Section 13: Facility ──
  final List<_FacilityRow> _facilityRows = [_FacilityRow()];

  // ── Section 14: Cost and conditions ──
  final List<_CostConditionRow> _costConditionRows = [_CostConditionRow()];

  // ── Section 15: Credit Rating ──
  final List<_CreditRatingRow> _creditRatingRows = [_CreditRatingRow()];

  // TEMP dummy options: replace with the real lists.
  static const _bankFacilities = [
    'Bank facility 1',
    'Bank facility 2',
    'Bank facility 3',
  ];
  static const _institutions = ['Bank A', 'Bank B', 'Factoring company'];
  static const _feeBases = [
    'Flat fee',
    'Per invoice',
    '% of limit',
    '% of amount',
  ];
  // ── Section 16: Exposure ──
  final List<_ExposureRow> _exposureRows = [_ExposureRow()];

  // ── Section 17: Policy ──
  final List<_PolicyRow> _policyRows = [_PolicyRow()];

  // ── Section 18: Dates and cover ──
  final List<_DatesCoverRow> _datesCoverRows = [_DatesCoverRow()];

  // ── Section 19: Insurance charges ──
  final List<_InsuranceChargeRow> _insuranceChargeRows = [
    _InsuranceChargeRow(),
  ];

  // TEMP dummy options: replace with the real lists.
  static const _policyRefs = ['POL-001', 'POL-002', 'POL-003'];
  static const _insurers = ['Insurer A', 'Insurer B', 'Insurer C'];
  static const _limitTypes = ['Per buyer', 'Per order', 'Aggregate'];
  static const _insuranceChargeTypes = [
    'Premium',
    'Policy fee',
    'Tax',
    'Other',
  ];
  // ── Section 20: Buyer bank information ──
  final List<_BankRow> _bankRows = [_BankRow()];

  // ── Section 21: Certificates required ──
  final List<_CertificateRequiredRow> _certificateRequiredRows = [
    _CertificateRequiredRow(),
  ];

  // ── Section 22: Client-approved factories ──
  final List<_ApprovedFactoryRow> _approvedFactoryRows = [
    _ApprovedFactoryRow(),
  ];

  // ── Section 23: Audits ──
  final List<_AuditRow> _auditRows = [_AuditRow()];
  // ── Section 24: Sampling requirements ──
  // The design starts with three rows.
  final List<_SamplingRow> _samplingRows = [_SamplingRow()];

  // Stage names from the flow strip. They are also the options of the
  // Sample stage and Prerequisite dropdowns.
  static const _sampleStages = [
    'Proto',
    'Fit',
    'Salesman',
    'Pre-production (PP)',
    'Gold Seal',
    'Size set',
    'Top of production (TOP)',
  ];

  // TEMP dummy options: replace with the real list.
  static const _uoms = ['Pcs', 'Set', 'Pair', 'Dozen'];

  // ── Section 25: Testing requirements ──
  final List<_TestingRow> _testingRows = [_TestingRow()];

  // ── Section 26: Quality assessment ──
  final List<_QualityRow> _qualityRows = [_QualityRow()];

  // ── Section 27: Inspection arrangement ──
  final List<_InspectionRow> _inspectionRows = [_InspectionRow()];

  // ── Section 28: Nominated items ──
  final List<_NominatedItemRow> _nominatedItemRows = [_NominatedItemRow()];


  /// The Testing requirements "Item category" options: Fabric, then every
  /// Material Master category (trims, packing, value addition). A bid's
  /// item matches a requirement by its category (#1853), so these are the
  /// names the cost sheet's items carry. Fabric alone until the list loads.
  List<String> _testCategories = const ['Fabric'];

  /// The Material Master's categories (every section), once loaded.
  List<String> _mmCategories = const [];

  /// The approved supplier list (status 32_supplier_active): the only
  /// suppliers a nomination may name. Empty until loaded.
  List<SupplierSummary> _approvedSuppliers = const [];

  /// Nominated items' "Item / process" options (spec §7): ALL, the
  /// material groups, then a specific fabric category or Material Master
  /// category. A group covers categories added to the master later.
  List<String> get _nominationScopes => nominationScopeOptions(_mmCategories);

  /// How many suppliers the rows nominate for each item and brand (by
  /// nominationShareKey; rows still valid, with a supplier): one makes the
  /// item single nominated, more multiple.
  Map<String, int> _nominationCounts() {
    final today = DateTime.now();
    final suppliers = <String, Set<int>>{};
    for (final row in _nominatedItemRows) {
      final id = row.supplierId;
      if (id == null ||
          row.item.text.trim().isEmpty ||
          !nominationLive(row.validity, today)) {
        continue;
      }
      suppliers
          .putIfAbsent(
            nominationShareKey(row.item.text, row.brand.text),
            () => {},
          )
          .add(id);
    }
    return {for (final e in suppliers.entries) e.key: e.value.length};
  }

  /// Loads [_approvedSuppliers].
  Future<void> _loadApprovedSuppliers() async {
    try {
      final list = await _fetchApi.fetchSupplierSummaries(
        status: supplierActiveStatus,
      );
      if (!mounted) return;
      setState(() => _approvedSuppliers = list);
    } catch (_) {
      // No suppliers to pick then; a saved row still shows its name.
    }
  }

  // TEMP dummy options: replace with the real lists.
  static const _testSpecimens = [
    'Tensile strength',
    'Shrinkage',
    'Pilling',
    'Colour fastness to washing',
  ];
  static const _labs = ['Intertek', 'SGS', 'Bureau Veritas', 'In-house lab'];
  static const _aqlLevels = ['AQL 1.0', 'AQL 1.5', 'AQL 2.5', 'AQL 4.0'];
  static const _inspectionConductors = [
    'Factory QA',
    'Buyer QA',
    'Third-party agency',
  ];
  static const _inspectionAgencies = [
    'SGS',
    'Intertek',
    'Bureau Veritas',
    'QIMA',
  ];
  static const _costBorneByOptions = ['Factory', 'Buyer', 'Shared'];
  // ── Section 29: Size list ──
  final List<_SizeListRow> _sizeListRows = [_SizeListRow()];

  // ── Section 30: Materials list ──
  final List<_MaterialListRow> _materialListRows = [_MaterialListRow()];

  // TEMP dummy options: replace with the real lists.
  static const _itemCategories = ['Fabric', 'Trim', 'Packaging', 'Label'];
  static const _subCategories = ['Woven', 'Knit', 'Zipper', 'Button'];
  static const _itemNames = ['Item 1', 'Item 2', 'Item 3'];
  static const _certificateNames = ['BSCI', 'OEKO-TEX', 'GOTS', 'WRAP'];
  static const _testRequirementNames = [
    'Colour fastness',
    'Shrinkage',
    'Tensile strength',
  ];
  //end

  @override
  void initState() {
    super.initState();
    final client = widget.initialClient;
    if (client != null) _populate(client);
    _loadTestCategories();
    _loadApprovedSuppliers();
  }

  /// Fills every section from the saved buyer [c]. Each row keeps the saved
  /// row as `loaded`, so [buildClient] sends back its id and the fields the
  /// form doesn't show. An empty grid keeps one blank starter row.
  void _populate(Client c) {
    _clientTypeController.text = c.clientType;
    _clientLegalNameController.text = c.clientLegalName;
    _displayNameController.text = c.buyerName;
    _labelController.text = c.label;
    _buyerGroupController.text = c.buyerGroup;
    _countryController.text = canonicalCountryName(c.country);
    _regionController.text = c.region;
    _registrationNoController.text = c.registrationNo;
    _taxIdController.text = c.taxId;
    _vendorCodeController.text = c.vendorCodeAtBuyer;
    _managementTeamController.text = c.managementTeam;
    _websiteController.text = c.website;
    _registeredAddressController.text = c.registeredAddress;
    _billingAddressController.text = c.billingAddress;
    _sameAsRegistered = c.billingSameAsRegistered;
    _pictureUrl = c.buyerPictureUrl;
    _pictureFileName = _fileNameOf(c.buyerPictureUrl);

    _replaceRows(
      _brandRows,
      [
        for (final m in c.brands)
          _BrandRow()
            ..loaded = m
            ..brandName.text = m.brandName
            ..department.text = m.department
            ..productCategory.text = m.productCategory
            ..logoUrl = m.logoUrl
            ..logoFileName = _fileNameOf(m.logoUrl)
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl),
      ],
      _BrandRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _contactRows,
      [
        for (final m in c.contacts)
          _ContactRow()
            ..loaded = m
            ..contactName.text = m.contactName
            ..designation.text = m.designation
            ..department.text = m.department
            ..email.text = m.email
            ..telephone.text = m.telephone
            ..brand.text = m.brand
            ..buyerOffice.text = m.buyerOffice,
      ],
      _ContactRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _shippingRows,
      [
        for (final m in c.shippingDestinations)
          _ShippingRow()
            ..loaded = m
            ..country.text = canonicalCountryName(m.destinationCountry)
            ..destinationName.text = m.destinationName
            ..address.text = m.address
            ..cityRegion.text = m.cityRegion
            ..postal.text = m.postal
            ..consignee.text = m.consignee
            ..portOrigin.text = m.portOrigin
            ..portDestination.text = m.portDestination,
      ],
      _ShippingRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _documentRows,
      [
        for (final m in c.documents)
          _DocumentRow()
            ..loaded = m
            ..type.text = m.docType
            ..title.text = m.title
            ..brand.text = m.brand
            ..version.text = m.docVersion
            ..issueDate = _parseDate(m.issueDate)
            ..effectiveDate = _parseDate(m.effectiveDate)
            ..source.text = m.source
            ..fileUrl = m.fileUrl
            ..fileName = _fileNameOf(m.fileUrl),
      ],
      _DocumentRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _businessRows,
      [
        for (final m in c.businessInfo)
          _BusinessRow()
            ..loaded = m
            ..businessCategory.text = m.businessCategory
            ..productCategory.text = m.productCategory
            ..turnover.text = m.annualBusinessTurnover
            ..orderQuantity.text = m.annualOrderQuantity,
      ],
      _BusinessRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _currencyRows,
      [
        for (final m in c.currencies)
          _CurrencyRow()
            ..loaded = m
            ..currency.text = m.currency
            ..factory.text = m.factory,
      ],
      _CurrencyRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _paymentTermRows,
      [
        for (final m in c.paymentTerms)
          _PaymentTermRow()
            ..loaded = m
            ..factory.text = m.factory
            ..paymentTerms.text = m.paymentTerms
            ..countDaysFrom = _parseDate(m.countDaysFrom)
            ..incoterm.text = m.incoterm
            ..incotermVersion.text = m.incotermVersion
            ..namedPlace.text = m.namedPlace
            ..shippingMode.text = m.shippingMode
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl)
            ..otherConditions.text = m.otherConditions,
      ],
      _PaymentTermRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _chargeRows,
      [
        for (final m in c.otherCharges)
          _ChargeRow()
            ..loaded = m
            ..chargeType.text = m.chargeType
            ..rate.text = _numText(m.rate)
            ..currency.text = m.currency
            ..chargeBasis.text = m.chargeBasis
            ..brand.text = m.brand
            ..validFrom = _parseDate(m.validFrom)
            ..validUntil = _parseDate(m.validUntil)
            ..factory.text = m.factory
            ..agreementUrl = m.agreementUrl
            ..agreementFileName = _fileNameOf(m.agreementUrl),
      ],
      _ChargeRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _expenseRows,
      [
        for (final m in c.commercialExpenses)
          _ExpenseRow()
            ..loaded = m
            ..category.text = m.expenseCategory
            ..actualTotal.text = _numText(m.actualTotal)
            ..eligiblePcs.text = _numText(m.eligibleOrderPcs)
            ..actualcost.text = _numText(m.actualCostPerPc),
      ],
      _ExpenseRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _earlyDiscountRows,
      [
        for (final m in c.earlyPaymentDiscounts)
          _EarlyDiscountRow()
            ..loaded = m
            ..available.text = m.available ? 'Yes' : 'No'
            ..receiptDays.text = _numText(m.receiptDays)
            ..referenceEvent.text = m.referenceEvent
            ..discountPercent.text = _numText(m.discountPercent)
            ..chargeBasis.text = m.chargeBasis
            ..validity.text = m.validityConditions
            ..agreementUrl = m.agreementUrl
            ..agreementFileName = _fileNameOf(m.agreementUrl),
      ],
      _EarlyDiscountRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _defaultFundingRows,
      [
        for (final m in c.defaultFundings)
          _DefaultFundingRow()
            ..loaded = m
            ..factory.text = m.factory
            ..bankFacility.text = m.bankFacility
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl),
      ],
      _DefaultFundingRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _facilityRows,
      [
        for (final m in c.facilities)
          _FacilityRow()
            ..loaded = m
            ..arrangementRef.text = m.arrangementRef
            ..institution.text = m.institution
            ..factory.text = m.factory
            ..limit.text = _numText(m.limitAmount)
            ..currency.text = m.currency
            ..advancePercent.text = _numText(m.advancePercent)
            ..preferred = m.preferred
            ..agreementUrl = m.agreementUrl
            ..agreementFileName = _fileNameOf(m.agreementUrl),
      ],
      _FacilityRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _costConditionRows,
      [
        for (final m in c.facilityCosts)
          _CostConditionRow()
            ..loaded = m
            ..arrangementRef.text = m.arrangementRef
            ..interestRate.text = _numText(m.interestRate)
            ..fee.text = _numText(m.feeAmount)
            ..currency.text = m.currency
            ..feeBasis.text = m.feeBasis
            ..advanceTiming.text = m.advanceTiming
            ..validFrom = _parseDate(m.validFrom)
            ..validUntil = _parseDate(m.validUntil)
            ..conditions.text = m.conditions,
      ],
      _CostConditionRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _creditRatingRows,
      [
        for (final m in c.creditRatings)
          _CreditRatingRow()
            ..loaded = m
            ..rating.text = m.rating
            ..source.text = m.sourceAgency
            ..reportDate = _parseDate(m.reportDate)
            ..reviewDate = _parseDate(m.reviewDate)
            ..factory.text = m.factory
            ..reportUrl = m.reportUrl
            ..reportFileName = _fileNameOf(m.reportUrl)
            ..verifiedBy.text = m.verifiedBy,
      ],
      _CreditRatingRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _exposureRows,
      [
        for (final m in c.exposures)
          _ExposureRow()
            ..loaded = m
            ..factory.text = m.factory
            ..exposureCap.text = _numText(m.exposureCap)
            ..currency.text = m.currency
            ..approvalReference.text = m.approvalReference
            ..reviewDate = _parseDate(m.reviewDate),
      ],
      _ExposureRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _policyRows,
      [
        for (final m in c.insurancePolicies)
          _PolicyRow()
            ..loaded = m
            ..policyRef.text = m.policyRef
            ..insurer.text = m.insurer
            ..insuredFactory.text = m.insuredFactory
            ..limitType.text = m.limitType
            ..buyerLimit.text = _numText(m.buyerLimit)
            ..currency.text = m.currency
            ..coverPercent.text = _numText(m.coverPercent)
            ..policyUrl = m.policyUrl
            ..policyFileName = _fileNameOf(m.policyUrl),
      ],
      _PolicyRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _datesCoverRows,
      [
        for (final m in c.insuranceCovers)
          _DatesCoverRow()
            ..loaded = m
            ..startDate = _parseDate(m.startDate)
            ..expiryDate = _parseDate(m.expiryDate)
            ..deductible.text = m.deductible
            ..eligibility.text = m.eligibility
            ..reportingClaimDue.text = m.reportingClaimDue,
      ],
      _DatesCoverRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _insuranceChargeRows,
      [
        for (final m in c.insuranceCharges)
          _InsuranceChargeRow()
            ..loaded = m
            ..chargeType.text = m.chargeType
            ..rate.text = _numText(m.rate)
            ..currency.text = m.currency
            ..chargeBasis.text = m.chargeBasis
            ..borneBy.text = m.borneBy
            ..factorySharePercent.text = _numText(m.factorySharePercent)
            ..allocationRule.text = m.allocationRule,
      ],
      _InsuranceChargeRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _bankRows,
      [
        for (final m in c.bankInfo)
          _BankRow()
            ..loaded = m
            ..bankName.text = m.bankName
            ..branchName.text = m.branchName
            ..accountHolderName.text = m.accountHolderName
            ..accountNumber.text = m.accountNumber
            ..swiftCode.text = m.swiftCode
            ..currency.text = m.currency,
      ],
      _BankRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _certificateRequiredRows,
      [
        for (final m in c.certificateRequirements)
          _CertificateRequiredRow()
            ..loaded = m
            ..requirement.text = m.requirement
            ..requiredCondition.text = m.requiredCondition
            ..brand.text = m.brand
            ..specialRules.text = m.specialRules
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl),
      ],
      _CertificateRequiredRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _approvedFactoryRows,
      [
        for (final m in c.approvedFactories)
          _ApprovedFactoryRow()
            ..loaded = m
            ..factory.text = m.factory
            ..brand.text = m.brand
            ..approvedScope.text = m.approvedScope
            ..approvalDate = _parseDate(m.approvalDate)
            ..expiryReview = _parseDate(m.expiryReview)
            ..restrictions.text = m.restrictions
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl),
      ],
      _ApprovedFactoryRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _auditRows,
      [
        for (final m in c.auditCompliance)
          _AuditRow()
            ..loaded = m
            ..factory.text = m.factory
            ..brand.text = m.brand
            ..auditName.text = m.auditName
            ..auditDate = _parseDate(m.auditDate)
            ..expiryDate = _parseDate(m.expiryDate)
            ..clientRating.text = m.clientRating
            ..annualCost.text = _numText(m.annualCost)
            ..reportUrl = m.reportUrl
            ..reportFileName = _fileNameOf(m.reportUrl),
      ],
      _AuditRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _samplingRows,
      [
        for (final m in c.samplingRequirements)
          _SamplingRow()
            ..loaded = m
            ..sampleStage.text = m.sampleStage
            ..brand.text = m.brand
            ..qty.text = _numText(m.qty)
            ..uom.text = m.uom
            ..colorWise = m.colorWise
            ..prerequisite1.text = m.prerequisite1
            ..prerequisite2.text = m.prerequisite2
            ..neededBeforeBulk = m.neededBeforeBulk,
      ],
      _SamplingRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _testingRows,
      [
        for (final m in c.testingRequirements)
          _TestingRow()
            ..loaded = m
            ..category.text = m.itemCategory
            ..specimen.text = m.testSpecimen
            ..brand.text = m.brand
            ..acceptanceCriteria.text = m.acceptanceCriteria
            ..stageFrequency.text = m.stageFrequency
            ..lab.text = m.lab
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl)
            ..instructions.text = m.instructions,
      ],
      _TestingRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _qualityRows,
      [
        for (final m in c.qualityAssessments)
          _QualityRow()
            ..loaded = m
            ..brand.text = m.brand
            ..aqlLevel.text = m.aqlLevel
            ..initialRating.text = m.initialRating
            ..assessmentReason.text = m.assessmentReason
            ..assessedBy.text = m.assessedBy
            ..assessmentDate = _parseDate(m.assessmentDate),
      ],
      _QualityRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _inspectionRows,
      [
        for (final m in c.inspectionArrangements)
          _InspectionRow()
            ..loaded = m
            ..brand.text = m.brand
            ..conductedBy.text = m.conductedBy
            ..agency.text = m.agency
            ..costBorneBy.text = m.costBorneBy
            ..factorySharePercent.text = _numText(m.factorySharePercent)
            ..manualUrl = m.manualUrl
            ..manualFileName = _fileNameOf(m.manualUrl),
      ],
      _InspectionRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _nominatedItemRows,
      [
        for (final m in c.nominatedItems)
          _NominatedItemRow()
            ..loaded = m
            ..item.text = m.itemCategory
            ..supplierId = m.nominatedSupplierId
            ..supplier.text = m.supplierName
            ..brand.text = m.brand
            ..costPerUnit.text = _numText(m.costPerUnit)
            ..currency.text = m.currency
            ..validity = _parseDate(m.validityDate)
            ..evidenceUrl = m.evidenceUrl
            ..evidenceFileName = _fileNameOf(m.evidenceUrl),
      ],
      _NominatedItemRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _sizeListRows,
      [
        for (final m in c.sizeList)
          _SizeListRow()
            ..loaded = m
            ..department.text = m.department
            ..productCategory.text = m.productCategory
            ..productType.text = m.productType
            ..sizeType.text = m.sizeType,
      ],
      _SizeListRow.new,
      (r) => r.dispose(),
    );
    _replaceRows(
      _materialListRows,
      [
        for (final m in c.materials)
          _MaterialListRow()
            ..loaded = m
            ..department.text = m.department
            ..itemCategory.text = m.itemCategory
            ..subCategory.text = m.subCategory
            ..itemName.text = m.materialName
            ..certificateName.text = _joinNames(m.certificateOverrides)
            ..testRequirementName.text = _joinNames(m.testRequirementOverrides),
      ],
      _MaterialListRow.new,
      (r) => r.dispose(),
    );
  }

  /// Swaps [rows]' starter rows for [loaded] (one blank row when empty).
  void _replaceRows<R>(
    List<R> rows,
    List<R> loaded,
    R Function() blank,
    void Function(R row) dispose,
  ) {
    rows.forEach(dispose);
    rows
      ..clear()
      ..addAll(loaded);
    if (rows.isEmpty) rows.add(blank());
  }

  /// A saved number as form text: blank for 0 (a blank field saves as 0)
  /// and no trailing ".0".
  static String _numText(num v) {
    if (v == 0) return '';
    return v == v.truncate() ? v.toInt().toString() : v.toString();
  }

  /// A saved JSON list of names, comma-joined as the multi-select cells
  /// store them; blank for anything else.
  static String _joinNames(Object? v) =>
      v is List ? v.map((e) => '$e').join(',') : '';

  static DateTime? _parseDate(String s) =>
      s.trim().isEmpty ? null : DateTime.tryParse(s.trim());

  /// The original file name of an uploaded file's hosted [url] (the upload
  /// prefix stripped), or null when there is no file.
  static String? _fileNameOf(String url) {
    if (url.trim().isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return 'Uploaded file';
    final stored = Uri.decodeComponent(uri.pathSegments.last).split('/').last;
    return stored.replaceFirst(RegExp(r'^\d+_[0-9a-fA-F-]{36}_'), '');
  }

  /// Loads [_testCategories] from the Material Master list (every section).
  Future<void> _loadTestCategories() async {
    try {
      final list = await _fetchApi.fetchMaterialMasterList('');
      if (!mounted) return;
      final names = <String>['Fabric'];
      for (final c in list.categories) {
        final name = c.trim();
        if (name.isNotEmpty &&
            !names.any((n) => n.toLowerCase() == name.toLowerCase())) {
          names.add(name);
        }
      }
      setState(() {
        _testCategories = names;
        _mmCategories = names.sublist(1);
      });
    } catch (_) {
      // Fabric alone; a saved category still shows (see _withSaved).
    }
  }

  /// [options] with [c]'s value added when it isn't one of them (a value
  /// saved before the list changed), so the dropdown still shows it.
  List<String> _withSaved(TextEditingController c, List<String> options) {
    final v = c.text.trim();
    if (v.isEmpty || options.any((o) => o.toLowerCase() == v.toLowerCase())) {
      return options;
    }
    return [v, ...options];
  }

  @override
  void dispose() {
    _clientTypeController.dispose();
    _clientLegalNameController.dispose();
    _displayNameController.dispose();
    _labelController.dispose();
    _buyerGroupController.dispose();
    _countryController.dispose();
    _regionController.dispose();
    _registrationNoController.dispose();
    _taxIdController.dispose();
    _vendorCodeController.dispose();
    _managementTeamController.dispose();
    _websiteController.dispose();
    _registeredAddressController.dispose();
    _billingAddressController.dispose();
    for (final row in _brandRows) {
      row.dispose();
    }
    for (final row in _contactRows) {
      row.dispose();
    }

    for (final row in _shippingRows) {
      row.dispose();
    }
    for (final row in _documentRows) {
      row.dispose();
    }
    for (final row in _businessRows) {
      row.dispose();
    }
    for (final row in _currencyRows) {
      row.dispose();
    }
    for (final row in _paymentTermRows) {
      row.dispose();
    }
    for (final row in _chargeRows) {
      row.dispose();
    }
    for (final row in _expenseRows) {
      row.dispose();
    }
    for (final row in _earlyDiscountRows) {
      row.dispose();
    }
    for (final row in _defaultFundingRows) {
      row.dispose();
    }
    for (final row in _facilityRows) {
      row.dispose();
    }
    for (final row in _costConditionRows) {
      row.dispose();
    }
    for (final row in _creditRatingRows) {
      row.dispose();
    }
    for (final row in _exposureRows) {
      row.dispose();
    }
    for (final row in _policyRows) {
      row.dispose();
    }
    for (final row in _datesCoverRows) {
      row.dispose();
    }
    for (final row in _insuranceChargeRows) {
      row.dispose();
    }
    for (final row in _bankRows) {
      row.dispose();
    }
    for (final row in _certificateRequiredRows) {
      row.dispose();
    }
    for (final row in _approvedFactoryRows) {
      row.dispose();
    }
    for (final row in _auditRows) {
      row.dispose();
    }

    for (final row in _samplingRows) {
      row.dispose();
    }
    for (final row in _sizeListRows) {
      row.dispose();
    }
    for (final row in _materialListRows) {
      row.dispose();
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
bool get isUploading =>
    _isUploadingPicture ||
    _brandRows.any((r) => r.uploadingLogo || r.uploadingEvidence) ||
    _documentRows.any((r) => r.uploading) ||
    _paymentTermRows.any((r) => r.uploadingEvidence) ||
    _chargeRows.any((r) => r.uploadingAgreement) ||
    _earlyDiscountRows.any((r) => r.uploadingAgreement) ||
    _defaultFundingRows.any((r) => r.uploadingEvidence) ||
    _facilityRows.any((r) => r.uploadingAgreement) ||
    _creditRatingRows.any((r) => r.uploadingReport) ||
    _policyRows.any((r) => r.uploadingPolicy) ||
    _certificateRequiredRows.any((r) => r.uploadingEvidence) ||
    _approvedFactoryRows.any((r) => r.uploadingEvidence) ||
    _auditRows.any((r) => r.uploadingReport) ||
    _testingRows.any((r) => r.uploadingEvidence) ||
    _inspectionRows.any((r) => r.uploadingManual) ||
    _nominatedItemRows.any((r) => r.uploadingEvidence);
  //input
  // one method that collects everything
  Client buildClient({required String status}) {
    // When editing, start from the saved buyer so its id, version and the
    // fields the form doesn't show (payer, bill-to, ...) survive the PUT.
    return (widget.initialClient ?? const Client()).copyWith(
      status: status,
      clientType: _clientTypeController.text.trim(),
      clientLegalName: _clientLegalNameController.text.trim(),
      buyerName: _displayNameController.text.trim(),
      label: _labelController.text.trim(),
      buyerGroup: _buyerGroupController.text.trim(),
      country: _countryController.text.trim(),
      region: _regionController.text.trim(),
      registrationNo: _registrationNoController.text.trim(),
      taxId: _taxIdController.text.trim(),
      vendorCodeAtBuyer: _vendorCodeController.text.trim(),
      managementTeam: _managementTeamController.text.trim(),
      website: _websiteController.text.trim(),
      registeredAddress: _registeredAddressController.text.trim(),
      billingAddress: _billingAddressController.text.trim(),
      billingSameAsRegistered: _sameAsRegistered,
      buyerPictureUrl: _pictureUrl,

      brands: _brandRows.map((row) {
        return (row.loaded ?? const ClientBrand()).copyWith(
          brandName: row.brandName.text.trim(),
          department: row.department.text.trim(),
          productCategory: row.productCategory.text.trim(),
          logoUrl: row.logoUrl,
          evidenceUrl: row.evidenceUrl,
        );
      }).toList(),
      contacts: _contactRows.map((row) {
        return (row.loaded ?? const ClientContact()).copyWith(
          contactName: row.contactName.text.trim(),
          designation: row.designation.text.trim(),
          department: row.department.text.trim(),
          email: row.email.text.trim(),
          telephone: row.telephone.text.trim(),
          brand: row.brand.text.trim(),
          buyerOffice: row.buyerOffice.text.trim(),
        );
      }).toList(),

      shippingDestinations: _shippingRows.map((row) {
        return (row.loaded ?? const ClientShippingDestination()).copyWith(
          destinationCountry: row.country.text.trim(),
          destinationName: row.destinationName.text.trim(),
          address: row.address.text.trim(),
          cityRegion: row.cityRegion.text.trim(),
          postal: row.postal.text.trim(),
          consignee: row.consignee.text.trim(),
          portOrigin: row.portOrigin.text.trim(),
          portDestination: row.portDestination.text.trim(),
        );
      }).toList(),

      documents: _documentRows.map((row) {
        return (row.loaded ?? const ClientDocument()).copyWith(
          docType: row.type.text.trim(),
          title: row.title.text.trim(),
          brand: row.brand.text.trim(),
          docVersion: row.version.text.trim(),
          issueDate: _dateToString(row.issueDate),
          effectiveDate: _dateToString(row.effectiveDate),
          source: row.source.text.trim(),
          fileUrl: row.fileUrl,
        );
      }).toList(),

      businessInfo: _businessRows.map((row) {
        return (row.loaded ?? const ClientBusinessInfo()).copyWith(
          businessCategory: row.businessCategory.text.trim(),
          productCategory: row.productCategory.text.trim(),
          annualBusinessTurnover: row.turnover.text.trim(),
          annualOrderQuantity: row.orderQuantity.text.trim(),
        );
      }).toList(),

      currencies: _currencyRows.map((row) {
        return (row.loaded ?? const ClientCurrency()).copyWith(
          currency: row.currency.text.trim(),
          factory: row.factory.text.trim(),
        );
      }).toList(),

      paymentTerms: _paymentTermRows.map((row) {
        return (row.loaded ?? const ClientPaymentTerm()).copyWith(
          factory: row.factory.text.trim(),
          paymentTerms: row.paymentTerms.text.trim(),
          countDaysFrom: _dateToString(row.countDaysFrom),
          incoterm: row.incoterm.text.trim(),
          incotermVersion: row.incotermVersion.text.trim(),
          namedPlace: row.namedPlace.text.trim(),
          shippingMode: row.shippingMode.text.trim(),
          evidenceUrl: row.evidenceUrl,
          otherConditions: row.otherConditions.text.trim(),
        );
      }).toList(),

      otherCharges: _chargeRows.map((row) {
        return (row.loaded ?? const ClientOtherCharge()).copyWith(
          chargeType: row.chargeType.text.trim(),
          rate: _toDouble(row.rate),
          currency: row.currency.text.trim(),
          chargeBasis: row.chargeBasis.text.trim(),
          brand: row.brand.text.trim(),
          validFrom: _dateToString(row.validFrom),
          validUntil: _dateToString(row.validUntil),
          factory: row.factory.text.trim(),
          agreementUrl: row.agreementUrl,
        );
      }).toList(),
      commercialExpenses: _expenseRows.map((row) {
        return (row.loaded ?? const ClientCommercialExpense()).copyWith(
          expenseCategory: row.category.text.trim(),
          actualTotal: _toDouble(row.actualTotal),
          eligibleOrderPcs: _toInt(row.eligiblePcs),
          actualCostPerPc: _toDouble(row.actualcost),
        );
      }).toList(),

      earlyPaymentDiscounts: _earlyDiscountRows.map((row) {
        return (row.loaded ?? const ClientEarlyPaymentDiscount()).copyWith(
          available: row.available.text.trim() == 'Yes',
          receiptDays: _toInt(row.receiptDays),
          referenceEvent: row.referenceEvent.text.trim(),
          discountPercent: _toDouble(row.discountPercent),
          chargeBasis: row.chargeBasis.text.trim(),
          validityConditions: row.validity.text.trim(),
          agreementUrl: row.agreementUrl,
        );
      }).toList(),

      defaultFundings: _defaultFundingRows.map((row) {
        return (row.loaded ?? const ClientDefaultFunding()).copyWith(
          factory: row.factory.text.trim(),
          bankFacility: row.bankFacility.text.trim(),
          evidenceUrl: row.evidenceUrl,
        );
      }).toList(),

      facilities: _facilityRows.map((row) {
        return (row.loaded ?? const ClientFacility()).copyWith(
          arrangementRef: row.arrangementRef.text.trim(),
          institution: row.institution.text.trim(),
          factory: row.factory.text.trim(),
          limitAmount: _toDouble(row.limit),
          currency: row.currency.text.trim(),
          advancePercent: _toDouble(row.advancePercent),
          preferred: row.preferred,
          agreementUrl: row.agreementUrl,
        );
      }).toList(),

      facilityCosts: _costConditionRows.map((row) {
        return (row.loaded ?? const ClientFacilityCost()).copyWith(
          arrangementRef: row.arrangementRef.text.trim(),
          interestRate: _toDouble(row.interestRate),
          feeAmount: _toDouble(row.fee),
          currency: row.currency.text.trim(),
          feeBasis: row.feeBasis.text.trim(),
          advanceTiming: row.advanceTiming.text.trim(),
          validFrom: _dateToString(row.validFrom),
          validUntil: _dateToString(row.validUntil),
          conditions: row.conditions.text.trim(),
        );
      }).toList(),

      creditRatings: _creditRatingRows.map((row) {
        return (row.loaded ?? const ClientCreditRating()).copyWith(
          rating: row.rating.text.trim(),
          sourceAgency: row.source.text.trim(),
          reportDate: _dateToString(row.reportDate),
          reviewDate: _dateToString(row.reviewDate),
          factory: row.factory.text.trim(),
          reportUrl: row.reportUrl,
          verifiedBy: row.verifiedBy.text.trim(),
        );
      }).toList(),

      exposures: _exposureRows.map((row) {
        return (row.loaded ?? const ClientExposure()).copyWith(
          factory: row.factory.text.trim(),
          exposureCap: _toDouble(row.exposureCap),
          currency: row.currency.text.trim(),
          approvalReference: row.approvalReference.text.trim(),
          reviewDate: _dateToString(row.reviewDate),
        );
      }).toList(),

      insurancePolicies: _policyRows.map((row) {
        return (row.loaded ?? const ClientInsurancePolicy()).copyWith(
          policyRef: row.policyRef.text.trim(),
          insurer: row.insurer.text.trim(),
          insuredFactory: row.insuredFactory.text.trim(),
          limitType: row.limitType.text.trim(),
          buyerLimit: _toDouble(row.buyerLimit),
          currency: row.currency.text.trim(),
          coverPercent: _toDouble(row.coverPercent),
          policyUrl: row.policyUrl,
        );
      }).toList(),

      insuranceCovers: _datesCoverRows.map((row) {
        return (row.loaded ?? const ClientInsuranceCover()).copyWith(
          startDate: _dateToString(row.startDate),
          expiryDate: _dateToString(row.expiryDate),
          deductible: row.deductible.text.trim(),
          eligibility: row.eligibility.text.trim(),
          reportingClaimDue: row.reportingClaimDue.text.trim(),
        );
      }).toList(),

      insuranceCharges: _insuranceChargeRows.map((row) {
        return (row.loaded ?? const ClientInsuranceCharge()).copyWith(
          chargeType: row.chargeType.text.trim(),
          rate: _toDouble(row.rate),
          currency: row.currency.text.trim(),
          chargeBasis: row.chargeBasis.text.trim(),
          borneBy: row.borneBy.text.trim(),
          factorySharePercent: _toDouble(row.factorySharePercent),
          allocationRule: row.allocationRule.text.trim(),
        );
      }).toList(),

      bankInfo: _bankRows.map((row) {
        return (row.loaded ?? const ClientBankInfo()).copyWith(
          bankName: row.bankName.text.trim(),
          branchName: row.branchName.text.trim(),
          accountHolderName: row.accountHolderName.text.trim(),
          accountNumber: row.accountNumber.text.trim(),
          swiftCode: row.swiftCode.text.trim(),
          currency: row.currency.text.trim(),
        );
      }).toList(),

      certificateRequirements: _certificateRequiredRows.map((row) {
        return (row.loaded ?? const ClientCertificateRequirement()).copyWith(
          requirement: row.requirement.text.trim(),
          requiredCondition: row.requiredCondition.text.trim(),
          brand: row.brand.text.trim(),
          specialRules: row.specialRules.text.trim(),
          evidenceUrl: row.evidenceUrl,
        );
      }).toList(),

      approvedFactories: _approvedFactoryRows.map((row) {
        return (row.loaded ?? const ClientApprovedFactory()).copyWith(
          factory: row.factory.text.trim(),
          brand: row.brand.text.trim(),
          approvedScope: row.approvedScope.text.trim(),
          approvalDate: _dateToString(row.approvalDate),
          expiryReview: _dateToString(row.expiryReview),
          restrictions: row.restrictions.text.trim(),
          evidenceUrl: row.evidenceUrl,
        );
      }).toList(),

      auditCompliance: _auditRows.map((row) {
        return (row.loaded ?? const ClientAuditCompliance()).copyWith(
          factory: row.factory.text.trim(),
          brand: row.brand.text.trim(),
          auditName: row.auditName.text.trim(),
          auditDate: _dateToString(row.auditDate),
          expiryDate: _dateToString(row.expiryDate),
          clientRating: row.clientRating.text.trim(),
          annualCost: _toDouble(row.annualCost),
          reportUrl: row.reportUrl,
        );
      }).toList(),

      samplingRequirements: [
        for (var i = 0; i < _samplingRows.length; i++)
          (_samplingRows[i].loaded ?? const ClientSamplingRequirement())
              .copyWith(
                sampleStage: _samplingRows[i].sampleStage.text.trim(),
                brand: _samplingRows[i].brand.text.trim(),
                qty: _toInt(_samplingRows[i].qty),
                uom: _samplingRows[i].uom.text.trim(),
                colorWise: _samplingRows[i].colorWise,
                prerequisite1: _samplingRows[i].prerequisite1.text.trim(),
                prerequisite2: _samplingRows[i].prerequisite2.text.trim(),
                neededBeforeBulk: _samplingRows[i].neededBeforeBulk,
                position: i + 1,
              ),
      ],

      testingRequirements: _testingRows.map((row) {
        return (row.loaded ?? const ClientTestingRequirement()).copyWith(
          itemCategory: row.category.text.trim(),
          testSpecimen: row.specimen.text.trim(),
          brand: row.brand.text.trim(),
          acceptanceCriteria: row.acceptanceCriteria.text.trim(),
          stageFrequency: row.stageFrequency.text.trim(),
          lab: row.lab.text.trim(),
          evidenceUrl: row.evidenceUrl,
          instructions: row.instructions.text.trim(),
        );
      }).toList(),

      qualityAssessments: _qualityRows.map((row) {
        return (row.loaded ?? const ClientQualityAssessment()).copyWith(
          brand: row.brand.text.trim(),
          aqlLevel: row.aqlLevel.text.trim(),
          initialRating: row.initialRating.text.trim(),
          assessmentReason: row.assessmentReason.text.trim(),
          assessedBy: row.assessedBy.text.trim(),
          assessmentDate: _dateToString(row.assessmentDate),
        );
      }).toList(),

      inspectionArrangements: _inspectionRows.map((row) {
        return (row.loaded ?? const ClientInspectionArrangement()).copyWith(
          brand: row.brand.text.trim(),
          conductedBy: row.conductedBy.text.trim(),
          agency: row.agency.text.trim(),
          costBorneBy: row.costBorneBy.text.trim(),
          factorySharePercent: _toDouble(row.factorySharePercent),
          manualUrl: row.manualUrl,
        );
      }).toList(),

      // A row with neither an item nor a supplier is the empty starter row:
      // it isn't sent (the server requires a nominated supplier).
      nominatedItems: _nominatedItemRows
          .where(
            (row) =>
                row.item.text.trim().isNotEmpty || row.supplierId != null,
          )
          .map((row) {
        return (row.loaded ?? const ClientNominatedItem()).copyWith(
          itemCategory: row.item.text.trim(),
          nominatedSupplierId: row.supplierId,
          supplierName: row.supplier.text.trim(),
          brand: row.brand.text.trim(),
          costPerUnit: _toDouble(row.costPerUnit),
          currency: row.currency.text.trim(),
          validityDate: _dateToString(row.validity),
          evidenceUrl: row.evidenceUrl,
        );
      }).toList(),

      sizeList: _sizeListRows.map((row) {
        return (row.loaded ?? const ClientSizeList()).copyWith(
          department: row.department.text.trim(),
          productCategory: row.productCategory.text.trim(),
          productType: row.productType.text.trim(),
          sizeType: row.sizeType.text.trim(),
        );
      }).toList(),

      materials: _materialListRows.map((row) {
        return (row.loaded ?? const ClientMaterial()).copyWith(
          department: row.department.text.trim(),
          itemCategory: row.itemCategory.text.trim(),
          subCategory: row.subCategory.text.trim(),
          materialName: row.itemName.text.trim(),
        );
      }).toList(),
    );
  }

  Future<void> _pickPicture() async {
    if (_isUploadingPicture) return;
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    setState(() => _isUploadingPicture = true);
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        _pictureUrl = url;
        _pictureFileName = picked.name;
      });
      _toast('Picture uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload picture: $e');
    } finally {
      if (mounted) setState(() => _isUploadingPicture = false);
    }
  }

  void _setSameAsRegistered(bool checked) {
    setState(() {
      _sameAsRegistered = checked;
      if (checked) {
        _billingAddressController.text = _registeredAddressController.text;
      }
    });
  }

  // ── Small builders (methods, not widgets) ──

  /// Fields side by side, or one under another on phone / tablet.
  Widget _row(List<Widget> children, bool isStacked, {double gap = 16}) {
    if (isStacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) SizedBox(height: gap),
          ],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          Expanded(child: children[i]),
          if (i != children.length - 1) SizedBox(width: gap),
        ],
      ],
    );
  }

  Widget _textField(
    String label,
    String hint,
    TextEditingController controller, {
    bool required = false,
  }) {
    return LabeledTextField(
      label: label,
      hintText: hint,
      controller: controller,
      height: 46,
      backgroundColor: AppColors.inputSectionBg,
      borderColor: AppColors.inputFieldBorder,
      hintStyle: _hintStyle,
      isRequired: required,
    );
  }

  Widget _dropdown(
    String label,
    String hint,
    TextEditingController controller,
    List<String> options, {
    bool required = false,
    ValueChanged<String>? onChanged,
  }) {
    final text = controller.text.trim();
    final value = text.isEmpty ? null : text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SelectableOverflowText(
                  label,
                  style: AppTextStyles.fieldLabel,
                ),
              ),
              if (required)
                Text(
                  ' *',
                  style: AppTextStyles.fieldLabel.copyWith(color: Colors.red),
                ),
            ],
          ),
        ),
        FilterDropdownWidget(
          label: value ?? hint,
          options: options,
          onSelected: (v) => setState(() {
            controller.text = v;
            onChanged?.call(v);
          }),
          width: double.infinity,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          backgroundColor: AppColors.inputSectionBg,
          borderColor: AppColors.inputFieldBorder,
          labelStyle: _hintStyle.copyWith(
            color: value == null
                ? AppColors.textSecondary
                : AppColors.textLabel,
          ),
          searchable: true,
        ),
      ],
    );
  }

  Widget _addressField({
    required String label,
    required TextEditingController controller,
    bool readOnly = false,
    ValueChanged<String>? onChanged,
  }) {
    return LabeledTextField(
      label: label,
      hintText: 'Enter your address here...',
      controller: controller,
      height: 87,
      maxLines: 3,
      minLines: 3,
      contentPadding: const EdgeInsets.all(16),
      textAlignVertical: TextAlignVertical.top,
      backgroundColor: AppColors.inputSectionBg,
      borderColor: AppColors.inputFieldBorder,
      hintStyle: _hintStyle,
      isRequired: false,
      readOnly: readOnly,
      onChanged: onChanged,
    );
  }

  // ── Section 1: Client identity ──

  Widget _buildClientIdentity(bool isStacked, bool isLaptop) {
    final fieldRows = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _row([
          _dropdown(
            'Client Type',
            'Select client type',
            _clientTypeController,
            _clientTypes,
            required: false,
          ),
          _textField(
            'Client Legal Name',
            'Enter client legal name',
            _clientLegalNameController,
            required: false,
          ),
          _textField(
            'Display Name',
            'Enter display name',
            _displayNameController,
            required: false,
          ),
          _textField(
            'Label',
            'Enter buyer label',
            _labelController,
            required: false,
          ),
        ], isStacked),
        const SizedBox(height: 24),
        _row([
          _dropdown(
            'Buyer group',
            'Select buyer group',
            _buyerGroupController,
            buyerGroups,
            required: false,
          ),
          _dropdown(
            'Country',
            'Select a country',
            _countryController,
            buyerCountries,
            required: false,
            // Fills the region; another one can still be picked after.
            onChanged: (v) => _regionController.text = regionOfCountry(v) ?? '',
          ),
          _dropdown(
            'Region',
            'Select region',
            _regionController,
            buyerRegions,
            required: false,
          ),
          _textField(
            'Registration No.',
            'Enter registration no.',
            _registrationNoController,
          ),
        ], isStacked),
        const SizedBox(height: 24),
        _row([
          _textField(
            'Tax ID (VAT / GST / PAN)',
            'Enter tax ID',
            _taxIdController,
          ),
          _textField(
            'Our vendor code at buyer',
            'Code the buyer gave us',
            _vendorCodeController,
          ),
          _dropdown(
            'Management team',
            'Select responsible team',
            _managementTeamController,
            _managementTeams,
          ),
          _textField('Website', 'Add a website link', _websiteController),
        ], isStacked),
      ],
    );

    final picture = ImageUploadDropzone(
      title: 'Upload a Picture',
      subtitle: 'Drag and drop files here',
      width: isStacked ? double.infinity : 344,
      height: 252,
      fileName: _pictureFileName,
      imageUrl: _pictureUrl,
      isUploading: _isUploadingPicture,
      onChooseFile: _pickPicture,
    );

    final topArea = isStacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [picture, const SizedBox(height: 24), fieldRows],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              picture,
              const SizedBox(width: 24),
              Expanded(child: fieldRows),
            ],
          );

    final registered = _addressField(
      label: 'Registered Address',
      controller: _registeredAddressController,
      onChanged: (v) {
        if (_sameAsRegistered) _billingAddressController.text = v;
      },
    );

    final billing = Stack(
      children: [
        _addressField(
          label: 'Billing Address',
          controller: _billingAddressController,
          readOnly: _sameAsRegistered,
        ),
        Positioned(
          top: 0,
          right: 0,
          child: InkWell(
            onTap: () => _setSameAsRegistered(!_sameAsRegistered),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Checkbox(
                    value: _sameAsRegistered,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (v) => _setSameAsRegistered(v ?? false),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'same as registered address',
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 12,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isLaptop ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableOverflowText(
            'Client identity',
            style: AppTextStyles.pageTitle.copyWith(
              fontSize: isLaptop ? 14 : 18,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
          ),
          SizedBox(height: isLaptop ? 12 : 16),
          topArea,
          const SizedBox(height: 24),
          _row([registered, billing], isStacked),
        ],
      ),
    );
  }

  // ── Section 2: Brands Information ──

  void _addBrandRow() => setState(() => _brandRows.add(_BrandRow()));

  void _deleteBrandRow(int index) {
    final removed = _brandRows[index];
    setState(() => _brandRows.removeAt(index));
    // Dispose after the frame: the row's TextField is still in the tree
    // until this rebuild finishes.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Picks and uploads the brand logo (image) or the evidence file (any
  /// type) of [row] through POST /upload; the returned hosted URL is kept on
  /// the row.
  Future<void> _uploadBrandFile(_BrandRow row, {required bool logo}) async {
    if (logo ? row.uploadingLogo : row.uploadingEvidence) return;
    final picked = await FilePicker.pickFile(
      type: logo ? FileType.image : FileType.any,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    setState(() {
      if (logo) {
        row.uploadingLogo = true;
      } else {
        row.uploadingEvidence = true;
      }
    });
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        if (logo) {
          row.logoUrl = url;
          row.logoFileName = picked.name;
        } else {
          row.evidenceUrl = url;
          row.evidenceFileName = picked.name;
        }
      });
      _toast(logo ? 'Brand logo uploaded' : 'Evidence uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload ${logo ? 'brand logo' : 'evidence'}: $e');
    } finally {
      if (mounted) {
        setState(() {
          if (logo) {
            row.uploadingLogo = false;
          } else {
            row.uploadingEvidence = false;
          }
        });
      }
    }
  }

  String? _valueOf(TextEditingController c) {
    final text = c.text.trim();
    return text.isEmpty ? null : text;
  }

  String _dateToString(DateTime? d) => d == null ? '' : d.toIso8601String();

  double _toDouble(TextEditingController c) =>
      double.tryParse(c.text.trim()) ?? 0;
  int _toInt(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Widget _buildBrandsInformation() {
    return SectionCard(
      title: 'Brands Information',
      isRequired: false,
      onAdd: _addBrandRow,
      child: SectionTable(
        // Widths from the design (1556px table): 250 / 200 / 200 / 259 / 259
        // / 259, scaled with the available width.
        columns: const [
          SectionTableColumn('Brand name', flex: 250, minWidth: 180),
          SectionTableColumn('Brand code', flex: 200, minWidth: 150),
          SectionTableColumn('Brand logo', flex: 200, minWidth: 160),
          SectionTableColumn('Department', flex: 259, minWidth: 180),
          SectionTableColumn('Product Category', flex: 259, minWidth: 190),
          SectionTableColumn('Evidence / reference', flex: 259, minWidth: 190),
        ],
        rowKeys: [for (final row in _brandRows) ObjectKey(row)],
        rows: [
          for (final row in _brandRows)
            [
              TableTextInputCell(
                controller: row.brandName,
                hint: 'Enter brand name',
                onChanged: (_) => setState(() {}),
              ),
              const TableSystemCell(),
              TableUploadCell(
                label: 'Upload a logo',
                icon: Icons.add_photo_alternate_outlined,
                fileName: row.logoFileName,
                uploading: row.uploadingLogo,
                onTap: () => _uploadBrandFile(row, logo: true),
              ),
              TableDropdownCell(
                value: _valueOf(row.department),
                hint: 'Select department',
                options: _departments,
                onChanged: (v) => setState(() => row.department.text = v),
              ),
              TableDropdownCell(
                value: _valueOf(row.productCategory),
                hint: 'Select product category',
                options: buyerProductCategories,
                onChanged: (v) => setState(() => row.productCategory.text = v),
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _uploadBrandFile(row, logo: false),
              ),
            ],
        ],
        onDeleteRow: _brandRows.length <= 1 ? null : _deleteBrandRow,
      ),
    );
  }

  // ── Section 3: Contacts information ──

  void _addContactRow() => setState(() => _contactRows.add(_ContactRow()));

  void _deleteContactRow(int index) {
    final removed = _contactRows[index];
    setState(() => _contactRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Brand names typed in the Brands Information table (blank rows skipped,
  /// duplicates removed) — the options of the Contacts "Brand" dropdown.
  List<String> get _brandOptions {
    final names = <String>[];
    for (final row in _brandRows) {
      final name = row.brandName.text.trim();
      if (name.isNotEmpty && !names.contains(name)) names.add(name);
    }
    return names;
  }

  Widget _buildContactsInformation() {
    return SectionCard(
      title: 'Contacts information',
      onAdd: _addContactRow,
      child: SectionTable(
        // Widths from the design (1556px table): 250 / 150 / 200 / 206 / 206
        // / 207 / 206, scaled with the available width.
        columns: const [
          SectionTableColumn('Contact Name', flex: 250, minWidth: 180),
          SectionTableColumn('Designation', flex: 150, minWidth: 140),
          SectionTableColumn('Department', flex: 200, minWidth: 170),
          SectionTableColumn('Email', flex: 206, minWidth: 180),
          SectionTableColumn('Telephone', flex: 206, minWidth: 180),
          SectionTableColumn('Brand', flex: 207, minWidth: 170),
          SectionTableColumn('Buyer office', flex: 206, minWidth: 180),
        ],
        rowKeys: [for (final row in _contactRows) ObjectKey(row)],
        rows: [
          for (final row in _contactRows)
            [
              TableTextInputCell(
                controller: row.contactName,
                hint: 'Enter a contact name',
              ),
              TableTextInputCell(
                controller: row.designation,
                hint: 'Enter designation',
              ),
              TableDropdownCell(
                value: _valueOf(row.department),
                hint: 'Enter department',
                options: _departments,
                onChanged: (v) => setState(() => row.department.text = v),
              ),
              TableTextInputCell(
                controller: row.email,
                hint: 'Enter a email address',
                keyboardType: TextInputType.emailAddress,
              ),
              TableTextInputCell(
                controller: row.telephone,
                hint: 'Enter a telephone number',
                keyboardType: TextInputType.phone,
              ),
              TableDropdownCell(
                value: _valueOf(row.brand),
                hint: 'Select a brand name',
                options: _brandOptions,
                onChanged: (v) => setState(() => row.brand.text = v),
              ),
              TableTextInputCell(
                controller: row.buyerOffice,
                hint: 'Enter a address here...',
              ),
            ],
        ],
        onDeleteRow: _contactRows.length <= 1 ? null : _deleteContactRow,
      ),
    );
  }

  // ── Section 4: Shipping Information's ──

  void _addShippingRow() => setState(() => _shippingRows.add(_ShippingRow()));

  void _deleteShippingRow(int index) {
    final removed = _shippingRows[index];
    setState(() => _shippingRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildShippingInformation() {
    return SectionCard(
      title: "Shipping Information's",
      onAdd: _addShippingRow,
      child: SectionTable(
        // Widths from the design (1556px table): 151 / 180 / 267 / 180 / 150
        // / 180 / 160 / 160, scaled with the available width.
        columns: const [
          SectionTableColumn('Shipping Country', flex: 151, minWidth: 170),
          SectionTableColumn('Destination Name', flex: 180, minWidth: 170),
          SectionTableColumn('Address', flex: 267, minWidth: 200),
          SectionTableColumn('City / Region', flex: 180, minWidth: 160),
          SectionTableColumn('Postal', flex: 150, minWidth: 140),
          SectionTableColumn('Consignee', flex: 180, minWidth: 170),
          SectionTableColumn('Port (origin)', flex: 160, minWidth: 150),
          SectionTableColumn('Port (destination)', flex: 160, minWidth: 170),
        ],
        rowKeys: [for (final row in _shippingRows) ObjectKey(row)],
        rows: [
          for (final row in _shippingRows)
            [
              TableDropdownCell(
                value: _valueOf(row.country),
                hint: 'Select a country',
                options: buyerCountries,
                onChanged: (v) => setState(() => row.country.text = v),
              ),
              TableTextInputCell(
                controller: row.destinationName,
                hint: 'Enter a warehouse name',
              ),
              TableTextInputCell(
                controller: row.address,
                hint: 'Enter address here...',
              ),
              TableTextInputCell(
                controller: row.cityRegion,
                hint: 'Enter a city / region',
              ),
              TableTextInputCell(
                controller: row.postal,
                hint: 'Enter a Postal code',
              ),
              TableTextInputCell(
                controller: row.consignee,
                hint: 'Enter a consignee name',
              ),
              TableDropdownCell(
                value: _valueOf(row.portOrigin),
                hint: 'Select a port',
                options: _ports,
                onChanged: (v) => setState(() => row.portOrigin.text = v),
              ),
              TableDropdownCell(
                value: _valueOf(row.portDestination),
                hint: 'Select a port',
                options: _ports,
                onChanged: (v) => setState(() => row.portDestination.text = v),
              ),
            ],
        ],
        onDeleteRow: _shippingRows.length <= 1 ? null : _deleteShippingRow,
      ),
    );
  }

  // ── Section 5: Manuals and documents ──

  void _addDocumentRow() => setState(() => _documentRows.add(_DocumentRow()));

  void _deleteDocumentRow(int index) {
    final removed = _documentRows[index];
    setState(() => _documentRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Picks and uploads the File Link / Reference file of [row]; the hosted
  /// URL is kept on the row.
  Future<void> _uploadDocumentFile(_DocumentRow row) async {
    if (row.uploading) return;
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    setState(() => row.uploading = true);
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        row.fileUrl = url;
        row.fileName = picked.name;
      });
      _toast('Document uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload document: $e');
    } finally {
      if (mounted) setState(() => row.uploading = false);
    }
  }

  Widget _buildManualsAndDocuments() {
    return SectionCard(
      title: 'Manuals and documents',
      onAdd: _addDocumentRow,
      child: SectionTable(
        // Widths from the design (1556px table): 160 / 150 / 180 / 180 / 180
        // / 180 / 180 / 216, scaled with the available width.
        columns: const [
          SectionTableColumn('Type', flex: 160, minWidth: 150),
          SectionTableColumn('Title', flex: 150, minWidth: 150),
          SectionTableColumn('Brand', flex: 180, minWidth: 160),
          SectionTableColumn('Version', flex: 180, minWidth: 120),
          SectionTableColumn('Issue Date', flex: 180, minWidth: 150),
          SectionTableColumn('Effective Date', flex: 180, minWidth: 160),
          SectionTableColumn('Source', flex: 180, minWidth: 150),
          SectionTableColumn('File Link / Reference', flex: 216, minWidth: 190),
        ],
        rowKeys: [for (final row in _documentRows) ObjectKey(row)],
        rows: [
          for (final row in _documentRows)
            [
              TableTextInputCell(controller: row.type, hint: 'Enter type'),
              TableTextInputCell(controller: row.title, hint: 'Document title'),
              TableDropdownCell(
                value: _valueOf(row.brand),
                hint: 'Select a brand',
                options: _brandOptions,
                onChanged: (v) => setState(() => row.brand.text = v),
              ),
              TableTextInputCell(controller: row.version, hint: 'Version'),
              TableDateCell(
                value: row.issueDate,
                onChanged: (d) => setState(() => row.issueDate = d),
              ),
              TableDateCell(
                value: row.effectiveDate,
                onChanged: (d) => setState(() => row.effectiveDate = d),
              ),
              TableTextInputCell(controller: row.source, hint: 'Enter source'),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.fileName,
                uploading: row.uploading,
                onTap: () => _uploadDocumentFile(row),
              ),
            ],
        ],
        onDeleteRow: _documentRows.length <= 1 ? null : _deleteDocumentRow,
      ),
    );
  }

  // ── Section 6: Business information ──

  void _addBusinessRow() => setState(() => _businessRows.add(_BusinessRow()));

  void _deleteBusinessRow(int index) {
    final removed = _businessRows[index];
    setState(() => _businessRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildBusinessInformation() {
    return SectionCard(
      title: 'Business information',
      onAdd: _addBusinessRow,
      child: SectionTable(
        // Four equal columns (about 357px each in the 1556px design).
        columns: const [
          SectionTableColumn('Business category', minWidth: 220),
          SectionTableColumn('Product category', minWidth: 220),
          SectionTableColumn('Annual business turnover', minWidth: 220),
          SectionTableColumn('Annual order quantity', minWidth: 220),
        ],
        rowKeys: [for (final row in _businessRows) ObjectKey(row)],
        rows: [
          for (final row in _businessRows)
            [
              TableDropdownCell(
                value: _valueOf(row.businessCategory),
                hint: 'Select buyer business category',
                options: buyerCategories,
                onChanged: (v) => setState(() => row.businessCategory.text = v),
              ),
              TableDropdownCell(
                value: _valueOf(row.productCategory),
                hint: 'Select buyer product category',
                options: buyerProductCategories,
                onChanged: (v) => setState(() => row.productCategory.text = v),
              ),
              TableTextInputCell(
                controller: row.turnover,
                hint: 'Enter annual business turnover',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableTextInputCell(
                controller: row.orderQuantity,
                hint: 'Enter annual order quantity',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ],
        ],
        onDeleteRow: _businessRows.length <= 1 ? null : _deleteBusinessRow,
      ),
    );
  }

  // ── Section 7: Currency ──

  void _addCurrencyRow() => setState(() => _currencyRows.add(_CurrencyRow()));

  void _deleteCurrencyRow(int index) {
    final removed = _currencyRows[index];
    setState(() => _currencyRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildCurrency() {
    return SectionCard(
      title: 'Currency',
      onAdd: _addCurrencyRow,
      child: SectionTable(
        // Widths from the design (1556px table): 120 / 427 / 220 / 220 / 220
        // / 220, scaled with the available width.
        columns: const [
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Factory', flex: 427, minWidth: 220),
          SectionTableColumn('Reporting currency', flex: 220, minWidth: 170),
          SectionTableColumn('FX rate', flex: 220, minWidth: 150),
          SectionTableColumn('Rate date', flex: 220, minWidth: 150),
          SectionTableColumn('Rate source', flex: 220, minWidth: 150),
        ],
        rowKeys: [for (final row in _currencyRows) ObjectKey(row)],
        rows: [
          for (final row in _currencyRows)
            [
              _currencyCell(row.currency),
              TableDropdownCell(
                value: _valueOf(row.factory),
                hint: 'Select a factory',
                options: _factories,
                onChanged: (v) => setState(() => row.factory.text = v),
              ),
              const TableSystemCell(),
              const TableSystemCell(),
              const TableSystemCell(),
              const TableSystemCell(),
            ],
        ],
        onDeleteRow: _currencyRows.length <= 1 ? null : _deleteCurrencyRow,
      ),
    );
  }

  // ── Shared helpers for sections 8 to 11 ──

  Widget _dropdownCell(
    TextEditingController c,
    String hint,
    List<String> options,
  ) {
    return TableDropdownCell(
      value: _valueOf(c),
      hint: hint,
      options: options,
      onChanged: (v) => setState(() => c.text = v),
    );
  }

  Widget _currencyCell(TextEditingController c) {
    final code = _valueOf(c);
    return TableDropdownCell(
      value: code,
      hint: 'Select',
      options: buyerCurrencies,
      onChanged: (v) => setState(() => c.text = v),
      valueStyle: AppTextStyles.dropdownLabel.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.2,
        letterSpacing: 0,
        color: const Color(0xFF191919),
      ),
      // The dropdown puts 6px after the leading widget; +2 makes Figma's 8px.
      leading: code == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(right: 2),
              child: CircularFlag(currency: code, size: 16),
            ),
    );
  }

  /// Picks any file, uploads it through POST /upload and hands the hosted
  /// URL + file name back through [onUploaded].
  Future<void> _pickAndUpload({
    required bool busy,
    required void Function(bool uploading) setUploading,
    required void Function(String url, String name) onUploaded,
    required String what,
  }) async {
    if (busy) return;
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    setState(() => setUploading(true));
    try {
      final url = await _fetchApi.uploadFile(bytes, picked.name);
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() => onUploaded(url, picked.name));
      _toast('$what uploaded');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to upload $what: $e');
    } finally {
      if (mounted) setState(() => setUploading(false));
    }
  }

  // ── Section 8: Payment and delivery terms ──

  void _addPaymentTermRow() =>
      setState(() => _paymentTermRows.add(_PaymentTermRow()));

  void _deletePaymentTermRow(int index) {
    final removed = _paymentTermRows[index];
    setState(() => _paymentTermRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildPaymentAndDeliveryTerms() {
    return SectionCard(
      title: 'Payment and delivery terms',
      onAdd: _addPaymentTermRow,
      child: SectionTable(
        columns: const [
          SectionTableColumn('Factory', flex: 170, minWidth: 170),
          SectionTableColumn('Payment Terms', flex: 160, minWidth: 160),
          SectionTableColumn('Count Days From', flex: 150, minWidth: 160),
          SectionTableColumn('Incoterm', flex: 130, minWidth: 120),
          SectionTableColumn('Incoterms Version', flex: 150, minWidth: 160),
          SectionTableColumn('Named Place', flex: 160, minWidth: 150),
          SectionTableColumn('Shipping Mode', flex: 130, minWidth: 130),
          SectionTableColumn('Payment evidence', flex: 190, minWidth: 170),
          SectionTableColumn('Other Conditions', flex: 190, minWidth: 170),
        ],
        rowKeys: [for (final row in _paymentTermRows) ObjectKey(row)],
        rows: [
          for (final row in _paymentTermRows)
            [
              _dropdownCell(row.factory, 'Select a factory', _factories),
              _dropdownCell(row.paymentTerms, 'Select terms', _paymentTerms),
              TableDateCell(
                value: row.countDaysFrom,
                onChanged: (d) => setState(() => row.countDaysFrom = d),
              ), //here
              TableTextInputCell(controller: row.incoterm, hint: 'Incoterm'),
              TableTextInputCell(
                controller: row.incotermVersion,
                hint: 'Incoterm version',
              ),
              TableTextInputCell(
                controller: row.namedPlace,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.shippingMode,
                hint: 'Shipping mode',
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingEvidence,
                  setUploading: (v) => row.uploadingEvidence = v,
                  onUploaded: (url, name) {
                    row.evidenceUrl = url;
                    row.evidenceFileName = name;
                  },
                  what: 'Payment evidence',
                ),
              ),
              TableTextInputCell(
                controller: row.otherConditions,
                hint: 'Your text here...',
              ),
            ],
        ],
        onDeleteRow: _paymentTermRows.length <= 1
            ? null
            : _deletePaymentTermRow,
      ),
    );
  }

  // ── Section 9: Other client-specific charges ──

  void _addChargeRow() => setState(() => _chargeRows.add(_ChargeRow()));

  void _deleteChargeRow(int index) {
    final removed = _chargeRows[index];
    setState(() => _chargeRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildOtherClientCharges() {
    return SectionCard(
      title: 'Other client-specific charges',
      onAdd: _addChargeRow,
      child: SectionTable(
        columns: const [
          SectionTableColumn('Charge type', flex: 160, minWidth: 150),
          SectionTableColumn('Rate / amount', flex: 170, minWidth: 160),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Charge basis', flex: 160, minWidth: 150),
          SectionTableColumn('Brand', flex: 160, minWidth: 150),
          SectionTableColumn('Valid from', flex: 160, minWidth: 150),
          SectionTableColumn('Valid until', flex: 160, minWidth: 150),
          SectionTableColumn('Factory', flex: 170, minWidth: 170),
          SectionTableColumn('Agreement link', flex: 190, minWidth: 170),
        ],
        rowKeys: [for (final row in _chargeRows) ObjectKey(row)],
        rows: [
          for (final row in _chargeRows)
            [
              TableTextInputCell(
                controller: row.chargeType,
                hint: 'Charge type',
              ),
              TableTextInputCell(
                controller: row.rate,
                hint: 'Enter rate / amount',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              TableTextInputCell(
                controller: row.chargeBasis,
                hint: 'Charge Basis',
              ),
              _dropdownCell(row.brand, 'Select a brand', _brandOptions),
              TableDateCell(
                value: row.validFrom,
                onChanged: (d) => setState(() => row.validFrom = d),
              ),
              TableDateCell(
                value: row.validUntil,
                minDate: row.validFrom,
                onChanged: (d) => setState(() => row.validUntil = d),
              ),
              _dropdownCell(row.factory, 'Select a factory', _factories),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.agreementFileName,
                uploading: row.uploadingAgreement,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingAgreement,
                  setUploading: (v) => row.uploadingAgreement = v,
                  onUploaded: (url, name) {
                    row.agreementUrl = url;
                    row.agreementFileName = name;
                  },
                  what: 'Agreement',
                ),
              ),
            ],
        ],
        onDeleteRow: _chargeRows.length <= 1 ? null : _deleteChargeRow,
      ),
    );
  }

  // ── Section 10: Commercial expenses — rolling six months ──

  void _addExpenseRow() => setState(() => _expenseRows.add(_ExpenseRow()));

  void _deleteExpenseRow(int index) {
    final removed = _expenseRows[index];
    setState(() => _expenseRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildCommercialExpenses() {
    return SectionCard(
      title: 'Commercial expenses — rolling six months',
      onAdd: _addExpenseRow,
      child: SectionTable(
        columns: const [
          SectionTableColumn('Expense category', flex: 420, minWidth: 220),
          SectionTableColumn('Actual total', flex: 330, minWidth: 180),
          SectionTableColumn('Eligible order pcs', flex: 330, minWidth: 180),
          SectionTableColumn('Actual cost / pc', flex: 330, minWidth: 180),
        ],
        rowKeys: [for (final row in _expenseRows) ObjectKey(row)],
        rows: [
          for (final row in _expenseRows)
            [
              TableTextInputCell(
                controller: row.category,
                hint: ' Expense category',
              ),
              TableTextInputCell(
                controller: row.actualTotal,
                hint: 'Enter actual total',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableTextInputCell(
                controller: row.eligiblePcs,
                hint: 'Enter eligible order pcs',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              TableTextInputCell(
                controller: row.actualcost,
                hint: 'actual cost',
              ),
            ],
        ],
        onDeleteRow: _expenseRows.length <= 1 ? null : _deleteExpenseRow,
      ),
    );
  }

  // ── Section 11: Early payment discount ──

  void _addEarlyDiscountRow() =>
      setState(() => _earlyDiscountRows.add(_EarlyDiscountRow()));

  void _deleteEarlyDiscountRow(int index) {
    final removed = _earlyDiscountRows[index];
    setState(() => _earlyDiscountRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildEarlyPaymentDiscount() {
    return SectionCard(
      title: 'Early payment discount',
      onAdd: _addEarlyDiscountRow,
      child: SectionTable(
        columns: const [
          SectionTableColumn('Available', flex: 120, minWidth: 120),
          SectionTableColumn('Receipt Days', flex: 170, minWidth: 150),
          SectionTableColumn('Reference Event', flex: 190, minWidth: 170),
          SectionTableColumn('Discount %', flex: 190, minWidth: 160),
          SectionTableColumn('Charge basis', flex: 190, minWidth: 160),
          SectionTableColumn('Validity / conditions', flex: 250, minWidth: 190),
          SectionTableColumn('Agreement link', flex: 220, minWidth: 170),
        ],
        rowKeys: [for (final row in _earlyDiscountRows) ObjectKey(row)],
        rows: [
          for (final row in _earlyDiscountRows)
            [
              _dropdownCell(row.available, 'Select', _yesNo),
              TableTextInputCell(
                controller: row.receiptDays,
                hint: 'Enter days',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              _dropdownCell(row.referenceEvent, 'Select', _referenceEvents),
              TableTextInputCell(
                controller: row.discountPercent,
                hint: 'Enter discount rate',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _dropdownCell(row.chargeBasis, 'Select', _chargeBases),
              TableTextInputCell(
                controller: row.validity,
                hint: 'Your text here...',
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.agreementFileName,
                uploading: row.uploadingAgreement,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingAgreement,
                  setUploading: (v) => row.uploadingAgreement = v,
                  onUploaded: (url, name) {
                    row.agreementUrl = url;
                    row.agreementFileName = name;
                  },
                  what: 'Agreement',
                ),
              ),
            ],
        ],
        onDeleteRow: _earlyDiscountRows.length <= 1
            ? null
            : _deleteEarlyDiscountRow,
      ),
    );
  }
  // ── Section 12: Default funding ──

  void _addDefaultFundingRow() =>
      setState(() => _defaultFundingRows.add(_DefaultFundingRow()));

  void _deleteDefaultFundingRow(int index) {
    final removed = _defaultFundingRows[index];
    setState(() => _defaultFundingRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildDefaultFunding() {
    return SectionCard(
      title: 'Default funding',
      onAdd: _addDefaultFundingRow,
      child: SectionTable(
        // All eight columns are the same width in the design.
        columns: const [
          SectionTableColumn('Factory', minWidth: 170),
          SectionTableColumn('Bank / Facility', minWidth: 170),
          SectionTableColumn('Default rate', minWidth: 150),
          SectionTableColumn('Day basis', minWidth: 150),
          SectionTableColumn('Funding source', minWidth: 150),
          SectionTableColumn('Cost / pc', minWidth: 150),
          SectionTableColumn('Rate date', minWidth: 150),
          SectionTableColumn('Evidence', minWidth: 170),
        ],
        rowKeys: [for (final row in _defaultFundingRows) ObjectKey(row)],
        rows: [
          for (final row in _defaultFundingRows)
            [
              _dropdownCell(row.factory, 'Select a factory', _factories),
              _dropdownCell(
                row.bankFacility,
                'Select a facility',
                _bankFacilities,
              ),
              const TableSystemCell(),
              const TableSystemCell(),
              const TableSystemCell(),
              const TableSystemCell(),
              const TableSystemCell(),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingEvidence,
                  setUploading: (v) => row.uploadingEvidence = v,
                  onUploaded: (url, name) {
                    row.evidenceUrl = url;
                    row.evidenceFileName = name;
                  },
                  what: 'Evidence',
                ),
              ),
            ],
        ],
        onDeleteRow: _defaultFundingRows.length <= 1
            ? null
            : _deleteDefaultFundingRow,
      ),
    );
  }

  // ── Section 13: Facility ──

  void _addFacilityRow() => setState(() => _facilityRows.add(_FacilityRow()));

  void _deleteFacilityRow(int index) {
    final removed = _facilityRows[index];
    setState(() => _facilityRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildFacility() {
    return SectionCard(
      title: 'Facility',
      onAdd: _addFacilityRow,
      child: SectionTable(
        // Widths from the design: 226 / 505 / 226 / 258 / 161 / 226 / 193 /
        // 505, scaled with the available width.
        columns: const [
          SectionTableColumn('Arrangement ref', flex: 226, minWidth: 150),
          SectionTableColumn('Institution', flex: 505, minWidth: 190),
          SectionTableColumn('Factory', flex: 226, minWidth: 160),
          SectionTableColumn('Limit', flex: 258, minWidth: 110),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Advance %', flex: 226, minWidth: 120),
          SectionTableColumn('Preferred', flex: 193, minWidth: 100),
          SectionTableColumn('Agreement File', flex: 505, minWidth: 180),
        ],
        rowKeys: [for (final row in _facilityRows) ObjectKey(row)],
        rows: [
          for (final row in _facilityRows)
            [
              TableTextInputCell(
                controller: row.arrangementRef,
                hint: 'Enter number',
              ),
              _dropdownCell(
                row.institution,
                'Select institution',
                _institutions,
              ),
              _dropdownCell(row.factory, 'Select a factory', _factories),
              TableTextInputCell(
                controller: row.limit,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              TableTextInputCell(
                controller: row.advancePercent,
                hint: 'Enter %',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableCheckboxCell(
                value: row.preferred,
                onChanged: (v) => setState(() => row.preferred = v),
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.agreementFileName,
                uploading: row.uploadingAgreement,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingAgreement,
                  setUploading: (v) => row.uploadingAgreement = v,
                  onUploaded: (url, name) {
                    row.agreementUrl = url;
                    row.agreementFileName = name;
                  },
                  what: 'Agreement',
                ),
              ),
            ],
        ],
        onDeleteRow: _facilityRows.length <= 1 ? null : _deleteFacilityRow,
      ),
    );
  }

  // ── Section 14: Cost and conditions ──

  void _addCostConditionRow() =>
      setState(() => _costConditionRows.add(_CostConditionRow()));

  void _deleteCostConditionRow(int index) {
    final removed = _costConditionRows[index];
    setState(() => _costConditionRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildCostAndConditions() {
    return SectionCard(
      title: 'Cost and conditions',
      onAdd: _addCostConditionRow,
      child: SectionTable(
        // Widths from the design: 226 / 226 / 226 / 161 / 388 / 235 / 226 /
        // 226 / 387, scaled with the available width.
        columns: const [
          SectionTableColumn('Arrangement ref', flex: 226, minWidth: 150),
          SectionTableColumn('Interest rate %', flex: 226, minWidth: 130),
          SectionTableColumn('Fee / amount', flex: 226, minWidth: 130),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Fee basis', flex: 388, minWidth: 180),
          SectionTableColumn('Advance timing', flex: 235, minWidth: 170),
          SectionTableColumn('Valid from', flex: 226, minWidth: 150),
          SectionTableColumn('Valid until', flex: 226, minWidth: 150),
          SectionTableColumn('Conditions', flex: 387, minWidth: 170),
        ],
        rowKeys: [for (final row in _costConditionRows) ObjectKey(row)],
        rows: [
          for (final row in _costConditionRows)
            [
              TableTextInputCell(
                controller: row.arrangementRef,
                hint: 'Enter number',
              ),
              TableTextInputCell(
                controller: row.interestRate,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableTextInputCell(
                controller: row.fee,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              _dropdownCell(row.feeBasis, 'Select fee basis', _feeBases),
              TableTextInputCell(
                controller: row.advanceTiming,
                hint: 'Enter advance timing',
              ),
              TableDateCell(
                value: row.validFrom,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.validFrom = d),
              ),
              TableDateCell(
                value: row.validUntil,
                hint: 'mm/dd/yy',
                minDate: row.validFrom,
                onChanged: (d) => setState(() => row.validUntil = d),
              ),
              TableTextInputCell(
                controller: row.conditions,
                hint: 'Enter conditions',
              ),
            ],
        ],
        onDeleteRow: _costConditionRows.length <= 1
            ? null
            : _deleteCostConditionRow,
      ),
    );
  }

  // ── Section 15: Credit Rating ──

  void _addCreditRatingRow() =>
      setState(() => _creditRatingRows.add(_CreditRatingRow()));

  void _deleteCreditRatingRow(int index) {
    final removed = _creditRatingRows[index];
    setState(() => _creditRatingRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildCreditRating() {
    return SectionCard(
      title: 'Credit Rating',
      onAdd: _addCreditRatingRow,
      child: SectionTable(
        // All seven columns are the same width in the design.
        columns: const [
          SectionTableColumn('Rating / Grade', minWidth: 150),
          SectionTableColumn('Source / Agency', minWidth: 150),
          SectionTableColumn('Report Date', minWidth: 150),
          SectionTableColumn('Review Date', minWidth: 150),
          SectionTableColumn('Factory / Scope', minWidth: 170),
          SectionTableColumn('Report Link', minWidth: 170),
          SectionTableColumn('Verified By', minWidth: 150),
        ],
        rowKeys: [for (final row in _creditRatingRows) ObjectKey(row)],
        rows: [
          for (final row in _creditRatingRows)
            [
              TableTextInputCell(
                controller: row.rating,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.source,
                hint: 'Your text here...',
              ),
              TableDateCell(
                value: row.reportDate,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.reportDate = d),
              ),
              TableDateCell(
                value: row.reviewDate,
                hint: 'mm/dd/yy',
                minDate: row.reportDate,
                onChanged: (d) => setState(() => row.reviewDate = d),
              ),
              _dropdownCell(row.factory, 'Select a factory', _factories),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.reportFileName,
                uploading: row.uploadingReport,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingReport,
                  setUploading: (v) => row.uploadingReport = v,
                  onUploaded: (url, name) {
                    row.reportUrl = url;
                    row.reportFileName = name;
                  },
                  what: 'Report',
                ),
              ),
              TableTextInputCell(
                controller: row.verifiedBy,
                hint: 'Your text here...',
              ),
            ],
        ],
        onDeleteRow: _creditRatingRows.length <= 1
            ? null
            : _deleteCreditRatingRow,
      ),
    );
  }
  // ── Section 16: Exposure ──

  void _addExposureRow() => setState(() => _exposureRows.add(_ExposureRow()));

  void _deleteExposureRow(int index) {
    final removed = _exposureRows[index];
    setState(() => _exposureRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildExposure() {
    return SectionCard(
      title: 'Exposure',
      onAdd: _addExposureRow,
      child: SectionTable(
        // Widths from the design: 357 / 357 / 161 / 357 / 357 / 357 / 357,
        // scaled with the available width.
        columns: const [
          SectionTableColumn('Factory', flex: 357, minWidth: 170),
          SectionTableColumn('Exposure Cap', flex: 357, minWidth: 150),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Current exposure', flex: 357, minWidth: 160),
          SectionTableColumn('Headroom', flex: 357, minWidth: 150),
          SectionTableColumn('Approval Reference', flex: 357, minWidth: 170),
          SectionTableColumn('Review Date', flex: 357, minWidth: 150),
        ],
        rowKeys: [for (final row in _exposureRows) ObjectKey(row)],
        rows: [
          for (final row in _exposureRows)
            [
              _dropdownCell(row.factory, 'Select a factory', _factories),
              TableTextInputCell(
                controller: row.exposureCap,
                hint: 'Your text here...',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              // Worked out by the server from the payer's open POs.
              const TableSystemCell(placeholder: 'From open POs'),
              const TableSystemCell(),
              TableTextInputCell(
                controller: row.approvalReference,
                hint: 'Your text here...',
              ),
              TableDateCell(
                value: row.reviewDate,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.reviewDate = d),
              ),
            ],
        ],
        onDeleteRow: _exposureRows.length <= 1 ? null : _deleteExposureRow,
      ),
    );
  }

  // ── Section 17: Policy ──

  void _addPolicyRow() => setState(() => _policyRows.add(_PolicyRow()));

  void _deletePolicyRow(int index) {
    final removed = _policyRows[index];
    setState(() => _policyRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildPolicy() {
    return SectionCard(
      title: 'Policy',
      onAdd: _addPolicyRow,
      child: SectionTable(
        // Widths from the design: 347 / 347 / 347 / 161 / 347 / 161 / 242 /
        // 347, scaled with the available width.
        columns: const [
          SectionTableColumn('Policy ref', flex: 347, minWidth: 170),
          SectionTableColumn('Insurer', flex: 347, minWidth: 160),
          SectionTableColumn(
            'Insured factory / entity',
            flex: 347,
            minWidth: 190,
          ),
          SectionTableColumn('Limit type', flex: 161, minWidth: 140),
          SectionTableColumn('Buyer limit', flex: 347, minWidth: 150),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Cover %', flex: 242, minWidth: 110),
          SectionTableColumn('Policy link', flex: 347, minWidth: 170),
        ],
        rowKeys: [for (final row in _policyRows) ObjectKey(row)],
        rows: [
          for (final row in _policyRows)
            [
              _dropdownCell(row.policyRef, 'Enter policy ref', _policyRefs),
              _dropdownCell(row.insurer, 'Select', _insurers),
              _dropdownCell(row.insuredFactory, 'Select a factory', _factories),
              _dropdownCell(row.limitType, 'Select', _limitTypes),
              TableTextInputCell(
                controller: row.buyerLimit,
                hint: 'Your text here...',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              TableTextInputCell(
                controller: row.coverPercent,
                hint: '%',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.policyFileName,
                uploading: row.uploadingPolicy,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingPolicy,
                  setUploading: (v) => row.uploadingPolicy = v,
                  onUploaded: (url, name) {
                    row.policyUrl = url;
                    row.policyFileName = name;
                  },
                  what: 'Policy',
                ),
              ),
            ],
        ],
        onDeleteRow: _policyRows.length <= 1 ? null : _deletePolicyRow,
      ),
    );
  }

  // ── Section 18: Dates and cover ──

  void _addDatesCoverRow() =>
      setState(() => _datesCoverRows.add(_DatesCoverRow()));

  void _deleteDatesCoverRow(int index) {
    final removed = _datesCoverRows[index];
    setState(() => _datesCoverRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildDatesAndCover() {
    return SectionCard(
      title: 'Dates and cover',
      onAdd: _addDatesCoverRow,
      child: SectionTable(
        // All seven columns are the same width in the design.
        columns: const [
          SectionTableColumn('Start date', minWidth: 150),
          SectionTableColumn('Expiry date', minWidth: 150),
          SectionTableColumn('Deductible / basis', minWidth: 160),
          SectionTableColumn('Eligibility / exclusions', minWidth: 180),
          SectionTableColumn('Reporting / claim due', minWidth: 170),
          SectionTableColumn('Used cover', minWidth: 140),
          SectionTableColumn('Available cover', minWidth: 150),
        ],
        rowKeys: [for (final row in _datesCoverRows) ObjectKey(row)],
        rows: [
          for (final row in _datesCoverRows)
            [
              TableDateCell(
                value: row.startDate,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.startDate = d),
              ),
              TableDateCell(
                value: row.expiryDate,
                hint: 'mm/dd/yy',
                minDate: row.startDate,
                onChanged: (d) => setState(() => row.expiryDate = d),
              ),
              TableTextInputCell(
                controller: row.deductible,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.eligibility,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.reportingClaimDue,
                hint: 'Your text here...',
              ),
              const TableSystemCell(),
              const TableSystemCell(),
            ],
        ],
        onDeleteRow: _datesCoverRows.length <= 1 ? null : _deleteDatesCoverRow,
      ),
    );
  }

  // ── Section 19: Insurance charges ──

  void _addInsuranceChargeRow() =>
      setState(() => _insuranceChargeRows.add(_InsuranceChargeRow()));

  void _deleteInsuranceChargeRow(int index) {
    final removed = _insuranceChargeRows[index];
    setState(() => _insuranceChargeRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildInsuranceCharges() {
    return SectionCard(
      title: 'Insurance charges',
      onAdd: _addInsuranceChargeRow,
      child: SectionTable(
        // Widths from the design: 357 / 357 / 161 / 357 / 357 / 357 / 357,
        // scaled with the available width.
        columns: const [
          SectionTableColumn('Charge type', flex: 357, minWidth: 160),
          SectionTableColumn('Rate / amount', flex: 357, minWidth: 150),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Charge basis', flex: 357, minWidth: 160),
          SectionTableColumn('Borne by', flex: 357, minWidth: 170),
          SectionTableColumn('Factory share %', flex: 357, minWidth: 150),
          SectionTableColumn('Allocation rule', flex: 357, minWidth: 160),
        ],
        rowKeys: [for (final row in _insuranceChargeRows) ObjectKey(row)],
        rows: [
          for (final row in _insuranceChargeRows)
            [
              _dropdownCell(row.chargeType, 'Select', _insuranceChargeTypes),
              TableTextInputCell(
                controller: row.rate,
                hint: 'Your text here...',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              _dropdownCell(row.chargeBasis, 'Select', _chargeBases),
              _dropdownCell(row.borneBy, 'Select a factory', _factories),
              TableTextInputCell(
                controller: row.factorySharePercent,
                hint: '%',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableTextInputCell(
                controller: row.allocationRule,
                hint: 'Your text here...',
              ),
            ],
        ],
        onDeleteRow: _insuranceChargeRows.length <= 1
            ? null
            : _deleteInsuranceChargeRow,
      ),
    );
  }
  // ── Section 20: Buyer bank information ──

  void _addBankRow() => setState(() => _bankRows.add(_BankRow()));

  void _deleteBankRow(int index) {
    final removed = _bankRows[index];
    setState(() => _bankRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildBuyerBankInformation() {
    return SectionCard(
      title: 'Buyer bank information',
      onAdd: _addBankRow,
      child: SectionTable(
        // Widths from the design: 428 x 5 and 161 for Currency, scaled with
        // the available width.
        columns: const [
          SectionTableColumn('Bank name', flex: 428, minWidth: 170),
          SectionTableColumn('Branch name', flex: 428, minWidth: 170),
          SectionTableColumn('Account holder name', flex: 428, minWidth: 190),
          SectionTableColumn('Account number', flex: 428, minWidth: 170),
          SectionTableColumn('SWIFT code', flex: 428, minWidth: 160),
          SectionTableColumn('Currency', width: 100),
        ],
        rowKeys: [for (final row in _bankRows) ObjectKey(row)],
        rows: [
          for (final row in _bankRows)
            [
              TableTextInputCell(
                controller: row.bankName,
                hint: 'Enter bank name',
              ),
              TableTextInputCell(
                controller: row.branchName,
                hint: 'Enter branch name',
              ),
              TableTextInputCell(
                controller: row.accountHolderName,
                hint: 'Enter account holder name',
              ),
              TableTextInputCell(
                controller: row.accountNumber,
                hint: 'Enter account number',
              ),
              TableTextInputCell(
                controller: row.swiftCode,
                hint: 'Enter SWIFT code',
              ),
              _currencyCell(row.currency),
            ],
        ],
        onDeleteRow: _bankRows.length <= 1 ? null : _deleteBankRow,
      ),
    );
  }

  // ── Section 21: Certificates required ──

  void _addCertificateRequiredRow() =>
      setState(() => _certificateRequiredRows.add(_CertificateRequiredRow()));

  void _deleteCertificateRequiredRow(int index) {
    final removed = _certificateRequiredRows[index];
    setState(() => _certificateRequiredRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildCertificatesRequired() {
    return SectionCard(
      title: 'Certificates required',
      onAdd: _addCertificateRequiredRow,
      child: SectionTable(
        // All five columns are the same width in the design.
        columns: const [
          SectionTableColumn('Requirement', minWidth: 170),
          SectionTableColumn('Required condition', minWidth: 170),
          SectionTableColumn('Brand', minWidth: 170),
          SectionTableColumn('Special rules / notes', minWidth: 180),
          SectionTableColumn('Evidence / manual link', minWidth: 190),
        ],
        rowKeys: [for (final row in _certificateRequiredRows) ObjectKey(row)],
        rows: [
          for (final row in _certificateRequiredRows)
            [
              TableTextInputCell(
                controller: row.requirement,
                hint: 'e.g. subcontracting',
              ),
              TableTextInputCell(
                controller: row.requiredCondition,
                hint: 'Condition',
              ),
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              TableTextInputCell(
                controller: row.specialRules,
                hint: 'Your text here...',
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingEvidence,
                  setUploading: (v) => row.uploadingEvidence = v,
                  onUploaded: (url, name) {
                    row.evidenceUrl = url;
                    row.evidenceFileName = name;
                  },
                  what: 'Evidence',
                ),
              ),
            ],
        ],
        onDeleteRow: _certificateRequiredRows.length <= 1
            ? null
            : _deleteCertificateRequiredRow,
      ),
    );
  }

  // ── Section 22: Client-approved factories ──

  void _addApprovedFactoryRow() =>
      setState(() => _approvedFactoryRows.add(_ApprovedFactoryRow()));

  void _deleteApprovedFactoryRow(int index) {
    final removed = _approvedFactoryRows[index];
    setState(() => _approvedFactoryRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildClientApprovedFactories() {
    return SectionCard(
      title: 'Client-approved factories',
      onAdd: _addApprovedFactoryRow,
      child: SectionTable(
        // Widths from the design: 343 / 242 / 343 x 5, scaled with the
        // available width.
        columns: const [
          SectionTableColumn('Factory', flex: 343, minWidth: 170),
          SectionTableColumn('Brand', flex: 242, minWidth: 150),
          SectionTableColumn('Approved scope', flex: 343, minWidth: 160),
          SectionTableColumn('Approval date', flex: 343, minWidth: 150),
          SectionTableColumn('Expiry / review', flex: 343, minWidth: 150),
          SectionTableColumn('Restrictions', flex: 343, minWidth: 160),
          SectionTableColumn('Approval evidence', flex: 343, minWidth: 180),
        ],
        rowKeys: [for (final row in _approvedFactoryRows) ObjectKey(row)],
        rows: [
          for (final row in _approvedFactoryRows)
            [
              _dropdownCell(row.factory, 'Select a factory', _factories),
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              TableTextInputCell(
                controller: row.approvedScope,
                hint: 'Your text here...',
              ),
              TableDateCell(
                value: row.approvalDate,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.approvalDate = d),
              ),
              TableDateCell(
                value: row.expiryReview,
                hint: 'mm/dd/yy',
                minDate: row.approvalDate,
                onChanged: (d) => setState(() => row.expiryReview = d),
              ),
              TableTextInputCell(
                controller: row.restrictions,
                hint: 'Your text here...',
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingEvidence,
                  setUploading: (v) => row.uploadingEvidence = v,
                  onUploaded: (url, name) {
                    row.evidenceUrl = url;
                    row.evidenceFileName = name;
                  },
                  what: 'Approval evidence',
                ),
              ),
            ],
        ],
        onDeleteRow: _approvedFactoryRows.length <= 1
            ? null
            : _deleteApprovedFactoryRow,
      ),
    );
  }

  // ── Section 23: Audits ──

  void _addAuditRow() => setState(() => _auditRows.add(_AuditRow()));

  void _deleteAuditRow(int index) {
    final removed = _auditRows[index];
    setState(() => _auditRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildAudits() {
    return SectionCard(
      title: 'Audits',
      onAdd: _addAuditRow,
      child: SectionTable(
        // Widths from the design: 234 / 194 / 234 x 8, scaled with the
        // available width.
        columns: const [
          // Figma: Brand 120, all others 145.11 (each incl. 1px left border,
          // 12px side padding).
          SectionTableColumn('Factory', flex: 145, minWidth: 130),
          SectionTableColumn('Brand', flex: 120, minWidth: 110),
          SectionTableColumn('Audit name', flex: 145, minWidth: 130),
          SectionTableColumn('Audit date', flex: 145, minWidth: 130),
          SectionTableColumn('Expiry date', flex: 145, minWidth: 130),
          SectionTableColumn('Client rating', flex: 145, minWidth: 130),
          SectionTableColumn('Annual cost', flex: 145, minWidth: 130),
          SectionTableColumn('Audit report link', flex: 145, minWidth: 130),
          SectionTableColumn('Open CAP', flex: 145, minWidth: 130),
          SectionTableColumn('Overdue CAP', flex: 145, minWidth: 130),
        ],
        rowKeys: [for (final row in _auditRows) ObjectKey(row)],
        rows: [
          for (final row in _auditRows)
            [
              _dropdownCell(row.factory, 'Select a factory', _factories),
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              TableTextInputCell(
                controller: row.auditName,
                hint: 'Your text here...',
              ),
              TableDateCell(
                value: row.auditDate,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.auditDate = d),
              ),
              TableDateCell(
                value: row.expiryDate,
                hint: 'mm/dd/yy',
                minDate: row.auditDate,
                onChanged: (d) => setState(() => row.expiryDate = d),
              ),
              TableTextInputCell(
                controller: row.clientRating,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.annualCost,
                hint: 'Your text here...',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.reportFileName,
                uploading: row.uploadingReport,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingReport,
                  setUploading: (v) => row.uploadingReport = v,
                  onUploaded: (url, name) {
                    row.reportUrl = url;
                    row.reportFileName = name;
                  },
                  what: 'Audit report',
                ),
              ),
              const TableSystemCell(),
              const TableSystemCell(),
            ],
        ],
        onDeleteRow: _auditRows.length <= 1 ? null : _deleteAuditRow,
      ),
    );
  }

  // ── Section 24: Sampling requirements ──

  void _addSamplingRow() => setState(() => _samplingRows.add(_SamplingRow()));

  void _deleteSamplingRow(int index) {
    final removed = _samplingRows[index];
    setState(() => _samplingRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Moves the row at [index] up (delta -1) or down (delta +1).
  void _moveSamplingRow(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _samplingRows.length) return;
    setState(() {
      final row = _samplingRows.removeAt(index);
      _samplingRows.insert(target, row);
    });
  }

  List<Widget> _samplingCells(int i) {
    final row = _samplingRows[i];
    return [
      _dropdownCell(row.sampleStage, 'Select sample stage', _sampleStages),
      _dropdownCell(row.brand, 'Select brand', _brandOptions),
      TableTextInputCell(
        controller: row.qty,
        hint: 'Enter qty',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      ),
      _dropdownCell(row.uom, 'Select', _uoms),
      TableCheckboxCell(
        value: row.colorWise,
        onChanged: (v) => setState(() => row.colorWise = v),
      ),
      _dropdownCell(row.prerequisite1, 'Select prerequisite', _sampleStages),
      _dropdownCell(row.prerequisite2, 'Select prerequisite', _sampleStages),
      TableCheckboxCell(
        value: row.neededBeforeBulk,
        onChanged: (v) => setState(() => row.neededBeforeBulk = v),
      ),
      TablePositionCell(
        onUp: i == 0 ? null : () => _moveSamplingRow(i, -1),
        onDown: i == _samplingRows.length - 1
            ? null
            : () => _moveSamplingRow(i, 1),
      ),
    ];
  }

  Widget _buildSamplingRequirements() {
    return SectionCard(
      title: 'Sampling requirements',
      onAdd: _addSamplingRow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const StageFlowStrip(stages: _sampleStages),
          const SizedBox(height: 16),
          SectionTable(
            // Widths estimated from the design (Position is 100px).
            columns: const [
              SectionTableColumn('Sample stage', flex: 230, minWidth: 180),
              SectionTableColumn('Brand', flex: 210, minWidth: 160),
              SectionTableColumn('Qty', flex: 140, minWidth: 110),
              SectionTableColumn('UOM', flex: 140, minWidth: 120),
              SectionTableColumn('Color-wise', flex: 130, minWidth: 110),
              SectionTableColumn('Prerequisite 1', flex: 230, minWidth: 180),
              SectionTableColumn('Prerequisite 2', flex: 230, minWidth: 180),
              SectionTableColumn(
                'Needed before bulk',
                flex: 170,
                minWidth: 160,
              ),
              SectionTableColumn('Position', flex: 100, minWidth: 100),
            ],
            rowKeys: [for (final row in _samplingRows) ObjectKey(row)],
            rows: [
              for (var i = 0; i < _samplingRows.length; i++) _samplingCells(i),
            ],
            onDeleteRow: _samplingRows.length <= 1 ? null : _deleteSamplingRow,
          ),
        ],
      ),
    );
  }
  // ── Section 25: Testing requirements ──

  void _addTestingRow() => setState(() => _testingRows.add(_TestingRow()));

  void _deleteTestingRow(int index) {
    final removed = _testingRows[index];
    setState(() => _testingRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildTestingRequirements() {
    return SectionCard(
      title: 'Testing requirements',
      onAdd: _addTestingRow,
      child: SectionTable(
        // Widths from the design: 297 / 297 / 226 / 296 / 297 / 296 / 297 /
        // 296, scaled with the available width.
        columns: const [
          SectionTableColumn('Category', flex: 297, minWidth: 170),
          SectionTableColumn('Test / specimen', flex: 297, minWidth: 170),
          SectionTableColumn('Brand', flex: 226, minWidth: 150),
          SectionTableColumn('Acceptance criteria', flex: 296, minWidth: 170),
          SectionTableColumn('Stage / frequency', flex: 297, minWidth: 170),
          SectionTableColumn('Lab', flex: 296, minWidth: 150),
          SectionTableColumn(
            'Evidence / manual link',
            flex: 297,
            minWidth: 190,
          ),
          SectionTableColumn('Instructions', flex: 296, minWidth: 160),
        ],
        rowKeys: [for (final row in _testingRows) ObjectKey(row)],
        rows: [
          for (final row in _testingRows)
            [
              _dropdownCell(
                row.category,
                'Select category',
                _withSaved(row.category, _testCategories),
              ),
              _dropdownCell(row.specimen, 'Select', _testSpecimens),
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              TableTextInputCell(
                controller: row.acceptanceCriteria,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.stageFrequency,
                hint: 'Your text here...',
              ),
              TableTextInputCell(controller: row.lab, hint: 'write lab'),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingEvidence,
                  setUploading: (v) => row.uploadingEvidence = v,
                  onUploaded: (url, name) {
                    row.evidenceUrl = url;
                    row.evidenceFileName = name;
                  },
                  what: 'Evidence',
                ),
              ),
              TableTextInputCell(
                controller: row.instructions,
                hint: 'Your text here...',
              ),
            ],
        ],
        onDeleteRow: _testingRows.length <= 1 ? null : _deleteTestingRow,
      ),
    );
  }

  // ── Section 26: Quality assessment ──

  void _addQualityRow() => setState(() => _qualityRows.add(_QualityRow()));

  void _deleteQualityRow(int index) {
    final removed = _qualityRows[index];
    setState(() => _qualityRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildQualityAssessment() {
    return SectionCard(
      title: 'Quality assessment',
      onAdd: _addQualityRow,
      child: SectionTable(
        // Widths from the design: 226 / 347 / 346 / 346 / 345 / 346 / 346,
        // scaled with the available width.
        columns: const [
          SectionTableColumn('Brand', flex: 226, minWidth: 150),
          SectionTableColumn('AQL level', flex: 347, minWidth: 160),
          SectionTableColumn('Initial rating', flex: 346, minWidth: 150),
          SectionTableColumn('Assessment reason', flex: 346, minWidth: 170),
          SectionTableColumn('Assessed by', flex: 345, minWidth: 150),
          SectionTableColumn('Assessment date', flex: 346, minWidth: 160),
          SectionTableColumn('Intel rating', flex: 346, minWidth: 150),
        ],
        rowKeys: [for (final row in _qualityRows) ObjectKey(row)],
        rows: [
          for (final row in _qualityRows)
            [
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              _dropdownCell(row.aqlLevel, 'Select AQL', _aqlLevels),
              TableTextInputCell(
                controller: row.initialRating,
                hint: 'Enter rating',
              ),
              TableTextInputCell(
                controller: row.assessmentReason,
                hint: 'Your text here...',
              ),
              TableTextInputCell(
                controller: row.assessedBy,
                hint: 'Your text here...',
              ),
              TableDateCell(
                value: row.assessmentDate,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.assessmentDate = d),
              ),
              const TableSystemCell(),
            ],
        ],
        onDeleteRow: _qualityRows.length <= 1 ? null : _deleteQualityRow,
      ),
    );
  }

  // ── Section 27: Inspection arrangement ──

  void _addInspectionRow() =>
      setState(() => _inspectionRows.add(_InspectionRow()));

  void _deleteInspectionRow(int index) {
    final removed = _inspectionRows[index];
    setState(() => _inspectionRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildInspectionArrangement() {
    return SectionCard(
      title: 'Inspection arrangement',
      onAdd: _addInspectionRow,
      child: SectionTable(
        // Widths from the design: 226 / 416 / 415 / 415 / 415 / 415, scaled
        // with the available width.
        columns: const [
          SectionTableColumn('Brand', flex: 226, minWidth: 150),
          SectionTableColumn('Conducted by', flex: 416, minWidth: 170),
          SectionTableColumn('Agency', flex: 415, minWidth: 160),
          SectionTableColumn('Cost borne by', flex: 415, minWidth: 160),
          SectionTableColumn('Factory share %', flex: 415, minWidth: 150),
          SectionTableColumn('Manual / reference', flex: 415, minWidth: 180),
        ],
        rowKeys: [for (final row in _inspectionRows) ObjectKey(row)],
        rows: [
          for (final row in _inspectionRows)
            [
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              _dropdownCell(
                row.conductedBy,
                'Factory QA',
                _inspectionConductors,
              ),
              _dropdownCell(row.agency, 'Select agency', _inspectionAgencies),
              _dropdownCell(row.costBorneBy, 'Factory', _costBorneByOptions),
              TableTextInputCell(
                controller: row.factorySharePercent,
                hint: '%',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.manualFileName,
                uploading: row.uploadingManual,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingManual,
                  setUploading: (v) => row.uploadingManual = v,
                  onUploaded: (url, name) {
                    row.manualUrl = url;
                    row.manualFileName = name;
                  },
                  what: 'Manual',
                ),
              ),
            ],
        ],
        onDeleteRow: _inspectionRows.length <= 1 ? null : _deleteInspectionRow,
      ),
    );
  }

  // ── Section 28: Nominated items ──

  void _addNominatedItemRow() =>
      setState(() => _nominatedItemRows.add(_NominatedItemRow()));

  void _deleteNominatedItemRow(int index) {
    final removed = _nominatedItemRows[index];
    setState(() => _nominatedItemRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildNominatedItems() {
    final counts = _nominationCounts();
    final today = DateTime.now();
    return SectionCard(
      title: 'Nominated items',
      onAdd: _addNominatedItemRow,
      child: SectionTable(
        // Widths from the design: 245 / 245 / 194 / 225 / 162 / 226 / 258 /
        // 259 / 244 / 244, scaled with the available width.
        columns: const [
          // Figma widths: 151.5 / 151.5 / 120 / 140 / 100 / 140 / 160 / 160 /
          // 151.5 / 151.5 (flex = width x 2 to keep the ratios as ints).
          SectionTableColumn('Item / process', flex: 303, minWidth: 130),
          SectionTableColumn('Nominated supplier', flex: 303, minWidth: 130),
          SectionTableColumn('Brand', flex: 240, minWidth: 110),
          SectionTableColumn('Cost / unit', flex: 280, minWidth: 120),
          SectionTableColumn('Currency', width: 100),
          SectionTableColumn('Validity', flex: 280, minWidth: 120),
          SectionTableColumn('Evidence', flex: 320, minWidth: 140),
          SectionTableColumn('Approve by', flex: 320, minWidth: 140),
          SectionTableColumn('Approve Date', flex: 303, minWidth: 130),
          SectionTableColumn('Verification status', flex: 303, minWidth: 130),
          // Single: the only supplier nominated for the item and brand;
          // Multiple: one of several (#1853d).
          SectionTableColumn('Type', flex: 240, minWidth: 110),
        ],
        rowKeys: [for (final row in _nominatedItemRows) ObjectKey(row)],
        rows: [
          for (final row in _nominatedItemRows)
            [
              _dropdownCell(
                row.item,
                'Select',
                _withSaved(row.item, _nominationScopes),
              ),
              TableDropdownCell(
                value: _valueOf(row.supplier),
                hint: 'Select',
                options: _withSaved(row.supplier, [
                  for (final s in _approvedSuppliers) s.supplierName,
                ]),
                onChanged: (v) => setState(() {
                  row.supplier.text = v;
                  row.supplierId = _approvedSuppliers
                      .where((s) => s.supplierName == v)
                      .firstOrNull
                      ?.id;
                }),
              ),
              _dropdownCell(row.brand, 'Select brand', _brandOptions),
              TableTextInputCell(
                controller: row.costPerUnit,
                hint: 'Enter cost',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInputFormatters,
              ),
              _currencyCell(row.currency),
              TableDateCell(
                value: row.validity,
                hint: 'mm/dd/yy',
                onChanged: (d) => setState(() => row.validity = d),
              ),
              TableUploadCell(
                label: 'Upload a file',
                fileName: row.evidenceFileName,
                uploading: row.uploadingEvidence,
                onTap: () => _pickAndUpload(
                  busy: row.uploadingEvidence,
                  setUploading: (v) => row.uploadingEvidence = v,
                  onUploaded: (url, name) {
                    row.evidenceUrl = url;
                    row.evidenceFileName = name;
                  },
                  what: 'Evidence',
                ),
              ),
              // The server copies the supplier's own final approval (who
              // and when) onto the row on save.
              const TableSystemCell(),
              const TableSystemCell(),
              // Only approved suppliers can be picked, so a picked one is
              // verified.
              row.supplierId == null
                  ? const TableStatusPillCell(
                      label: 'Pending',
                      background: AppColors.statusCriticalBg,
                      textColor: AppColors.statusCriticalText,
                    )
                  : const TableStatusPillCell(
                      label: 'Verified',
                      background: AppColors.statusGoodBg,
                      textColor: AppColors.statusGoodText,
                    ),
              NominationTypePill(
                supplierCount:
                    row.supplierId == null ||
                        !nominationLive(row.validity, today)
                    ? 0
                    : counts[nominationShareKey(
                            row.item.text,
                            row.brand.text,
                          )] ??
                          0,
              ),
            ],
        ],
        onDeleteRow: _nominatedItemRows.length <= 1
            ? null
            : _deleteNominatedItemRow,
      ),
    );
  }
  // ── Section 29: Size list ──

  void _addSizeListRow() => setState(() => _sizeListRows.add(_SizeListRow()));

  void _deleteSizeListRow(int index) {
    final removed = _sizeListRows[index];
    setState(() => _sizeListRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Widget _buildSizeList() {
    return SectionCard(
      title: 'Size list',
      onAdd: _addSizeListRow,
      child: SectionTable(
        // Four equal columns (about 357px each in the 1556px design).
        columns: const [
          SectionTableColumn('Department', minWidth: 200),
          SectionTableColumn('Product category', minWidth: 200),
          SectionTableColumn('Product type', minWidth: 200),
          SectionTableColumn('Size type', minWidth: 200),
        ],
        rowKeys: [for (final row in _sizeListRows) ObjectKey(row)],
        rows: [
          for (final row in _sizeListRows)
            [
              _dropdownCell(row.department, 'Select', _departments),
              _dropdownCell(
                row.productCategory,
                'Select',
                buyerProductCategories,
              ),
              _dropdownCell(
                row.productType,
                'Select brand',
                sizeListProductTypes,
              ),
              _dropdownCell(row.sizeType, 'Select brand', sizeListSizeTypes),
            ],
        ],
        onDeleteRow: _sizeListRows.length <= 1 ? null : _deleteSizeListRow,
      ),
    );
  }

  // ── Section 30: Materials list ──

  void _addMaterialListRow() =>
      setState(() => _materialListRows.add(_MaterialListRow()));

  void _deleteMaterialListRow(int index) {
    final removed = _materialListRows[index];
    setState(() => _materialListRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Picks are stored comma-joined in one controller, the same way the old
  /// Add Buyer page stores its multi-selects.
  List<String> _splitValues(TextEditingController c) => c.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Widget _multiSelectCell(
    TextEditingController c,
    String hint,
    List<String> options, {
    String emptyText = 'No data yet',
  }) {
    return TableMultiSelectCell(
      values: _splitValues(c),
      hint: hint,
      options: options,
      emptyText: emptyText,
      onChanged: (values) => setState(() => c.text = values.join(',')),
    );
  }

  Widget _buildMaterialsList() {
    return SectionCard(
      title: 'Materials list',
      onAdd: _addMaterialListRow,
      child: SectionTable(
        // Six equal columns (about 256px each in the 1556px design).
        columns: const [
          SectionTableColumn('Department', minWidth: 170),
          SectionTableColumn('Item category', minWidth: 170),
          SectionTableColumn('Sub-category', minWidth: 170),
          SectionTableColumn('Item name', minWidth: 170),
          SectionTableColumn('Certificate name', minWidth: 190),
          SectionTableColumn('Test requirement name', minWidth: 200),
        ],
        rowKeys: [for (final row in _materialListRows) ObjectKey(row)],
        rows: [
          for (final row in _materialListRows)
            [
              _dropdownCell(row.department, 'Select', _departments),
              _dropdownCell(row.itemCategory, 'Select', _itemCategories),
              _dropdownCell(row.subCategory, 'Select', _subCategories),
              _dropdownCell(row.itemName, 'Select', _itemNames),
              _multiSelectCell(
                row.certificateName,
                'Select',
                _certificateNames,
                emptyText: 'No certificates yet',
              ),
              _multiSelectCell(
                row.testRequirementName,
                'Select',
                _testRequirementNames,
                emptyText: 'No tests yet',
              ),
            ],
        ],
        onDeleteRow: _materialListRows.length <= 1
            ? null
            : _deleteMaterialListRow,
      ),
    );
  }

  //build()
  @override
  Widget build(BuildContext context) {
    final device = Responsive.getDeviceType(context);
    final isStacked =
        device == DeviceType.mobile || device == DeviceType.tablet;
    final isLaptop = device == DeviceType.laptop;
    final sectionGap = isLaptop ? 12.0 : 20.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildClientIdentity(isStacked, isLaptop),
        SizedBox(height: sectionGap),
        _buildBrandsInformation(),
        SizedBox(height: sectionGap),
        _buildContactsInformation(),
        SizedBox(height: sectionGap),
        _buildShippingInformation(),
        SizedBox(height: sectionGap),
        _buildManualsAndDocuments(),
        SizedBox(height: sectionGap),
        _buildBusinessInformation(),
        SizedBox(height: sectionGap),
        _buildCurrency(),
        SizedBox(height: sectionGap),
        _buildPaymentAndDeliveryTerms(),
        SizedBox(height: sectionGap),
        _buildOtherClientCharges(),
        SizedBox(height: sectionGap),
        _buildCommercialExpenses(),
        SizedBox(height: sectionGap),
        _buildEarlyPaymentDiscount(),
        SizedBox(height: sectionGap),
        _buildDefaultFunding(),
        SizedBox(height: sectionGap),
        _buildFacility(),
        SizedBox(height: sectionGap),
        _buildCostAndConditions(),
        SizedBox(height: sectionGap),
        _buildCreditRating(),
        SizedBox(height: sectionGap),
        _buildExposure(),
        SizedBox(height: sectionGap),
        _buildPolicy(),
        SizedBox(height: sectionGap),
        _buildDatesAndCover(),
        SizedBox(height: sectionGap),
        _buildInsuranceCharges(),
        SizedBox(height: sectionGap),
        _buildBuyerBankInformation(),
        SizedBox(height: sectionGap),
        _buildCertificatesRequired(),
        SizedBox(height: sectionGap),
        _buildClientApprovedFactories(),
        SizedBox(height: sectionGap),
        _buildAudits(),
        SizedBox(height: sectionGap),
        _buildSamplingRequirements(),
        SizedBox(height: sectionGap),
        _buildTestingRequirements(),
        SizedBox(height: sectionGap),
        _buildQualityAssessment(),
        SizedBox(height: sectionGap),
        _buildInspectionArrangement(),
        SizedBox(height: sectionGap),
        _buildNominatedItems(),
        SizedBox(height: sectionGap),
        _buildSizeList(),
        SizedBox(height: sectionGap),
        _buildMaterialsList(),
      ],
    );
  }
}

/// One row of the Brands Information table: its input controllers plus the
/// hosted URLs / file names / upload flags of the logo and evidence files.
/// Brand code is system-generated, so it has no input here.
class _BrandRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientBrand? loaded;

  final brandName = TextEditingController();
  final department = TextEditingController();
  final productCategory = TextEditingController();

  String logoUrl = '';
  String? logoFileName;
  bool uploadingLogo = false;

  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    brandName.dispose();
    department.dispose();
    productCategory.dispose();
  }
}

/// One row of the Contacts information table.
class _ContactRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientContact? loaded;

  final contactName = TextEditingController();
  final designation = TextEditingController();
  final department = TextEditingController();
  final email = TextEditingController();
  final telephone = TextEditingController();
  final brand = TextEditingController();
  final buyerOffice = TextEditingController();

  void dispose() {
    contactName.dispose();
    designation.dispose();
    department.dispose();
    email.dispose();
    telephone.dispose();
    brand.dispose();
    buyerOffice.dispose();
  }
}

/// One row of the Shipping Information's table.
class _ShippingRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientShippingDestination? loaded;

  final country = TextEditingController();
  final destinationName = TextEditingController();
  final address = TextEditingController();
  final cityRegion = TextEditingController();
  final postal = TextEditingController();
  final consignee = TextEditingController();
  final portOrigin = TextEditingController();
  final portDestination = TextEditingController();

  void dispose() {
    country.dispose();
    destinationName.dispose();
    address.dispose();
    cityRegion.dispose();
    postal.dispose();
    consignee.dispose();
    portOrigin.dispose();
    portDestination.dispose();
  }
}

/// One row of the Manuals and documents table.
class _DocumentRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientDocument? loaded;

  final type = TextEditingController();
  final title = TextEditingController();
  final brand = TextEditingController();
  final version = TextEditingController();
  final source = TextEditingController();

  DateTime? issueDate;
  DateTime? effectiveDate;

  String fileUrl = '';
  String? fileName;
  bool uploading = false;

  void dispose() {
    type.dispose();
    title.dispose();
    brand.dispose();
    version.dispose();
    source.dispose();
  }
}

/// One row of the Business information table.
class _BusinessRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientBusinessInfo? loaded;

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

/// One row of the Currency table. The last four columns (reporting
/// currency, FX rate, rate date, rate source) are system-generated, so they
/// have no fields here.
class _CurrencyRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientCurrency? loaded;

  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final factory = TextEditingController();

  void dispose() {
    currency.dispose();
    factory.dispose();
  }
}

/// One row of the Payment and delivery terms table.
class _PaymentTermRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientPaymentTerm? loaded;

  final factory = TextEditingController();
  final paymentTerms = TextEditingController();

  final incoterm = TextEditingController();
  final incotermVersion = TextEditingController();
  final namedPlace = TextEditingController();
  final shippingMode = TextEditingController();
  final otherConditions = TextEditingController();
  DateTime? countDaysFrom;
  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    factory.dispose();
    paymentTerms.dispose();

    incoterm.dispose();
    incotermVersion.dispose();
    namedPlace.dispose();
    shippingMode.dispose();
    otherConditions.dispose();
  }
}

/// One row of the Other client-specific charges table.
class _ChargeRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientOtherCharge? loaded;

  final chargeType = TextEditingController();
  final rate = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final chargeBasis = TextEditingController();
  final brand = TextEditingController();
  final factory = TextEditingController();

  DateTime? validFrom;
  DateTime? validUntil;

  String agreementUrl = '';
  String? agreementFileName;
  bool uploadingAgreement = false;

  void dispose() {
    chargeType.dispose();
    rate.dispose();
    currency.dispose();
    chargeBasis.dispose();
    brand.dispose();
    factory.dispose();
  }
}

/// One row of the Commercial expenses table. Actual cost / pc is
/// system-generated, so it has no field here.
class _ExpenseRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientCommercialExpense? loaded;

  final category = TextEditingController();
  final actualTotal = TextEditingController();
  final eligiblePcs = TextEditingController();
  final actualcost = TextEditingController();

  void dispose() {
    category.dispose();
    actualTotal.dispose();
    eligiblePcs.dispose();
    actualcost.dispose();
  }
}

/// One row of the Early payment discount table.
class _EarlyDiscountRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientEarlyPaymentDiscount? loaded;

  // New rows start on "Yes", as in the design.
  final available = TextEditingController(text: 'Yes');
  final receiptDays = TextEditingController();
  final referenceEvent = TextEditingController();
  final discountPercent = TextEditingController();
  final chargeBasis = TextEditingController();
  final validity = TextEditingController();

  String agreementUrl = '';
  String? agreementFileName;
  bool uploadingAgreement = false;

  void dispose() {
    available.dispose();
    receiptDays.dispose();
    referenceEvent.dispose();
    discountPercent.dispose();
    chargeBasis.dispose();
    validity.dispose();
  }
}

/// One row of the Default funding table. Default rate, Day basis, Funding
/// source, Cost / pc and Rate date are system-generated, so they have no
/// fields here.
class _DefaultFundingRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientDefaultFunding? loaded;

  final factory = TextEditingController();
  final bankFacility = TextEditingController();

  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    factory.dispose();
    bankFacility.dispose();
  }
}

/// One row of the Facility table.
class _FacilityRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientFacility? loaded;

  final arrangementRef = TextEditingController();
  final institution = TextEditingController();
  final factory = TextEditingController();
  final limit = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final advancePercent = TextEditingController();

  bool preferred = false;

  String agreementUrl = '';
  String? agreementFileName;
  bool uploadingAgreement = false;

  void dispose() {
    arrangementRef.dispose();
    institution.dispose();
    factory.dispose();
    limit.dispose();
    currency.dispose();
    advancePercent.dispose();
  }
}

/// One row of the Cost and conditions table.
class _CostConditionRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientFacilityCost? loaded;

  final arrangementRef = TextEditingController();
  final interestRate = TextEditingController();
  final fee = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final feeBasis = TextEditingController();
  final advanceTiming = TextEditingController();
  final conditions = TextEditingController();

  DateTime? validFrom;
  DateTime? validUntil;

  void dispose() {
    arrangementRef.dispose();
    interestRate.dispose();
    fee.dispose();
    currency.dispose();
    feeBasis.dispose();
    advanceTiming.dispose();
    conditions.dispose();
  }
}

/// One row of the Credit Rating table.
class _CreditRatingRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientCreditRating? loaded;

  final rating = TextEditingController();
  final source = TextEditingController();
  final factory = TextEditingController();
  final verifiedBy = TextEditingController();

  DateTime? reportDate;
  DateTime? reviewDate;

  String reportUrl = '';
  String? reportFileName;
  bool uploadingReport = false;

  void dispose() {
    rating.dispose();
    source.dispose();
    factory.dispose();
    verifiedBy.dispose();
  }
}

/// One row of the Exposure table. Current exposure and Headroom are
/// system-generated (from the payer's open POs), so they have no fields
/// here.
class _ExposureRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientExposure? loaded;

  final factory = TextEditingController();
  final exposureCap = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final approvalReference = TextEditingController();
  DateTime? reviewDate;

  void dispose() {
    factory.dispose();
    exposureCap.dispose();
    currency.dispose();
    approvalReference.dispose();
  }
}

/// One row of the Policy table.
class _PolicyRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientInsurancePolicy? loaded;

  final policyRef = TextEditingController();
  final insurer = TextEditingController();
  final insuredFactory = TextEditingController();
  final limitType = TextEditingController();
  final buyerLimit = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final coverPercent = TextEditingController();

  String policyUrl = '';
  String? policyFileName;
  bool uploadingPolicy = false;

  void dispose() {
    policyRef.dispose();
    insurer.dispose();
    insuredFactory.dispose();
    limitType.dispose();
    buyerLimit.dispose();
    currency.dispose();
    coverPercent.dispose();
  }
}

/// One row of the Dates and cover table. Used cover and Available cover are
/// system-generated, so they have no fields here.
class _DatesCoverRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientInsuranceCover? loaded;

  final deductible = TextEditingController();
  final eligibility = TextEditingController();
  final reportingClaimDue = TextEditingController();

  DateTime? startDate;
  DateTime? expiryDate;

  void dispose() {
    deductible.dispose();
    eligibility.dispose();
    reportingClaimDue.dispose();
  }
}

/// One row of the Insurance charges table.
class _InsuranceChargeRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientInsuranceCharge? loaded;

  final chargeType = TextEditingController();
  final rate = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final chargeBasis = TextEditingController();
  final borneBy = TextEditingController();
  final factorySharePercent = TextEditingController();
  final allocationRule = TextEditingController();

  void dispose() {
    chargeType.dispose();
    rate.dispose();
    currency.dispose();
    chargeBasis.dispose();
    borneBy.dispose();
    factorySharePercent.dispose();
    allocationRule.dispose();
  }
}

/// One row of the Buyer bank information table.
class _BankRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientBankInfo? loaded;

  final bankName = TextEditingController();
  final branchName = TextEditingController();
  final accountHolderName = TextEditingController();
  final accountNumber = TextEditingController();
  final swiftCode = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');

  void dispose() {
    bankName.dispose();
    branchName.dispose();
    accountHolderName.dispose();
    accountNumber.dispose();
    swiftCode.dispose();
    currency.dispose();
  }
}

/// One row of the Certificates required table.
class _CertificateRequiredRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientCertificateRequirement? loaded;

  final requirement = TextEditingController();
  final requiredCondition = TextEditingController();
  final brand = TextEditingController();
  final specialRules = TextEditingController();

  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    requirement.dispose();
    requiredCondition.dispose();
    brand.dispose();
    specialRules.dispose();
  }
}

/// One row of the Client-approved factories table.
class _ApprovedFactoryRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientApprovedFactory? loaded;

  final factory = TextEditingController();
  final brand = TextEditingController();
  final approvedScope = TextEditingController();
  final restrictions = TextEditingController();

  DateTime? approvalDate;
  DateTime? expiryReview;

  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    factory.dispose();
    brand.dispose();
    approvedScope.dispose();
    restrictions.dispose();
  }
}

/// One row of the Audits table. Open CAP and Overdue CAP are
/// system-generated, so they have no fields here.
class _AuditRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientAuditCompliance? loaded;

  final factory = TextEditingController();
  final brand = TextEditingController();
  final auditName = TextEditingController();
  final clientRating = TextEditingController();
  final annualCost = TextEditingController();

  DateTime? auditDate;
  DateTime? expiryDate;

  String reportUrl = '';
  String? reportFileName;
  bool uploadingReport = false;

  void dispose() {
    factory.dispose();
    brand.dispose();
    auditName.dispose();
    clientRating.dispose();
    annualCost.dispose();
  }
}

/// One row of the Sampling requirements table. Position is the row's place
/// in the list, so it has no field of its own.
class _SamplingRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientSamplingRequirement? loaded;

  final sampleStage = TextEditingController();
  final brand = TextEditingController();
  final qty = TextEditingController();
  final uom = TextEditingController();
  final prerequisite1 = TextEditingController();
  final prerequisite2 = TextEditingController();

  bool colorWise = false;
  bool neededBeforeBulk = false;

  void dispose() {
    sampleStage.dispose();
    brand.dispose();
    qty.dispose();
    uom.dispose();
    prerequisite1.dispose();
    prerequisite2.dispose();
  }
}

/// One row of the Testing requirements table.
class _TestingRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientTestingRequirement? loaded;

  final category = TextEditingController();
  final specimen = TextEditingController();
  final brand = TextEditingController();
  final acceptanceCriteria = TextEditingController();
  final stageFrequency = TextEditingController();
  final lab = TextEditingController();
  final instructions = TextEditingController();

  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    category.dispose();
    specimen.dispose();
    brand.dispose();
    acceptanceCriteria.dispose();
    stageFrequency.dispose();
    lab.dispose();
    instructions.dispose();
  }
}

/// One row of the Quality assessment table. Intel rating is
/// system-generated, so it has no field here.
class _QualityRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientQualityAssessment? loaded;

  final brand = TextEditingController();
  final aqlLevel = TextEditingController();
  final initialRating = TextEditingController();
  final assessmentReason = TextEditingController();
  final assessedBy = TextEditingController();

  DateTime? assessmentDate;

  void dispose() {
    brand.dispose();
    aqlLevel.dispose();
    initialRating.dispose();
    assessmentReason.dispose();
    assessedBy.dispose();
  }
}

/// One row of the Inspection arrangement table.
class _InspectionRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientInspectionArrangement? loaded;

  final brand = TextEditingController();
  final conductedBy = TextEditingController();
  final agency = TextEditingController();
  final costBorneBy = TextEditingController();
  final factorySharePercent = TextEditingController();

  String manualUrl = '';
  String? manualFileName;
  bool uploadingManual = false;

  void dispose() {
    brand.dispose();
    conductedBy.dispose();
    agency.dispose();
    costBorneBy.dispose();
    factorySharePercent.dispose();
  }
}

/// One row of the Nominated items table. Cost / unit, Approve by, Approve
/// Date and verification status are system-controlled, so they have no
/// fields here.
class _NominatedItemRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientNominatedItem? loaded;

  final item = TextEditingController();

  /// The nominated supplier's name, shown; [supplierId] is what is saved.
  final supplier = TextEditingController();
  int? supplierId;
  final brand = TextEditingController();
  // New rows start on USD, as in the design.
  final currency = TextEditingController(text: 'USD');
  final costPerUnit = TextEditingController();

  DateTime? validity;

  String evidenceUrl = '';
  String? evidenceFileName;
  bool uploadingEvidence = false;

  void dispose() {
    item.dispose();
    supplier.dispose();
    brand.dispose();
    currency.dispose();
    costPerUnit.dispose();
  }
}

/// One row of the Size list table.
class _SizeListRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientSizeList? loaded;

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

/// One row of the Materials list table. Certificate name and Test
/// requirement name hold several picks, stored comma-joined.
class _MaterialListRow {
  /// The saved row this one edits (null for a new row): keeps its id and
  /// the fields the form doesn't show.
  ClientMaterial? loaded;

  final department = TextEditingController();
  final itemCategory = TextEditingController();
  final subCategory = TextEditingController();
  final itemName = TextEditingController();
  final certificateName = TextEditingController();
  final testRequirementName = TextEditingController();

  void dispose() {
    department.dispose();
    itemCategory.dispose();
    subCategory.dispose();
    itemName.dispose();
    certificateName.dispose();
    testRequirementName.dispose();
  }
}
