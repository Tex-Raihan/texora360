package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/sourcing"
	"backend2/models"
)

type quotationDetailJSON struct {
	Event      biddingEventJSON `json:"event"`
	Status     string           `json:"status"`
	Label      string           `json:"statusLabel"`
	CostSheets []struct {
		CsNumber    string  `json:"csNumber"`
		StyleNumber string  `json:"styleNumber"`
		Consumption float64 `json:"consumption"`
		RequiredQty float64 `json:"requiredQty"`
		BudgetValue float64 `json:"budgetValue"`
	} `json:"costSheets"`
	ConcernMerchants []struct {
		Name  string `json:"name"`
		Email string `json:"email"`
	} `json:"concernMerchants"`
	Offers []struct {
		Method  string `json:"method"`
		AddedBy string `json:"addedBy"`
	} `json:"offers"`
	Quotation *struct {
		ID            uint                       `json:"id"`
		Code          string                     `json:"code"`
		Version       int                        `json:"version"`
		Status        string                     `json:"status"`
		StatusLabel   string                     `json:"statusLabel"`
		TargetPrice   float64                    `json:"targetPrice"`
		Awards        []models.BidQuotationAward `json:"awards"`
		Steps         []models.BidQuotationStep  `json:"steps"`
		ApprovedPrice float64                    `json:"approvedPrice"`
	} `json:"quotation"`
	Actions map[string]bool `json:"actions"`
}

func decodeQuotation(t *testing.T, body []byte) quotationDetailJSON {
	t.Helper()
	var d quotationDetailJSON
	require.NoError(t, json.Unmarshal(body, &d))
	return d
}

func quotationList(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, path string) sourcing.QuotationList {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	var l sourcing.QuotationList
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &l))
	return l
}

func awardedList(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, path string) sourcing.AwardedList {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	var l sourcing.AwardedList
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &l))
	return l
}

// launchAndClose launches an event over itemIDs, records offers on it and
// closes it, answering its path.
func launchAndClose(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, itemIDs []uint, offers ...map[string]any) (string, uint) {
	t.Helper()
	body := map[string]any{"source": "uns_pool", "itemIds": itemIDs, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	if len(offers) > 0 {
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers", map[string]any{"offers": offers}), http.StatusCreated)
	}
	require.NoError(t, config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&models.BiddingEvent{}).Where("id = ?", e.ID).
			UpdateColumn("status", models.BiddingStatusClosed).Error; err != nil {
			return err
		}
		return sourcing.UpdateEventItemSourcingStatus(tx, e.ID, models.BiddingStatusClosed)
	}))
	return path, e.ID
}

