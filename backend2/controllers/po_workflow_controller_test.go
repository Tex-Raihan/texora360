package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupPoWorkflowRouter wires /orderbook, /po-orderbook, the PO approval
// flow (po_workflow_controller.go) and the cost sheet PATCH (for approving
// a cost sheet) over an isolated DB, with Audit holding the PO approval
// keys and the CEO the cost sheet's final approval key — as
// rbac.SeedRoleTemplateDefaults sets up at boot.
func setupPoWorkflowRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, append(models.BuyerModels(),
		&models.OrderBook{}, &models.PoOrderBook{}, &models.PoChangeRequest{},
		&models.Factory{}, &models.CostSheet{}, &models.Item{}, &models.Activity{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
	)...)
	config.DB = db
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	repo := rbac.NewRolePermissionRepo(db)
	require.NoError(t, repo.Grant(ctx, "Audit", rbac.PermPoAuditApprove))
	require.NoError(t, repo.Grant(ctx, "Audit", rbac.PermPoAuditReject))
	require.NoError(t, repo.Grant(ctx, "CEO", rbac.PermCostSheetCeoApprove))
	require.NoError(t, repo.Grant(ctx, "CEO", rbac.PermPoCeoApprove))
	require.NoError(t, repo.Grant(ctx, "CEO", rbac.PermPoCeoReject))
	require.NoError(t, rbac.InitCache(ctx, db))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	gc := controllers.NewGenericControllers(db)
	router := gin.New()
	p := router.Group("/api")
	p.Use(authz.AuthMiddleware(issuer))
	gc.OrderBooks.RegisterRoutes(p, "/orderbook")
	p.GET("/po-orderbook", controllers.GetPoOrderBookSummaries)
	p.GET("/po-orderbook/summary", controllers.GetPoOrderBookOrderSummaries)
	p.POST("/po-orderbook/check-duplicates", controllers.CheckPoDuplicates)
	p.GET("/po-orderbook/approvals", controllers.GetPoApprovals)
	p.GET("/po-orderbook/:id", controllers.GetPoOrderBook)
	p.POST("/po-orderbook", controllers.CreatePoOrderBook)
	p.PATCH("/po-orderbook/:id", controllers.PatchPoOrderBook)
	p.DELETE("/po-orderbook/:id", controllers.DeletePoOrderBook)
	p.POST("/po-orderbook/:id/submit", controllers.SubmitPoOrderBook)
	p.POST("/po-orderbook/:id/approve", controllers.ApprovePoOrderBook)
	p.POST("/po-orderbook/:id/reject", controllers.RejectPoOrderBook)
	p.POST("/po-orderbook/:id/cancel", controllers.CancelPoOrderBook)
	p.GET("/po-orderbook/:id/change-requests", controllers.GetPoChangeRequests)
	p.POST("/po-orderbook/:id/change-requests", controllers.CreatePoChangeRequest)
	p.POST("/po-change-requests/:id/approve", rbac.RequirePermission(rbac.Cache, rbac.PermPoAuditApprove), controllers.ApprovePoChangeRequest)
	p.POST("/po-change-requests/:id/reject", rbac.RequirePermission(rbac.Cache, rbac.PermPoAuditReject), controllers.RejectPoChangeRequest)
	p.POST("/orderbook/:id/submit-pos", controllers.SubmitOrderPos)
	p.PATCH("/cost-sheets/:id", controllers.PatchCostSheet)
	return router, issuer
}

// named issues a request as userID with a display name, so the decision
// stamps (approvedByName, ...) have something to show.
func named(issuer *authn.TokenIssuer, userID uint, name, role, method, path string, body any) *http.Request {
	req := authedRequest(issuer, userID, role, method, path, body)
	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Name: name, Role: role})
	req.Header.Set("Authorization", "Bearer "+token)
	return req
}

func do(t *testing.T, router *gin.Engine, req *http.Request, want int) *httptest.ResponseRecorder {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, want, w.Code, w.Body.String())
	return w
}

type poErr struct {
	Error struct {
		Code    string `json:"code"`
		Message string `json:"message"`
	} `json:"error"`
	Details json.RawMessage `json:"details"`
}

func decodeErr(t *testing.T, w *httptest.ResponseRecorder) poErr {
	t.Helper()
	var e poErr
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &e))
	return e
}

func decodePo(t *testing.T, w *httptest.ResponseRecorder) dto.PoOrderBookSummaryDTO {
	t.Helper()
	var po dto.PoOrderBookSummaryDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &po))
	return po
}

