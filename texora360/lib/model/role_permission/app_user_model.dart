/// A user account as backend2 returns it (dto.UserProfileDTO, from
/// GET /users) — never the password or any token.
class AppUser {
  final int id;
  final String name;
  final String email;
  final String role;
  final String status;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.status = '',
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    role: json['role'] as String? ?? '',
    status: json['status'] as String? ?? '',
  );

  AppUser copyWith({String? role}) => AppUser(
    id: id,
    name: name,
    email: email,
    role: role ?? this.role,
    status: status,
  );
}
