package controllers

import (
	"context"
	"testing"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/authn"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"
)

// #1464: the workflow boards' topics are open to staff, and every step tells
// the role it now waits on (and the owner when it comes back to them).

func TestAuthorizeTopic_WorkflowTopicsOpenToStaff(t *testing.T) {
	ctx := context.Background()
	staff := &authn.Claims{UserID: 9, Role: "IE"}
	supplier := &authn.Claims{UserID: 10, Role: rbac.RoleSupplier}
	for _, topic := range []string{
		"uns_pool:all", "item_group:all", "uns_verification:all",
		"supplier:all", "material_request:all", "sap:all",
	} {
		if !authorizeTopic(ctx, staff, topic) {
			t.Errorf("staff should get %s", topic)
		}
		if authorizeTopic(ctx, supplier, topic) {
			t.Errorf("a supplier should not get %s", topic)
		}
	}
	// A role's feed only comes through /events/notifications, with the
	// caller's own role.
	if authorizeTopic(ctx, staff, "role:ie") || authorizeTopic(ctx, staff, "role:ceo") {
		t.Error("role topics must not be open through /events")
	}
}

// listen subscribes to topics on a fresh hub and returns a function that
// drains what was published so far.
func listen(t *testing.T, topics ...string) func() []sse.Event {
	t.Helper()
	previous := eventHub
	InitSSE(sse.NewHub())
	t.Cleanup(func() { InitSSE(previous) })
	ch, unsubscribe := eventHub.Subscribe(topics)
	t.Cleanup(unsubscribe)
	return func() []sse.Event {
		var out []sse.Event
		for {
			select {
			case e := <-ch:
				out = append(out, e)
			default:
				return out
			}
		}
	}
}

// notifications is the bell notifications in events, by topic.
func notifications(events []sse.Event) map[string][]gin.H {
	out := map[string][]gin.H{}
	for _, e := range events {
		if e.Name == "notification" {
			out[e.Topic] = append(out[e.Topic], e.Data.(gin.H))
		}
	}
	return out
}

func TestNotify_CostSheetStepsReachTheNextRole(t *testing.T) {
	drain := listen(t, "role:ie", "role:audit", "role:ceo", sse.TopicUser(5))
	var cs models.CostSheet
	cs.OrderNo = "G26-13"
	cs.ID, cs.OUId, cs.UpdatedByName = 7, 5, "Rahim"

	steps := []struct {
		from, to, role, message string
	}{
		{models.CostSheetStatusCreated, models.CostSheetStatusIeReview, "role:ie", "Cost sheet G26-13 submitted for IE review by Rahim"},
		{models.CostSheetStatusIeReview, models.CostSheetStatusAuditReview, "role:audit", "Cost sheet G26-13 sent for Audit review by Rahim"},
		{models.CostSheetStatusAuditReview, models.CostSheetStatusCeoReview, "role:ceo", "Cost sheet G26-13 sent for CEO approval by Rahim"},
		{models.CostSheetStatusIeSentBack, models.CostSheetStatusIeResend, "role:ie", "Cost sheet G26-13 submitted for IE review by Rahim"},
	}
	for _, s := range steps {
		cs.Status = s.to
		publishCostSheetStatusChange(&cs, s.from)
		got := notifications(drain())
		if len(got[s.role]) != 1 || got[s.role][0]["message"] != s.message {
			t.Errorf("%s → %s: want one %q on %s, got %v", s.from, s.to, s.message, s.role, got)
		}
		if got[s.role][0]["costSheetId"] != uint(7) {
			t.Errorf("%s: the notification should name the cost sheet", s.to)
		}
		if len(got) != 2 || len(got[sse.TopicUser(5)]) != 1 {
			t.Errorf("%s: only that role and the owner hear about it, got %v", s.to, got)
		}
	}

	// A send-back and the final approval go to the owner only.
	for _, to := range []string{models.CostSheetStatusIeSentBack, models.CostSheetStatusCeoApproved} {
		cs.Status = to
		publishCostSheetStatusChange(&cs, models.CostSheetStatusCeoReview)
		got := notifications(drain())
		if len(got) != 1 || len(got[sse.TopicUser(5)]) != 1 {
			t.Errorf("%s: only the owner hears about it, got %v", to, got)
		}
	}

	// Saving without a status change tells nobody.
	publishCostSheetStatusChange(&cs, cs.Status)
	if got := drain(); len(got) != 0 {
		t.Errorf("no status change, no events: %v", got)
	}
}

func TestNotify_QuotationAndPoSteps(t *testing.T) {
	drain := listen(t, "role:audit", "role:ceo", sse.TopicUser(3))

	q := &models.BidQuotation{BiddingEventID: 7}
	q.ID, q.OUId = 2, 3
	for _, s := range []struct{ status, topic, message string }{
		{models.BidQuotationStatusAuditReview, "role:audit", "Price quotation for BE-0007 sent for Audit review by Sumon"},
		{models.BidQuotationStatusCeoReview, "role:ceo", "Price quotation for BE-0007 sent for CEO approval by Sumon"},
		{models.BidQuotationStatusSentBack, sse.TopicUser(3), "Price quotation for BE-0007 was sent back by Sumon"},
		{models.BidQuotationStatusApproved, sse.TopicUser(3), "Price quotation for BE-0007 was approved by Sumon"},
	} {
		q.Status = s.status
		notifyQuotationStep(q, "Sumon")
		got := notifications(drain())
		if len(got) != 1 || len(got[s.topic]) != 1 || got[s.topic][0]["message"] != s.message {
			t.Errorf("%s: want %q on %s, got %v", s.status, s.message, s.topic, got)
		}
	}
	q.Status = models.BidQuotationStatusDraft
	notifyQuotationStep(q, "Sumon")
	if got := drain(); len(got) != 0 {
		t.Errorf("a draft tells nobody: %v", got)
	}

	before := &models.PoOrderBook{Status: models.PoStatusDraft}
	po := &models.PoOrderBook{PoNumber: "PO-88"}
	po.ID, po.OUId = 4, 3
	for _, s := range []struct{ status, topic, message string }{
		{models.PoStatusPendingApproval, "role:audit", "PO PO-88 sent for Audit approval by Nadia"},
		{models.PoStatusPendingCeo, "role:ceo", "PO PO-88 sent for CEO approval by Nadia"},
		{models.PoStatusApproved, sse.TopicUser(3), "PO PO-88 was approved by Nadia"},
		{models.PoStatusRejected, sse.TopicUser(3), "PO PO-88 was rejected by Nadia"},
	} {
		po.Status = s.status
		notifyPoStep(before, po, "Nadia")
		got := notifications(drain())
		if len(got) != 1 || len(got[s.topic]) != 1 || got[s.topic][0]["message"] != s.message {
			t.Errorf("%s: want %q on %s, got %v", s.status, s.message, s.topic, got)
		}
	}
	// An edit that leaves the status where it was tells nobody.
	notifyPoStep(&models.PoOrderBook{Status: po.Status}, po, "Nadia")
	if got := drain(); len(got) != 0 {
		t.Errorf("no status change, no notification: %v", got)
	}
}

func TestTopicRole(t *testing.T) {
	if got := sse.TopicRole(" Audit "); got != "role:audit" {
		t.Errorf("TopicRole = %q", got)
	}
	if got := sse.TopicRole(""); got != "" {
		t.Errorf("no role, no topic: %q", got)
	}
}
