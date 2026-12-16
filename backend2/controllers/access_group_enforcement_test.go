package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// Access groups (task 3): a partial user only reaches rows of their groups'
// buyers, on lists, row checks and creates; a head is unaffected.

type enforceFixture struct {
	router           *gin.Engine
	issuer           *authn.TokenIssuer
	partial, head    models.User
	buyerA, buyerB   uint
	sheetA, sheetB   uint
	orderA, orderB   uint
	groupID          uint
	merchandiserRole uint
}

func newEnforceFixture(t *testing.T) *enforceFixture {
	t.Helper()
	gin.SetMode(gin.TestMode)
	tables := append(models.BuyerModels(), rbac.AccessModels()...)
	tables = append(tables, rbac.AccessGroupModels()...)
	tables = append(tables, &models.User{}, &models.CostSheet{}, &models.CostSheetMessage{}, &models.Activity{},
		&models.Item{}, &models.ItemSets{}, &models.OrderBreak{}, &models.OrderBook{}, &models.PoOrderBook{},
		&models.FeasibilityModel{}, &models.FeasibilitySubModel{}, &models.PriceQuotation{}, &models.PI{},
		&models.ReviewInformation{}, &models.FileApproval{}, &models.Factory{})
	db := testutil.SetupDB(t, tables...)
	config.DB = db
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	f := &enforceFixture{issuer: authn.NewTokenIssuer("test-secret", time.Hour)}
	gc := controllers.NewGenericControllers(db)
	f.router = gin.New()
	api := f.router.Group("")
	api.Use(authz.AuthMiddleware(f.issuer))
	api.GET("/cost-sheets/summary", controllers.GetCostSheetSummaries)
	api.GET("/cost-sheets/:id", controllers.GetCostSheet)
	api.POST("/cost-sheets", controllers.CreateCostSheet)
	api.PATCH("/cost-sheets/:id", controllers.PatchCostSheet)
	gc.OrderBooks.RegisterRoutes(api, "/orderbook")
	api.GET("/buyers/summary", controllers.GetBuyerSummaries)
	api.GET("/buyers/:id", controllers.RequireBuyerReach, controllers.GetBuyer)

	raw := db.Session(&gorm.Session{SkipHooks: true})
	user := func(name string) models.User {
		u := models.User{UserId: uuid.New(), Name: name, Email: name + "@example.com", Role: "Merchandiser", Status: "active"}
		require.NoError(t, raw.Create(&u).Error)
		return u
	}
	f.partial, f.head = user("partial"), user("head")
	f.buyerA, f.buyerB = seedReadyBuyer(t, "Alpha"), seedReadyBuyer(t, "Bravo")

	// The partial user owns a sheet and an order of each buyer, so only the
	// buyer filter can keep B's away from them.
	sheet := func(buyerID uint, name string) uint {
		id := buyerID
		cs := models.CostSheet{Order: models.Order{Buyer: name}, PublicID: uuid.New(), BuyerID: &id}
		cs.OUId = f.partial.ID
		require.NoError(t, raw.Create(&cs).Error)
		return cs.ID
	}
	f.sheetA, f.sheetB = sheet(f.buyerA, "Alpha"), sheet(f.buyerB, "Bravo")
	order := func(buyerID uint, style string) uint {
		o := models.OrderBook{BuyerID: buyerID, StyleNum: style}
		o.OUId = f.partial.ID
		require.NoError(t, raw.Create(&o).Error)
		return o.ID
	}
	f.orderA, f.orderB = order(f.buyerA, "STY-A"), order(f.buyerB, "STY-B")

	var role rbac.Role
	require.NoError(t, db.Where("name = ?", "Merchandiser").First(&role).Error)
	f.merchandiserRole = role.ID
	g, err := rbac.CreateAccessGroup(ctx, db, 1, rbac.AccessGroupInput{
		Name: "Alpha team", MemberRoleID: role.ID, BuyerIDs: []uint{f.buyerA}, MemberIDs: []uint{f.partial.ID},
	})
	require.NoError(t, err)
	f.groupID = g.ID
	return f
}

func (f *enforceFixture) do(t *testing.T, u models.User, method, path string, body any, want int) []byte {
	t.Helper()
	return doActivityRequest(t, f.router, activityRequest(f.issuer, u.ID, u.Name, u.Role, method, path, body), want).Body.Bytes()
}

func (f *enforceFixture) sheetIDs(t *testing.T, u models.User) []uint {
	t.Helper()
	var rows []dto.CostSheetSummaryDTO
	require.NoError(t, json.Unmarshal(f.do(t, u, http.MethodGet, "/cost-sheets/summary", nil, http.StatusOK), &rows))
	ids := []uint{}
	for _, r := range rows {
		ids = append(ids, r.ID)
	}
	return ids
}

