import '../model/sourcing/sourcing_models.dart';

/// A live bidding event as the Active Bids List shows it (backend2
/// GET /bidding-events with status live).
class ActiveBidListItem {
  const ActiveBidListItem({
    required this.serial,
    this.id = 0,
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.itemName,
    this.multi = false,
    this.invitedSuppliers,
    required this.totalResponded,
    this.launchedBy,
    required this.startDateTime,
    required this.completedDateTime,
    this.paused = false,
  });

  /// From a live [BiddingEvent].
  factory ActiveBidListItem.fromEvent(
    BiddingEvent event, {
    required int serial,
  }) {
    final start = event.startAt ?? event.launchedAt ?? DateTime.now();
    final end = event.endAt ?? start.add(Duration(days: event.biddingDays));
    final lines = event.items;
    final groups = {
      for (final line in lines)
        if (line.groupCode.trim().isNotEmpty) line.groupCode.trim(),
    };
    final usns = {
      for (final line in lines)
        if (line.line.usn.trim().isNotEmpty) line.line.usn.trim(),
    };

    // A bid containing one USN is identified by that USN. Once several
    // USNs are bundled, the list identifies the bundle by its group number.
    final String type;
    if ((event.lineCount == 1 || usns.length == 1) && usns.isNotEmpty) {
      type = usns.first;
    } else if (groups.length == 1) {
      type = groups.first;
    } else if (event.groupLabel.trim().isNotEmpty) {
      type = event.groupLabel.trim();
    } else if (groups.isNotEmpty) {
      type = groups.join(', ');
    } else {
      type = event.lineCount == 1 ? '1 USN' : '${event.lineCount} USNs';
    }

    final source = event.sourceType.trim();
    final sourceType = source.toLowerCase() == 'mixed'
        ? 'Nomination (M)'
        : source.toLowerCase().startsWith('non')
        ? 'Non-nomination'
        : source.isEmpty
        ? '-'
        : 'Nomination';

    final lineItemNames = {
      for (final line in lines)
        if (line.line.itemName.trim().isNotEmpty) line.line.itemName.trim(),
    };
    final itemName = event.item.trim().isNotEmpty
        ? event.item.trim()
        : lineItemNames.length == 1
        ? lineItemNames.first
        : lineItemNames.isEmpty
        ? '-'
        : '${lineItemNames.length} items';
    return ActiveBidListItem(
      serial: serial,
      id: event.id,
      bidId: event.code,
      type: type,
      sourceType: sourceType,
      itemName: itemName,
      multi: event.groupCount > 1 || event.lineCount > 1,
      invitedSuppliers: event.inviteCount,
      totalResponded: event.offerCount,
      launchedBy: event.createdByName.isEmpty ? null : event.createdByName,
      startDateTime: start,
      completedDateTime: end,
      paused: event.paused,
    );
  }

  final int serial;

  /// The bidding event's numeric id — what the details routes address it
  /// by. [bidId] is its code (BE-0007) and is for display only.
  final int id;
  final String bidId;
  final String type;
  final String sourceType;
  final String itemName;
  final bool multi;
  final int? invitedSuppliers;
  final int totalResponded;
  final String? launchedBy;
  final DateTime startDateTime;
  final DateTime completedDateTime;

  /// The bid is live but switched "Bid Off": its deadline is frozen and
  /// suppliers cannot change their offers.
  final bool paused;

  bool get isSingle => !multi;
  bool get isMulti => multi;

  int get durationDays =>
      DateTime(
            completedDateTime.year,
            completedDateTime.month,
            completedDateTime.day,
          )
          .difference(
            DateTime(
              startDateTime.year,
              startDateTime.month,
              startDateTime.day,
            ),
          )
          .inDays;
  String get durationLabel =>
      '$durationDays ${durationDays == 1 ? 'Day' : 'Days'}';
  String get startDateLabel => _date(startDateTime);
  String get startTimeLabel => _time(startDateTime);
  String get completedDateLabel => _date(completedDateTime);
  String get completedTimeLabel => _time(completedDateTime);

  String get searchText => [
    bidId,
    type,
    sourceType,
    itemName,
    '${invitedSuppliers ?? ''}',
    '$totalResponded',
    launchedBy ?? '',
    startDateLabel,
    startTimeLabel,
    completedDateLabel,
    completedTimeLabel,
    durationLabel,
  ].join(' ').toLowerCase();

  static String _date(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${value.day.toString().padLeft(2, '0')} ${months[value.month - 1]},${value.year}';
  }

  static String _time(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    return '${hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')} ${value.hour < 12 ? 'AM' : 'PM'}';
  }
}