// navyWhite is Navy 40 (over two sizes) + White 20 = 60 pieces.
var navyWhite = []map[string]any{
	{"colour": "Navy", "size": "S", "qty": 20, "orderQty": 40},
	{"colour": "Navy", "size": "M", "qty": 20, "orderQty": 40},
	{"colour": "White", "size": "S", "qty": 20, "orderQty": 20},
}

func newPo(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID uint, name string, buyerID, orderID uint, poNumber string, fob float64) dto.PoOrderBookSummaryDTO {
	t.Helper()
	w := do(t, router, named(issuer, userID, name, "Merchandiser", http.MethodPost, "/api/po-orderbook", map[string]any{
		"orderBookId": orderID, "buyerId": buyerID, "poNumber": poNumber, "poFob": fob,
		"pcd": "2026-12-01", "shipDate": "2027-01-15", "matrix": navyWhite,
	}), http.StatusCreated)
	return decodePo(t, w)
}

// approvedCostSheet stores an approved cost sheet for orderID — the gate a
// PO submission needs.
func approvedCostSheet(t *testing.T, orderID uint, status string) uint {
	t.Helper()
	cs := models.CostSheet{}
	cs.Order.OrderNo = fmt.Sprintf("G26-%d", orderID)
	cs.Order.Buyer = "RedTape"
	cs.Order.Style = fmt.Sprintf("STY-%d", orderID)
	cs.Order.Status = status
	id := orderID
	cs.OrderBookID = &id
	cs.OUId = 7
	require.NoError(t, config.DB.Create(&cs).Error)
	return cs.ID
}

func poRow(t *testing.T, id uint) models.PoOrderBook {
	t.Helper()
	var po models.PoOrderBook
	require.NoError(t, config.DB.First(&po, id).Error)
	return po
}

func sheetQty(t *testing.T, id uint) int {
	t.Helper()
	var qty int
	require.NoError(t, config.DB.Raw(`SELECT qty FROM cost_sheets WHERE id = ?`, id).Scan(&qty).Error)
	return qty
}

// createDraftOrder POSTs an order saved only as a draft (New Order's draft
// code) as userID and returns its id.
func createDraftOrder(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID, buyerID uint, styleNum string) uint {
	t.Helper()
	w := do(t, router, authedRequest(issuer, userID, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyerID, "styleNum": styleNum, "status": "24_new_order",
	}), http.StatusCreated)
	var created models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	return created.ID
}

// TestPo_ApprovedWithOrder: a PO saved with a live order that has no cost
// sheet yet is Approved with the order, stamped with who saved it; the
// server works out PO qty and PO value = qty × PO FOB. On an order still
// saved as a draft it stays Draft, and is approved once the order is added
// and its POs saved again.
func TestPo_ApprovedWithOrder(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-1")

	po := newPo(t, router, issuer, 7, "Asha", buyer, order, "  PO-100 ", 2.55)
	require.Equal(t, models.PoStatusApproved, po.Status)
	require.Equal(t, "Asha", po.ApprovedByName)
	require.NotNil(t, po.ApprovedAt)
	require.Equal(t, "PO-100", po.PoNumber, "stored trimmed")
	require.Equal(t, 60, po.PoQty)
	require.InDelta(t, 153.0, po.PoValue, 1e-9)

	// A client can't set the status itself.
	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", po.ID),
		map[string]any{"status": models.PoStatusDraft}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "managed by the server")

	// A draft order's PO stays Draft (and is fully editable)...
	draftOrder := createDraftOrder(t, router, issuer, 7, buyer, "STY-2")
	draft := newPo(t, router, issuer, 7, "Asha", buyer, draftOrder, "PO-200", 2)
	require.Equal(t, models.PoStatusDraft, draft.Status)
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", draft.ID),
		map[string]any{"poFob": 3}), http.StatusOK)
	require.Equal(t, models.PoStatusDraft, decodePo(t, w).Status)
	require.InDelta(t, 180.0, decodePo(t, w).PoValue, 1e-9)

	// ...until the order is added ("Add Now") and its POs saved again.
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/orderbook/%d", draftOrder),
		map[string]any{"status": "21_order_create", "smv": 10.0, "fob": 5.0, "cm": 1.0}), http.StatusOK)
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", draft.ID),
		map[string]any{"destination": "Hamburg"}), http.StatusOK)
	require.Equal(t, models.PoStatusApproved, decodePo(t, w).Status)

	// The order list's roll-up carries the total PO value and status counts.
	sums := getOrderSummaries(t, router, issuer, 7, "Merchandiser", "")
	byOrder := map[uint]dto.PoOrderBookOrderSummaryDTO{}
	for _, r := range sums {
		byOrder[r.OrderBookID] = r
	}
	require.InDelta(t, 153.0, byOrder[order].TotalPoValue, 1e-9)
	require.Equal(t, map[string]int{models.PoStatusApproved: 1}, byOrder[order].StatusCounts)
}

