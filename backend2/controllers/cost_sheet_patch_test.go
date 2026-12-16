package controllers_test

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"
)

// TestPatchCostSheet_PreservesOmittedFields is the regression test for the
// PATCH endpoint added to mirror PatchBuyer: a request that only sends
// "status" must not touch Buyer/Style/Financials or any other field.
// Authenticated as ADMIN (costsheet:patch.all) so this stays focused on the
// omitted-field-preservation regression rather than the patch.less
// field-allowlist, which TestPatchCostSheet_LessTierRejectsFieldOutsideDTO
// covers separately.
func TestPatchCostSheet_PreservesOmittedFields(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Status = models.CostSheetStatusDraft
	seed.Order.Financials = datatypes.NewJSONType(models.Financials{Commercial: 5, Fob: 12.5})
	require.NoError(t, config.DB.Create(&seed).Error)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"status": models.CostSheetStatusIeReview}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var patched dto.CostSheetDetailDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &patched))
	require.Equal(t, models.CostSheetStatusIeReview, patched.Status, "the field the patch actually targeted must change")
	require.Equal(t, "Acme", patched.Buyer, "PATCH must not wipe fields the payload omitted")
	require.Equal(t, "Style-1", patched.Style)
	require.Equal(t, 5.0, patched.Financials.Data().Commercial, "unrelated Financials sub-fields must survive too")
	require.Equal(t, 12.5, patched.Financials.Data().Fob)
	require.Equal(t, 2, patched.Version, "BaseModel.Version must bump on every successful patch")

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, 1).Error)
	require.Equal(t, models.CostSheetStatusIeReview, reloaded.Status)
	require.Equal(t, "Acme", reloaded.Buyer)
}

// TestPatchCostSheet_ApprovalNeedsStagePermission: moving a sheet out of a
// stage's review needs that stage's own key — approve to pass it on,
// send-back to return it. Holding patch.less (the merchant) or patch.all
// (a full-access role of another stage) is not enough on its own.
func TestPatchCostSheet_CeoSendbackAppearsInConversation(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	ceo := models.User{Name: "CEO Smith", Email: "ceo@example.test", Role: "CEO"}
	require.NoError(t, config.DB.Create(&ceo).Error)
	permissions := rbac.NewRolePermissionRepo(config.DB)
	require.NoError(t, permissions.Grant(context.Background(), "CEO", rbac.PermCostSheetCeoSendBack))
	require.NoError(t, rbac.Cache.Reload(context.Background()))

	sheet := models.CostSheet{}
	sheet.Order.OrderNo = "CS-CEO-1"
	sheet.Order.Buyer = "Acme"
	sheet.Order.Style = "Style-1"
	sheet.Order.Status = models.CostSheetStatusCeoReview
	sheet.OUId = ceo.ID
	require.NoError(t, config.DB.Create(&sheet).Error)

	hub := sse.NewHub()
	controllers.InitSSE(hub)
	events, unsubscribe := hub.Subscribe([]string{sse.TopicCostSheet(sheet.ID)})
	defer unsubscribe()

	body, err := json.Marshal(map[string]any{
		"status":          models.CostSheetStatusCeoSentBack,
		"ceoSendbackCmnt": "Please revise the FOB breakdown.",
	})
	require.NoError(t, err)
	token, err := issuer.IssueAccessToken(authn.IssueClaims{
		UserID: ceo.ID, Name: ceo.Name, Role: "CEO",
	})
	require.NoError(t, err)
	request := httptest.NewRequest(http.MethodPatch, fmt.Sprintf("/cost-sheets/%d", sheet.ID), bytes.NewReader(body))
	request.Header.Set("Authorization", "Bearer "+token)
	request.Header.Set("Content-Type", "application/json")
	response := httptest.NewRecorder()
	router.ServeHTTP(response, request)
	require.Equal(t, http.StatusOK, response.Code, response.Body.String())

	var conversation struct {
		Items []struct {
			SenderName string    `json:"senderName"`
			Message    string    `json:"message"`
			CreatedAt  time.Time `json:"createdAt"`
		} `json:"items"`
	}
	request = httptest.NewRequest(http.MethodGet, fmt.Sprintf("/cost-sheets/%d/messages", sheet.ID), nil)
	request.Header.Set("Authorization", "Bearer "+token)
	response = httptest.NewRecorder()
	router.ServeHTTP(response, request)
	require.Equal(t, http.StatusOK, response.Code, response.Body.String())
	require.NoError(t, json.Unmarshal(response.Body.Bytes(), &conversation))
	require.Len(t, conversation.Items, 1)
	require.Equal(t, ceo.Name, conversation.Items[0].SenderName)
	require.Equal(t, "Please revise the FOB breakdown.", conversation.Items[0].Message)
	require.False(t, conversation.Items[0].CreatedAt.IsZero())

	messagePublished := false
	for range 2 {
		select {
		case event := <-events:
			if event.Name != "cost_sheet.message_created" {
				continue
			}
			encoded, err := json.Marshal(event.Data)
			require.NoError(t, err)
			require.Contains(t, string(encoded), ceo.Name)
			require.Contains(t, string(encoded), "Please revise the FOB breakdown.")
			messagePublished = true
		case <-time.After(time.Second):
			t.Fatal("send-back comment was not published to the conversation")
		}
	}
	if !messagePublished {
		t.Fatal("send-back comment was not published to the conversation")
	}
}

