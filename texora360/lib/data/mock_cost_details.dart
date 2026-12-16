import 'package:texora360/widgets/item_detail_comments_widget.dart';

import '../models/cost_details_model.dart';
import '../widgets/costing_activity_widget.dart';

/// Mock content for the Cost Details screen (CS number G26-585), mirroring
/// the provided mockup.

const Map<String, List<String>> mockBuyerDetails = {
  'Buyer': ['Redtape'],
  'Brand': ['RTS'],
  'Label': ['RTD-D'],
  'Department': ['Mens'],
  'Season': ['AW -26'],
};

const Map<String, List<String>> mockProductDetails = {
  'Style': ['RFS6383'],
  'Quantity & Pack': ['15400', 'Single'],
  'No. of Color': ['09'],
  'Line (Budget)': ['1'],
  'Sales Contract Number': ['122494641'],
};

// Current FOB price followed by the two struck-through prior prices.
const List<String> mockFobPrices = ['\$ 4.60', '\$4.20', '\$3.60'];

const List<OperationalBreakdownRow> mockOperationalBreakdown = [
  OperationalBreakdownRow(
    usnCode: 'F591-ERYYT6',
    productCategory: 'T-Shirts',
    productType: 'Woven',
    itemName: 'Long Sleeve Shirt',
    smv: '18.00',
    mcPerLine: '48',
    efficiency: '5%',
    requiredDay: '0.92',
    avgProductionPerLine: '1123 pcs',
    epm: '\$0.09',
    cm: '\$2 (23%)',
    revenuePerMc: '\$41.42',
  ),
];

const List<LineItemStat> mockLineItemStats = [
  LineItemStat('Single Unit Price', '\$2.04', emphasis: StatEmphasis.unitPrice),
  LineItemStat('Avg Mat Price', '\$1.20', emphasis: StatEmphasis.avgPrice),
  LineItemStat('Total Qty', '26172', emphasis: StatEmphasis.quantity),
  LineItemStat('Total Cost', '\$26172.78', emphasis: StatEmphasis.totalCost),
  LineItemStat('Cost', '44%', emphasis: StatEmphasis.good),
  LineItemStat('P&L', '\$0.10', emphasis: StatEmphasis.highlight),
];

