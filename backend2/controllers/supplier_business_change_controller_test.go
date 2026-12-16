package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupBusinessChangeRouter wires sign-up, the portal's Business
// Configuration change routes and staff's review routes the way routes.go
// does.
func setupBusinessChangeRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, &models.User{}, &models.RefreshToken{},
		&models.Supplier{}, &models.SupplierBusinessConfig{},
		&models.SupplierBusinessConfigChange{}, &models.SupplierBusinessConfigChangeStep{},
		&models.SupplierCertification{}, &models.SupplierNomination{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{},
		&rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{}, &rbac.RolePermissionTemplate{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))
	t.Cleanup(controllers.SetSupplierOtp(testSupplierOtp))
	t.Cleanup(controllers.StubSupplierOtpEmail(func(string, string, time.Duration) error { return nil }))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	controllers.InitAuth(issuer)

	router := gin.New()
	router.POST("/supplier/register", controllers.SupplierRegister)
	router.POST("/supplier/verify-otp", controllers.SupplierVerifyOtp)

	portal := router.Group("/supplier-portal")
	portal.Use(authz.AuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	portal.GET("/me", controllers.GetMySupplier)
	portal.GET("/me/business-config-changes", controllers.GetMyBusinessConfigChanges)
	portal.POST("/me/business-config-changes", controllers.PostMyBusinessConfigChange)
	portal.DELETE("/me/business-config-changes/:id", controllers.DeleteMyBusinessConfigChange)

	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/suppliers/:id/business-config-changes", controllers.GetSupplierBusinessConfigChanges)
	write := staff.Group("")
	write.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierWrite))
	write.PUT("/suppliers/:id", controllers.UpdateSupplier)
	review := staff.Group("")
	review.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierApprove))
	review.POST("/suppliers/:id/business-config-changes/review", controllers.ReviewSupplierBusinessConfigChanges)
	return router, issuer
}

// activePortalSupplier is a signed-up supplier already approved, with a
// Woven Fabric row and a Zipper row.
func activePortalSupplier(t *testing.T, router *gin.Engine) (portalSupplier, []models.SupplierBusinessConfig) {
	t.Helper()
	s := signUpSupplier(t, router, "Fabric Supplier", "fabric@supplier.test")
	require.NoError(t, config.DB.Exec("UPDATE suppliers SET status = ? WHERE id = ?",
		models.SupplierStatusActive, s.supplierID).Error)
	rows := []models.SupplierBusinessConfig{
		{SupplierID: s.supplierID, ItemCategory: "fabric", ItemSubCategory: "Woven Fabric", ItemName: "Woven Fabric",
			MonthlyCapacityQty: 1000000, Unit: "Yard"},
		{SupplierID: s.supplierID, ItemCategory: "trim", ItemSubCategory: "Zipper", ItemName: "Zipper",
			MonthlyCapacityQty: 30000, Unit: "Piece (PC)"},
	}
	require.NoError(t, config.DB.Create(&rows).Error)
	return s, rows
}

func liveRows(t *testing.T, supplierID uint) []models.SupplierBusinessConfig {
	t.Helper()
	var rows []models.SupplierBusinessConfig
	require.NoError(t, config.DB.Where("supplier_id = ?", supplierID).Order("id ASC").Find(&rows).Error)
	return rows
}

func requestChange(t *testing.T, router *gin.Engine, s portalSupplier, body map[string]any, want int) models.SupplierBusinessConfigChange {
	t.Helper()
	w := serve(router, portalRequest(s, http.MethodPost, "/supplier-portal/me/business-config-changes", body))
	require.Equal(t, want, w.Code, w.Body.String())
	var ch models.SupplierBusinessConfigChange
	if want == http.StatusCreated {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &ch))
	}
	return ch
}

func reviewChanges(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, role string, supplierID uint,
	body map[string]any, want int) {
	t.Helper()
	path := fmt.Sprintf("/suppliers/%d/business-config-changes/review", supplierID)
	w := serve(router, authedRequest(issuer, 7, role, http.MethodPost, path, body))
	require.Equal(t, want, w.Code, w.Body.String())
}

func changeStatus(t *testing.T, id uint) models.SupplierBusinessConfigChange {
	t.Helper()
	var ch models.SupplierBusinessConfigChange
	require.NoError(t, config.DB.Preload("Steps").First(&ch, id).Error)
	return ch
}

