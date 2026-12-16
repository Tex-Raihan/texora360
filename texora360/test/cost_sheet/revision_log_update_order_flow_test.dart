import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/cost_sheet/revision_log_update_order_model.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_flow.dart';
import 'package:texora360/model/status/statusmap.dart';

/// The flow the frontend offers has to be the one the server enforces
/// (backend2 models.RevisionOrderTransitions) — anything the UI lets a
/// user press that the server refuses is a 409 they cannot act on.
void main() {
  group('RevisionOrderStatus', () {
    test('the two-stage flow allows exactly the moves the server does', () {
      const allowed = [
        // The merchant submits.
        [RevisionOrderStatus.draft, RevisionOrderStatus.audit],
        // Audit passes it on, or sends it back.
        [RevisionOrderStatus.audit, RevisionOrderStatus.ceo],
        [RevisionOrderStatus.audit, RevisionOrderStatus.auditSentBack],
        // Sent back by Audit: correct, resubmit to Audit, decided again.
        [RevisionOrderStatus.auditSentBack, RevisionOrderStatus.resendAudit],
        [RevisionOrderStatus.resendAudit, RevisionOrderStatus.ceo],
        [RevisionOrderStatus.resendAudit, RevisionOrderStatus.auditSentBack],
        // The CEO approves, or sends it back.
        [RevisionOrderStatus.ceo, RevisionOrderStatus.approved],
        [RevisionOrderStatus.ceo, RevisionOrderStatus.ceoSentBack],
        // Sent back by the CEO: correct, resubmit to the CEO.
        [RevisionOrderStatus.ceoSentBack, RevisionOrderStatus.resendCeo],
        [RevisionOrderStatus.resendCeo, RevisionOrderStatus.approved],
        [RevisionOrderStatus.resendCeo, RevisionOrderStatus.ceoSentBack],
      ];
      for (final move in allowed) {
        expect(
          RevisionOrderStatus.canTransition(move[0], move[1]),
          isTrue,
          reason: '${move[0]} -> ${move[1]} should be allowed',
        );
      }

      const refused = [
        // No skipping a stage, and the merchant never decides their own.
        [RevisionOrderStatus.draft, RevisionOrderStatus.ceo],
        [RevisionOrderStatus.draft, RevisionOrderStatus.approved],
        [RevisionOrderStatus.audit, RevisionOrderStatus.approved],
        // A CEO send-back does not reopen Audit's decision.
        [RevisionOrderStatus.ceoSentBack, RevisionOrderStatus.resendAudit],
        // Approved is the end of it.
        [RevisionOrderStatus.approved, RevisionOrderStatus.ceoSentBack],
        [RevisionOrderStatus.approved, RevisionOrderStatus.audit],
        // Nothing moves to where it already is.
        [RevisionOrderStatus.audit, RevisionOrderStatus.audit],
      ];
      for (final move in refused) {
        expect(
          RevisionOrderStatus.canTransition(move[0], move[1]),
          isFalse,
          reason: '${move[0]} -> ${move[1]} should be refused',
        );
      }

      // A row stored before the flow existed is read as a draft.
      expect(
        RevisionOrderStatus.canTransition('', RevisionOrderStatus.audit),
        isTrue,
      );
    });

    test('every status is in the shared statusMap, under its own code', () {
      expect(RevisionOrderStatus.all.length, 8);
      for (final status in RevisionOrderStatus.all) {
        final code = statusCodeOf(status);
        expect(code, isNotNull, reason: status);
        expect(statusMap[code], status, reason: status);
      }
    });

    test('stageOf says who is holding the row', () {
      const withMerchant = [
        RevisionOrderStatus.draft,
        RevisionOrderStatus.auditSentBack,
        RevisionOrderStatus.ceoSentBack,
        RevisionOrderStatus.approved,
      ];
      for (final status in withMerchant) {
        expect(RevisionOrderStatus.stageOf(status), '', reason: status);
      }
      for (final status in RevisionOrderStatus.withAudit) {
        expect(RevisionOrderStatus.stageOf(status), 'audit', reason: status);
      }
      for (final status in RevisionOrderStatus.withCeo) {
        expect(RevisionOrderStatus.stageOf(status), 'ceo', reason: status);
      }
    });

    test('submitting is one-way: a submitted row can never be deleted', () {
      const deletable = {
        '': true, // never saved
        RevisionOrderStatus.draft: true,
        RevisionOrderStatus.audit: false,
        // Sent back, so the merchant is holding it again — but it has
        // been submitted once, so it stays on the record.
        RevisionOrderStatus.auditSentBack: false,
        RevisionOrderStatus.resendAudit: false,
        RevisionOrderStatus.ceo: false,
        RevisionOrderStatus.ceoSentBack: false,
        RevisionOrderStatus.resendCeo: false,
        RevisionOrderStatus.approved: false,
      };
      deletable.forEach((status, canDelete) {
        expect(
          RevisionLogUpdateOrderLine(
            changeType: RevisionOrderChangeType.fobUpcharge,
            status: status,
          ).isDeletable,
          canDelete,
          reason: 'deletable at "$status"',
        );
      });
    });

    test('a row is editable only while the merchant is holding it', () {
      const editable = {
        '': true,
        RevisionOrderStatus.draft: true,
        RevisionOrderStatus.audit: false,
        RevisionOrderStatus.auditSentBack: true,
        RevisionOrderStatus.resendAudit: false,
        RevisionOrderStatus.ceo: false,
        RevisionOrderStatus.ceoSentBack: true,
        RevisionOrderStatus.resendCeo: false,
        RevisionOrderStatus.approved: false,
      };
      editable.forEach((status, canEdit) {
        expect(
          RevisionOrderStatus.isEditable(status),
          canEdit,
          reason: 'editable at "$status"',
        );
      });
    });

    test('Submit takes a row back to the stage that sent it back', () {
      expect(
        RevisionOrderStatus.submitTarget(RevisionOrderStatus.draft),
        RevisionOrderStatus.audit,
      );
      expect(
        RevisionOrderStatus.submitTarget(RevisionOrderStatus.auditSentBack),
        RevisionOrderStatus.resendAudit,
      );
      expect(
        RevisionOrderStatus.submitTarget(RevisionOrderStatus.ceoSentBack),
        RevisionOrderStatus.resendCeo,
      );
      // Nothing to submit while an approver is holding it.
      expect(RevisionOrderStatus.submitTarget(RevisionOrderStatus.ceo), '');
      expect(RevisionOrderStatus.submitTarget(RevisionOrderStatus.approved), '');

      // Whatever Submit offers, the flow has to allow.
      for (final status in [
        RevisionOrderStatus.draft,
        RevisionOrderStatus.auditSentBack,
        RevisionOrderStatus.ceoSentBack,
      ]) {
        expect(
          RevisionOrderStatus.canTransition(
            status,
            RevisionOrderStatus.submitTarget(status),
          ),
          isTrue,
          reason: status,
        );
      }
    });

    test('every status shows its own status code', () {
      for (final status in RevisionOrderStatus.all) {
        expect(RevisionOrderStatus.label(status), status, reason: status);
      }
      expect(RevisionOrderStatus.label(''), RevisionOrderStatus.draft);
    });
  });

  group('the approval lists', () {
    test('a submitted change puts an approved sheet back on Audit and CEO', () {
      const approvedSheet = costSheetCeoApprovedStatus;

      // Nothing outstanding: an approved sheet is on nobody's list.
      expect(costSheetVisibleToRole(approvedSheet, 'Audit'), isFalse);
      expect(costSheetVisibleToRole(approvedSheet, 'CEO'), isFalse);

      // Submitted — Audit's list, not the CEO's yet.
      expect(
        costSheetVisibleToRole(approvedSheet, 'Audit', revisionsWithAudit: 1),
        isTrue,
      );
      expect(
        costSheetVisibleToRole(approvedSheet, 'CEO', revisionsWithAudit: 1),
        isFalse,
      );

      // Audit passed it on — the CEO's list.
      expect(
        costSheetVisibleToRole(approvedSheet, 'CEO', revisionsWithCeo: 1),
        isTrue,
      );
      expect(
        costSheetVisibleToRole(approvedSheet, 'Audit', revisionsWithCeo: 1),
        isFalse,
      );

      // IE is never pulled in by a revision, and the merchant sees
      // everything regardless.
      expect(
        costSheetVisibleToRole(
          approvedSheet,
          'IE',
          revisionsWithAudit: 1,
          revisionsWithCeo: 1,
        ),
        isFalse,
      );
      expect(costSheetVisibleToRole(approvedSheet, 'Merchandiser'), isTrue);
    });
  });
}
