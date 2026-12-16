import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/supplier/supplier_model.dart';
import 'package:texora_supplier/supplier_home.dart';
import 'package:texora_supplier/supplier_paths.dart';

// Where a signed-in supplier belongs: the portal only once the CEO has
// approved it — internal or external alike — and otherwise its application.

void main() {
  test('an approved supplier, internal or external, gets the portal', () {
    for (final type in ['internal', 'external']) {
      expect(
        supplierHomeFor(
          Supplier(status: supplierActiveStatus, supplierType: type),
        ),
        SupplierPaths.dashboard,
      );
    }
  });

  test('one in review waits on Application Submitted', () {
    for (final status in [supplierAddStatus, supplierSentForApprovalStatus]) {
      expect(
        supplierHomeFor(Supplier(status: status)),
        SupplierPaths.applicationSubmitted,
      );
    }
  });

  test('a draft or sent-back application goes where it was left', () {
    expect(
      supplierHomeFor(const Supplier(status: supplierDraftStatus)),
      SupplierPaths.generalInformation,
    );
    const filledIn = Supplier(
      status: supplierRejectedStatus,
      website: 'https://mill.test',
      address: '12 Mill Road',
      documents: SupplierDocuments({
        SupplierDocumentSlot.businessProfile: 'https://files.test/p.pdf',
      }),
    );
    expect(supplierHomeFor(filledIn), SupplierPaths.commercialInformation);
  });
}