// An add, an edit and a delete each go Source -> Audit -> CEO, and only the
// CEO's approval reaches the live rows (which bid matching reads).
func TestBusinessChange_ApprovalTrailAppliesOnlyAtCeo(t *testing.T) {
	router, issuer := setupBusinessChangeRouter(t)
	s, rows := activePortalSupplier(t, router)

	add := requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "fabric", "itemSubCategory": "Knit Fabric", "itemName": "Knit Fabric",
		"monthlyCapacityQty": 500000, "unit": "Yard",
	}, http.StatusCreated)
	require.Equal(t, models.BusinessChangePendingSource, add.Status)
	edit := requestChange(t, router, s, map[string]any{
		"action": "edit", "configId": rows[1].ID, "itemCategory": "trim", "itemSubCategory": "Zipper",
		"itemType": "Metal", "itemName": "Metal Zipper", "monthlyCapacityQty": 45000, "unit": "Piece (PC)",
	}, http.StatusCreated)
	del := requestChange(t, router, s, map[string]any{"action": "delete", "configId": rows[0].ID}, http.StatusCreated)
	require.Equal(t, "Woven Fabric", del.ItemName, "a delete carries the row it removes")

	ids := []uint{add.ID, edit.ID, del.ID}
	approve := map[string]any{"ids": ids, "decision": "approve"}

	// Out of order: Audit and the CEO can't take Source's step.
	reviewChanges(t, router, issuer, "Audit", s.supplierID, approve, http.StatusConflict)
	reviewChanges(t, router, issuer, "CEO", s.supplierID, approve, http.StatusConflict)
	reviewChanges(t, router, issuer, "Merchandiser", s.supplierID, approve, http.StatusForbidden)

	reviewChanges(t, router, issuer, "Source", s.supplierID, approve, http.StatusOK)
	require.Equal(t, models.BusinessChangePendingAudit, changeStatus(t, add.ID).Status)
	reviewChanges(t, router, issuer, "Audit", s.supplierID, approve, http.StatusOK)
	require.Equal(t, models.BusinessChangePendingCeo, changeStatus(t, add.ID).Status)

	// Still the approved rows, untouched.
	before := liveRows(t, s.supplierID)
	require.Len(t, before, 2)
	require.Equal(t, "Zipper", before[1].ItemName)

	reviewChanges(t, router, issuer, "CEO", s.supplierID, approve, http.StatusOK)
	after := liveRows(t, s.supplierID)
	require.Len(t, after, 2, "Woven removed, Knit added")
	require.Equal(t, rows[1].ID, after[0].ID, "the edit kept its row")
	require.Equal(t, "Metal Zipper", after[0].ItemName)
	require.Equal(t, 45000, after[0].MonthlyCapacityQty)
	require.Equal(t, "Knit Fabric", after[1].ItemName)
	require.Equal(t, "Yard", after[1].Unit)

	done := changeStatus(t, add.ID)
	require.Equal(t, models.BusinessChangeApproved, done.Status)
	require.NotNil(t, done.DecidedAt)
	require.NotNil(t, done.ConfigID)
	require.Equal(t, after[1].ID, *done.ConfigID)
	require.Len(t, done.Steps, 4, "requested, Source, Audit, CEO")

	// Already decided: nothing more to approve.
	reviewChanges(t, router, issuer, "CEO", s.supplierID, approve, http.StatusConflict)
}

// Any step may reject, with a reason; the live row stays as it was.
func TestBusinessChange_RejectNeedsReasonAtAnyStep(t *testing.T) {
	router, issuer := setupBusinessChangeRouter(t)
	s, rows := activePortalSupplier(t, router)

	edit := requestChange(t, router, s, map[string]any{
		"action": "edit", "configId": rows[0].ID, "itemCategory": "fabric", "itemSubCategory": "Woven Fabric",
		"itemName": "Woven Fabric", "monthlyCapacityQty": 2000000, "unit": "Yard",
	}, http.StatusCreated)
	ids := []uint{edit.ID}

	reviewChanges(t, router, issuer, "Source", s.supplierID, map[string]any{"ids": ids, "decision": "approve"}, http.StatusOK)
	reviewChanges(t, router, issuer, "Audit", s.supplierID, map[string]any{"ids": ids, "decision": "reject"}, http.StatusBadRequest)
	reviewChanges(t, router, issuer, "Audit", s.supplierID,
		map[string]any{"ids": ids, "decision": "reject", "comment": "Capacity not backed by the audit report"}, http.StatusOK)

	ch := changeStatus(t, edit.ID)
	require.Equal(t, models.BusinessChangeRejected, ch.Status)
	require.Equal(t, "Capacity not backed by the audit report", ch.RejectionReason)
	require.Equal(t, 1000000, liveRows(t, s.supplierID)[0].MonthlyCapacityQty)

	// The supplier sees it, then hides it.
	w := serve(router, portalRequest(s, http.MethodGet, "/supplier-portal/me/business-config-changes", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var mine []models.SupplierBusinessConfigChange
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &mine))
	require.Len(t, mine, 1)
	require.Equal(t, models.BusinessChangeRejected, mine[0].Status)

	w = serve(router, portalRequest(s, http.MethodDelete, fmt.Sprintf("/supplier-portal/me/business-config-changes/%d", edit.ID), nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, models.BusinessChangeDismissed, changeStatus(t, edit.ID).Status)
}

func TestBusinessChange_RefusesDuplicatesAndLastRow(t *testing.T) {
	router, _ := setupBusinessChangeRouter(t)
	s, rows := activePortalSupplier(t, router)

	// Already a live row.
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "fabric", "itemSubCategory": "woven  fabric", "itemName": "Woven Fabric",
	}, http.StatusConflict)
	// "Woven Fabric – Any" is live, so a specific type of it overlaps too.
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "fabric", "itemSubCategory": "Woven Fabric", "itemType": "Poplin",
		"itemName": "Poplin Woven Fabric",
	}, http.StatusConflict)
	// And the reverse: "Button – Metal" waiting, then "Button – Any".
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "trim", "itemSubCategory": "Shank", "itemType": "Metal", "itemName": "Metal Shank",
	}, http.StatusCreated)
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "trim", "itemSubCategory": "Shank", "itemName": "Shank",
	}, http.StatusConflict)
	// No sub-category.
	requestChange(t, router, s, map[string]any{"action": "add", "itemCategory": "fabric"}, http.StatusBadRequest)
	// Already waiting.
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "trim", "itemSubCategory": "Button", "itemName": "Button",
	}, http.StatusCreated)
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "trim", "itemSubCategory": "Button", "itemName": "Button",
	}, http.StatusConflict)

	// Two rows: deleting one is fine, the other would leave none.
	requestChange(t, router, s, map[string]any{"action": "delete", "configId": rows[0].ID}, http.StatusCreated)
	requestChange(t, router, s, map[string]any{"action": "delete", "configId": rows[1].ID}, http.StatusConflict)

	// Another supplier's row is not found.
	requestChange(t, router, s, map[string]any{"action": "delete", "configId": 9999}, http.StatusNotFound)
}