// TestPo_DuplicatePoNumberRefused: the same buyer can't hold one PO number
// twice — whoever enters it, however it's spaced or cased — and the refusal
// names the PO already holding it and who created it. Another buyer may use
// the same number; a cancelled PO frees it. (Draft orders, so the POs stay
// editable Drafts.)
func TestPo_DuplicatePoNumberRefused(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	other := poBuyer(t, "Primark")
	orderA := createDraftOrder(t, router, issuer, 7, buyer, "STY-A")
	orderB := createDraftOrder(t, router, issuer, 8, buyer, "STY-B")
	orderC := createDraftOrder(t, router, issuer, 8, other, "STY-C")

	first := newPo(t, router, issuer, 7, "Asha", buyer, orderA, "PO-1", 2)

	// A second merchant on the same buyer, a different order.
	w := do(t, router, named(issuer, 8, "Bilal", "Merchandiser", http.MethodPost, "/api/po-orderbook", map[string]any{
		"orderBookId": orderB, "buyerId": buyer, "poNumber": " po-1 ", "matrix": navyWhite,
	}), http.StatusConflict)
	e := decodeErr(t, w)
	require.Equal(t, "duplicate_po", e.Error.Code)
	require.Contains(t, e.Error.Message, "created by Asha")
	var existing models.DuplicatePoInfo
	require.NoError(t, json.Unmarshal(e.Details, &existing))
	require.Equal(t, first.ID, existing.PoID)
	require.Equal(t, orderA, existing.OrderBookID)
	require.Equal(t, "STY-A", existing.StyleNum)
	require.Equal(t, "Asha", existing.CreatedByName)

	// Renaming another PO onto the number is refused the same way.
	second := newPo(t, router, issuer, 8, "Bilal", buyer, orderB, "PO-2", 2)
	w = do(t, router, named(issuer, 8, "Bilal", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", second.ID),
		map[string]any{"poNumber": "PO-1"}), http.StatusConflict)
	require.Equal(t, "duplicate_po", decodeErr(t, w).Error.Code)

	// The check endpoint (the form, AI Extract) sees it too.
	w = do(t, router, named(issuer, 8, "Bilal", "Merchandiser", http.MethodPost, "/api/po-orderbook/check-duplicates", map[string]any{
		"buyerId": buyer, "poNumbers": []string{"PO-1", "PO-9", "po-2"}, "excludeIds": []uint{second.ID},
	}), http.StatusOK)
	var check struct {
		Duplicates []struct {
			PoNumber string                 `json:"poNumber"`
			Existing models.DuplicatePoInfo `json:"existing"`
		} `json:"duplicates"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &check))
	require.Len(t, check.Duplicates, 1)
	require.Equal(t, "PO-1", check.Duplicates[0].PoNumber)

	// Another buyer: fine.
	newPo(t, router, issuer, 8, "Bilal", other, orderC, "PO-1", 2)

	// Cancelling the draft frees the number.
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/cancel", first.ID), nil), http.StatusOK)
	newPo(t, router, issuer, 8, "Bilal", buyer, orderB, "PO-1", 2)
}

// TestPo_AddedAfterCostSheetGoesToAudit: once the order has a cost sheet
// (whatever its stage), a PO added to it goes straight to Pending Approval —
// no Submit — and doesn't count towards the sheet's qty until Audit
// approves it. Audit (not the merchant) decides; a rejection needs a reason,
// and the merchant's correction sends it back to Audit by itself. Cost sheet
// approval itself doesn't approve any PO.
func TestPo_AddedAfterCostSheetGoesToAudit(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-1")
	first := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-1", 2)
	require.Equal(t, models.PoStatusApproved, first.Status, "booked with the order")
	sheet := approvedCostSheet(t, order, models.CostSheetStatusCeoReview)

	po := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-2", 2.5)
	require.Equal(t, models.PoStatusPendingApproval, po.Status)
	require.Equal(t, "Asha", po.SubmittedByName)
	require.NotNil(t, po.SubmittedAt)
	require.Equal(t, 60, sheetQty(t, sheet), "only the approved PO counts")

	// Approving the cost sheet leaves the pending PO alone.
	do(t, router, named(issuer, 1, "Ceo", "CEO", http.MethodPatch, fmt.Sprintf("/api/cost-sheets/%d", sheet),
		map[string]any{"status": models.CostSheetStatusCeoApproved}), http.StatusOK)
	require.Equal(t, models.PoStatusPendingApproval, poRow(t, po.ID).Status)

	// Pending: no direct edits, no delete.
	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", po.ID),
		map[string]any{"shipDate": "2027-02-01"}), http.StatusConflict)
	require.Equal(t, "po_locked", decodeErr(t, w).Error.Code)
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodDelete, fmt.Sprintf("/api/po-orderbook/%d", po.ID), nil), http.StatusConflict)

	// It's on Audit's queue.
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodGet, "/api/po-orderbook/approvals", nil), http.StatusOK)
	var queue struct {
		Pos []struct {
			ID uint `json:"id"`
		} `json:"pos"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &queue))
	require.Len(t, queue.Pos, 1)
	require.Equal(t, po.ID, queue.Pos[0].ID)
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodGet, "/api/po-orderbook/approvals", nil), http.StatusForbidden)

	// Merchant can't approve; a rejection needs a reason.
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/approve", po.ID), nil), http.StatusForbidden)
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/reject", po.ID), map[string]any{}), http.StatusUnprocessableEntity)
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/reject", po.ID),
		map[string]any{"comment": "FOB doesn't match the costing"}), http.StatusOK)
	rejected := decodePo(t, w)
	require.Equal(t, models.PoStatusRejected, rejected.Status)
	require.Equal(t, "Rafi", rejected.RejectedByName)

	// The merchant's correction goes straight back to Audit.
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", po.ID),
		map[string]any{"poFob": 2}), http.StatusOK)
	require.Equal(t, models.PoStatusPendingApproval, decodePo(t, w).Status)

	// Audit's approval sends it on to the CEO; it doesn't count yet.
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/approve", po.ID), nil), http.StatusOK)
	audited := decodePo(t, w)
	require.Equal(t, models.PoStatusPendingCeo, audited.Status)
	require.Equal(t, "Rafi", audited.AuditApprovedByName)
	require.NotNil(t, audited.AuditApprovedAt)
	require.Empty(t, audited.ApprovedByName)
	require.Equal(t, 60, sheetQty(t, sheet), "not counted until the CEO approves")

	w = do(t, router, named(issuer, 1, "Ceo", "CEO", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/approve", po.ID), nil), http.StatusOK)
	approved := decodePo(t, w)
	require.Equal(t, models.PoStatusApproved, approved.Status)
	require.Equal(t, "Ceo", approved.ApprovedByName)
	require.Equal(t, 120, sheetQty(t, sheet), "counts once the CEO approves")

	// Every step is on the PO's timeline, with who did it.
	var acts []models.Activity
	require.NoError(t, config.DB.Where("entity_type = ? AND entity_id = ?", "poorderbook", po.ID).Order("id").Find(&acts).Error)
	var steps []string
	for _, a := range acts {
		steps = append(steps, a.Action+":"+a.ActorName)
	}
	require.Equal(t, []string{"create:Asha", "reject:Rafi", "patch:Asha", "audit_approve:Rafi", "approve:Ceo"}, steps)
	require.Equal(t, "Rafi (Audit) approved PO PO-2 — sent to the CEO for approval", acts[len(acts)-2].Message)
	require.Equal(t, "Ceo (CEO) approved PO PO-2", acts[len(acts)-1].Message)
}

func TestPoOrderBook_ApprovalScopeShowsOrderPosOnceSubmitted(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-1")
	first := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-1", 2)
	approvedCostSheet(t, order, models.CostSheetStatusCeoApproved)
	pending := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-2", 2.5)
	require.Equal(t, models.PoStatusPendingApproval, pending.Status)

	w := do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodGet,
		fmt.Sprintf("/api/po-orderbook?orderBookId=%d&scope=approval&pageSize=100", order), nil), http.StatusOK)
	var page struct {
		Items []dto.PoOrderBookSummaryDTO `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Len(t, page.Items, 2)
	require.Equal(t, first.ID, page.Items[0].ID)
	require.Equal(t, pending.ID, page.Items[1].ID)

	// Once Audit approves (the PO moves on to the CEO), Audit can still open
	// the order and see every PO on it, whatever its status.
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost,
		fmt.Sprintf("/api/po-orderbook/%d/approve", pending.ID), nil), http.StatusOK)
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodGet,
		fmt.Sprintf("/api/po-orderbook?orderBookId=%d&scope=approval&pageSize=100", order), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Len(t, page.Items, 2)
	require.Equal(t, models.PoStatusPendingCeo, page.Items[1].Status)

	// Audit's normal list remains limited to its own rows.
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodGet,
		fmt.Sprintf("/api/po-orderbook?orderBookId=%d", order), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Empty(t, page.Items)

	otherOrder := createOrderBook(t, router, issuer, 8, buyer, "STY-2")
	newPo(t, router, issuer, 8, "Bilal", buyer, otherOrder, "PO-OTHER", 2)
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodGet,
		fmt.Sprintf("/api/po-orderbook?orderBookId=%d&scope=approval", otherOrder), nil), http.StatusForbidden)
	do(t, router, named(issuer, 8, "Bilal", "Merchandiser", http.MethodGet,
		fmt.Sprintf("/api/po-orderbook?orderBookId=%d&scope=approval", order), nil), http.StatusForbidden)
}

// approvedPoFor creates an order with a cost sheet and a PO added to it,
// approved by Audit and then the CEO, returning the PO, the order and the
// cost sheet.
func approvedPoFor(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, buyer uint, style, number string) (dto.PoOrderBookSummaryDTO, uint, uint) {
	t.Helper()
	order := createOrderBook(t, router, issuer, 7, buyer, style)
	sheet := approvedCostSheet(t, order, models.CostSheetStatusCeoApproved)
	po := newPo(t, router, issuer, 7, "Asha", buyer, order, number, 2)
	require.Equal(t, models.PoStatusPendingApproval, po.Status)
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/approve", po.ID), nil), http.StatusOK)
	w := do(t, router, named(issuer, 1, "Ceo", "CEO", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/approve", po.ID), nil), http.StatusOK)
	return decodePo(t, w), order, sheet
}

// TestPo_ApprovedPoEdits: on an approved PO, ship date / PCD / destination /
// attachments apply directly (the old attachment stays retrievable), while
// qty, FOB and PO number are refused — they need an edit request — and it
// can't be deleted.
func TestPo_ApprovedPoEdits(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	po, _, _ := approvedPoFor(t, router, issuer, buyer, "STY-1", "PO-1")
	path := fmt.Sprintf("/api/po-orderbook/%d", po.ID)

	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path,
		map[string]any{"poSheet": "https://files.example/po-v1.pdf"}), http.StatusOK)
	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path, map[string]any{
		"shipDate": "2027-02-01", "destination": "Hamburg", "poSheet": "https://files.example/po-v2.pdf",
		// Sending the unchanged locked fields back (as the form does) is fine.
		"poNumber": "PO-1", "poFob": 2, "matrix": navyWhite,
	}), http.StatusOK)
	edited := decodePo(t, w)
	require.Equal(t, models.PoStatusApproved, edited.Status)
	require.Equal(t, "2027-02-01", edited.ShipDate)
	var history []models.PoAttachmentVersion
	require.NoError(t, json.Unmarshal(edited.AttachmentHistory, &history))
	require.Len(t, history, 1)
	require.Equal(t, "poSheet", history[0].Field)
	require.Equal(t, "https://files.example/po-v1.pdf", history[0].URL)
	require.Equal(t, "Asha", history[0].ReplacedByName)

	for _, body := range []map[string]any{
		{"poFob": 3},
		{"poNumber": "PO-1B"},
		{"matrix": []map[string]any{{"colour": "Navy", "size": "S", "qty": 99, "orderQty": 99}}},
	} {
		w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path, body), http.StatusConflict)
		require.Equal(t, "po_locked", decodeErr(t, w).Error.Code)
		require.Contains(t, decodeErr(t, w).Error.Message, "edit request")
	}
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodDelete, path, nil), http.StatusConflict)
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, path+"/cancel", nil), http.StatusConflict)
	require.Equal(t, "edit_request_required", decodeErr(t, w).Error.Code)
}

// TestPo_EditRequestQtyAndFob: a qty + FOB change waits for Audit (the PO
// keeps its approved figures meanwhile), then applies in place and the cost
// sheet's qty follows. A qty reduction is flagged.
func TestPo_EditRequestQtyAndFob(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	po, _, sheet := approvedPoFor(t, router, issuer, buyer, "STY-1", "PO-1")
	require.Equal(t, 60, sheetQty(t, sheet))
	crPath := fmt.Sprintf("/api/po-orderbook/%d/change-requests", po.ID)

	// Nothing that needs approval → refused.
	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{"poFob": 2}), http.StatusUnprocessableEntity)
	require.Equal(t, "nothing_to_change", decodeErr(t, w).Error.Code)

	bigger := []map[string]any{
		{"colour": "Navy", "size": "S", "qty": 50, "orderQty": 100},
		{"colour": "Navy", "size": "M", "qty": 50, "orderQty": 100},
	}
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{
		"matrix": bigger, "poFob": 2.4, "reason": "Buyer added quantity",
	}), http.StatusCreated)
	var cr models.PoChangeRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &cr))
	var types []string
	require.NoError(t, json.Unmarshal(cr.ChangeTypes, &types))
	require.ElementsMatch(t, []string{models.PoChangeTypeQtyIncrease, models.PoChangeTypeFob}, types)
	require.Equal(t, 100, cr.NewPoQty)
	require.InDelta(t, 240.0, cr.NewPoValue, 1e-9)

	got := poRow(t, po.ID)
	require.Equal(t, models.PoStatusEditRequested, got.Status)
	require.Equal(t, 60, got.PoQty, "approved figures stay until Audit decides")
	require.Equal(t, 60, sheetQty(t, sheet))
	// One request at a time.
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{"poFob": 9}), http.StatusConflict)
	require.Equal(t, "edit_request_pending", decodeErr(t, w).Error.Code)

	// The merchant can't decide it.
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, fmt.Sprintf("/api/po-change-requests/%d/approve", cr.ID), nil), http.StatusForbidden)
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-change-requests/%d/approve", cr.ID), nil), http.StatusOK)
	got = poRow(t, po.ID)
	require.Equal(t, models.PoStatusApproved, got.Status)
	require.Equal(t, 100, got.PoQty)
	require.InDelta(t, 2.4, got.PoFob, 1e-9)
	require.InDelta(t, 240.0, got.PoValue, 1e-9)
	require.Equal(t, "Rafi", got.ApprovedByName)
	require.Equal(t, 100, sheetQty(t, sheet), "material qty follows the approved change")

	// A reduction is flagged, and a rejection leaves the PO as it was.
	smaller := []map[string]any{{"colour": "Navy", "size": "S", "qty": 30, "orderQty": 30}}
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{"matrix": smaller}), http.StatusCreated)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &cr))
	require.Contains(t, string(cr.Warnings), "reduces from 100 to 30")
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-change-requests/%d/reject", cr.ID), map[string]any{}), http.StatusUnprocessableEntity)
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-change-requests/%d/reject", cr.ID),
		map[string]any{"comment": "Buyer never confirmed"}), http.StatusOK)
	got = poRow(t, po.ID)
	require.Equal(t, models.PoStatusApproved, got.Status)
	require.Equal(t, 100, got.PoQty)

	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodGet, crPath, nil), http.StatusOK)
	var list []models.PoChangeRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list, 2)
	require.Equal(t, models.PoChangeRequestRejected, list[0].Status)
	require.Equal(t, models.PoChangeRequestApproved, list[1].Status)
}

// TestPo_EditRequestPoNumberChange: an approved PO number change creates a
// new PO and marks the old one Superseded (kept, not deleted); only the new
// one counts towards the sheet's qty, so nothing is double-counted.
func TestPo_EditRequestPoNumberChange(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	po, order, sheet := approvedPoFor(t, router, issuer, buyer, "STY-1", "PO-1")
	newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-TAKEN", 2)

	crPath := fmt.Sprintf("/api/po-orderbook/%d/change-requests", po.ID)
	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{"poNumber": "PO-TAKEN"}), http.StatusConflict)
	require.Equal(t, "duplicate_po", decodeErr(t, w).Error.Code)

	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{
		"poNumber": "PO-1-R", "matrix": []map[string]any{{"colour": "Navy", "size": "S", "qty": 80, "orderQty": 80}},
	}), http.StatusCreated)
	var cr models.PoChangeRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &cr))
	w = do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-change-requests/%d/approve", cr.ID), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &cr))
	require.NotNil(t, cr.ResultPoID)

	old := poRow(t, po.ID)
	require.Equal(t, models.PoStatusSuperseded, old.Status)
	require.NotNil(t, old.SupersededByPoID)
	next := poRow(t, *cr.ResultPoID)
	require.Equal(t, *old.SupersededByPoID, next.ID)
	require.Equal(t, "PO-1-R", next.PoNumber)
	require.Equal(t, models.PoStatusApproved, next.Status)
	require.Equal(t, 80, next.PoQty)
	require.NotNil(t, next.SupersedesPoID)
	require.Equal(t, po.ID, *next.SupersedesPoID)
	require.Equal(t, "Asha", next.CreatedByName)
	require.EqualValues(t, 7, next.OUId, "the new PO stays the merchant's")
	require.Equal(t, 80, sheetQty(t, sheet), "the superseded PO no longer counts (PO-TAKEN is a draft after approval)")

	// The order list shows the new PO, not the superseded one.
	sums := getOrderSummaries(t, router, issuer, 7, "Merchandiser", "")
	require.Len(t, sums, 1)
	require.ElementsMatch(t, []string{"PO-1-R", "PO-TAKEN"}, sums[0].PoNumbers)

	// The superseded number is free again.
	newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-1", 2)
}

// TestPo_EditRequestCancel: cancelling an approved PO needs a reason and
// Audit's approval; it then drops out of the sheet's qty.
func TestPo_EditRequestCancel(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	po, _, sheet := approvedPoFor(t, router, issuer, buyer, "STY-1", "PO-1")
	crPath := fmt.Sprintf("/api/po-orderbook/%d/change-requests", po.ID)

	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{"cancel": true}), http.StatusUnprocessableEntity)
	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, crPath, map[string]any{"cancel": true, "reason": "Buyer cancelled"}), http.StatusCreated)
	var cr models.PoChangeRequest
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &cr))
	do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost, fmt.Sprintf("/api/po-change-requests/%d/approve", cr.ID), nil), http.StatusOK)

	got := poRow(t, po.ID)
	require.Equal(t, models.PoStatusCancelled, got.Status)
	require.Equal(t, "Rafi", got.ApprovedByName)
	require.Zero(t, sheetQty(t, sheet))

	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodGet,
		fmt.Sprintf("/api/po-orderbook?orderBookId=%d", po.OrderBookID), nil), http.StatusOK)
	var page struct {
		Items []dto.PoOrderBookSummaryDTO `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Len(t, page.Items, 1)
	require.Equal(t, models.PoStatusCancelled, page.Items[0].Status)
}

