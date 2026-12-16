package controllers_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

func setupOrderBookDeleteRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, append(models.BuyerModels(),
		&models.OrderBook{}, &models.PoOrderBook{}, &models.PoChangeRequest{},
		&models.RevisionLogUpdateOrder{}, &models.Factory{}, &models.CostSheet{}, &models.Item{},
		&models.ItemSets{}, &models.OrderBreak{}, &models.FeasibilityModel{}, &models.FeasibilitySubModel{},
		&models.FileApproval{}, &models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
	)...)
	config.DB = db
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	gc := controllers.NewGenericControllers(db)
	router := gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	gc.OrderBooks.RegisterRoutes(protected, "/orderbook")
	protected.POST("/po-orderbook", controllers.CreatePoOrderBook)
	return router, issuer
}

// TestOrderBookDelete_CascadesToAllChildren: deleting an order soft-deletes
// its POs (an Approved one included), their change requests, its revision
// logs and its cost sheet with that sheet's items — and the PO number is
// free to use again on a new order of the same buyer.
func TestOrderBookDelete_CascadesToAllChildren(t *testing.T) {
	router, issuer := setupOrderBookDeleteRouter(t)
	buyer := poBuyer(t, "Trutex")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-DEL")
	other := createOrderBook(t, router, issuer, 7, buyer, "STY-KEEP")
	createPo(t, router, issuer, 7, buyer, order, "PO-DUP-1", "2026-12-01", "2026-12-20")
	createPo(t, router, issuer, 7, buyer, other, "PO-KEEP-1", "2026-12-01", "2026-12-20")

	db := config.DB
	var po models.PoOrderBook
	require.NoError(t, db.Where("po_number = ?", "PO-DUP-1").Take(&po).Error)
	require.NoError(t, db.Model(&po).UpdateColumn("status", models.PoStatusApproved).Error)

	// Seed the child rows directly; their validation hooks aren't what's
	// under test here.
	raw := db.Session(&gorm.Session{SkipHooks: true})
	cr := models.PoChangeRequest{PoID: po.ID, OrderBookID: order}
	require.NoError(t, raw.Create(&cr).Error)
	sheet := models.CostSheet{OrderBookID: &order}
	require.NoError(t, raw.Create(&sheet).Error)
	item := models.Item{CostSheetID: sheet.ID}
	require.NoError(t, raw.Create(&item).Error)
	rev := models.RevisionLogUpdateOrder{CostSheetID: sheet.ID, OrderBookID: order}
	require.NoError(t, raw.Create(&rev).Error)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodDelete, "/api/orderbook/"+itoa(order), nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())

	count := func(model any, where string, args ...any) int64 {
		var n int64
		require.NoError(t, db.Model(model).Where(where, args...).Count(&n).Error)
		return n
	}
	require.Zero(t, count(&models.PoOrderBook{}, "order_book_id = ?", order))
	require.Zero(t, count(&models.PoChangeRequest{}, "id = ?", cr.ID))
	require.Zero(t, count(&models.CostSheet{}, "id = ?", sheet.ID))
	require.Zero(t, count(&models.Item{}, "id = ?", item.ID))
	require.Zero(t, count(&models.RevisionLogUpdateOrder{}, "id = ?", rev.ID))
	// Soft-deleted, not hard-deleted.
	var n int64
	require.NoError(t, db.Unscoped().Model(&models.PoOrderBook{}).Where("order_book_id = ? AND deleted_at IS NOT NULL", order).Count(&n).Error)
	require.EqualValues(t, 1, n)
	// The other order's PO is untouched.
	require.EqualValues(t, 1, count(&models.PoOrderBook{}, "order_book_id = ?", other))

	// The number is free again: re-entering it on a new order succeeds.
	fresh := createOrderBook(t, router, issuer, 7, buyer, "STY-NEW")
	createPo(t, router, issuer, 7, buyer, fresh, "PO-DUP-1", "2026-12-01", "2026-12-20")
}
