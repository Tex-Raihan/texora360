package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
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

// The Revision Log's "Update Order Information" rows: an order-level FOB
// or SMV change, raised by the merchant, checked by Audit and then by the
// CEO. The CEO's approval is the moment it reaches the order itself.

func setupRevisionOrderRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t,
		&models.CostSheet{}, &models.Item{}, &models.ItemSets{},
		&models.RevisionLogUpdateOrder{}, &models.OrderBook{}, &models.PoOrderBook{},
		// OrderBook.BeforeUpdate looks the buyer name up as it saves.
		&models.Buyer{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{},
		&rbac.AccessAudit{}, &rbac.Assignment{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))
	// The two approval stages need their own keys; the baseline seed
	// creates the permissions but does not hand them out.
	perms := rbac.NewRolePermissionRepo(gdb)
	for role, keys := range map[string][]string{
		"Audit": {rbac.PermCostSheetAuditApprove, rbac.PermCostSheetAuditSendBack},
		"CEO":   {rbac.PermCostSheetCeoApprove, rbac.PermCostSheetCeoSendBack},
	} {
		for _, key := range keys {
			require.NoError(t, perms.Grant(ctx, role, key))
		}
	}
	require.NoError(t, rbac.Cache.Reload(ctx))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.GET("/cost-sheets/order-book/:id/order-revisions", controllers.ListRevisionOrderChanges)
	router.POST("/cost-sheets/order-book/:id/order-revisions", controllers.CreateRevisionOrderChange)
	router.PATCH("/cost-sheets/order-book/:id/order-revisions/:rowId", controllers.UpdateRevisionOrderChange)
	router.PATCH("/cost-sheets/order-book/:id/order-revisions/:rowId/status", controllers.UpdateRevisionOrderChangeStatus)
	router.DELETE("/cost-sheets/order-book/:id/order-revisions/:rowId", controllers.DeleteRevisionOrderChange)
	return router, issuer
}

// seedRevisionOrderSheet puts an approved order and its cost sheet in
// place: FOB 5.15, SMV 18.
func seedRevisionOrderSheet(t *testing.T) {
	t.Helper()
	// OrderBook validates its buyer on every save.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO buyers (id, buyer_name, ou_id) VALUES (1, 'Redtape', 1)`,
	).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, buyer_id, buyer_name, brand, style_num, planed_line, fob, fob_history, smv, cm, ou_id)
		 VALUES (7, 1, 'Redtape', 'RTS', 'RFS6383', 2, 5.15, '[5.15]', 18, 1, 1)`,
	).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (id, order_book_id, order_no, status, ou_id)
		 VALUES (3, 7, 'G26-7', ?, 1)`, models.CostSheetStatusCeoApproved,
	).Error)
}