// TestPo_AiExtractedPoNumberIsReadOnly: a PO number read by Auto Extract
// (aiFields lists "poNumber") can't be changed by a direct edit, nor can its
// marker be dropped to get round that; the PO's other fields stay editable.
// A PO number typed in by hand stays editable.
func TestPo_AiExtractedPoNumberIsReadOnly(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createDraftOrder(t, router, issuer, 7, buyer, "STY-1")

	w := do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPost, "/api/po-orderbook", map[string]any{
		"orderBookId": order, "buyerId": buyer, "poNumber": "PO-AI-1", "matrix": navyWhite,
		"aiFields": []string{"poNumber", "matrix"}, "sourceFileName": "po.pdf",
	}), http.StatusCreated)
	ai := decodePo(t, w)
	path := fmt.Sprintf("/api/po-orderbook/%d", ai.ID)

	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path,
		map[string]any{"poNumber": "PO-AI-2"}), http.StatusConflict)
	e := decodeErr(t, w)
	require.Equal(t, "po_locked", e.Error.Code)
	require.Contains(t, e.Error.Message, "Auto Extract")
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path,
		map[string]any{"aiFields": []string{"matrix"}, "poNumber": "PO-AI-2"}), http.StatusConflict)
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path,
		map[string]any{"aiFields": []string{}}), http.StatusConflict)
	// Everything else on it still saves, and re-sending the same number is fine.
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, path,
		map[string]any{"destination": "Hamburg", "poNumber": "PO-AI-1"}), http.StatusOK)
	require.Equal(t, "Hamburg", decodePo(t, w).Destination)

	manual := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-M-1", 2)
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", manual.ID),
		map[string]any{"poNumber": "PO-M-2"}), http.StatusOK)
	require.Equal(t, "PO-M-2", decodePo(t, w).PoNumber)
}

