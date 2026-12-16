class CostSheetMessage {
  final int id;
  final int costSheetId;
  final int senderId;
  final String senderName;
  final String message;
  final DateTime createdAt;

  const CostSheetMessage({
    required this.id,
    required this.costSheetId,
    required this.senderId,
    required this.senderName,
    required this.message,
    required this.createdAt,
  });

  factory CostSheetMessage.fromJson(Map<String, dynamic> json) =>
      CostSheetMessage(
        id: (json['id'] as num).toInt(),
        costSheetId: (json['costSheetId'] as num).toInt(),
        senderId: (json['senderId'] as num).toInt(),
        senderName: json['senderName'] as String? ?? 'Someone',
        message: json['message'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      );
}

class CostSheetMessagePage {
  final List<CostSheetMessage> items;
  final String? nextCursor;

  const CostSheetMessagePage({required this.items, this.nextCursor});

  factory CostSheetMessagePage.fromJson(Map<String, dynamic> json) =>
      CostSheetMessagePage(
        items: (json['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CostSheetMessage.fromJson)
            .toList(),
        nextCursor: json['nextCursor'] as String?,
      );
}