// A newer request for the same row withdraws the open one; the supplier can
// withdraw a change only while Source hasn't acted on it.
func TestBusinessChange_NewerRequestReplacesOpenOne(t *testing.T) {
	router, issuer := setupBusinessChangeRouter(t)
	s, rows := activePortalSupplier(t, router)

	first := requestChange(t, router, s, map[string]any{
		"action": "edit", "configId": rows[1].ID, "itemCategory": "trim", "itemSubCategory": "Zipper",
		"itemName": "Zipper", "monthlyCapacityQty": 40000, "unit": "Piece (PC)",
	}, http.StatusCreated)
	second := requestChange(t, router, s, map[string]any{
		"action": "edit", "configId": rows[1].ID, "itemCategory": "trim", "itemSubCategory": "Zipper",
		"itemName": "Zipper", "monthlyCapacityQty": 50000, "unit": "Piece (PC)",
	}, http.StatusCreated)
	require.Equal(t, models.BusinessChangeWithdrawn, changeStatus(t, first.ID).Status)

	reviewChanges(t, router, issuer, "Source", s.supplierID,
		map[string]any{"ids": []uint{second.ID}, "decision": "approve"}, http.StatusOK)
	w := serve(router, portalRequest(s, http.MethodDelete, fmt.Sprintf("/supplier-portal/me/business-config-changes/%d", second.ID), nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

// Only an approved supplier requests changes.
func TestBusinessChange_DraftSupplierCannotRequest(t *testing.T) {
	router, _ := setupBusinessChangeRouter(t)
	s := signUpSupplier(t, router, "New Supplier", "new@supplier.test")
	requestChange(t, router, s, map[string]any{
		"action": "add", "itemCategory": "trim", "itemSubCategory": "Button", "itemName": "Button",
	}, http.StatusConflict)
}

// A staff save keeps Business Configuration rows by id, so a pending
// change still points at its row.
func TestSupplierUpdate_KeepsBusinessConfigIDs(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	created := createSupplier(t, router, issuer, fullSupplierBody())
	require.Len(t, created.BusinessConfigs, 2)
	keptID := created.BusinessConfigs[0].ID

	body := fullSupplierBody()
	body["version"] = created.Version
	body["businessConfigs"] = []map[string]any{
		{"id": keptID, "itemCategory": "Woven", "itemSubCategory": "Shirt", "itemName": "Poplin Shirt",
			"monthlyCapacityQty": 12000, "unit": "Piece (PC)"},
		{"itemCategory": "Knit", "itemSubCategory": "Tee", "itemName": "Jersey Tee", "monthlyCapacityQty": 8000},
	}
	w := serve(router, authedRequest(issuer, 7, "Merchandiser", http.MethodPut, fmt.Sprintf("/suppliers/%d", created.ID), body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	rows := liveRows(t, created.ID)
	require.Len(t, rows, 2)
	require.Equal(t, keptID, rows[0].ID)
	require.Equal(t, 12000, rows[0].MonthlyCapacityQty)
	require.Equal(t, "Piece (PC)", rows[0].Unit)
	require.Equal(t, "Jersey Tee", rows[1].ItemName)
	require.NotEqual(t, created.BusinessConfigs[1].ID, rows[1].ID, "the dropped row is gone")
}
