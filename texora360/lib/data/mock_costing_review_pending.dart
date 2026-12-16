import '../models/costing_review_row_model.dart';

const _csNumbers = [
  'G26-085', 'G26-087', 'G26-090', 'G26-091', 'G26-092',
  'G26-093', 'G26-094', 'G26-095', 'G26-096', 'G26-097',
  'G26-098', 'G26-099', 'G26-100', 'G26-101', 'G26-102',
  'G26-103', 'G26-104', 'G26-105', 'G26-106', 'G26-107',
];

const _buyers = [
  'RedTape', 'BlueSky', 'GreenLeaf', 'SilverLine', 'AquaGlow',
  'BrightStar', 'DarkMatter', 'Sunbeam', 'CloudNine', 'Moonlight',
  'OceanWave', 'FireFly', 'RiverStone', 'StoneGate', 'WindChime',
  'ThunderBolt', 'CrystalClear', 'StarLight', 'NightShade', 'DreamWeaver',
];

const _qty = [
  3000, 2500, 4200, 3700, 1800, 3900, 2300, 3100, 4500, 3600,
  2000, 3800, 2600, 4000, 3400, 2700, 1900, 3300, 4100, 3500,
];

const _merchants = [
  'Joybordhan', 'Suman Das', 'Priya Sharma', 'Rajesh Kumar', 'Meera Joshi',
  'Deepak Singh', 'Tanvi Mehta', 'Nikhil Agarwal', 'Sanjay Verma', 'Riya Kapoor',
  'Karan Singh', 'Siddharth Iyer', 'Anjali Verma', 'Vikram Rao', 'Neha Choudhury',
  'Rohit Nair', 'Aditi Singh', 'Vani Sharma', 'Arjun Patel', 'Pooja Yadav',
];

const _smv = [
  16.4, 14.8, 15.2, 12.3, 18.0, 13.7, 19.4, 20.1, 15.9, 17.3,
  16.0, 14.5, 15.1, 13.8, 20.3, 18.1, 16.7, 19.2, 15.6, 12.9,
];

const _m = CostingSmvSource.manual;
const _s = CostingSmvSource.system;
const _source = [
  _m, _s, _m, _s, _m, _s, _m, _m, _s, _m,
  _s, _m, _m, _s, _m, _m, _m, _s, _m, _s,
];

const _due = [
  '02 Days', '03 Days', '01 Day', '05 Days', '02 Days',
  '04 Days', '01 Day', '03 Days', '02 Days', '04 Days',
  '01 Day', '03 Days', '02 Days', '01 Day', '03 Days',
  '04 Days', '02 Days', '03 Days', '01 Day', '02 Days',
];

const _short = CostingCmCheck.cmShort;
const _ok = CostingCmCheck.ok;
const _chk = CostingCmCheck.check;
const _cm = [
  _short, _ok, _chk, _short, _ok, _short, _ok, _chk, _short, _ok,
  _short, _chk, _ok, _chk, _short, _ok, _chk, _short, _ok, _short,
];

/// 100 rows = 5 pages of 20. Page 1 matches the Figma design.
final List<CostingReviewRow> mockCostingReviewPending = List.generate(100, (i) {
  final b = i % 20;
  return CostingReviewRow(
    sl: i + 1,
    csNumber: i < 20 ? _csNumbers[i] : 'G26-${108 + i - 20}',
    buyer: _buyers[b],
    style: 'AFG-LW CK${86 + i}',
    orderQty: _qty[b],
    factory: 'GEAL',
    merchant: _merchants[b],
    smvInCosting: _smv[b],
    smvSource: _source[b],
    submitted: '${(6 + b).toString().padLeft(2, '0')} Nov 2026',
    dueDay: _due[b],
    cmCheck: _cm[b],
  );
});


/// Same rows as the pending list, but every CM check is OK.
final List<CostingReviewRow> mockCostingReviewApproved = [
  for (final r in mockCostingReviewPending)
    CostingReviewRow(
      sl: r.sl,
      csNumber: r.csNumber,
      buyer: r.buyer,
      style: r.style,
      orderQty: r.orderQty,
      factory: r.factory,
      merchant: r.merchant,
      smvInCosting: r.smvInCosting,
      smvSource: r.smvSource,
      submitted: r.submitted,
      dueDay: r.dueDay,
      cmCheck: CostingCmCheck.ok,
    ),
];


/// Re-submitted list: same rows as the Figma pending list.
final List<CostingReviewRow> mockCostingReviewResubmitted =
    mockCostingReviewPending;