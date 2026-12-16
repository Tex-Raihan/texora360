/// One label / value line of the Fabric Short Information card.
typedef FabricInfoRow = ({String label, String value});

/// The fabric spec shown beside the price trend on the Active Bid details
/// page ("Fabric Short Information").
///
class FabricShortInfo {
  const FabricShortInfo({
    this.title = 'Fabric Short Information',
    this.itemRows = const [],
    this.fabricType = '',
    this.fabricSubType = '',
    this.composition = '',
    this.yarnCount = '',
    this.warpYarnCount = '',
    this.weftYarnCount = '',
    this.construction = '',
    this.epi = '',
    this.ppi = '',
    this.cuttableWidth = '',
    this.shrinkageLength = '',
    this.shrinkageWidth = '',
    this.shrinkage = '',
    this.finishType = '',
    this.dyeType = '',
    this.gsmBefore = '',
    this.gsmAfter = '',
    this.gsm = '',
    this.colorCount = 0,
  });

  /// The heading and rows can be supplied directly by the item-status API.
  /// This lets non-fabric categories (hanger, trims, packing, and so on)
  /// show their own specification instead of being forced into fabric labels.
  final String title;
  final List<FabricInfoRow> itemRows;

  final String fabricType;
  final String fabricSubType;
  final String composition;
  final String yarnCount;
  final String warpYarnCount;
  final String weftYarnCount;
  final String construction;
  final String epi;
  final String ppi;
  final String cuttableWidth;
  final String shrinkageLength;
  final String shrinkageWidth;
  final String shrinkage;
  final String finishType;
  final String dyeType;

  /// GSM before / after wash ("B 170 | A 180").
  final String gsmBefore;
  final String gsmAfter;
  final String gsm;
  final int colorCount;

  /// Keys are a guess: align them with the backend when it exists.
  factory FabricShortInfo.fromJson(Map<String, dynamic> json) {
    String s(String key) => json[key]?.toString() ?? '';
    return FabricShortInfo(
      fabricType: s('fabricType'),
      fabricSubType: s('fabricSubType'),
      composition: s('composition'),
      yarnCount: s('yarnCount'),
      warpYarnCount: s('warpYarnCount'),
      weftYarnCount: s('weftYarnCount'),
      construction: s('construction'),
      epi: s('epi'),
      ppi: s('ppi'),
      cuttableWidth: s('cuttableWidth'),
      shrinkageLength: s('shrinkageLength'),
      shrinkageWidth: s('shrinkageWidth'),
      shrinkage: s('shrinkage'),
      finishType: s('finishType'),
      dyeType: s('dyeType'),
      gsmBefore: s('gsmBefore'),
      gsmAfter: s('gsmAfter'),
      gsm: s('gsm'),
      colorCount: json['colorCount'] is num
          ? (json['colorCount'] as num).toInt()
          : 0,
    );
  }

  static String _pair(String a, String b) {
    final parts = [a, b].where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? '–' : parts.join(' | ');
  }

  static String _or(String value) => value.isEmpty ? '–' : value;

  /// The card's lines, in display order.
  List<FabricInfoRow> get rows => itemRows.isNotEmpty ? itemRows : [
    (label: 'Fabric Type:', value: _pair(fabricType, fabricSubType)),
    (label: 'Composition:', value: _or(composition)),
    (
      label: 'Yarn Count:',
      value: yarnCount.isNotEmpty
          ? yarnCount
          : _pair(
              warpYarnCount.isEmpty ? '' : 'WARP: $warpYarnCount',
              weftYarnCount.isEmpty ? '' : 'WEFT: $weftYarnCount',
            ),
    ),
    (
      label: 'Construction:',
      value: construction.isNotEmpty
          ? construction
          : _pair(
              epi.isEmpty ? '' : 'EPI: $epi',
              ppi.isEmpty ? '' : 'PPI: $ppi',
            ),
    ),
    (label: 'Cuttable Width:', value: _or(cuttableWidth)),
    (
      label: 'Shrinkage:',
      value: shrinkage.isNotEmpty
          ? shrinkage
          : _pair(
              shrinkageLength.isEmpty ? '' : 'Length: $shrinkageLength',
              shrinkageWidth.isEmpty ? '' : 'Width: $shrinkageWidth',
            ),
    ),
    (label: 'Finish Type:', value: _or(finishType)),
    (label: 'Dye Type:', value: _or(dyeType)),
    (
      label: 'GSM:',
      value: gsm.isNotEmpty
          ? gsm
          : _pair(
              gsmBefore.isEmpty ? '' : 'B $gsmBefore',
              gsmAfter.isEmpty ? '' : 'A $gsmAfter',
            ),
    ),
    (label: 'No. Color:', value: colorCount == 0 ? '–' : '$colorCount'),
  ];
}
