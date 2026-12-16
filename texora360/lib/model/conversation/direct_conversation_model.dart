class DirectConversation {
  final int id;
  final String name;
  final String role;
  final String imageUrl;
  final String preview;
  final String createdAt;

  const DirectConversation({
    required this.id,
    required this.name,
    required this.role,
    this.imageUrl = '',
    this.preview = '',
    this.createdAt = '',
  });

  factory DirectConversation.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : json;
    final last = json['lastMessage'] is Map<String, dynamic>
        ? json['lastMessage'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return DirectConversation(
      id: (user['id'] as num?)?.toInt() ?? 0,
      name: user['name'] as String? ?? '',
      role: user['role'] as String? ?? '',
      imageUrl: user['imageUrl'] as String? ?? '',
      preview: last['preview'] as String? ?? '',
      createdAt: last['createdAt'] as String? ?? '',
    );
  }
}
