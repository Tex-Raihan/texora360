package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/rbac"
	"backend2/models"
)

// Access groups holding factories: a user limited by factory only reaches
// order book rows whose free-text factory names one of theirs (or none),
// and only their factories on the capacity board.

func seedNamedFactory(t *testing.T, full, short string) uint {
	t.Helper()
	f := models.Factory{FullName: full, ShortName: short}
	require.NoError(t, config.DB.Session(&gorm.Session{SkipHooks: true}).Create(&f).Error)
	return f.ID
}

func TestAccessGroupFactories_OrderBook(t *testing.T) {
	f := newEnforceFixture(t)
	fa := seedNamedFactory(t, "Alpha Knit", "AK")
	seedNamedFactory(t, "Beta Wovens", "BW")

	raw := config.DB.Session(&gorm.Session{SkipHooks: true})
	order := func(factory, style string) uint {
		o := models.OrderBook{BuyerID: f.buyerA, StyleNum: style, Factory: factory}
		o.OUId = f.partial.ID
		require.NoError(t, raw.Create(&o).Error)
		return o.ID
	}
	byShort := order("AK", "STY-AK")
	byFull := order(" alpha knit ", "STY-AK2")
	other := order("BW", "STY-BW")
	unknown := order("Gamma", "STY-G")

	listIDs := func() []uint {
		var page dbmodel.Page[dto.OrderBookSummaryDTO]
		require.NoError(t, json.Unmarshal(f.do(t, f.partial, http.MethodGet, "/orderbook", nil, http.StatusOK), &page))
		ids := []uint{}
		for _, it := range page.Items {
			ids = append(ids, it.ID)
		}
		return ids
	}

	// Buyer-only group: every factory of buyer A.
	require.ElementsMatch(t, []uint{f.orderA, byShort, byFull, other, unknown}, listIDs())

	_, err := rbac.SetAccessGroupFactories(context.Background(), config.DB, 1, f.groupID, []uint{fa})
	require.NoError(t, err)

	// Now buyer A AND factory Alpha Knit; orderA names no factory, so it
	// stays. Buyer B's order is still out on its buyer.
	require.ElementsMatch(t, []uint{f.orderA, byShort, byFull}, listIDs())

	f.do(t, f.partial, http.MethodGet, "/orderbook/"+itoa(byShort), nil, http.StatusOK)
	f.do(t, f.partial, http.MethodGet, "/orderbook/"+itoa(byFull), nil, http.StatusOK)
	f.do(t, f.partial, http.MethodGet, "/orderbook/"+itoa(other), nil, http.StatusForbidden)
	f.do(t, f.partial, http.MethodGet, "/orderbook/"+itoa(unknown), nil, http.StatusForbidden)
	// Moving an order to another factory is refused.
	f.do(t, f.partial, http.MethodPatch, "/orderbook/"+itoa(byShort), map[string]any{"factory": "BW"}, http.StatusForbidden)
}

func TestAccessGroupFactories_API(t *testing.T) {
	f := newEnforceFixture(t)
	fa := seedNamedFactory(t, "Alpha Knit", "AK")
	fb := seedNamedFactory(t, "Beta Wovens", "BW")

	api := f.router.Group("")
	api.Use(authz.AuthMiddleware(f.issuer))
	api.GET("/me/access", controllers.GetMyAccess)
	api.GET("/access-groups/options", controllers.GetAccessGroupOptions)
	api.POST("/access-groups", controllers.PostAccessGroup)
	api.PUT("/access-groups/:id/factories", controllers.PutAccessGroupFactories)

	// Options list every factory.
	var opts rbac.AccessGroupOptions
	require.NoError(t, json.Unmarshal(f.do(t, f.head, http.MethodGet, "/access-groups/options", nil, http.StatusOK), &opts))
	require.Len(t, opts.Factories, 2)
	require.Equal(t, "Alpha Knit", opts.Factories[0].FullName)
	require.Equal(t, "AK", opts.Factories[0].ShortName)

	// Before: limited by buyer only.
	var me controllers.MyAccessResponse
	require.NoError(t, json.Unmarshal(f.do(t, f.partial, http.MethodGet, "/me/access", nil, http.StatusOK), &me))
	require.Equal(t, rbac.AccessLevelPartial, me.Level)
	require.True(t, me.BuyersRestricted)
	require.Equal(t, []uint{f.buyerA}, me.BuyerIDs)
	require.False(t, me.FactoriesRestricted)
	require.Empty(t, me.FactoryIDs)

	path := "/access-groups/" + itoa(f.groupID) + "/factories"
	var g rbac.AccessGroupView
	require.NoError(t, json.Unmarshal(f.do(t, f.head, http.MethodPut, path, map[string]any{"factoryIds": []uint{fb, fa}}, http.StatusOK), &g))
	require.Equal(t, []uint{fa, fb}, g.FactoryIDs)
	require.Equal(t, []uint{f.buyerA}, g.BuyerIDs)

	f.do(t, f.head, http.MethodPut, path, map[string]any{}, http.StatusBadRequest)
	f.do(t, f.head, http.MethodPut, path, map[string]any{"factoryIds": []uint{9999}}, http.StatusUnprocessableEntity)

	require.NoError(t, json.Unmarshal(f.do(t, f.partial, http.MethodGet, "/me/access", nil, http.StatusOK), &me))
	require.True(t, me.FactoriesRestricted)
	require.Equal(t, []uint{fa, fb}, me.FactoryIDs)

	// Create takes factories too.
	var created rbac.AccessGroupView
	require.NoError(t, json.Unmarshal(f.do(t, f.head, http.MethodPost, "/access-groups", map[string]any{
		"name": "Beta floor", "memberRoleId": f.merchandiserRole, "factoryIds": []uint{fb},
	}, http.StatusCreated), &created))
	require.Equal(t, []uint{fb}, created.FactoryIDs)
	require.Empty(t, created.BuyerIDs)
}

