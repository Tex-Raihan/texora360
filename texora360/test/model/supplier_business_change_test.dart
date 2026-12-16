import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/buyer/buyer_record_meta_model.dart';
import 'package:texora360/model/supplier/supplier_business_change_model.dart';
import 'package:texora360/model/supplier/supplier_model.dart';

// supplierBusinessConfigView merges a supplier's live Business
// Configuration rows with the changes it asked for from the portal, as both
// the portal Profile and staff Supplier Details show them.

SupplierBusinessConfig _live(int id, String sub, int qty) =>
    SupplierBusinessConfig(
      meta: BuyerRecordMeta(id: id),
      itemCategory: 'trim',
      itemSubCategory: sub,
      itemName: sub,
      monthlyCapacityQty: qty,
      unit: 'Piece (PC)',
    );

SupplierBusinessConfigChange _change(
  int id,
  String action,
  String status, {
  int? configId,
  String sub = 'Zipper',
  int qty = 1,
  String reason = '',
}) => SupplierBusinessConfigChange.fromJson({
  'id': id,
  'supplierId': 1,
  'configId': configId,
  'action': action,
  'itemCategory': 'trim',
  'itemSubCategory': sub,
  'itemName': sub,
  'monthlyCapacityQty': qty,
  'unit': 'Piece (PC)',
  'status': status,
  'rejectionReason': reason,
  'createdByName': 'Fabric Supplier',
  'steps': [
    {'action': 'requested', 'byName': 'Fabric Supplier', 'byRole': 'Supplier'},
  ],
});

void main() {
  final zipper = _live(10, 'Zipper', 30000);
  final button = _live(11, 'Button', 40000);

  test('live rows with no change are approved', () {
    final rows = supplierBusinessConfigView([zipper, button], const []);
    expect(rows.map((r) => r.statusLabel), ['Approved', 'Approved']);
    expect(rows.first.values.monthlyCapacityQty, 30000);
  });

  test('an open edit shows the proposed values, the live ones as previous', () {
    final rows = supplierBusinessConfigView(
      [zipper],
      [
        _change(5, supplierBusinessChangeEdit, supplierBusinessChangePendingAudit,
            configId: 10, qty: 45000),
      ],
    );
    expect(rows.single.state, SupplierBusinessRowState.pending);
    expect(rows.single.statusLabel, 'Pending Audit');
    expect(rows.single.values.monthlyCapacityQty, 45000);
    expect(rows.single.previous?.monthlyCapacityQty, 30000);
  });

  test('an open delete keeps the live values, marked for deletion', () {
    final rows = supplierBusinessConfigView(
      [zipper],
      [
        _change(5, supplierBusinessChangeDelete, supplierBusinessChangePendingCeo,
            configId: 10),
      ],
    );
    expect(rows.single.statusLabel, 'Deletion – Pending CEO');
    expect(rows.single.values.monthlyCapacityQty, 30000);
  });

  test('open and rejected adds follow the live rows, oldest first', () {
    final rows = supplierBusinessConfigView(
      [zipper],
      [
        _change(7, supplierBusinessChangeAdd, supplierBusinessChangePendingSource,
            sub: 'Elastic'),
        _change(6, supplierBusinessChangeAdd, supplierBusinessChangeRejected,
            sub: 'Chain', reason: 'Not in our catalogue'),
        _change(4, supplierBusinessChangeAdd, supplierBusinessChangeDismissed,
            sub: 'Label'),
        _change(3, supplierBusinessChangeAdd, supplierBusinessChangeApproved,
            configId: 10),
      ],
    );
    expect(rows.map((r) => r.values.itemSubCategory), ['Zipper', 'Chain', 'Elastic']);
    expect(rows[1].state, SupplierBusinessRowState.rejected);
    expect(rows[1].reason, 'Not in our catalogue');
    expect(rows[2].statusLabel, 'Pending Source');
  });

  test('only the newest change of a row counts', () {
    // Rejected, then asked again and withdrawn: plainly approved.
    final rows = supplierBusinessConfigView(
      [zipper],
      [
        _change(9, supplierBusinessChangeEdit, supplierBusinessChangeWithdrawn,
            configId: 10),
        _change(8, supplierBusinessChangeEdit, supplierBusinessChangeRejected,
            configId: 10, reason: 'No'),
      ],
    );
    expect(rows.single.state, SupplierBusinessRowState.approved);

    // A rejected edit: the live row stays, with the reason.
    final rejected = supplierBusinessConfigView(
      [zipper],
      [
        _change(8, supplierBusinessChangeEdit, supplierBusinessChangeRejected,
            configId: 10, qty: 90000, reason: 'Capacity not audited'),
      ],
    );
    expect(rejected.single.statusLabel, 'Rejected');
    expect(rejected.single.values.monthlyCapacityQty, 30000);
    expect(rejected.single.reason, 'Capacity not audited');
  });

  test('a change reads its trail and who waits next', () {
    final c = _change(5, supplierBusinessChangeEdit, supplierBusinessChangePendingSource,
        configId: 10);
    expect(c.isOpen, isTrue);
    expect(c.waitingOn, 'Source');
    expect(c.configId, 10);
    expect(c.requestedByName, 'Fabric Supplier');
    expect(c.steps.single.label, 'Requested');
    expect(
      _change(6, supplierBusinessChangeAdd, supplierBusinessChangeApproved).isOpen,
      isFalse,
    );
  });
}