const List<LineItemStat> mockSupplementaryStats = [
  LineItemStat('Single Unit Price', '\$2.04', emphasis: StatEmphasis.unitPrice),
  LineItemStat('Avg Mat Price', '\$1.20', emphasis: StatEmphasis.avgPrice),
  LineItemStat('Total Qty', '26172', emphasis: StatEmphasis.quantity),
  LineItemStat('Total Cost', '\$26172.78', emphasis: StatEmphasis.totalCost),
  LineItemStat('Cost', '44%', emphasis: StatEmphasis.good),
];
const List<CostLineItemRow> mockFabricItems = [
  CostLineItemRow(
    usnCode: 'F591-ERYYT6',
    itemName: 'Non Iron Plain Weave Fabrics',
    source: 'Nominated',
    wastage: '1%',
    quantity: '1109y',
    price: '\$0.00',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
];

const List<CostLineItemRow> mockStitchingTrims = [
  CostLineItemRow(
    usnCode: 'F591-ERYYT6',
    itemName: 'Non Iron Plain Weave Fabrics',
    source: 'Nominated',
    wastage: '3%',
    quantity: '5000 pcs',
    price: '\$0.003',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'G795-HTJLD9',
    itemName: 'Cotton Blend Twill Fabrics',
    source: 'Non-nominated',
    wastage: '4%',
    quantity: '3000 pcs',
    price: '\$0.005',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'H842-MNQRE1',
    itemName: 'Silk Satin Fabrics',
    source: 'Non-nominated',
    wastage: '5%',
    quantity: '2000 pcs',
    price: '\$0.012',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'J102-PLKXQ3',
    itemName: 'Linen Blend Fabrics',
    source: 'Nominated',
    wastage: '2%',
    quantity: '4000 pcs',
    price: '\$0.007',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
];

const List<CostLineItemRow> mockFinishingTrims = [
  CostLineItemRow(
    usnCode: 'F591-ERYYT6',
    itemName: 'Non Iron Plain Weave Fabrics',
    source: 'Nominated',
    wastage: '1%',
    quantity: '1109y',
    price: '\$0.0000',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'F592-ERYYT7',
    itemName: 'Cotton Blend Twill',
    source: 'Non-Nominated',
    wastage: '3%',
    quantity: '1109y',
    price: '\$2.5000',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'F593-ERYYT8',
    itemName: 'Linen Smooth Finish',
    source: 'Nominated',
    wastage: '2%',
    quantity: '1109y',
    price: '\$1.7500',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'F594-ERYYT9',
    itemName: 'Silk Satin Blend',
    source: 'Nominated',
    wastage: '4%',
    quantity: '1109y',
    price: '\$5.0000',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'F595-ERYYT0',
    itemName: 'Polyester Microfiber',
    source: 'Non-Nominated',
    wastage: '2.5%',
    quantity: '1109y',
    price: '\$3.7500',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
  CostLineItemRow(
    usnCode: 'F596-ERYYT1',
    itemName: 'Rayon Soft Touch',
    source: 'Nominated',
    wastage: '3.5%',
    quantity: '1109y',
    price: '\$4.2000',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
];

const List<CostLineItemRow> mockValueAdditionItems = [
  CostLineItemRow(
    usnCode: 'F591-ERYYT6',
    itemName: 'Non Iron Plain Weave Fabrics',
    source: 'Nominated',
    wastage: '1%',
    quantity: '1109y',
    price: '\$0.0000',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
];

const List<CostLineItemRow> mockOtherChargeItems = [
  CostLineItemRow(
    usnCode: 'F591-ERYYT6',
    itemName: 'Non Iron Plain Weave Fabrics',
    source: 'Nominated',
    wastage: '3%',
    quantity: '5000 pcs',
    price: '\$0.003',
    value: '\$0.00',
    plValue: '\$0.10',
  ),
];

const List<SupplementaryItemRow> mockSupplementaryItems = [
  SupplementaryItemRow(
    usnCode: 'F591-ERYYT6',
    itemName: 'Non Iron Plain Weave Fabrics',
    source: 'Nominated',
    reason: 'Over Consumption',
    quantity: '5000 pcs',
    price: '\$0.003',
    value: '\$0.00',
  ),
  SupplementaryItemRow(
    usnCode: 'G795-HTJLD9',
    itemName: 'Cotton Blend Twill Fabrics',
    source: 'Non-nominated',
    reason: 'Material price increase',
    quantity: '3000 pcs',
    price: '\$0.005',
    value: '\$0.00',
  ),
  SupplementaryItemRow(
    usnCode: 'H842-MNQRE1',
    itemName: 'Silk Satin Fabrics',
    source: 'Non-nominated',
    reason: 'Factory Lost Item',
    quantity: '2000 pcs',
    price: '\$0.012',
    value: '\$0.00',
  ),
  SupplementaryItemRow(
    usnCode: 'J102-PLKXQ3',
    itemName: 'Linen Blend Fabrics',
    source: 'Nominated',
    reason: 'Over Consumption',
    quantity: '4000 pcs',
    price: '\$0.007',
    value: '\$0.00',
  ),
];

// The mockup shows Upcharge with the exact same sample rows as Supplementary.
const List<SupplementaryItemRow> mockUpchargeItems = mockSupplementaryItems;

const List<PhaseStatRow> _phase1Rows = [
  PhaseStatRow('Total Order Value', '\$2854.40'),
  PhaseStatRow('COGS', '\$854.40'),
  PhaseStatRow('Commercial & Interest', '\$1,250.75'),
  PhaseStatRow('Buying Commission', '\$320.50'),
  PhaseStatRow('CM', '\$150.00'),
  PhaseStatRow('Per Pcs CM', '\$500.00'),
  PhaseStatRow('MC Earning/Day', '\$30.90', isAlert: true),
  PhaseStatRow('MC Earning/Month', '\$803.04', isAlert: true),
  PhaseStatRow('Planned Line', '1'),
  PhaseStatRow('Planned Machine', '48'),
];

List<PhaseStatRow> _onTargetPhaseRows({
  required String totalLabel,
  required String lineLabel,
  required String machineLabel,
}) => [
  PhaseStatRow(totalLabel, '\$2854.40'),
  const PhaseStatRow('COGS', '\$854.40'),
  const PhaseStatRow('Commercial & Interest', '\$1,250.75'),
  const PhaseStatRow('Buying Commission', '\$320.50'),
  const PhaseStatRow('CM', '\$150.00'),
  const PhaseStatRow('Per Pcs CM', '\$500.00'),
  const PhaseStatRow('MC Earning/Day', '\$75.90'),
  const PhaseStatRow('MC Earning/Month', '\$1,973.4'),
  PhaseStatRow(lineLabel, '1'),
  PhaseStatRow(machineLabel, '48'),
];

final List<PhaseComparison> mockPhaseComparisons = [
  const PhaseComparison(title: 'Phase 1', rows: _phase1Rows),
  PhaseComparison(
    title: 'Phase 2',
    rows: _onTargetPhaseRows(
      totalLabel: 'Total Order Value',
      lineLabel: 'Actual Line',
      machineLabel: 'Actual Machine',
    ),
  ),
  PhaseComparison(
    title: 'Phase 3',
    rows: _onTargetPhaseRows(
      totalLabel: 'Total Shipment value',
      lineLabel: 'Actual Line',
      machineLabel: 'Actual Machine',
    ),
  ),
  PhaseComparison(
    title: 'Phase 4',
    rows: _onTargetPhaseRows(
      totalLabel: 'Total Bank Realized Value',
      lineLabel: 'Actual Line',
      machineLabel: 'Actual Machine',
    ),
  ),
];

const List<CostingActivityStep> mockCostingActivitySteps = [
  CostingActivityStep(
    iconAsset: 'assets/icons/created.png',
    label: 'Created By',
    name: 'Joybordhan',
    timestamp: '15 Oct 2026, 03:38 PM',
  ),
  CostingActivityStep(
    iconAsset: 'assets/icons/submitted.png',
    label: 'Submitted By',
    name: 'Taslima Shila',
    timestamp: '15 Oct 2026, 03:38 PM',
  ),
  CostingActivityStep(
    iconAsset: 'assets/icons/bom.png',
    label: 'BOM & Feasibility Verified By',
    name: 'Sabbir Munshi',
    timestamp: '15 Oct 2026, 03:38 PM',
  ),
  CostingActivityStep(
    iconAsset: 'assets/icons/audited.png',
    label: 'Audited By',
    name: 'Hasan Mahmud',
    timestamp: '15 Oct 2026, 03:38 PM',
  ),
  CostingActivityStep(
    iconAsset: 'assets/icons/approved.png',
    label: 'Approved By',
    name: 'Abul Masud',
    timestamp: '15 Oct 2026, 03:38 PM',
  ),
];

// --- "Add <section>" popup dropdown options ---------------------------
// Placeholder option lists for the AddRowField.dropdown fields used by
// CostDetailsPage's "Add Operational Breakdown" / "Add Fabric" / etc.
// popups (opened from each CollapsibleCard's leading `+`).

const List<String> mockUSNOptions = [
  'F591-ERYYT6',
  'G795-HTJLD9',
  'H842-MNQRE1',
  'J102-PLKXQ3',
];

const List<String> mockDepartmentOptions = [
  "Men's",
  "Women's",
  'Kids',
  'Unisex',
];
const List<String> mockProductTypeOptions = ['Woven', 'Knit', 'Sweater'];
const List<String> mockItemNameOptions = [
  'Long Sleeve Shirt',
  'Short Sleeve Shirt',
  'Trouser',
  'Jacket',
];

const List<String> mockFabricCategoryOptions = ['Woven', 'Knit', 'Non-woven'];
const List<String> mockFabricTypeOptions = ['Twill', 'Plain', 'Rib', 'Fleece'];
const List<String> mockDyeTypeOptions = ['Reactive', 'Pigment', 'Disperse'];

const List<String> mockTrimCategoryOptions = [
  'Sewing Thread',
  'Button',
  'Zipper',
  'Label',
];
const List<String> mockTrimTypeOptions = [
  'Woven Label',
  'Printed Label',
  'Care Label',
];
const List<String> mockConstructionOptions = ['Plain', 'Twill', 'Satin'];

const List<String> mockUnitOfMeasureOptions = [
  'PCS',
  'MTR',
  'YDS',
  'KG',
  'DZN',
];
const List<String> mockDevelopSupplierOptions = [
  'Supplier A',
  'Supplier B',
  'Supplier C',
];
const List<String> mockSourceOptions = ['Nominated', 'Non-Nominated', 'TBA'];

const List<FabricDetailSection> mockFabricDetailSections = [
  FabricDetailSection(
    title: 'Product Information:',
    fields: [
      FabricDetailField('Category:', 'Fabrics'),
      FabricDetailField('Type:', 'Denim Types | Rigid Denim'),
      FabricDetailField('Fabric Name:', 'Non Iron Plain Weave Fabrics'),
      FabricDetailField('Compositions:', 'polyester'),
      FabricDetailField('Finish Type:', 'Mechanical'),
      FabricDetailField('Source:', 'Notimated', link: true),
      FabricDetailField('Develop Supplier:', 'Zara'),
      FabricDetailField('Cuttable Width (Inch):', '58"'),
      FabricDetailField('GSM:', 'B 170 | A 180'),
      FabricDetailField('Count Warp:', 'WARP: 60S | WEFT: 40S'),
      FabricDetailField('Fabric Construction:', 'EPI: 120 | PPI: 80'),
      FabricDetailField('Shrinkage:', 'Length: 75 cm | Width: 40 cm'),
      FabricDetailField('UM:', 'Yard'),
      FabricDetailField('Yarn Count:', 'WARP: 40S | WEFT: 40S'),
      FabricDetailField('Count Weft:', '60'),
      FabricDetailField('Dye Type:', 'Fiber Dye'),
    ],
  ),
  FabricDetailSection(
    title: 'Consumption Information:',
    fields: [
      FabricDetailField('Costed (Wastage):', '1.5000y', highlight: true),
      FabricDetailField('Approved:', '1.5000y', highlight: true),
      FabricDetailField('Actual:', '1.5000y'),
    ],
  ),
  FabricDetailSection(
    title: 'Details:',
    fields: [
      FabricDetailField('Budget:', '\$1.2'),
      FabricDetailField('Costed Unit Price:', '\$1.2'),
      FabricDetailField('Approved:', '\$0.2', highlight: true),
      FabricDetailField('PI:', '\$1.5'),
    ],
  ),
  FabricDetailSection(
    title: 'Quantity & Requirement Details:',
    fields: [
      FabricDetailField('Costed Qty:', '12000 Yrd'),
      FabricDetailField('Required Qty:', '12000 Yrd'),
      FabricDetailField('PI Qty:', '15000 Yrd', badge: '3000'),
      FabricDetailField('Supplementary Qty:', '12000 Yrd'),
      FabricDetailField('Received Qty:', '12000 Yrd'),
      FabricDetailField('Utilised Qty:', '10000 Yrd', badge: '3000'),
      FabricDetailField('LC Acceptance:', '12000 Yrd'),
      FabricDetailField('Stock Qty:', '2000 Yrd', badge: '3000'),
    ],
  ),
  FabricDetailSection(
    title: 'Summary:',
    fields: [
      FabricDetailField('Budget:', '\$12000'),
      FabricDetailField('Costed Amount:', '\$12000'),
      FabricDetailField('PI:', '\$12000'),
      FabricDetailField('LC:', '\$12000'),
      FabricDetailField('LC Acceptance:', '\$12000'),
      FabricDetailField('P&L:', '\$12000'),
    ],
  ),
];

const List<UsnActivityStep> mockFabricActivitySteps = [
  UsnActivityStep(
    iconAsset: 'assets/icons/created.png',
    label: 'Created Date',
    date: '15 Oct 2026, 03:38 PM',
  ),
  UsnActivityStep(
    iconAsset: 'assets/icons/submitted.png',
    label: 'Consumption Date',
    date: '15 Oct 2026, 03:38 PM',
  ),
  UsnActivityStep(
    iconAsset: 'assets/icons/audited.png',
    label: 'Price Approval Date',
    date: '15 Oct 2026, 03:38 PM',
  ),
  UsnActivityStep(
    iconAsset: 'assets/icons/approved.png',
    label: 'Booking Released Date',
    date: '15 Oct 2026, 03:38 PM',
  ),
];

const List<SupplyChainRow> mockFabricSupplyChainRows = [
  SupplyChainRow(
    date: 'Oct 1',
    piFlag: '🇺🇸',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250857',
    poQty: '\$5,400',
    poValue: '\$32',
    lcNumber: 'LC250857',
    lcValue: '\$32',
    hasView: true,
    challanLabel: 'VIEW#1',
    acceptanceNumber: 'ACC250855',
    acceptanceQty: '400',
    acceptanceValue: '1146',
    paymentAuthorize: 'AU250855',
    paymentTxn: 'TXN250855',
    flagGreen: true,
  ),
  SupplyChainRow(
    date: 'Oct 2',
    piFlag: '🇨🇳',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250857',
    poQty: '\$5,400',
    poValue: '\$32',
    lcNumber: 'LC250857',
    lcValue: '\$32',
    hasView: true,
    challanLabel: 'VIEW#1',
    acceptanceNumber: 'ACC250855',
    acceptanceQty: '400',
    acceptanceValue: '1146',
    paymentAuthorize: 'AU250855',
    paymentTxn: 'TXN250855',
    flagGreen: false,
  ),
  SupplyChainRow(
    date: 'Oct 3',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250858',
    poQty: '\$4,800',
    poValue: '\$28',
    lcNumber: 'LC250858',
    lcValue: '\$28',
    hasView: true,
    challanLabel: 'VIEW#2',
    acceptanceNumber: 'ACC250856',
    acceptanceQty: '500',
    acceptanceValue: '1250',
    paymentAuthorize: 'AU250856',
    paymentTxn: 'TXN250856',
  ),
  SupplyChainRow(
    date: 'Oct 4',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250858',
    poQty: '\$4,800',
    poValue: '\$28',
    lcNumber: 'LC250858',
    lcValue: '\$28',
    hasView: true,
    challanLabel: 'VIEW#2',
    acceptanceNumber: 'ACC250856',
    acceptanceQty: '500',
    acceptanceValue: '1250',
    paymentAuthorize: 'AU250856',
    paymentTxn: 'TXN250856',
  ),
  SupplyChainRow(
    date: 'Oct 5',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250859',
    poQty: '\$6,200',
    poValue: '\$40',
    lcNumber: 'LC250859',
    lcValue: '\$40',
    hasView: true,
    challanLabel: 'VIEW#3',
    acceptanceNumber: 'ACC250857',
    acceptanceQty: '600',
    acceptanceValue: '1350',
    paymentAuthorize: 'AU250857',
    paymentTxn: 'TXN250857',
  ),
  SupplyChainRow(
    date: 'Oct 6',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250859',
    poQty: '\$6,200',
    poValue: '\$40',
    lcNumber: 'LC250859',
    lcValue: '\$40',
    hasView: true,
    challanLabel: 'VIEW#3',
    acceptanceNumber: 'ACC250857',
    acceptanceQty: '600',
    acceptanceValue: '1350',
    paymentAuthorize: 'AU250857',
    paymentTxn: 'TXN250857',
  ),
  SupplyChainRow(
    date: 'Oct 7',
    piNumber: 'JJL250855',
    bookingNumber: 'BNL250855',
    piQty: '45734 y',
    piValue: '\$72000.0',
    poNumber: 'PO250859',
    poQty: '\$6,200',
    poValue: '\$40',
    lcNumber: 'LC250859',
    lcValue: '\$40',
    hasView: true,
    challanLabel: 'VIEW#3',
    acceptanceNumber: 'ACC250858',
    acceptanceQty: '700',
    acceptanceValue: '1450',
    paymentAuthorize: 'AU250858',
    paymentTxn: 'TXN250858',
  ),
];