func TestBidQuotations_CompleteToApproved(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 11, 10, 9, 0, 0, 0, time.UTC)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET style = 'ST-77' WHERE id = 1`).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO users (id, name, email, role, phone_number) VALUES (1, 'Joy Sarkar', 'joy@example.com', 'Merchandiser', '+8801700000000')`).Error)
	a := seedLine(t, 1, "fabric", "F1-AAAA", "Woven Interlining", 10, 2, true)
	b := seedLine(t, 1, "trim", "T1-BBBB", "Button", 100, 0.1, true)
	require.NoError(t, config.DB.Exec(`UPDATE items SET yy = 0.5 WHERE id = ?`, a).Error)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive)
	seedSupplierWith(t, 2, "Delta", models.SupplierStatusActive)
	seedSupplierWith(t, 3, "Whole Co", models.SupplierStatusActive)

	path, eventID := launchAndClose(t, router, issuer, []uint{a, b},
		map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 1.6, "negotiatedPrice": 1.5},
		map[string]any{"itemId": a, "supplierId": 2, "offerPrice": 1.8},
		map[string]any{"supplierId": 3, "offerPrice": 0.09}, // the whole event
	)

	// Complete Bid List: the closed bid, no quotation yet.
	list := quotationList(t, router, issuer, "/bid-quotations/complete")
	require.EqualValues(t, 1, list.TotalCount)
	row := list.Items[0]
	require.Equal(t, eventID, row.EventID)
	require.Nil(t, row.QuotationID)
	require.Equal(t, row.EventCode, row.QuotationNo)
	require.Equal(t, "2 items", row.Item)
	require.Equal(t, "Mixed", row.Category)
	require.Equal(t, "Acme", row.Buyer)
	require.Equal(t, "ST-77", row.Style)
	require.Equal(t, 3, row.EventAttend)
	require.Equal(t, "Bid Completed", row.StatusLabel)
	require.Equal(t, []sourcing.FilterOption{{Value: "fabric", Label: "Fabric"}, {Value: "trim", Label: "Stitching Trims"}}, list.Filters.Categories)
	require.Equal(t, []string{"ST-77"}, list.Filters.Styles)
	require.EqualValues(t, 1, quotationList(t, router, issuer, "/bid-quotations/complete?category=Stitching+Trims&buyer=acme").TotalCount)
	require.EqualValues(t, 0, quotationList(t, router, issuer, "/bid-quotations/complete?style=other").TotalCount)
	require.EqualValues(t, 1, quotationList(t, router, issuer, "/bid-quotations/complete?search=interlining").TotalCount)

	// The detail, with the buttons the caller may use.
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, path+"/quotation", nil), http.StatusOK)
	d := decodeQuotation(t, w.Body.Bytes())
	require.Nil(t, d.Quotation)
	require.Equal(t, "Bid Completed", d.Label)
	require.True(t, d.Actions["canSaveDraft"] && d.Actions["canSubmit"] && d.Actions["canRelaunch"])
	require.False(t, d.Actions["canAuditApprove"])
	require.Len(t, d.CostSheets, 2)
	require.Equal(t, "G26-1", d.CostSheets[0].CsNumber)
	require.Equal(t, "ST-77", d.CostSheets[0].StyleNumber)
	require.InDelta(t, 0.5, d.CostSheets[0].Consumption, 1e-9)
	require.InDelta(t, 20.0, d.CostSheets[0].BudgetValue, 1e-9)
	require.Len(t, d.ConcernMerchants, 1)
	require.Equal(t, "joy@example.com", d.ConcernMerchants[0].Email)
	require.Len(t, d.Offers, 3)
	require.Equal(t, "manual", d.Offers[0].Method)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/quotation", nil), http.StatusOK)
	require.False(t, decodeQuotation(t, w.Body.Bytes()).Actions["canSaveDraft"], "no sourcing:bid.write")

	// Save Draft: line a split between two suppliers; line b not yet.
	split := []map[string]any{
		{"itemId": a, "supplierId": 1, "qty": 6, "approvedPrice": 1.5},
		{"itemId": a, "supplierId": 2, "qty": 4, "approvedPrice": 1.8},
	}
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPut, path+"/quotation", map[string]any{"awards": split}), http.StatusForbidden)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path+"/quotation", map[string]any{"version": 0, "awards": split}), http.StatusOK)
	d = decodeQuotation(t, w.Body.Bytes())
	require.NotNil(t, d.Quotation)
	require.Equal(t, models.BidQuotationCode(d.Quotation.ID), d.Quotation.Code)
	require.Equal(t, "Draft", d.Quotation.StatusLabel)
	require.Len(t, d.Quotation.Awards, 2)
	require.Equal(t, "Etasia", d.Quotation.Awards[0].SupplierName)
	qPath := fmt.Sprintf("/bid-quotations/%d", d.Quotation.ID)
	version := d.Quotation.Version

	// A stale version, and awards that don't fit, are refused.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path+"/quotation", map[string]any{"version": version - 1, "awards": split}), http.StatusConflict)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path+"/quotation",
		map[string]any{"version": version, "awards": []map[string]any{{"itemId": b, "supplierId": 2, "qty": 1, "approvedPrice": 1}}}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "invalid_awards")
	// Submitting with line b unawarded is refused.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"version": version}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "T1-BBBB")

	// Send for approval with line b to the whole-event bidder.
	full := append(split, map[string]any{"itemId": b, "supplierId": 3, "qty": 100, "approvedPrice": 0.09})
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"version": version, "awards": full}), http.StatusOK)
	d = decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "Wait for CAV Review", d.Quotation.StatusLabel)
	var item models.Item
	require.NoError(t, config.DB.First(&item, a).Error)
	require.Equal(t, models.BidQuotationStatusAuditReview, item.SourcingStatus)
	require.False(t, d.Actions["canSaveDraft"])
	require.Equal(t, "Wait for CAV Review", quotationList(t, router, issuer, "/bid-quotations/complete").Items[0].StatusLabel)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path+"/quotation", map[string]any{"version": d.Quotation.Version, "awards": full}), http.StatusConflict)

	// Audit sends it back: a reason is needed, and only Audit may.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, qPath+"/audit/send-back", map[string]any{"comment": "x"}), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/send-back", map[string]any{}), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/ceo/approve", nil), http.StatusForbidden)
	w = sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/send-back", map[string]any{"comment": "Check Delta's price"}), http.StatusOK)
	d = decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "Sent back by Audit", d.Quotation.StatusLabel)

	// Resubmit (the stored awards), Audit approves, the CEO sets a target.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"version": d.Quotation.Version}), http.StatusOK)
	d = decodeQuotation(t, w.Body.Bytes())
	sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", nil), http.StatusConflict) // still with Audit
	w = sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/approve", map[string]any{"version": d.Quotation.Version}), http.StatusOK)
	require.Equal(t, "Wait for CEO approve", decodeQuotation(t, w.Body.Bytes()).Quotation.StatusLabel)
	require.NoError(t, config.DB.First(&item, a).Error)
	require.Equal(t, models.BidQuotationStatusCeoReview, item.SourcingStatus)
	w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodGet, path+"/quotation", nil), http.StatusOK)
	require.True(t, decodeQuotation(t, w.Body.Bytes()).Actions["canCeoSendBack"])
	w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/send-back", map[string]any{"targetPrice": 0.2}), http.StatusOK)
	d = decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "CEO set Target", d.Quotation.StatusLabel)
	require.InDelta(t, 0.2, d.Quotation.TargetPrice, 1e-9)
	require.Equal(t, "CEO set Target", quotationList(t, router, issuer, "/bid-quotations/complete").Items[0].StatusLabel)
	// Not CEO-approved yet (sent back), so it is not on the Awarded List.
	require.EqualValues(t, 0, awardedList(t, router, issuer, "/awarded-bids").TotalCount)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/awarded-bids/%d", eventID), nil), http.StatusNotFound)

	// Round again: through Audit and the CEO to approved.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"version": d.Quotation.Version}), http.StatusOK)
	sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/approve", nil), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", map[string]any{"comment": "OK"}), http.StatusOK)
	d = decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "Approved", d.Quotation.StatusLabel)
	require.NoError(t, config.DB.First(&item, a).Error)
	require.Equal(t, models.BidQuotationStatusApproved, item.SourcingStatus)
	// (6×1.5 + 4×1.8 + 100×0.09) ÷ 110
	require.InDelta(t, 25.2/110, d.Quotation.ApprovedPrice, 1e-9)
	actions := []string{}
	for _, s := range d.Quotation.Steps {
		if s.Action != models.BidQuotationActionSave {
			actions = append(actions, s.Action)
		}
	}
	require.Equal(t, []string{"submit", "audit_send_back", "submit", "audit_approve", "ceo_send_back", "submit", "audit_approve", "ceo_approve"}, actions)

	// It leaves the Complete Bid List for the Approved Quotation List.
	require.EqualValues(t, 0, quotationList(t, router, issuer, "/bid-quotations/complete").TotalCount)
	approved := quotationList(t, router, issuer, "/bid-quotations/approved")
	require.EqualValues(t, 1, approved.TotalCount)
	got := approved.Items[0]
	require.Equal(t, d.Quotation.Code, got.QuotationNo)
	require.Equal(t, "Approved", got.StatusLabel)
	require.NotNil(t, got.ApprovedDate)
	require.InDelta(t, 30.0/110, got.CsPrice, 1e-9)
	require.InDelta(t, 25.2/110, got.ApprovedPrice, 1e-9)
	require.Equal(t, []string{"Etasia", "Delta", "Whole Co"}, got.ApprovedSuppliers)

	// The Cost Details item popup reads the same CEO approval time through
	// the award's item_id, for every USN covered by this quotation.
	w = sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/cost-sheets/order-book/1", nil), http.StatusOK)
	var sheet struct {
		CostSheet *struct {
			Items []struct {
				PriceApprovedAt string `json:"priceApprovedAt"`
			} `json:"items"`
		} `json:"costSheet"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &sheet))
	require.NotNil(t, sheet.CostSheet)
	require.Len(t, sheet.CostSheet.Items, 2)
	for _, item := range sheet.CostSheet.Items {
		require.Equal(t, now.Format(time.RFC3339Nano), item.PriceApprovedAt)
	}

	// The CEO's approval puts it on the Awarded List.
	awarded := awardedList(t, router, issuer, "/awarded-bids")
	require.EqualValues(t, 1, awarded.TotalCount)
	ar := awarded.Items[0]
	require.Equal(t, eventID, ar.EventID)
	require.Equal(t, got.EventCode, ar.BidID)
	require.Equal(t, "Mixed", ar.Type)
	require.Equal(t, "3", ar.ApprovedSupplier)
	require.Equal(t, 3, ar.SupplierCount)
	require.InDelta(t, 30.0, ar.TotalCsValue, 1e-9)
	require.InDelta(t, 25.2, ar.TotalBidValue, 1e-9)
	require.InDelta(t, 4.8, ar.TotalSavedValue, 1e-9)
	require.Equal(t, got.ApprovedByName, ar.ApprovedBy) // test tokens carry no name
	require.NotNil(t, ar.ApprovedDate)
	require.EqualValues(t, 1, awardedList(t, router, issuer, "/awarded-bids?search=delta").TotalCount)

	// The Awarded Details page: budget 20 + 10, approved 25.2.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/awarded-bids/%d", eventID), nil), http.StatusOK)
	var ad sourcing.AwardedDetail
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &ad))
	require.Equal(t, got.EventCode, ad.BidID)
	require.Equal(t, "Mixed", ad.ItemCategory)
	require.Equal(t, "2 items", ad.Description)
	require.InDelta(t, 110, ad.RequiredQty, 1e-9)
	require.Equal(t, 1, ad.CsNumberCovered)
	require.Equal(t, "Approved", ad.StatusLabel)
	require.InDelta(t, 30.0, ad.BudgetedValue, 1e-9)
	require.InDelta(t, 25.2, ad.ApprovedValue, 1e-9)
	require.InDelta(t, 4.8, ad.PnL, 1e-9)
	require.InDelta(t, 16.0, ad.PnLPercent, 1e-9)
	require.InDelta(t, 25.2/110, ad.ApprovedPrice, 1e-9)
	require.NotNil(t, ad.Timeline.PriceApprovedAt)
	require.Len(t, ad.Suppliers, 3)
	bySupplier := map[string]sourcing.AwardedSupplierRow{}
	for _, s := range ad.Suppliers {
		bySupplier[s.Supplier] = s
		require.True(t, s.IsApproved)
	}
	etasia := bySupplier["Etasia"]
	require.InDelta(t, 9.0, *etasia.ApprovedValue, 1e-9) // 6 × 1.5
	require.InDelta(t, 1.5, *etasia.ApprovedPrice, 1e-9)
	require.InDelta(t, -3.0, *etasia.PnL, 1e-9) // 9 − 6 × 2: a saving
	require.InDelta(t, 1.6, etasia.BidPrice, 1e-9)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/awarded-bids/999999", nil), http.StatusNotFound)

	// Nothing more to decide, and an approved bid can't be re-launched.
	sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", nil), http.StatusConflict)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/relaunch", nil), http.StatusConflict)
}

func TestBidQuotation_CeoCanAwardTwoSuppliers(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	itemID := seedLine(t, 1, "fabric", "F1-MULTI", "Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Supplier One", models.SupplierStatusActive)
	seedSupplierWith(t, 2, "Supplier Two", models.SupplierStatusActive)
	path, _ := launchAndClose(t, router, issuer, []uint{itemID},
		map[string]any{"itemId": itemID, "supplierId": 1, "offerPrice": 1.5},
		map[string]any{"itemId": itemID, "supplierId": 2, "offerPrice": 1.8},
	)

	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{
		"awards": []map[string]any{{"itemId": itemID, "supplierId": 1, "qty": 10, "approvedPrice": 1.5}},
	}), http.StatusOK)
	detail := decodeQuotation(t, w.Body.Bytes())
	qPath := fmt.Sprintf("/bid-quotations/%d", detail.Quotation.ID)
	sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/approve", nil), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", map[string]any{
		"supplierIds": []uint{1, 2},
	}), http.StatusOK)
	detail = decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "Approved", detail.Quotation.StatusLabel)
	require.Len(t, detail.Quotation.Awards, 2)
	require.EqualValues(t, 1, detail.Quotation.Awards[0].SupplierID)
	require.EqualValues(t, 2, detail.Quotation.Awards[1].SupplierID)
	require.InDelta(t, 5, detail.Quotation.Awards[0].Qty, 1e-9)
	require.InDelta(t, 5, detail.Quotation.Awards[1].Qty, 1e-9)
}

func TestBidQuotation_SubmitClearsOutdatedItemVerification(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	itemID := seedLine(t, 1, "fabric", "F1-VERIFY", "Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Supplier One", models.SupplierStatusActive)
	path, _ := launchAndClose(t, router, issuer, []uint{itemID},
		map[string]any{"itemId": itemID, "supplierId": 1, "offerPrice": 1.5},
	)
	// Verification can leave the independent item status behind sourcing.
	require.NoError(t, config.DB.Model(&models.Item{}).Where("id = ?", itemID).
		UpdateColumns(map[string]any{"status": models.ItemStatusForVerification, "verify_status": "requested",
			"verify_requested_at": time.Now(), "verify_requested_by": "Source", "verify_prev_status": models.ItemStatusPending}).Error)
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{
		"awards": []map[string]any{{"itemId": itemID, "supplierId": 1, "qty": 10, "approvedPrice": 1.5}},
	}), http.StatusOK)
	require.Equal(t, models.BidQuotationStatusAuditReview, decodeQuotation(t, w.Body.Bytes()).Status)
	var item models.Item
	require.NoError(t, config.DB.First(&item, itemID).Error)
	require.Equal(t, models.BidQuotationStatusDraft, item.Status)
	require.Equal(t, models.BidQuotationStatusAuditReview, item.SourcingStatus)
	require.Empty(t, item.VerifyStatus)
	require.Nil(t, item.VerifyRequestedAt)
	require.Empty(t, item.VerifyRequestedBy)
	require.Empty(t, item.VerifyPrevStatus)
	require.Equal(t, "Cotton", item.ItemName)
	require.EqualValues(t, 1, item.CostSheetID)
}

func TestBidQuotations_Relaunch(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "Twill", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive)
	path, oldID := launchAndClose(t, router, issuer, []uint{a}, map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 3})

	// Re-launching needs sourcing:bid.write.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, path+"/relaunch", nil), http.StatusForbidden)

	// Save a quotation draft first, so the re-bid has one to clear.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path+"/quotation", map[string]any{"awards": []any{}}), http.StatusOK)
	var before models.BiddingEvent
	require.NoError(t, config.DB.First(&before, oldID).Error)

	// The same bid goes back to draft: same id and code, same lines, and its
	// supplier (offer and invite) stays.
	// The re-bid carries the CEO's note, kept on the bid.
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/relaunch", map[string]any{"comment": "  Testing  "}), http.StatusOK)
	next := decodeEvent(t, w.Body.Bytes())
	require.Equal(t, oldID, next.ID)
	require.Equal(t, "Testing", next.CeoComment)
	var stored models.BiddingEvent
	require.NoError(t, config.DB.First(&stored, oldID).Error)
	require.Equal(t, "Testing", stored.CeoComment)
	require.Equal(t, before.Code, next.Code)
	require.Equal(t, models.BiddingStatusDraft, next.Status)
	require.Nil(t, next.StartAt)
	require.Nil(t, next.EndAt)
	require.Len(t, next.Items, 1)
	require.Equal(t, a, next.Items[0].ItemID)
	// offerCount is suppliers who accepted the invite in the portal, not recorded offers.
	require.Zero(t, next.OfferCount)
	require.Equal(t, 1, next.InviteCount)

	// It leaves the Complete Bid List, keeps its offers and invites, and its
	// old quotation is gone.
	require.EqualValues(t, 0, quotationList(t, router, issuer, "/bid-quotations/complete").TotalCount)
	var offers, invites, quotations int64
	require.NoError(t, config.DB.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", oldID).Count(&offers).Error)
	require.NoError(t, config.DB.Model(&models.BiddingInvite{}).Where("bidding_event_id = ?", oldID).Count(&invites).Error)
	require.NoError(t, config.DB.Model(&models.BidQuotation{}).Where("bidding_event_id = ?", oldID).Count(&quotations).Error)
	require.EqualValues(t, 1, offers)
	require.EqualValues(t, 1, invites)
	require.Zero(t, quotations)

	// A draft cannot be re-launched again, and it launches like any other,
	// with its supplier still on it.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/relaunch", nil), http.StatusConflict)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/launch", oldID), nil), http.StatusOK)
	// The CEO's note stays through launching (and so through saving as draft
	// and scheduling, which go the same way).
	require.Equal(t, "Testing", decodeEvent(t, w.Body.Bytes()).CeoComment)
	require.NoError(t, config.DB.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", oldID).Count(&offers).Error)
	require.EqualValues(t, 1, offers)
}

func TestBidQuotations_NoBidsCannotBeSubmitted(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	itemID := seedLine(t, 1, "trim", "T1-NOBID", "Main label", 100, 0.013, true)
	path, _ := launchAndClose(t, router, issuer, []uint{itemID})

	list := quotationList(t, router, issuer, "/bid-quotations/complete")
	require.Len(t, list.Items, 1)
	require.Equal(t, "Closed – No Bids", list.Items[0].StatusLabel)
	require.Zero(t, list.Items[0].EventAttend)

	w := sapDo(t, router,
		authedRequest(issuer, 7, "Source", http.MethodGet, path+"/quotation", nil),
		http.StatusOK,
	)
	detail := decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "Closed – No Bids", detail.Label)
	require.False(t, detail.Actions["canSaveDraft"])
	require.False(t, detail.Actions["canSubmit"])
	require.True(t, detail.Actions["canRelaunch"])

	w = sapDo(t, router,
		authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"awards": []any{}}),
		http.StatusConflict,
	)
	require.Contains(t, w.Body.String(), "no_bids")
}

func TestBidQuotation_CeoLowestPricePerItemIncludesTies(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-LOW-A", "Cotton", 10, 2, true)
	b := seedLine(t, 1, "fabric", "F1-LOW-B", "Twill", 12, 3, true)
	for id := uint(1); id <= 3; id++ {
		seedSupplierWith(t, id, fmt.Sprintf("Supplier %d", id), models.SupplierStatusActive)
	}
	path, _ := launchAndClose(t, router, issuer, []uint{a, b},
		map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 1.5},
		map[string]any{"itemId": a, "supplierId": 2, "offerPrice": 1.5},
		map[string]any{"itemId": a, "supplierId": 3, "offerPrice": 1.8},
		map[string]any{"itemId": b, "supplierId": 1, "offerPrice": 2.5},
		map[string]any{"itemId": b, "supplierId": 2, "offerPrice": 2.8},
		map[string]any{"itemId": b, "supplierId": 3, "offerPrice": 2.0},
	)
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{
		"skipAudit": true,
		"awards": []map[string]any{
			{"itemId": a, "supplierId": 3, "qty": 10, "approvedPrice": 1.8},
			{"itemId": b, "supplierId": 1, "qty": 12, "approvedPrice": 2.5},
		},
	}), http.StatusOK)
	detail := decodeQuotation(t, w.Body.Bytes())
	qPath := fmt.Sprintf("/bid-quotations/%d", detail.Quotation.ID)
	w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", map[string]any{
		"lowestPricePerItem": true,
	}), http.StatusOK)
	detail = decodeQuotation(t, w.Body.Bytes())
	require.Equal(t, "Approved", detail.Quotation.StatusLabel)
	require.Len(t, detail.Quotation.Awards, 3)
	for _, award := range detail.Quotation.Awards {
		if award.ItemID == a {
			require.Contains(t, []uint{1, 2}, award.SupplierID)
			require.InDelta(t, 5, award.Qty, 1e-9)
			require.InDelta(t, 1.5, award.ApprovedPrice, 1e-9)
		} else {
			require.Equal(t, b, award.ItemID)
			require.EqualValues(t, 3, award.SupplierID)
			require.InDelta(t, 12, award.Qty, 1e-9)
			require.InDelta(t, 2, award.ApprovedPrice, 1e-9)
		}
	}

	// Each item's popup must show only that item's winners and amounts.
	router.GET("/items/:id/approved-awards", controllers.GetItemApprovedAwards)
	for _, tc := range []struct {
		item      uint
		suppliers []uint
		qty       float64
		price     float64
	}{
		{a, []uint{1, 2}, 5, 1.5},
		{b, []uint{3}, 12, 2},
	} {
		w := sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodGet,
			fmt.Sprintf("/items/%d/approved-awards", tc.item), nil), http.StatusOK)
		var response struct {
			Items []struct {
				SupplierID uint    `json:"supplierId"`
				Qty        float64 `json:"qty"`
				Price      float64 `json:"approvedPrice"`
				Value      float64 `json:"value"`
			} `json:"items"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &response))
		require.Len(t, response.Items, len(tc.suppliers))
		for _, award := range response.Items {
			require.Contains(t, tc.suppliers, award.SupplierID)
			require.InDelta(t, tc.qty, award.Qty, 1e-9)
			require.InDelta(t, tc.price, award.Price, 1e-9)
			require.InDelta(t, tc.qty*tc.price, award.Value, 1e-9)
		}
	}
}

