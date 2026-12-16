/// CAD Buyer Assignment page data (GET /cad-buyer-assignments): every CAD
/// user with the buyers Head of CAD assigned them, and every buyer to pick
/// from. A CAD user sees and works on the cost sheets of their buyers.
class CadBuyerAssignments {
  final List<CadUser> users;
  final List<CadBuyer> buyers;

  const CadBuyerAssignments({required this.users, required this.buyers});

  factory CadBuyerAssignments.fromJson(Map<String, dynamic> json) =>
      CadBuyerAssignments(
        users: (json['users'] as List<dynamic>? ?? const [])
            .map((e) => CadUser.fromJson(e as Map<String, dynamic>))
            .toList(),
        buyers: (json['buyers'] as List<dynamic>? ?? const [])
            .map((e) => CadBuyer.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// One CAD user and the ids of the buyers assigned to them.
class CadUser {
  final int id;
  final String name;
  final String email;
  final List<int> buyerIds;

  const CadUser({
    required this.id,
    required this.name,
    required this.email,
    this.buyerIds = const [],
  });

  factory CadUser.fromJson(Map<String, dynamic> json) => CadUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    buyerIds: (json['buyerIds'] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
  );

  CadUser copyWith({List<int>? buyerIds}) => CadUser(
    id: id,
    name: name,
    email: email,
    buyerIds: buyerIds ?? this.buyerIds,
  );
}

/// One buyer Head of CAD can assign.
class CadBuyer {
  final int id;
  final String buyerName;
  final String buyerCode;

  const CadBuyer({
    required this.id,
    required this.buyerName,
    this.buyerCode = '',
  });

  factory CadBuyer.fromJson(Map<String, dynamic> json) => CadBuyer(
    id: (json['id'] as num?)?.toInt() ?? 0,
    buyerName: json['buyerName'] as String? ?? '',
    buyerCode: json['buyerCode'] as String? ?? '',
  );
}
