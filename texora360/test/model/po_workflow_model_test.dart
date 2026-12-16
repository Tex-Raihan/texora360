import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/order_book/po_auto_extract_model.dart';
import 'package:texora360/model/po_order_book/po_change_request_model.dart';
import 'package:texora360/model/po_order_book/po_order_book_model.dart';
import 'package:texora360/model/po_order_book/po_order_book_summary_model.dart';
import 'package:texora360/model/status/statusmap.dart';

void main() {
  const navyWhite = [
    PoOrderBookMatrixEntry(colour: 'Navy', size: 'S', qty: 20, orderQty: 40),
    PoOrderBookMatrixEntry(colour: 'Navy', size: 'M', qty: 20, orderQty: 40),
    PoOrderBookMatrixEntry(colour: 'White', size: 'S', qty: 10, orderQty: 20),
  ];

  test('PO qty counts each colour row once; PO value = qty × PO FOB', () {
    const po = PoOrderBook(matrix: navyWhite, poFob: 2.55);
    expect(po.poQty, 60);
    expect(po.poValue, 153.0);
  });

  test('summary reads the workflow fields and keeps them on toPoOrderBook', () {
    final s = PoOrderBookSummary.fromJson({
      'id': 7,
      'version': 3,
      'poNumber': 'PO-1',
      'poFob': 2.5,
      'poQty': 60,
      'poValue': 150,
      'status': PoStatus.approved,
      'approvedByName': 'Rafi',
      'approvedAt': '2026-11-19T10:00:00Z',
      'sourceFileName': 'po.pdf',
      'sourceFileUrl': 'https://x/po.pdf',
      'aiFields': ['poNumber', 'matrix'],
      'attachmentHistory': [
        {
          'field': 'poSheet',
          'url': 'https://x/old.pdf',
          'replacedByName': 'Asha',
        },
      ],
      'matrix': [for (final e in navyWhite) e.toJson()],
    });
    expect(s.status, PoStatus.approved);
    expect(s.poValue, 150);
    final po = s.toPoOrderBook();
    expect(po.id, 7);
    expect(po.meta.version, 3);
    expect(po.workflow.approvedByName, 'Rafi');
    expect(po.workflow.attachmentHistory.single.url, 'https://x/old.pdf');
    expect(po.aiFields, {'poNumber', 'matrix'});
    // An approved PO only sends what it may still change directly.
    expect(
      po.toLogisticsPatchJson().keys,
      unorderedEquals([
        'destination',
        'pcd',
        'shipDate',
        'poSheet',
        'salesContractNumber',
        'salesContract',
      ]),
    );
    expect(po.toPatchJson()['poFob'], 2.5);
  });

  test('PoStatus decides what a PO may do', () {
    expect(PoStatus.canSubmit(PoStatus.draft), isTrue);
    expect(PoStatus.canSubmit(PoStatus.rejected), isTrue);
    expect(PoStatus.canSubmit(PoStatus.approved), isFalse);
    expect(PoStatus.isLogisticsOnly(PoStatus.approved), isTrue);
    expect(
      PoStatus.isLogisticsOnly(''),
      isTrue,
      reason: 'a row stored before the flow is live data',
    );
    expect(PoStatus.isLocked(PoStatus.pendingApproval), isTrue);
    expect(PoStatus.canDelete(PoStatus.approved), isFalse);
    expect(PoStatus.canRequestEdit(PoStatus.approved), isTrue);
    expect(PoStatus.isInactive(PoStatus.superseded), isTrue);
    expect(statusMap[2930], PoStatus.approved);
  });

  test('change request summary and duplicate info', () {
    final cr = PoChangeRequest.fromJson({
      'id': 1,
      'changeTypes': ['qty_increase', 'fob'],
      'fieldDiffs': {
        'poQty': {'old': 60, 'new': 100},
        'poFob': {'old': 2, 'new': 2.4},
      },
      'warnings': [],
      'status': PoChangeRequestStatus.pending,
    });
    expect(cr.summary, 'Qty 60 → 100; FOB 2 → 2.4');

    const dup = DuplicatePoInfo(
      poNumber: 'PO-1',
      orderNo: 'G26-144',
      styleNum: 'STY-A',
      createdByName: 'Asha',
    );
    expect(dup.where, 'on G26-144 (style STY-A), created by Asha');
  });

  test(
    'auto extract result carries duplicates; extracted PO keeps its source',
    () {
      final r = PoAutoExtractResult.fromJson({
        'purchaseOrders': [
          {
            'poNumber': 'PO-9',
            'shipDate': '2027-01-15',
            'lines': [
              {'colour': 'Navy', 'size': 'S', 'qty': 10},
            ],
          },
        ],
        'duplicates': [
          {
            'poNumber': 'PO-9',
            'existing': {
              'poNumber': 'PO-9',
              'createdByName': 'Bilal',
              'status': PoStatus.draft,
            },
          },
        ],
      });
      expect(r.duplicates['PO-9']!.createdByName, 'Bilal');
      final po = r.purchaseOrders.single
          .withSource('po.pdf', 'https://x/po.pdf')
          .toPoOrderBook(sizeLater: false);
      expect(po.sourceFileUrl, 'https://x/po.pdf');
      expect(po.aiFields, {'poNumber', 'shipDate', 'matrix'});
    },
  );
}
