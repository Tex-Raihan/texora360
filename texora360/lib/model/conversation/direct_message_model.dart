class DirectMessage {
  final String message;
  final bool mine;
  final List<String> attachments;

  const DirectMessage({required this.message, required this.mine, this.attachments = const []});

  factory DirectMessage.fromJson(Map<String, dynamic> json) => DirectMessage(
    message: json['message'] as String? ?? '',
    mine: json['mine'] as bool? ?? false,
    attachments: (json['attachments'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((a) => a['url'] as String? ?? '')
        .where((url) => url.isNotEmpty)
        .toList(),
  );
}