func revisionOrderBody(t *testing.T, w *httptest.ResponseRecorder) models.RevisionLogUpdateOrder {
	t.Helper()
	var wrapper struct {
		Data models.RevisionLogUpdateOrder `json:"data"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &wrapper), w.Body.String())
	if wrapper.Data.ID == 0 {
		// Some responses are the row itself rather than wrapped.
		var row models.RevisionLogUpdateOrder
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &row), w.Body.String())
		return row
	}
	return wrapper.Data
}

// createRevisionOrder raises one change and returns it.
func createRevisionOrder(
	t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, body map[string]any,
) models.RevisionLogUpdateOrder {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN",
		http.MethodPost, "/cost-sheets/order-book/7/order-revisions", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	return revisionOrderBody(t, w)
}

// move sends one status transition as the given role.
func moveRevisionOrder(
	t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer,
	id uint, role, status string,
) *httptest.ResponseRecorder {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, role, http.MethodPatch,
		"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(id), 10)+"/status",
		map[string]any{"status": status, "comment": "TEST – reason"}))
	return w
}

func loadOrderBook(t *testing.T) models.OrderBook {
	t.Helper()
	var order models.OrderBook
	require.NoError(t, config.DB.First(&order, 7).Error)
	return order
}

// An FOB upcharge approved by the CEO writes the new FOB onto the order
// book and appends it to the FOB history — and does neither a moment
// earlier.
func TestRevisionOrder_CeoApprovalMovesTheOrdersFob(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge,
		"image":      "https://files/buyer-email.webp",
		"source":     "Email",
		"reason":     "Buyer upcharge for wash",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.25,
	})
	require.Equal(t, models.RevisionOrderStatusDraft, row.Status)
	require.Equal(t, "FOB Upcharge", row.ItemName)
	require.InDelta(t, 252000, row.Value, 0.001)
	require.InDelta(t, 4800, row.DeltaValue, 0.001)

	// Raised, submitted and passed to the CEO: the order is untouched
	// throughout — only the final approval counts.
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)
	require.InDelta(t, 5.15, loadOrderBook(t).Fob, 0.0001)

	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusCeo).Code)
	order := loadOrderBook(t)
	require.InDelta(t, 5.15, order.Fob, 0.0001)
	require.Equal(t, []float64{5.15}, []float64(order.FobHistory))

	// The CEO approves: now it lands.
	w := moveRevisionOrder(t, router, issuer, row.ID, "CEO", models.RevisionOrderStatusApproved)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, models.RevisionOrderStatusApproved, revisionOrderBody(t, w).Status)

	order = loadOrderBook(t)
	require.InDelta(t, 5.25, order.Fob, 0.0001)
	// Appended, not replaced: the trail keeps what the order was booked at.
	require.Equal(t, []float64{5.15, 5.25}, []float64(order.FobHistory))
	// An SMV change is not what this was, so the SMV stands.
	require.InDelta(t, 18, order.Smv, 0.0001)
}

// An approved SMV change writes the new SMV and leaves the money alone —
// it moves production pcs per day, not COGS or CM value.
func TestRevisionOrder_CeoApprovalMovesTheOrdersSmv(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderSmvIncrease,
		"image":      "https://files/ie-sheet.webp",
		"source":     "As per Garments",
		"reason":     "Extra pocket added",
		"totalQty":   48000,
		"currentSmv": 18,
		"latestSmv":  19,
		// Sent by a client that shouldn't be: an SMV row carries no FOB.
		"latestFob": 9.99,
	})
	require.Equal(t, "SMV Change", row.ItemName)
	require.Zero(t, row.LatestFob)
	require.Zero(t, row.Value)
	require.Zero(t, row.DeltaValue)

	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusCeo).Code)
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "CEO", models.RevisionOrderStatusApproved).Code)

	order := loadOrderBook(t)
	require.InDelta(t, 19, order.Smv, 0.0001)
	// The FOB and its history are untouched.
	require.InDelta(t, 5.15, order.Fob, 0.0001)
	require.Equal(t, []float64{5.15}, []float64(order.FobHistory))
}

// Each stage's decision is its own: the merchant cannot approve, and
// Audit cannot do the CEO's job.
func TestRevisionOrder_EachStageDecidesItsOwnStep(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.25,
	})

	// Skipping Audit is not a move the flow has.
	require.Equal(t, http.StatusConflict,
		moveRevisionOrder(t, router, issuer, row.ID, "CEO", models.RevisionOrderStatusApproved).Code)

	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)
	// The merchant cannot wave their own change past Audit.
	require.Equal(t, http.StatusForbidden,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusCeo).Code)

	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusCeo).Code)
	// Audit does not get the CEO's approval either.
	require.Equal(t, http.StatusForbidden,
		moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusApproved).Code)

	// Nothing reached the order while all that was refused.
	require.InDelta(t, 5.15, loadOrderBook(t).Fob, 0.0001)
}

// Submitting is one-way: a draft can be deleted, a submitted row never
// can, whatever is decided about it.
func TestRevisionOrder_SubmittedRowCannotBeDeleted(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobDeduction,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.00,
	})

	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodDelete,
		"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(row.ID), 10), nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	// Sent back by Audit, it is the merchant's to correct — but still
	// cannot be dropped.
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusAuditSentBack).Code)
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodDelete,
		"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(row.ID), 10), nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

// A row being checked cannot be edited underneath the approver holding
// it; a sent-back one can, which is the point of sending it back.
func TestRevisionOrder_EditableOnlyWhileTheMerchantHoldsIt(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.25,
	})
	edit := func(latest float64) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPatch,
			"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(row.ID), 10),
			map[string]any{
				"image": "https://files/buyer-email.webp", "totalQty": 48000,
				"currentFob": 5.15, "latestFob": latest,
			}))
		return w
	}

	require.Equal(t, http.StatusOK, edit(5.30).Code)
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)
	require.Equal(t, http.StatusConflict, edit(5.40).Code)

	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusAuditSentBack).Code)
	w := edit(5.20)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.InDelta(t, 5.20, revisionOrderBody(t, w).LatestFob, 0.0001)
}

// A send-back says why; one without a comment is refused.
func TestRevisionOrder_SendBackNeedsAComment(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.25,
	})
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "Audit", http.MethodPatch,
		"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(row.ID), 10)+"/status",
		map[string]any{"status": models.RevisionOrderStatusAuditSentBack}))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
}

// Admin is management: it may take Audit's and the CEO's steps on a
// change someone else raised.
func TestRevisionOrder_AdminDecidesAnotherUsersChange(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.25,
	})
	require.Equal(t, http.StatusOK,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)

	asOtherAdmin := func(status string) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 2, "ADMIN", http.MethodPatch,
			"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(row.ID), 10)+"/status",
			map[string]any{"status": status}))
		return w
	}
	// The Admin who raised it cannot pass its own change on.
	require.Equal(t, http.StatusForbidden,
		moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusCeo).Code)

	w := asOtherAdmin(models.RevisionOrderStatusCeo)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	// Approving is allowed too (whatever the seed sheet's own figures
	// then make of it).
	w = asOtherAdmin(models.RevisionOrderStatusApproved)
	require.NotEqual(t, http.StatusForbidden, w.Code, w.Body.String())
}

// Only one FOB (and one SMV) change may be open on a sheet at a time: a
// second one is refused until the first is approved.
func TestRevisionOrder_OnlyOneOpenChangePerMeasure(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)

	createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.25,
	})

	post := func(body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN",
			http.MethodPost, "/cost-sheets/order-book/7/order-revisions", body))
		return w
	}
	// A second FOB change — even the other direction — is refused.
	w := post(map[string]any{
		"changeType": models.RevisionOrderFobDeduction,
		"image":      "https://files/buyer-email.webp",
		"totalQty":   48000,
		"currentFob": 5.15,
		"latestFob":  5.00,
	})
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	// An SMV change is a different measure and is still allowed.
	w = post(map[string]any{
		"changeType": models.RevisionOrderSmvIncrease,
		"image":      "https://files/ie-sheet.webp",
		"totalQty":   48000,
		"currentSmv": 12,
		"latestSmv":  13,
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
}
