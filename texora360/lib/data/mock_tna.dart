import '../models/order_model.dart';
import '../models/tna_row_model.dart';

const List<String> _buyers = [
  'RedTape', 'Nexa', 'Vortex', 'Celestia', 'Aether',
  'Horizon', 'Zenith', 'Fusion', 'Nucleus', 'Quasar',
  'Orion', 'Elysian', 'Stellar', 'Nova', 'Pinnacle',
  'Astral', 'Aura', 'Momentum', 'Catalyst', 'Radiance',
  'Infinity', 'Solstice', 'Exodus', 'Genesis', 'Meridian',
];

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(DateTime d) => '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, ${d.year}';

TnaProgress _cycleStatus(int seed) => TnaProgress(
      percentage: (seed * 37) % 101,
      status: TnaStatus.values[seed % TnaStatus.values.length],
    );

TnaRow _buildRow(int i) {
  final pcd = DateTime(2026, 8, 5).add(Duration(days: i * 45));
  final ship = pcd.add(const Duration(days: 40));

  return TnaRow(
    id: 'T&A-${1035 + i}',
    oan: 'G26-${13 + i}',
    buyer: _buyers[i % _buyers.length],
    style: 'RFS${6322 + i}',
    poNumber: '${5242580 + i}',
    orderQty: '${(15 + i * 10) * 1000}',
    pcdDate: _formatDate(pcd),
    shipDate: _formatDate(ship),
    sample: _cycleStatus(i),
    fabric: _cycleStatus(i + 1),
    stitchingTrim: _cycleStatus(i + 2),
    finishingTrim: _cycleStatus(i),
    fileApprovals: _cycleStatus(i + 1),
    risk: OrderPriority.values[i % OrderPriority.values.length],
  );
}

/// Mock T&A (Time & Action) tracking rows for UI development.
final List<TnaRow> mockTnaRows = List.generate(25, _buildRow);
