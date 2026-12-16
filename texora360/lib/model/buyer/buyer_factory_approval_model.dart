// #1854: how an order's factory stands against the buyer's approved
// factories (backend2 GET /buyers/:id/factory-approval).

/// Nothing to check: no factory, or no approved factories for the brand.
const factoryApprovalNone = 'none';
const factoryApprovalApproved = 'approved';

/// On the list, but its expiry / review date has passed.
const factoryApprovalExpired = 'expired';

/// The buyer keeps a list and the factory isn't on it.
const factoryApprovalNotApproved = 'not_approved';

class FactoryApproval {
  final String status;
  final String factory;
  final String brand;

  /// What to tell the user; empty when there is nothing to warn about.
  final String warning;

  /// The factories the buyer approves for the brand, still in date.
  final List<String> approvedFactories;
  final String expiryReview;

  const FactoryApproval({
    this.status = factoryApprovalNone,
    this.factory = '',
    this.brand = '',
    this.warning = '',
    this.approvedFactories = const [],
    this.expiryReview = '',
  });

  factory FactoryApproval.fromJson(Map<String, dynamic> json) =>
      FactoryApproval(
        status: json['status'] as String? ?? factoryApprovalNone,
        factory: json['factory'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        warning: json['warning'] as String? ?? '',
        approvedFactories: [
          for (final e in (json['approvedFactories'] as List? ?? const []))
            if (e is String) e,
        ],
        expiryReview: json['expiryReview'] as String? ?? '',
      );

  /// The factory is not approved (or no longer is): show [warning].
  bool get warns =>
      status == factoryApprovalNotApproved || status == factoryApprovalExpired;
}
