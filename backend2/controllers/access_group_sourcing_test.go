package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authz"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// Access groups on the Sourcing side: a partial user's USN Pool, Item's
// Groups and the :id routes only reach their buyers' lines and groups.
func TestAccessGroupEnforcement_Sourcing(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	// The routes as routes.go registers them, with the reach middleware.
	router.GET("/guarded/uns-pool/:id/status", authz.AuthMiddleware(issuer), controllers.RequireUsnBuyerReach, controllers.GetUnsStatus)
	router.GET("/guarded/item-groups/:id/suggestions", authz.AuthMiddleware(issuer), controllers.RequireItemGroupBuyerReach, controllers.GetItemGroupSuggestions)

	ctx := context.Background()
	raw := config.DB.Session(&gorm.Session{SkipHooks: true})
	partial := models.User{UserId: uuid.New(), Name: "p", Email: "p@example.com", Role: "Merchandiser", Status: "active"}
	require.NoError(t, raw.Create(&partial).Error)

	alpha, bravo := seedReadyBuyer(t, "Alpha"), seedReadyBuyer(t, "Bravo")
	pcd := time.Now().AddDate(0, 0, 10).Format(time.DateOnly)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", pcd)
	seedSheet(t, 2, models.CostSheetStatusCeoApproved, "Factory 1", pcd)
	require.NoError(t, config.DB.Exec("UPDATE cost_sheets SET buyer_id = ? WHERE id = 1", alpha).Error)
	require.NoError(t, config.DB.Exec("UPDATE cost_sheets SET buyer_id = ? WHERE id = 2", bravo).Error)
	lineA := seedLine(t, 1, "fabric", "F1-AAAA", "Cotton", 10, 1, true)
	lineB := seedLine(t, 2, "fabric", "F2-BBBB", "Cotton", 10, 1, true)
	lineB2 := seedLine(t, 2, "trim", "T2-CCCC", "Button", 10, 1, true)
	lineB3 := seedLine(t, 2, "trim", "T2-DDDD", "Zip", 10, 1, true)

	// Groups: a nominated one of Bravo's, and a non-nominated (buyer 0) one
	// mixing an Alpha and a Bravo line, and a non-nominated one holding
	// Bravo only.
	group := func(code, category, name, kind string, buyerID uint, items ...uint) uint {
		g := models.ItemGroup{Code: code, Category: category, ItemName: name, ItemNameKey: models.ItemGroupNameKey(name),
			Kind: kind, BuyerID: buyerID, Status: models.ItemGroupStatusOpen, SupplierKey: code}
		require.NoError(t, raw.Create(&g).Error)
		for _, it := range items {
			require.NoError(t, raw.Create(&models.ItemGroupMember{ItemGroupID: g.ID, ItemID: it}).Error)
		}
		return g.ID
	}
	bravoOnly := group("G-B", "trim", "Button", sourcing.NominationVerified, bravo, lineB2)
	mixed := group("G-M", "fabric", "Cotton", sourcing.NominationNonNominated, 0, lineA, lineB)
	bravoMixed := group("G-BM", "trim", "Zip", sourcing.NominationNonNominated, 0, lineB3)

	// lineA and lineB are grouped now; put two fresh pool lines back.
	poolA := seedLine(t, 1, "mis", "M1-EEEE", "Label", 10, 1, true)
	poolB := seedLine(t, 2, "mis", "M2-FFFF", "Tag", 10, 1, true)

	var merch rbac.Role
	require.NoError(t, config.DB.Where("name = ?", "Merchandiser").First(&merch).Error)
	_, err := rbac.CreateAccessGroup(ctx, config.DB, 1, rbac.AccessGroupInput{
		Name: "Alpha", MemberRoleID: merch.ID, BuyerIDs: []uint{alpha}, MemberIDs: []uint{partial.ID},
	})
	require.NoError(t, err)

	get := func(path string, want int) []byte {
		return sapDo(t, router, authedRequest(issuer, partial.ID, "Merchandiser", http.MethodGet, path, nil), want).Body.Bytes()
	}

	// USN Pool: Alpha's line only.
	var pool struct {
		Items      []sourcing.Line `json:"items"`
		TotalCount int64           `json:"totalCount"`
	}
	require.NoError(t, json.Unmarshal(get("/uns-pool", http.StatusOK), &pool))
	require.EqualValues(t, 1, pool.TotalCount)
	require.Equal(t, poolA, pool.Items[0].ItemID)

	// Item's Groups: the mixed group (it holds an Alpha line), not Bravo's.
	var groups groupPage
	require.NoError(t, json.Unmarshal(get("/item-groups", http.StatusOK), &groups))
	require.EqualValues(t, 1, groups.TotalCount)
	require.Equal(t, mixed, groups.Items[0].ID)

	// The :id routes.
	get("/guarded/uns-pool/"+itoa(poolA)+"/status", http.StatusOK)
	get("/guarded/uns-pool/"+itoa(poolB)+"/status", http.StatusForbidden)
	get("/guarded/item-groups/"+itoa(mixed)+"/suggestions", http.StatusOK)
	get("/guarded/item-groups/"+itoa(bravoOnly)+"/suggestions", http.StatusForbidden)
	get("/guarded/item-groups/"+itoa(bravoMixed)+"/suggestions", http.StatusForbidden)
	get("/guarded/uns-pool/99999/status", http.StatusNotFound) // unknown: the handler's own 404
}
