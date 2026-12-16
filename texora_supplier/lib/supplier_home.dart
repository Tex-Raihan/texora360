import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/supplier/supplier_model.dart';

import 'supplier_paths.dart';

/// Where a signed-in supplier belongs, by its application's status — the
/// same rules the login page applies after signing in (supplierDestination in
/// lib/auth/supplier_login.html; keep them in step):
/// - approved (CEO): the portal dashboard;
/// - in review (with Source / Audit, or sent on to the CEO): Application
///   Submitted;
/// - a draft or sent back: where the application was left — General
///   Information until it is filled in, then Commercial Information.
///
/// The portal itself (dashboard, bidding, Supplier Details) opens only for an
/// approved supplier, internal or external alike.
String supplierHomeFor(Supplier supplier) {
  switch (supplier.status) {
    case supplierActiveStatus:
      return SupplierPaths.dashboard;
    case supplierAddStatus:
    case supplierSentForApprovalStatus:
      return SupplierPaths.applicationSubmitted;
  }
  final generalDone =
      supplier.website.isNotEmpty &&
      supplier.address.isNotEmpty &&
      supplier.documents
          .urlFor(SupplierDocumentSlot.businessProfile)
          .isNotEmpty;
  return generalDone
      ? SupplierPaths.commercialInformation
      : SupplierPaths.generalInformation;
}