func TestPatchCostSheet_ApprovalNeedsStagePermission(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	merchant := models.User{
		Name:  "Cost Sheet Merchant",
		Email: "merchant@example.test",
		Role:  "Merchandiser",
	}
	merchant.ID = 7
	require.NoError(t, config.DB.Create(&merchant).Error)

	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Status = models.CostSheetStatusIeReview
	seed.OUId = 7
	require.NoError(t, config.DB.Create(&seed).Error)

	patch := func(userID uint, role, status string, note ...string) *httptest.ResponseRecorder {
		body := map[string]any{"status": status}
		if len(note) != 0 {
			body["resubmitNote"] = note[0]
		}
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, userID, role, http.MethodPatch, "/cost-sheets/1",
			body))
		return w
	}
	grant := func(role string, keys ...string) {
		repo := rbac.NewRolePermissionRepo(config.DB)
		for _, key := range keys {
			require.NoError(t, repo.Grant(context.Background(), role, key))
		}
		require.NoError(t, rbac.Cache.Reload(context.Background()))
	}

	// The owning merchant can't approve their own sheet past IE.
	w := patch(7, "Merchandiser", models.CostSheetStatusAuditReview)
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	// Nor can the CEO act at IE's stage, despite holding patch.all.
	w = patch(1, "CEO", models.CostSheetStatusAuditReview)
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	// Even switched on for IE's key (Role Permission page), a merchant is
	// still not IE: the stage is locked to its role.
	grant("Merchandiser", rbac.PermCostSheetIeApprove)
	w = patch(7, "Merchandiser", models.CostSheetStatusAuditReview)
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	// Nor may it write IE's approval comment.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"ieApproveCmnt": "ok"}))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())

	grant("IE", rbac.PermCostSheetIeApprove)
	w = patch(2, "IE", models.CostSheetStatusAuditReview)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Audit may approve but not send back.
	grant("Audit", rbac.PermCostSheetAuditApprove)
	w = patch(3, "Audit", models.CostSheetStatusAuditSentBack)
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = patch(3, "Audit", models.CostSheetStatusCeoReview)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// The CEO may send back but not approve.
	grant("CEO", rbac.PermCostSheetCeoSendBack)
	w = patch(1, "CEO", models.CostSheetStatusCeoApproved)
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = patch(1, "CEO", models.CostSheetStatusCeoSentBack)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// A send-back is the merchant's again: resubmitting needs no stage key,
	// but must include a note describing the changes.
	w = patch(7, "Merchandiser", models.CostSheetStatusCeoResend)
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	w = patch(7, "Merchandiser", models.CostSheetStatusCeoResend, "Updated the requested figures.")
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, 1).Error)
	require.Equal(t, models.CostSheetStatusCeoResend, reloaded.Status)
	var messages []models.CostSheetMessage
	require.NoError(t, config.DB.Where("cost_sheet_id = ?", reloaded.ID).Find(&messages).Error)
	require.Len(t, messages, 1)
	require.Equal(t, "Updated the requested figures.", messages[0].Body)

	grant("CEO", rbac.PermCostSheetCeoApprove)
	w = patch(1, "CEO", models.CostSheetStatusCeoApproved)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// A draft can't skip the chain onto the legacy approved code either.
	draft := models.CostSheet{}
	draft.Order.OrderNo = "ORD-2"
	draft.Order.Buyer = "Acme"
	draft.Order.Style = "Style-2"
	draft.Order.Status = models.CostSheetStatusCreated
	draft.OUId = 7
	require.NoError(t, config.DB.Create(&draft).Error)
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/2",
		map[string]any{"status": models.CostSheetStatusApproved}))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
}

