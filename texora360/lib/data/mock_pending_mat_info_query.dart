/// One attribute cell in the Pending Mat. Info Query material summary card.
class MatInfoSpecItem {
  final String label;
  final String iconAsset;
  final String? value;
  final List<String> tags;

  const MatInfoSpecItem({
    required this.label,
    required this.iconAsset,
    this.value,
    this.tags = const [],
  });
}

/// One sourcing query & merchant answer thread under "Queries with merchant".
class MerchantQueryItem {
  final int number;
  final String title;
  final String askedAt;
  final String fromUser;
  final String fromTeam;
  final String answerTimestamp;
  final String sourcingDescription;
  final bool hasUnreadDot;

  const MerchantQueryItem({
    required this.number,
    required this.title,
    required this.askedAt,
    required this.fromUser,
    required this.fromTeam,
    required this.answerTimestamp,
    required this.sourcingDescription,
    this.hasUnreadDot = true,
  });
}

/// Complete detail payload for [PendingMatInfoQueryPage].
/// Designed so an API repository can return the same model in the future
/// without changing the UI layer.
class PendingMatInfoDetail {
  final String csNumber;
  final String usn;
  final List<MatInfoSpecItem> specs;
  final List<MerchantQueryItem> queries;

  const PendingMatInfoDetail({
    required this.csNumber,
    required this.usn,
    required this.specs,
    required this.queries,
  });
}

/// Mock data provider for [PendingMatInfoQueryPage].
class MockPendingMatInfoQueryData {
  const MockPendingMatInfoQueryData._();

  static PendingMatInfoDetail getByCsNumber(
    String csNumber, {
    String? usn,
  }) {
    final resolvedCs = csNumber.trim().isEmpty ? 'G26-585' : csNumber.trim();
    final resolvedUsn =
        (usn == null || usn.trim().isEmpty) ? 'F591-ERYYT6' : usn.trim();

    return PendingMatInfoDetail(
      csNumber: resolvedCs,
      usn: resolvedUsn,
      specs: _defaultSpecs,
      queries: _defaultQueries,
    );
  }

  static const List<MatInfoSpecItem> _defaultSpecs = [
    MatInfoSpecItem(
      label: 'Quantity',
      iconAsset: 'assets/icons/Quantity.png',
      value: '5,000.00 Mtr',
    ),
    MatInfoSpecItem(
      label: 'Compositions',
      iconAsset: 'assets/icons/Compositions.png',
      value: 'Polyester',
    ),
    MatInfoSpecItem(
      label: 'Count Warp',
      iconAsset: 'assets/icons/Count Warp.png',
      value: 'WARP: 60S, WEFT: 40S',
    ),
    MatInfoSpecItem(
      label: 'Count Weft',
      iconAsset: 'assets/icons/Count Weft.png',
      value: '-',
    ),
    MatInfoSpecItem(
      label: 'Fabric Construction',
      iconAsset: 'assets/icons/Fabric Construction.png',
      value: 'EPI: 120, PPI: 80',
    ),
    MatInfoSpecItem(
      label: 'GSM',
      iconAsset: 'assets/icons/GSM.png',
      value: '-',
    ),
    MatInfoSpecItem(
      label: 'Cuttable Width (Inch)',
      iconAsset: 'assets/icons/Cuttable Width (Inch).png',
      value: '-',
    ),
    MatInfoSpecItem(
      label: 'Dye Type',
      iconAsset: 'assets/icons/Dye Type.png',
      value: '-',
    ),
    MatInfoSpecItem(
      label: 'Finish Type',
      iconAsset: 'assets/icons/Finish Type.png',
      value: '-',
    ),
    MatInfoSpecItem(
      label: 'Shrinkage',
      iconAsset: 'assets/icons/Shrinkage.png',
      value: 'Length: 75 cm, Width: 40 cm',
    ),
    MatInfoSpecItem(
      label: 'Source',
      iconAsset: 'assets/icons/Source.png',
      value: 'Nominated',
    ),
    MatInfoSpecItem(
      label: 'Yarn Count',
      iconAsset: 'assets/icons/Yarn Count.png',
      value: 'WARP: 40S, WEFT: 40S',
    ),
    MatInfoSpecItem(
      label: 'UM',
      iconAsset: 'assets/icons/UM.png',
      value: 'Yard',
    ),
    MatInfoSpecItem(
      label: 'Test Requirement',
      iconAsset: 'assets/icons/Test Requirement.png',
      tags: ['Zipper', 'Trims', 'Fabric'],
    ),
    MatInfoSpecItem(
      label: 'Certificate Requirement',
      iconAsset: 'assets/icons/Certificate Requirement.png',
      tags: ['OEKO-TEX', 'ISO 9001', 'BSCI', 'SEDX'],
    ),
  ];

  static const List<MerchantQueryItem> _defaultQueries = [
    MerchantQueryItem(
      number: 1,
      title: 'Cuttable Width (Inch)',
      askedAt: '11/01/2026 , 12:22 PM',
      fromUser: 'Joybordhan Sarkar',
      fromTeam: 'Sourcing Team',
      answerTimestamp: '11/01/2026 , 12:22 AM',
      sourcingDescription:
          'Contrary to popular belief, Lorem Ipsum is not simply random text. '
          'It has roots in a piece of classical Latin literature from 45 BC, '
          'making it over 2000 years',
    ),
    MerchantQueryItem(
      number: 2,
      title: 'Cuttable Height (Inch)',
      askedAt: '11/02/2026 , 1:15 PM',
      fromUser: 'Joybordhan Sarkar',
      fromTeam: 'Sourcing Team',
      answerTimestamp: '11/02/2026 , 1:15 PM',
      sourcingDescription:
          'Please confirm the cuttable height tolerance for this fabric batch '
          'before final booking.',
    ),
    MerchantQueryItem(
      number: 3,
      title: 'Material Type',
      askedAt: '11/03/2026 , 2:45 PM',
      fromUser: 'Joybordhan Sarkar',
      fromTeam: 'Sourcing Team',
      answerTimestamp: '11/03/2026 , 2:45 PM',
      sourcingDescription:
          'Kindly verify whether the nominated supplier uses recycled or '
          'virgin polyester yarn.',
    ),
    MerchantQueryItem(
      number: 4,
      title: 'Quantity Ordered',
      askedAt: '11/04/2026 , 3:30 PM',
      fromUser: 'Joybordhan Sarkar',
      fromTeam: 'Sourcing Team',
      answerTimestamp: '11/04/2026 , 3:30 PM',
      sourcingDescription:
          'Please confirm if the 5,000.00 Mtr quantity includes 3% wastage '
          'allowance.',
    ),
  ];
}
