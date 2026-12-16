package controllers

import (
	"context"
	"fmt"
	"testing"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// The bidding topics are open to any staff caller, as their GET endpoints
// are; never to a supplier, and an unknown resource stays refused.
func TestAuthorizeTopic_BiddingTopicsOpenToStaff(t *testing.T) {
	ctx := context.Background()
	staff := &authn.Claims{UserID: 9, Role: "Merchandiser"}
	supplier := &authn.Claims{UserID: 10, Role: rbac.RoleSupplier}
	for _, topic := range []string{"bidding_event:all", "bidding_offer:all", "bidding_invite:all"} {
		if !authorizeTopic(ctx, staff, topic) {
			t.Errorf("staff should get %s", topic)
		}
		if authorizeTopic(ctx, supplier, topic) {
			t.Errorf("a supplier should not get %s", topic)
		}
	}
	if authorizeTopic(ctx, staff, "bidding_secret:all") {
		t.Error("an unknown resource must stay refused")
	}
}

func TestAuthorizeTopic_BiddingInviteRecordOpenOnlyToStaff(t *testing.T) {
	config.DB = testutil.SetupDB(t, &models.BiddingInvite{})
	invite := models.BiddingInvite{
		BiddingEventID: 1,
		SupplierID:     2,
		SupplierName:   "Mill",
		Source:         models.BiddingInviteSourceSystem,
	}
	if err := config.DB.Create(&invite).Error; err != nil {
		t.Fatal(err)
	}
	topic := "biddinginvite:" + fmt.Sprint(invite.ID)
	if !authorizeTopic(context.Background(), &authn.Claims{UserID: 9, Role: "Source"}, topic) {
		t.Fatal("staff should be able to subscribe to a visible bidding invite")
	}
	if authorizeTopic(context.Background(), &authn.Claims{UserID: 10, Role: rbac.RoleSupplier}, topic) {
		t.Fatal("supplier must use its ownership-checked portal SSE endpoint")
	}
}
