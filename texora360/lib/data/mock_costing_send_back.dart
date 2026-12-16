import '../models/costing_review_row_model.dart';
import '../models/costing_send_back_row_model.dart';

const _buyers = [
  'American Eagle', 'Hollister', 'Abercrombie', 'Old Navy', 'Uniqlo',
  'Zara', 'Forever 21', 'Mango', 'Pull & Bear', 'Bershka',
  'Gap', 'Express', 'Tommy Hilfiger', "Levi's", 'Reebok',
  'Nike', 'Adidas', 'Puma', 'Asics', 'New Balance',
];

const _qty = [
  3000, 2500, 4000, 1800, 3200, 5500, 2400, 3600, 2900, 4700,
  3300, 5900, 2300, 4100, 3900, 6000, 2800, 3400, 3700, 5100,
];

const _merchants = [
  'Joybordhan', 'Rohit Sharma', 'Ananya Singh', 'Sunil Patel', 'Nisha Verma',
  'Rajesh Kumar', 'Priya Desai', 'Karan Singh', 'Suresh Babu', 'Anjali Mehta',
  'Deepak Sharma', 'Vikram Reddy', 'Arjun Patel', 'Neha Joshi', 'Sanjay Kumar',
  'Ravi Singh', 'Smita Rao', 'Laxmi Patel', 'Kriti Sharma', 'Vijay Kumar',
];

const _smv = [
  16.4, 15.2, 18.6, 12.3, 14.5, 17.8, 19.0, 13.5, 16.0, 12.9,
  14.2, 19.5, 15.7, 13.4, 18.2, 14.9, 16.5, 19.4, 11.8, 15.0,
];

const _m = CostingSmvSource.manual;
const _s = CostingSmvSource.system;
const _source = [
  _m, _s, _m, _m, _s, _m, _s, _m, _m, _m,
  _s, _m, _m, _m, _s, _m, _m, _s, _m, _m,
];

/// '-' = no reason.
const _reasons = [
  'Contrary to popular belief, Lorem Ipsum is not simply random text. It has roots in a piece of classical Latin literature.',
  'The standard chunk of Lorem Ipsum used since the 1500s is reproduced below for those interested.',
  '-',
  'It is a paradox that the more we learn about technology, the more we realise how little we know.',
  'A lot of people think that Lorem Ipsum is just a placeholder, but it has a long and interesting history.',
  '-',
  'Contrary to popular belief, not all text is meaningless, and some placeholder text is carefully chosen.',
  "Lorem Ipsum has been the industry's standard dummy text ever since the 1500s, when an unknown printer took a galley of type.",
  'It has survived not only five centuries, but also the leap into electronic typesetting.',
  '-',
  'Many desktop publishing packages and web page editors now use Lorem Ipsum as their default model text.',
  'There are many variations of passages of Lorem Ipsum available, but the majority have suffered alteration.',
  'If you are going to use a passage of Lorem Ipsum, you need to be sure there is nothing embarrassing hidden.',
  '-',
  'The generated Lorem Ipsum is therefore always free from repetition, injected humour, or non-characteristic words.',
  'You can use Lorem Ipsum in your projects to fill space until the final content is ready.',
  '-',
  'Utilizing Lorem Ipsum allows for the presentation of layouts without the distraction of readable content.',
  '-',
  'Incorporating Lorem Ipsum into your layouts helps focus attention on design rather than on the words.',
];

String _day(int d) => '${d.toString().padLeft(2, '0')} Nov 2026';

/// 100 rows = 5 pages of 20. Page 1 matches the Figma design.
final List<CostingSendBackRow> mockCostingSendBack = List.generate(100, (i) {
  final b = i % 20;
  return CostingSendBackRow(
    sl: i + 1,
    csNumber: 'G26-${(85 + i).toString().padLeft(3, '0')}',
    buyer: _buyers[b],
    style: 'AFG-LW CK${86 + i}',
    orderQty: _qty[b],
    factory: 'GEAL',
    merchant: _merchants[b],
    smvInCosting: _smv[b],
    smvSource: _source[b],
    submitted: _day(6 + b),
    sendBackDate: _day(8 + b),
    reason: _reasons[b],
  );
});