import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_flow.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/model/status/statusmap.dart';

/// The approval chain is described once, in [costSheetApprovalStages], and
/// the cost sheet list's per-role filter is derived from it. These pin the
/// parts a reader of the list would notice if the derivation drifted.
void main() {
  group('cost sheet list, per role', () {
    test('IE sees 101 and 150 only', () {
      expect(costSheetStatusCodesForRole('IE'), [101, 150]);
    });

    test('Audit sees 201 and 250, CEO sees 301 and 350', () {
      expect(costSheetStatusCodesForRole('Audit'), [201, 250]);
      expect(costSheetStatusCodesForRole('Ceo'), [301, 350]);
    });

    test('a legacy submitted sheet is not on IE\'s list', () {
      expect(costSheetVisibleToRole(costSheetSubmittedStatus, 'IE'), isFalse);
      // ...but IE can still act on one opened directly.
      expect(
        costSheetStageAwaitingReview(costSheetSubmittedStatus)?.role,
        'ie',
      );
    });

    test('the merchant and other roles are unrestricted', () {
      expect(costSheetStatusCodesForRole('Merchandiser'), isNull);
      expect(costSheetStatusCodesForRole('ADMIN'), isNull);
      expect(
        costSheetVisibleToRole(costSheetAuditReviewStatus, 'ADMIN'),
        isTrue,
      );
    });
  });

  group('send-back resubmits to the stage that reviews the resend', () {
    CostSheetDetail sheetAt(String status) =>
        CostSheetDetail(id: 1, status: status);

    /// Each stage reviews its own resend code.
    const resendReviewer = {'ie': 'ie', 'audit': 'audit', 'ceo': 'ceo'};

    test('each stage resubmits to the stage that reviews its resend', () {
      for (final stage in costSheetApprovalStages) {
        final sentBack = sheetAt(stage.sentBack);
        expect(sentBack.isEditable, isTrue, reason: '${stage.role} send-back');
        expect(sentBack.submitStatus, stage.resend);
        expect(
          costSheetStageAwaitingReview(stage.resend)?.role,
          resendReviewer[stage.role],
          reason: stage.resend,
        );
        // Editing a sent-back sheet keeps it on its send-back status, so the
        // stage it owes a resubmit to survives a Save as draft.
        expect(sentBack.draftStatus, stage.sentBack);
      }
    });

    test('a CEO send-back returns directly to the CEO', () {
      final sentBack = sheetAt(costSheetCeoSentBackStatus);
      expect(sentBack.submitStatus, costSheetCeoResendStatus);
      final ceo = costSheetStageAwaitingReview(costSheetCeoResendStatus);
      expect(ceo?.role, 'ceo');
      expect(ceo?.approve, costSheetCeoApprovedStatus);
      expect(costSheetVisibleToRole(costSheetCeoResendStatus, 'Ceo'), isTrue);
      expect(
        costSheetVisibleToRole(costSheetCeoResendStatus, 'Audit'),
        isFalse,
      );
      expect(sheetAt(costSheetCeoResendStatus).isEditable, isFalse);
    });

    test('a sheet under review is locked and goes nowhere on submit', () {
      for (final stage in costSheetApprovalStages) {
        for (final status in stage.review) {
          expect(sheetAt(status).isEditable, isFalse, reason: status);
          expect(sheetAt(status).isSubmitted, isTrue, reason: status);
        }
      }
    });

    test('a fresh draft submits to the first stage', () {
      final draft = sheetAt(costSheetCreatedStatus);
      expect(draft.isEditable, isTrue);
      expect(draft.submitStatus, costSheetIeReviewStatus);
      expect(draft.draftStatus, costSheetCreatedStatus);
    });

    test('400 is approved and final', () {
      final approved = sheetAt(costSheetCeoApprovedStatus);
      expect(approved.isApproved, isTrue);
      expect(approved.isEditable, isFalse);
      expect(approved.reviewStage, isNull);
    });
  });

  group('approve and send back are separate permissions per stage', () {
    test('each stage has its own pair, matching backend2\'s codes', () {
      final byRole = {
        for (final stage in costSheetApprovalStages)
          stage.role: [stage.approvePermission, stage.sendBackPermission],
      };
      expect(byRole, {
        'ie': [PermissionCodes.csIeApprove, PermissionCodes.csIeSendBack],
        'audit': [
          PermissionCodes.csAuditApprove,
          PermissionCodes.csAuditSendBack,
        ],
        'ceo': [PermissionCodes.csCeoApprove, PermissionCodes.csCeoSendBack],
      });
      final all = byRole.values.expand((codes) => codes).toList();
      expect(all.toSet().length, all.length, reason: 'no code is shared');
      for (final code in all) {
        expect(permissionCodeNames, contains(code));
      }
    });
  });
}