func TestAccessGroupEnforcement_CostSheetList(t *testing.T) {
	f := newEnforceFixture(t)
	require.Equal(t, []uint{f.sheetA}, f.sheetIDs(t, f.partial), "partial: own sheets of their buyers only")

	// Leaving the group makes them head again, on the next request.
	_, err := rbac.SetAccessGroupMembers(context.Background(), config.DB, 1, f.groupID, []uint{})
	require.NoError(t, err)
	require.ElementsMatch(t, []uint{f.sheetA, f.sheetB}, f.sheetIDs(t, f.partial))
}

func TestAccessGroupEnforcement_CostSheetRowChecks(t *testing.T) {
	f := newEnforceFixture(t)
	f.do(t, f.partial, http.MethodGet, "/cost-sheets/"+itoa(f.sheetA), nil, http.StatusOK)
	f.do(t, f.partial, http.MethodGet, "/cost-sheets/"+itoa(f.sheetB), nil, http.StatusForbidden)
	f.do(t, f.partial, http.MethodPatch, "/cost-sheets/"+itoa(f.sheetB), map[string]any{"style": "x"}, http.StatusForbidden)
	// Moving their own sheet to a buyer outside their groups.
	f.do(t, f.partial, http.MethodPatch, "/cost-sheets/"+itoa(f.sheetA), map[string]any{"buyerId": f.buyerB}, http.StatusForbidden)
}

func TestAccessGroupEnforcement_CostSheetCreate(t *testing.T) {
	f := newEnforceFixture(t)
	body := func(buyerID uint) map[string]any {
		return map[string]any{"buyerId": buyerID, "style": "NEW-1", "orderQty": 100}
	}
	w := f.do(t, f.partial, http.MethodPost, "/cost-sheets", body(f.buyerB), http.StatusForbidden)
	require.Contains(t, string(w), "buyer_not_in_group")
	f.do(t, f.partial, http.MethodPost, "/cost-sheets", body(f.buyerA), http.StatusCreated)
}

func TestAccessGroupEnforcement_GenericOrderBook(t *testing.T) {
	f := newEnforceFixture(t)
	var page dbmodel.Page[dto.OrderBookSummaryDTO]
	require.NoError(t, json.Unmarshal(f.do(t, f.partial, http.MethodGet, "/orderbook", nil, http.StatusOK), &page))
	require.Len(t, page.Items, 1)
	require.Equal(t, f.orderA, page.Items[0].ID)
	require.EqualValues(t, 1, page.TotalCount)

	f.do(t, f.partial, http.MethodGet, "/orderbook/"+itoa(f.orderA), nil, http.StatusOK)
	f.do(t, f.partial, http.MethodGet, "/orderbook/"+itoa(f.orderB), nil, http.StatusForbidden)
	f.do(t, f.partial, http.MethodPatch, "/orderbook/"+itoa(f.orderA), map[string]any{"buyerId": f.buyerB}, http.StatusForbidden)
}

func TestAccessGroupEnforcement_Buyers(t *testing.T) {
	f := newEnforceFixture(t)
	ids := func(u models.User) []uint {
		var rows []map[string]any
		require.NoError(t, json.Unmarshal(f.do(t, u, http.MethodGet, "/buyers/summary", nil, http.StatusOK), &rows))
		out := []uint{}
		for _, r := range rows {
			out = append(out, uint(r["id"].(float64)))
		}
		return out
	}
	require.Equal(t, []uint{f.buyerA}, ids(f.partial))
	require.ElementsMatch(t, []uint{f.buyerA, f.buyerB}, ids(f.head))

	f.do(t, f.partial, http.MethodGet, "/buyers/"+itoa(f.buyerA), nil, http.StatusOK)
	f.do(t, f.partial, http.MethodGet, "/buyers/"+itoa(f.buyerB), nil, http.StatusForbidden)
	f.do(t, f.head, http.MethodGet, "/buyers/"+itoa(f.buyerB), nil, http.StatusOK)
}

func TestAccessGroupEnforcement_HeadUnaffected(t *testing.T) {
	f := newEnforceFixture(t)
	// The head owns nothing, so they see nothing of their own — but nothing
	// they can reach is refused for its buyer.
	f.do(t, f.head, http.MethodPost, "/cost-sheets", map[string]any{"buyerId": f.buyerB, "style": "H-1", "orderQty": 1}, http.StatusCreated)
}