// TestPatchCostSheet_LessTierRejectsFieldOutsideDTO proves the field-shape
// half of patch.less on CostSheet's bespoke handler: a caller who only
// holds patch.less (owns the row, no patch.all) can patch a field that's in
// dto.CostSheetSummaryDTO's field set (status, label), but is rejected with
// 422 for one that isn't (qty).
func TestPatchCostSheet_LessTierRejectsFieldOutsideDTO(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Status = models.CostSheetStatusDraft
	seed.OUId = 7
	require.NoError(t, config.DB.Create(&seed).Error)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"qty": 100}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"status": models.CostSheetStatusIeReview}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"label": "Label-1"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, 1).Error)
	require.Equal(t, "Label-1", reloaded.Label)
}

// TestPatchCostSheet_LessTierSavesCostDetailsHeader covers the Cost Details
// page's inline header edits for the role that uses it: a Merchandiser
// (patch.less) picking Buyer Details "Label", Product Details "Pack" and
// Financial Details "Payment Term" must have each one stored, not 422'd for
// being outside dto.CostSheetSummaryDTO.
func TestPatchCostSheet_LessTierSavesCostDetailsHeader(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Status = models.CostSheetStatusDraft
	seed.OUId = 7
	require.NoError(t, config.DB.Create(&seed).Error)

	for _, body := range []map[string]any{
		{"label": "Private Label"},
		{"pack": 2},
		{"payTeam": "LC 30 Days"},
	} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1", body))
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	}

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, 1).Error)
	require.Equal(t, "Private Label", reloaded.Label)
	require.Equal(t, 2, reloaded.Pack)
	require.Equal(t, "LC 30 Days", reloaded.PayTeam, "Payment Term must reach the database")
}

// TestPatchCostSheet_LessTierSavesFinancialPercentages covers the Cost
// Details page's Financial Details rows: a merchandiser types "Commercial
// + Finance" and "Buying Commission" as percentages of FOB and each row's
// save icon PATCHes that percentage on its own, with the per-piece amount
// it works out to sent alongside.
//
// Merchandisers hold patch.less, so both keys have to be in
// costSheetPatchLessFields or every save comes back 422 instead of
// reaching the database — which is exactly what this asserts, along with
// the percentages surviving as stored values and the amounts landing in
// the Commercial/Buying fields everything downstream already reads.
func TestPatchCostSheet_LessTierSavesFinancialPercentages(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Status = models.CostSheetStatusDraft
	seed.Order.Financials = datatypes.NewJSONType(models.Financials{Fob: 60})
	seed.OUId = 7
	require.NoError(t, config.DB.Create(&seed).Error)

	// 3% and 4% of a $60 FOB — what the page sends for each row.
	for _, body := range []map[string]any{
		{"commercialPercent": 3.0, "commercial": 1.8},
		{"buyingCommissionPercent": 4.0, "buying": 2.4},
	} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1", body))
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	}

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, 1).Error)
	financials := reloaded.Financials.Data()

	require.NotNil(t, financials.CommercialPercent, "the typed percentage must reach the database")
	require.Equal(t, 3.0, *financials.CommercialPercent)
	require.NotNil(t, financials.BuyingCommissionPercent)
	require.Equal(t, 4.0, *financials.BuyingCommissionPercent)

	require.Equal(t, 1.8, financials.Commercial, "the derived amount rides along for everything already reading it")
	require.Equal(t, 2.4, financials.Buying)
	require.Equal(t, 60.0, financials.Fob, "patching one row must not disturb the rest of Financials")
}