func TestAccessGroupFactories_CapacityBoard(t *testing.T) {
	router, issuer := setupCapacityBoardRouter(t)
	require.NoError(t, config.DB.AutoMigrate(&models.User{}))
	geal := seedFactory(t, "GEAL")
	ravn := seedFactory(t, "RAVN")
	buyer := seedBuyer(t, "RedTape")

	seedCapacity(t, geal, 2026, 4, 1000, 70)
	seedCapacity(t, ravn, 2026, 4, 9000, 70)
	seedConfirmed(t, order{Factory: "GEAL", Buyer: buyer, Pcd: "2026-04-10", Qty: 10, Smv: 25, Fob: 5, Cm: 1})
	seedConfirmed(t, order{Factory: "RAVN", Buyer: buyer, Pcd: "2026-04-10", Qty: 99, Smv: 25, Fob: 5, Cm: 1})
	seedConfirmed(t, order{Factory: "Nowhere", Buyer: buyer, Pcd: "2026-04-10", Qty: 5, Smv: 25, Fob: 5, Cm: 1})

	// getBoard asks as user 7: make them a Merchandiser.
	raw := config.DB.Session(&gorm.Session{SkipHooks: true})
	m7 := models.User{Name: "m7", Email: "m7@example.com", Role: "Merchandiser"}
	m7.ID = 7
	require.NoError(t, raw.Create(&m7).Error)

	factoryIDs := func(fs []dto.CapacityBoardFactoryDTO) []uint {
		out := []uint{}
		for _, f := range fs {
			out = append(out, f.ID)
		}
		return out
	}

	// No group: every factory.
	board := getBoard(t, router, issuer, "?year=2026")
	require.ElementsMatch(t, []uint{geal, ravn}, factoryIDs(board.Factories))
	require.InDelta(t, 10000.0, board.Months[0].CapacityMinutes, 1e-6)
	require.Equal(t, 1, board.UnmatchedBookings)

	var role rbac.Role
	require.NoError(t, config.DB.Where("name = ?", "Merchandiser").First(&role).Error)
	_, err := rbac.CreateAccessGroup(context.Background(), config.DB, 1, rbac.AccessGroupInput{
		Name: "GEAL floor", MemberRoleID: role.ID, FactoryIDs: []uint{geal}, MemberIDs: []uint{7},
	})
	require.NoError(t, err)

	board = getBoard(t, router, issuer, "?year=2026")
	require.Equal(t, []uint{geal}, factoryIDs(board.Factories), "factory options: theirs only")
	require.InDelta(t, 1000.0, board.Months[0].CapacityMinutes, 1e-6, "totals leave RAVN out")
	require.Equal(t, 10.0, board.BuyerWise.GrandTotal.Total.Qty)
	require.Zero(t, board.UnmatchedBookings)
	for _, row := range board.Heatmap.Rows {
		require.Equal(t, geal, row.FactoryID)
	}

	// Asking for a factory outside their groups shows nothing of it.
	board = getBoard(t, router, issuer, "?year=2026&factoryId="+itoa(ravn))
	require.Zero(t, board.Months[0].CapacityMinutes)
	require.Zero(t, board.BuyerWise.GrandTotal.Total.Qty)

	year := getBoardYear(t, router, issuer, "?year=2026")
	require.Equal(t, []uint{geal}, factoryIDs(year.Factories))
	require.Len(t, year.Scopes, 2, "the all-factories scope plus GEAL")
	require.InDelta(t, 1000.0, year.Scopes[0].Months[0].CapacityMinutes, 1e-6, "the total is theirs only")
	require.Zero(t, year.UnmatchedBookings)

	// Someone in no group still sees everything.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 8, "Merchandiser", http.MethodGet, "/api/capacity-board?year=2026", nil))
	require.Equal(t, http.StatusOK, w.Code)
	var headBoard dto.CapacityBoardDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &headBoard))
	require.ElementsMatch(t, []uint{geal, ravn}, factoryIDs(headBoard.Factories))
}
