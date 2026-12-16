import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/status/statusmap.dart';

void main() {
  group('RevisionLogStatus', () {
    test('defines five revision types with six unique statuses each', () {
      expect(RevisionLogStatus.all, hasLength(30));
      expect(RevisionLogStatus.all.toSet(), hasLength(30));

      final mapped = statusMap.entries
          .where((entry) => entry.key >= 5000 && entry.key <= 5405)
          .map((entry) => entry.value)
          .toSet();
      expect(mapped, RevisionLogStatus.all.toSet());
    });

    test('builds the required list labels and workflow owners', () {
      expect(
        RevisionLogStatus.listLabel(RevisionLogStatus.fobAudit),
        'FOB Revision • Audit',
      );
      expect(
        RevisionLogStatus.listLabel(RevisionLogStatus.smvCeo),
        'SMV Revision • CEO',
      );
      expect(
        RevisionLogStatus.listLabel(
          RevisionLogStatus.newMaterialMerchant,
          usn: 'F01-001',
        ),
        'Revision : +New F01-001 • Merchant',
      );
      expect(
        RevisionLogStatus.listLabel(
          RevisionLogStatus.priceAuditSentBack,
          usn: 'T01-002',
        ),
        'Price Change T01-002 • Merchant (Audit sent back)',
      );
      expect(
        RevisionLogStatus.listLabel(
          RevisionLogStatus.qtyCeoSentBack,
          usn: 'P01-003',
        ),
        'Qty Change P01-003 • Merchant (CEO sent back)',
      );
      expect(
        RevisionLogStatus.statusFor(
          RevisionLogStatus.kindPrice,
          RevisionLogStatus.stageCeo,
        ),
        RevisionLogStatus.priceCeo,
      );
      expect(
        RevisionLogStatus.statusFor(
          RevisionLogStatus.kindFob,
          RevisionLogStatus.stageApproved,
        ),
        RevisionLogStatus.fobApproved,
      );
    });

    test('cost-sheet list parses typed revision status records', () {
      final item = CostSheetListItem.fromJson({
        'id': 1,
        'revisionStatuses': [
          {
            'status': RevisionLogStatus.priceCeo,
            'usn': 'F01-009',
          },
        ],
      });

      expect(item.revisionStatuses, hasLength(1));
      expect(
        item.revisionStatuses.single.label,
        'Price Change F01-009 • CEO',
      );
    });
  });
}