// TestPatchCostSheet_UntouchedPercentagesStayUnset: a sheet nobody has
// typed a percentage into must come back with both keys absent, not as a
// zero. The Cost Details page shows "-" for an absent key and a real
// "0.00%" for a stored zero, so a non-nullable field here would make every
// sheet ever saved look like it had been answered with 0%.
func TestPatchCostSheet_UntouchedPercentagesStayUnset(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	seed := models.CostSheet{}
	seed.Order.OrderNo = "ORD-1"
	seed.Order.Buyer = "Acme"
	seed.Order.Style = "Style-1"
	seed.Order.Status = models.CostSheetStatusDraft
	// A sheet saved before these fields existed: commercial sits at a
	// plain 0 and the percentages were never written at all.
	seed.Order.Financials = datatypes.NewJSONType(models.Financials{Fob: 60, Commercial: 0})
	seed.OUId = 7
	require.NoError(t, config.DB.Create(&seed).Error)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"label": "Private Label"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var patched dto.CostSheetDetailDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &patched))
	require.Nil(t, patched.Financials.Data().CommercialPercent, "never-typed must stay absent, not become 0%")
	require.Nil(t, patched.Financials.Data().BuyingCommissionPercent)

	// And the JSON the page actually parses must omit the keys entirely,
	// since that absence is what _savedPercent reads as "not set".
	var body map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &body))
	financials, ok := body["financials"].(map[string]any)
	require.True(t, ok, "financials must be present in the response")
	require.NotContains(t, financials, "commercialPercent")
	require.NotContains(t, financials, "buyingCommissionPercent")
}

