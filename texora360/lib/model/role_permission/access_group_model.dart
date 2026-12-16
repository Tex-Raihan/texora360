/// Access groups (GID): head / partial access by buyer and by factory
/// (backend2 internal/rbac/access_group.go).
///
/// A group is made for one role and holds a set of buyers and a set of
/// factories, either of which may be empty. Users of that role who are in at
/// least one active group are "partial"; users of the role in no group are
/// "head" and see everything their role allows.
///
/// Buyers and factories limit separately: a partial user is limited by buyer
/// only when one of their groups holds a buyer (then they see the buyers of
/// those groups), and by factory the same way. A record with both must pass
/// both. A group holding neither limits nothing. A buyer or factory may be in
/// many groups, and a user in many groups.
library;

int _int(dynamic v) => (v as num?)?.toInt() ?? 0;

List<int> _ints(dynamic v) =>
    (v as List<dynamic>? ?? const []).map((e) => (e as num).toInt()).toList();

/// One access group (GET /access-groups, /access-groups/:id).
class AccessGroup {
  final int id;

  /// "GID-0001".
  final String groupCode;
  final String name;
  final String description;
  final int memberRoleId;
  final String memberRoleName;
  final bool isActive;
  final List<int> buyerIds;
  final List<int> factoryIds;
  final List<AccessGroupUser> members;
  final int version;

  const AccessGroup({
    required this.id,
    required this.groupCode,
    required this.name,
    this.description = '',
    required this.memberRoleId,
    this.memberRoleName = '',
    this.isActive = true,
    this.buyerIds = const [],
    this.factoryIds = const [],
    this.members = const [],
    this.version = 1,
  });

  factory AccessGroup.fromJson(Map<String, dynamic> json) => AccessGroup(
    id: _int(json['id']),
    groupCode: json['groupCode'] as String? ?? '',
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    memberRoleId: _int(json['memberRoleId']),
    memberRoleName: json['memberRoleName'] as String? ?? '',
    isActive: json['isActive'] as bool? ?? true,
    buyerIds: _ints(json['buyerIds']),
    factoryIds: _ints(json['factoryIds']),
    members: (json['members'] as List<dynamic>? ?? const [])
        .map((e) => AccessGroupUser.fromJson(e as Map<String, dynamic>))
        .toList(),
    version: _int(json['version']),
  );

  List<int> get memberIds => [for (final m in members) m.id];
}

/// A member of a group, or a user who can join one.
class AccessGroupUser {
  final int id;
  final String name;
  final String email;
  final String role;

  const AccessGroupUser({
    required this.id,
    required this.name,
    required this.email,
    this.role = '',
  });

  factory AccessGroupUser.fromJson(Map<String, dynamic> json) =>
      AccessGroupUser(
        id: _int(json['id']),
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        role: json['role'] as String? ?? '',
      );

  String get label => name.isEmpty ? email : name;
}

/// A role a group can be made for.
class AccessGroupRole {
  final int id;
  final String name;

  const AccessGroupRole({required this.id, required this.name});

  factory AccessGroupRole.fromJson(Map<String, dynamic> json) =>
      AccessGroupRole(
        id: _int(json['id']),
        name: json['name'] as String? ?? '',
      );
}

/// A buyer a group can hold.
class AccessGroupBuyer {
  final int id;
  final String buyerName;
  final String buyerCode;

  const AccessGroupBuyer({
    required this.id,
    required this.buyerName,
    this.buyerCode = '',
  });

  factory AccessGroupBuyer.fromJson(Map<String, dynamic> json) =>
      AccessGroupBuyer(
        id: _int(json['id']),
        buyerName: json['buyerName'] as String? ?? '',
        buyerCode: json['buyerCode'] as String? ?? '',
      );
}

/// A factory a group can hold.
class AccessGroupFactory {
  final int id;
  final String fullName;
  final String shortName;

  const AccessGroupFactory({
    required this.id,
    required this.fullName,
    this.shortName = '',
  });

