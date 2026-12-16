class LiveBid {
  final int serial;
  final String quotationNumber;
  final String item;
  final String category;
  final String launchedBy;
  final DateTime startDate;
  final DateTime completeDate;

  const LiveBid({
    required this.serial,
    required this.quotationNumber,
    required this.item,
    required this.category,
    required this.launchedBy,
    required this.startDate,
    required this.completeDate,
  });

  int get durationDays => completeDate.difference(startDate).inDays;
  String get durationLabel =>
      '$durationDays ${durationDays == 1 ? 'Day' : 'Days'}';
  String get startDateLabel => _formatDate(startDate);
  String get completeDateLabel => _formatDate(completeDate);

  static String _formatDate(DateTime date) {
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
    return '${date.day} ${months[date.month - 1]}, ${date.year}';
  }
}