func TestBidQuotation_CeoUsesBidPriceAndApprovesZeroQuantity(t *testing.T) {
	for _, tc := range []struct {
		name    string
		qty     float64
		prices  []float64
		winners []uint
	}{
		{"different bids with tied negotiated prices", 10, []float64{2, 3}, []uint{1}},
		{"sole supplier with zero quantity", 0, []float64{0.056}, []uint{1}},
		{"tied lowest bids", 10, []float64{2, 2, 3}, []uint{1, 2}},
		{"zero quantity tied bids", 0, []float64{2, 2, 3}, []uint{1, 2}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			router, issuer := setupSourcingRouter(t)
			seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
			item := seedLine(t, 1, "fabric", "F1-BID-PRICE", "Cotton", tc.qty, 2, true)
			offers := []map[string]any{}
			for i, price := range tc.prices {
				id := uint(i + 1)
				seedSupplierWith(t, id, fmt.Sprintf("Supplier %d", id), models.SupplierStatusActive)
				offers = append(offers, map[string]any{"itemId": item, "supplierId": id, "offerPrice": price, "negotiatedPrice": 3})
			}
			path, _ := launchAndClose(t, router, issuer, []uint{item}, offers...)
			awards := []map[string]any{}
			if tc.qty > 0 {
				awards = append(awards, map[string]any{"itemId": item, "supplierId": 1, "qty": tc.qty, "approvedPrice": 3})
			}
			w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"skipAudit": true, "awards": awards}), http.StatusOK)
			detail := decodeQuotation(t, w.Body.Bytes())
			qPath := fmt.Sprintf("/bid-quotations/%d", detail.Quotation.ID)
			w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", map[string]any{"lowestPricePerItem": true}), http.StatusOK)
			detail = decodeQuotation(t, w.Body.Bytes())
			require.Len(t, detail.Quotation.Awards, len(tc.winners))
			for _, award := range detail.Quotation.Awards {
				require.Contains(t, tc.winners, award.SupplierID)
				require.InDelta(t, tc.prices[0], award.ApprovedPrice, 1e-9)
				require.InDelta(t, tc.qty/float64(len(tc.winners)), award.Qty, 1e-9)
			}
			w = sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodGet, fmt.Sprintf("/awarded-bids/%d", detail.Event.ID), nil), http.StatusOK)
			var awarded struct {
				ApprovedPrice float64 `json:"approvedPrice"`
				Suppliers     []struct {
					SupplierID    uint     `json:"supplierId"`
					IsApproved    bool     `json:"isApproved"`
					ApprovedPrice *float64 `json:"approvedPrice"`
				} `json:"suppliers"`
			}
			require.NoError(t, json.Unmarshal(w.Body.Bytes(), &awarded))
			require.InDelta(t, tc.prices[0], awarded.ApprovedPrice, 1e-9)
			for _, supplier := range awarded.Suppliers {
				want := false
				for _, id := range tc.winners {
					if id == supplier.SupplierID {
						want = true
					}
				}
				require.Equal(t, want, supplier.IsApproved)
				if want {
					require.NotNil(t, supplier.ApprovedPrice)
					require.InDelta(t, tc.prices[0], *supplier.ApprovedPrice, 1e-9)
				}
			}
		})
	}
}