  factory AccessGroupFactory.fromJson(Map<String, dynamic> json) =>
      AccessGroupFactory(
        id: _int(json['id']),
        fullName: json['fullName'] as String? ?? '',
        shortName: json['shortName'] as String? ?? '',
      );

  /// The full name, else the short one.
  String get label => fullName.isEmpty ? shortName : fullName;
}

/// What the group page picks from (GET /access-groups/options?roleId=): the
/// roles, every buyer, every factory, and the users of the asked role (empty
/// without one).
class AccessGroupOptions {
  final List<AccessGroupRole> roles;
  final List<AccessGroupBuyer> buyers;
  final List<AccessGroupFactory> factories;
  final List<AccessGroupUser> users;

  const AccessGroupOptions({
    this.roles = const [],
    this.buyers = const [],
    this.factories = const [],
    this.users = const [],
  });

  factory AccessGroupOptions.fromJson(Map<String, dynamic> json) =>
      AccessGroupOptions(
        roles: (json['roles'] as List<dynamic>? ?? const [])
            .map((e) => AccessGroupRole.fromJson(e as Map<String, dynamic>))
            .toList(),
        buyers: (json['buyers'] as List<dynamic>? ?? const [])
            .map((e) => AccessGroupBuyer.fromJson(e as Map<String, dynamic>))
            .toList(),
        factories: (json['factories'] as List<dynamic>? ?? const [])
            .map((e) => AccessGroupFactory.fromJson(e as Map<String, dynamic>))
            .toList(),
        users: (json['users'] as List<dynamic>? ?? const [])
            .map((e) => AccessGroupUser.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// A group named on a user (GET /users, GET /me/access).
class AccessGroupRef {
  final int id;
  final String groupCode;
  final String name;

  const AccessGroupRef({
    required this.id,
    required this.groupCode,
    this.name = '',
  });

  factory AccessGroupRef.fromJson(Map<String, dynamic> json) => AccessGroupRef(
    id: _int(json['id']),
    groupCode: json['groupCode'] as String? ?? '',
    name: json['name'] as String? ?? '',
  );
}

/// The signed-in user's buyer and factory access (GET /me/access).
class MyAccess {
  static const head = 'head';
  static const partial = 'partial';

  /// [head] (in no group: everything the role allows) or [partial] (in at
  /// least one group, limited by the kinds below).
  final String level;
  final String role;
  final List<AccessGroupRef> groups;

  /// True when the user sees only [buyerIds]; false means every buyer.
  final bool buyersRestricted;
  final List<int> buyerIds;

  /// True when the user sees only [factoryIds]; false means every factory.
  final bool factoriesRestricted;
  final List<int> factoryIds;

  const MyAccess({
    this.level = head,
    this.role = '',
    this.groups = const [],
    this.buyersRestricted = false,
    this.buyerIds = const [],
    this.factoriesRestricted = false,
    this.factoryIds = const [],
  });

  factory MyAccess.fromJson(Map<String, dynamic> json) => MyAccess(
    level: json['level'] as String? ?? head,
    role: json['role'] as String? ?? '',
    groups: (json['groups'] as List<dynamic>? ?? const [])
        .map((e) => AccessGroupRef.fromJson(e as Map<String, dynamic>))
        .toList(),
    buyersRestricted: json['buyersRestricted'] as bool? ?? false,
    buyerIds: _ints(json['buyerIds']),
    factoriesRestricted: json['factoriesRestricted'] as bool? ?? false,
    factoryIds: _ints(json['factoryIds']),
  );

  bool get isPartial => level == partial;

  /// Whether this user may work with [buyerId].
  bool allowsBuyer(int buyerId) =>
      !buyersRestricted || buyerIds.contains(buyerId);

  /// Whether this user may work with [factoryId].
  bool allowsFactory(int factoryId) =>
      !factoriesRestricted || factoryIds.contains(factoryId);
}
