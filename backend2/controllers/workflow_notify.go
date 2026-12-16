package controllers

import (
	"fmt"
	"strings"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/sse"
	"backend2/models"
)

// workflow_notify.go tells the people a workflow step now waits on (#1464):
// when a cost sheet, bid quotation or PO moves to a stage, every user of the
// role that acts next gets a bell notification live — the merchant submits,
// IE hears about it; IE approves, Audit does; and so on — and the record's
// owner hears when it comes back to them (sent back, rejected, approved).
// The notification rides the caller's GET /events/notifications stream
// (role:<role> and user:<id>, see NotificationsSSE), in the shape the bell
// already reads: {kind, message, …ids}.

// The roles a step can wait on, as they are named in the roles table.
const (
	roleIE    = "IE"
	roleAudit = "Audit"
	roleCEO   = "CEO"
)

// notifyRole sends a bell notification to every user holding role.
func notifyRole(role string, data gin.H) {
	if hub := Hub(); hub != nil && role != "" {
		hub.Publish(sse.Event{Topic: sse.TopicRole(role), Name: "notification", Data: data})
	}
}

// notifyUser sends a bell notification to one user.
func notifyUser(userID uint, data gin.H) {
	if hub := Hub(); hub != nil && userID != 0 {
		hub.Publish(sse.Event{Topic: sse.TopicUser(userID), Name: "notification", Data: data})
	}
}

// by is " by <name>", or "" when the name isn't known.
func by(name string) string {
	if name = strings.TrimSpace(name); name == "" {
		return ""
	}
	return " by " + name
}

// costSheetNextRole is the role a cost sheet in status waits on, and what
// it waits for; "" once it waits on nobody but its owner.
func costSheetNextRole(status string) (role, step string) {
	switch status {
	case models.CostSheetStatusIeReview, models.CostSheetStatusIeResend, models.CostSheetStatusSubmitted:
		return roleIE, "submitted for IE review"
	case models.CostSheetStatusAuditReview, models.CostSheetStatusAuditResend:
		return roleAudit, "sent for Audit review"
	case models.CostSheetStatusCeoReview, models.CostSheetStatusCeoResend:
		return roleCEO, "sent for CEO approval"
	}
	return "", ""
}

// notifyCostSheetStep tells the role a cost sheet now waits on (see
// costSheetNextRole). The owner's own notification is
// publishCostSheetStatusChange's.
func notifyCostSheetStep(cs *models.CostSheet) {
	role, step := costSheetNextRole(cs.Status)
	if role == "" {
		return
	}
	notifyRole(role, gin.H{
		"kind":        "costsheet.awaiting",
		"message":     fmt.Sprintf("Cost sheet %s %s%s", cs.OrderNo, step, by(cs.UpdatedByName)),
		"costSheetId": cs.ID,
		"status":      cs.Status,
	})
}

// notifyQuotationStep tells whoever a bid quotation now waits on: Audit
// once submitted, the CEO once Audit approves; its creator when it is sent
// back or approved. A draft save tells nobody.
func notifyQuotationStep(q *models.BidQuotation, byName string) {
	code := models.BiddingEventCode(q.BiddingEventID)
	data := func(kind, message string) gin.H {
		return gin.H{
			"kind": kind, "message": message,
			"bidQuotationId": q.ID, "biddingEventId": q.BiddingEventID, "status": q.Status,
		}
	}
	switch q.Status {
	case models.BidQuotationStatusAuditReview:
		notifyRole(roleAudit, data("bid_quotation.awaiting",
			fmt.Sprintf("Price quotation for %s sent for Audit review%s", code, by(byName))))
	case models.BidQuotationStatusCeoReview:
		notifyRole(roleCEO, data("bid_quotation.awaiting",
			fmt.Sprintf("Price quotation for %s sent for CEO approval%s", code, by(byName))))
	case models.BidQuotationStatusSentBack:
		notifyUser(q.OUId, data("bid_quotation.sent_back",
			fmt.Sprintf("Price quotation for %s was sent back%s", code, by(byName))))
	case models.BidQuotationStatusApproved:
		notifyUser(q.OUId, data("bid_quotation.approved",
			fmt.Sprintf("Price quotation for %s was approved%s", code, by(byName))))
	}
}

// notifyPoStep tells whoever a PO now waits on, when its status moved:
// Audit once it is pending approval, the CEO once Audit approves; its owner
// when it is approved or rejected.
func notifyPoStep(before, after *models.PoOrderBook, byName string) {
	if after == nil || (before != nil && before.Status == after.Status) {
		return
	}
	data := func(kind, message string) gin.H {
		return gin.H{"kind": kind, "message": message, "poId": after.ID, "status": after.Status}
	}
	po := strings.TrimSpace(after.PoNumber)
	if po == "" {
		po = fmt.Sprintf("#%d", after.ID)
	}
	switch after.Status {
	case models.PoStatusPendingApproval:
		notifyRole(roleAudit, data("po.awaiting", fmt.Sprintf("PO %s sent for Audit approval%s", po, by(byName))))
	case models.PoStatusPendingCeo:
		notifyRole(roleCEO, data("po.awaiting", fmt.Sprintf("PO %s sent for CEO approval%s", po, by(byName))))
	case models.PoStatusApproved:
		notifyUser(after.OUId, data("po.approved", fmt.Sprintf("PO %s was approved%s", po, by(byName))))
	case models.PoStatusRejected:
		notifyUser(after.OUId, data("po.rejected", fmt.Sprintf("PO %s was rejected%s", po, by(byName))))
	}
}

// notifyRevisionStep tells whoever a Revision Log move now waits on: Audit
// when a revision (item or order-level) is submitted or resubmitted, the
// CEO when Audit passes it on, and the cost sheet's merchant when it is
// approved or sent back — with the approver's comment on a send-back.
func notifyRevisionStep(cs *models.CostSheet, what, status, comment, byName string) {
	base := gin.H{
		"kind":        "costsheet.revision",
		"costSheetId": cs.ID,
		"status":      status,
	}
	msg := func(step string) gin.H {
		data := gin.H{"message": fmt.Sprintf("%s on cost sheet %s %s%s", what, cs.OrderNo, step, by(byName))}
		for k, v := range base {
			data[k] = v
		}
		return data
	}
	switch status {
	case models.RevisionStatusSubmitted, models.RevisionOrderStatusAudit, models.RevisionOrderStatusResendAudit:
		notifyRole(roleAudit, msg("submitted for Audit review"))
	case models.RevisionStatusCeo, models.RevisionOrderStatusCeo, models.RevisionOrderStatusResendCeo:
		notifyRole(roleCEO, msg("sent for CEO approval"))
	case models.RevisionStatusApproved, models.RevisionOrderStatusApproved:
		notifyUser(cs.OUId, msg("approved"))
	case models.RevisionStatusRejected, models.RevisionOrderStatusAuditSentBack, models.RevisionOrderStatusCeoSentBack:
		data := msg("rejected")
		if comment != "" {
			data["message"] = data["message"].(string) + ": " + comment
		}
		notifyUser(cs.OUId, data)
	}
}