// #1452: the CEO's approval stamps the sheet's approved date — its lines
// enter the USN Pool then, and the pool's Due Day counts from it. A date
// already there is kept; other moves stamp nothing.
func TestPatchCostSheet_CeoApprovalStampsApprovedDate(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	ceo := models.User{Name: "CEO Smith", Email: "ceo2@example.test", Role: "CEO"}
	require.NoError(t, config.DB.Create(&ceo).Error)
	permissions := rbac.NewRolePermissionRepo(config.DB)
	require.NoError(t, permissions.Grant(context.Background(), "CEO", rbac.PermCostSheetCeoApprove))
	require.NoError(t, permissions.Grant(context.Background(), "CEO", rbac.PermCostSheetCeoSendBack))
	require.NoError(t, rbac.Cache.Reload(context.Background()))

	sheet := func(no, approved string) models.CostSheet {
		s := models.CostSheet{}
		s.Order.OrderNo = no
		s.Order.Buyer = "Acme"
		s.Order.Style = "Style-1"
		s.Order.Status = models.CostSheetStatusCeoReview
		s.Order.ApprovedDate = approved
		s.OUId = ceo.ID
		require.NoError(t, config.DB.Create(&s).Error)
		return s
	}
	patch := func(id uint, status string) {
		t.Helper()
		token, err := issuer.IssueAccessToken(authn.IssueClaims{UserID: ceo.ID, Name: ceo.Name, Role: "CEO"})
		require.NoError(t, err)
		body, err := json.Marshal(map[string]any{"status": status})
		require.NoError(t, err)
		req := httptest.NewRequest(http.MethodPatch, fmt.Sprintf("/cost-sheets/%d", id), bytes.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	}
	approvedDate := func(id uint) string {
		var s models.CostSheet
		require.NoError(t, config.DB.First(&s, id).Error)
		return s.ApprovedDate
	}

	fresh := sheet("CS-APPROVE-1", "")
	patch(fresh.ID, models.CostSheetStatusCeoApproved)
	require.Equal(t, time.Now().Format("2006-01-02"), approvedDate(fresh.ID))

	dated := sheet("CS-APPROVE-2", "2026-10-01")
	patch(dated.ID, models.CostSheetStatusCeoApproved)
	require.Equal(t, "2026-10-01", approvedDate(dated.ID), "an existing date is kept")

	sentBack := sheet("CS-APPROVE-3", "")
	patch(sentBack.ID, models.CostSheetStatusCeoSentBack)
	require.Empty(t, approvedDate(sentBack.ID), "a send-back is no approval")
}

// TestPatchCostSheet_StageDecisionNeedsNoEditPermission: a CEO role with
// only "Can CEO approve / send back" ticked — no cost sheet edit permission
// — can still approve or send back a sheet in CEO review, but nothing more:
// another field in the same body, a comment without a decision, or a sheet
// at another stage's review is still refused.
func TestPatchCostSheet_StageDecisionNeedsNoEditPermission(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	repo := rbac.NewRolePermissionRepo(config.DB)
	ctx := context.Background()
	for _, key := range []string{
		rbac.ResourceCostSheet + ":patch.all",
		rbac.ResourceCostSheet + ":patch.less",
	} {
		require.NoError(t, repo.Revoke(ctx, "CEO", key))
	}
	require.NoError(t, repo.Grant(ctx, "CEO", rbac.PermCostSheetCeoApprove))
	require.NoError(t, repo.Grant(ctx, "CEO", rbac.PermCostSheetCeoSendBack))
	require.NoError(t, rbac.Cache.Reload(ctx))
	ceo := models.User{Name: "CEO Only Approve", Email: "ceo-approve@example.test", Role: "CEO"}
	require.NoError(t, config.DB.Create(&ceo).Error)

	newSheet := func(status string) uint {
		sheet := models.CostSheet{}
		sheet.Order.OrderNo = "CS-" + status
		sheet.Order.Buyer = "Acme"
		sheet.Order.Style = "Style-1"
		sheet.Order.Status = status
		sheet.OUId = 99
		require.NoError(t, config.DB.Create(&sheet).Error)
		return sheet.ID
	}
	patch := func(id uint, body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, ceo.ID, "CEO", http.MethodPatch,
			fmt.Sprintf("/cost-sheets/%d", id), body))
		return w
	}

	// Approve with only the approve tick.
	approveID := newSheet(models.CostSheetStatusCeoReview)
	w := patch(approveID, map[string]any{"status": models.CostSheetStatusCeoApproved})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Send back, with the CEO's comment.
	sendBackID := newSheet(models.CostSheetStatusCeoReview)
	w = patch(sendBackID, map[string]any{
		"status":          models.CostSheetStatusCeoSentBack,
		"ceoSendbackCmnt": "Please revise the FOB breakdown.",
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// A decision that also edits another field needs an edit permission.
	otherID := newSheet(models.CostSheetStatusCeoReview)
	w = patch(otherID, map[string]any{
		"status": models.CostSheetStatusCeoApproved,
		"buyer":  "Changed",
	})
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())

	// A comment alone is not a decision.
	w = patch(otherID, map[string]any{"ceoSendbackCmnt": "just a note"})
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())

	// The CEO's keys don't reach a sheet still at IE's review.
	ieID := newSheet(models.CostSheetStatusIeReview)
	w = patch(ieID, map[string]any{"status": models.CostSheetStatusAuditReview})
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, otherID).Error)
	require.Equal(t, "Acme", reloaded.Buyer)
	require.Equal(t, models.CostSheetStatusCeoReview, reloaded.Status)
}
