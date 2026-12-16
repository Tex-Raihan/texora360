/// One entry in the backend RolePermissionTemplate catalog.
///
/// The [code] is the stable permission identifier (for example,
/// `cs_view_all`). A template describes a permission; it does not grant it
/// to a role by itself.
class RolePermissionTemplate {
  final int id;
  final String code;
  final String name;
  final String description;
  final String section;
  final String subSection;
  final bool value;

  const RolePermissionTemplate({
    this.id = 0,
    required this.code,
    required this.name,
    this.description = '',
    required this.section,
    this.subSection = '',
    this.value = false,
  });

  factory RolePermissionTemplate.fromJson(Map<String, dynamic> json) {
    return RolePermissionTemplate(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      section: json['section'] as String? ?? '',
      subSection: json['subSection'] as String? ?? '',
      value: json['value'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    if (id != 0) 'id': id,
    'code': code,
    'name': name,
    'description': description,
    'section': section,
    'subSection': subSection,
    'value': value,
  };

  RolePermissionTemplate copyWith({
    int? id,
    String? code,
    String? name,
    String? description,
    String? section,
    String? subSection,
    bool? value,
  }) {
    return RolePermissionTemplate(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      description: description ?? this.description,
      section: section ?? this.section,
      subSection: subSection ?? this.subSection,
      value: value ?? this.value,
    );
  }
}