// TestPo_CeoStage: each stage is decided only by its own approver — the CEO
// can't jump ahead of Audit, Audit can't give the final approval — each
// sees only its own stage in the queue, and a CEO rejection sends the PO
// back to the merchant, whose correction starts again at Audit.
func TestPo_CeoStage(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-1")
	sheet := approvedCostSheet(t, order, models.CostSheetStatusCeoApproved)
	po := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-9", 2)
	require.Equal(t, models.PoStatusPendingApproval, po.Status)

	queue := func(name, role string) []uint {
		w := do(t, router, named(issuer, 9, name, role, http.MethodGet, "/api/po-orderbook/approvals", nil), http.StatusOK)
		var q struct {
			Pos []struct {
				ID uint `json:"id"`
			} `json:"pos"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &q))
		ids := []uint{}
		for _, p := range q.Pos {
			ids = append(ids, p.ID)
		}
		return ids
	}
	approve := func(name, role string, want int) *httptest.ResponseRecorder {
		return do(t, router, named(issuer, 9, name, role, http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/approve", po.ID), nil), want)
	}
	require.Equal(t, []uint{po.ID}, queue("Rafi", "Audit"))
	require.Empty(t, queue("Ceo", "CEO"))

	// The CEO can't decide it before Audit.
	w := approve("Ceo", "CEO", http.StatusForbidden)
	require.Contains(t, decodeErr(t, w).Error.Message, "waiting for Audit")
	approve("Rafi", "Audit", http.StatusOK)
	require.Equal(t, models.PoStatusPendingCeo, poRow(t, po.ID).Status)
	require.Empty(t, queue("Rafi", "Audit"))
	require.Equal(t, []uint{po.ID}, queue("Ceo", "CEO"))

	// Audit can't give the final approval; the merchant can't touch it.
	w = approve("Rafi", "Audit", http.StatusForbidden)
	require.Contains(t, decodeErr(t, w).Error.Message, "waiting for CEO")
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", po.ID),
		map[string]any{"shipDate": "2027-02-01"}), http.StatusConflict)
	do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodDelete, fmt.Sprintf("/api/po-orderbook/%d", po.ID), nil), http.StatusConflict)

	// The CEO rejects it: back to the merchant, never counted.
	do(t, router, named(issuer, 1, "Ceo", "CEO", http.MethodPost, fmt.Sprintf("/api/po-orderbook/%d/reject", po.ID),
		map[string]any{"comment": "FOB too low"}), http.StatusOK)
	rejected := poRow(t, po.ID)
	require.Equal(t, models.PoStatusRejected, rejected.Status)
	require.Equal(t, "Ceo", rejected.RejectedByName)
	require.Equal(t, 0, sheetQty(t, sheet))

	// The merchant's correction starts again at Audit.
	w = do(t, router, named(issuer, 7, "Asha", "Merchandiser", http.MethodPatch, fmt.Sprintf("/api/po-orderbook/%d", po.ID),
		map[string]any{"poFob": 2.5}), http.StatusOK)
	require.Equal(t, models.PoStatusPendingApproval, decodePo(t, w).Status)
	approve("Rafi", "Audit", http.StatusOK)
	approve("Ceo", "CEO", http.StatusOK)
	require.Equal(t, models.PoStatusApproved, poRow(t, po.ID).Status)
	require.Equal(t, 60, sheetQty(t, sheet), "counted once the CEO approves")
}

// TestPo_IncompletePoIsNotApproved: a PO with no PO FOB (so no PO value) is
// never approved — not with its order (it stays Draft), and not by Audit.
func TestPo_IncompletePoIsNotApproved(t *testing.T) {
	router, issuer := setupPoWorkflowRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-1")

	booked := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-1", 0)
	require.Equal(t, models.PoStatusDraft, booked.Status, "not approved with the order without a PO FOB")

	approvedCostSheet(t, order, models.CostSheetStatusCeoReview)
	pending := newPo(t, router, issuer, 7, "Asha", buyer, order, "PO-2", 0)
	require.Equal(t, models.PoStatusPendingApproval, pending.Status)
	w := do(t, router, named(issuer, 5, "Rafi", "Audit", http.MethodPost,
		fmt.Sprintf("/api/po-orderbook/%d/approve", pending.ID), nil), http.StatusUnprocessableEntity)
	require.Equal(t, "po_incomplete", decodeErr(t, w).Error.Code)
	require.Equal(t, models.PoStatusPendingApproval, poRow(t, pending.ID).Status)
}
