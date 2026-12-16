import '../models/fabric_short_info_model.dart';

/// Dummy fabric spec for the Active Bid details page, until backend2 sends
/// the real one. Remove with the fallback in `ActiveBidPage`.
const mockFabricShortInfo = FabricShortInfo(
  fabricType: 'Denim Types',
  fabricSubType: 'Rigid Denim',
  composition: 'Polyester',
  warpYarnCount: '40S',
  weftYarnCount: '40S',
  epi: '120',
  ppi: '80',
  cuttableWidth: '58"',
  shrinkageLength: '3%',
  shrinkageWidth: '5%',
  finishType: 'Mechanical',
  dyeType: 'Fiber Dye',
  gsmBefore: '170',
  gsmAfter: '180',
  colorCount: 10,
);
