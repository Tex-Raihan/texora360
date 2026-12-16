package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/rbac"
	"backend2/models"
)

// A supplier's bid details carry what the items' buyer asks of it (#1853):
// the buyer's documents shared with suppliers, in the revision the bid went
// live with, and the tests and certificates for the item's category and
// brand.
func TestSupplierPortalBids_BuyerDocumentsAndRequirements(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	addPortalBidRoutes(t, router, issuer)
	require.NoError(t, config.DB.AutoMigrate(
		&models.BuyerDocument{}, &models.BuyerTestingRequirement{}, &models.BuyerCertificateRequirement{},
		&models.Buyer{}, &models.BuyerPaymentTerm{}))
	now := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	// The sheet is buyer 1's (Acme), for its brand Acme Kids.
	require.NoError(t, config.DB.Exec(`INSERT INTO buyers (id) VALUES (1)`).Error)
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET buyer_id = 1, pay_team = 'Wire Transfer (TT)' WHERE id = 1`).Error)
	require.NoError(t, config.DB.Exec(`UPDATE orderbook SET brand = 'Acme Kids' WHERE id = 1`).Error)
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "100% Cotton"})
	linkPortalUser(t, 1, etasiaUser, "Bangladesh")

	raw := config.DB.Session(&gorm.Session{SkipHooks: true})
	doc := func(title, version, effective, brand, url string, shared bool) {
		d := models.BuyerDocument{DocType: "Buyer Manual", Title: title, DocVersion: version,
			EffectiveDate: effective, Brand: brand, FileURL: url, ShareWithSuppliers: shared}
		d.BuyerID = 1
		require.NoError(t, raw.Create(&d).Error)
	}
	doc("QA Manual", "1", "2026-07-01", "", "https://files.example/qa1.pdf", true)
	doc("Men only", "1", "", "Acme Men", "https://files.example/men.pdf", true)
	doc("Internal", "1", "", "", "https://files.example/internal.pdf", false)
	for _, r := range []models.BuyerTestingRequirement{
		{ItemCategory: "Fabric", TestSpecimen: "Shrinkage", AcceptanceCriteria: "±3%", Lab: "SGS"},
		{ItemCategory: "Zipper", TestSpecimen: "Pull strength"},
	} {
		r.BuyerID = 1
		require.NoError(t, raw.Create(&r).Error)
	}
	cert := models.BuyerCertificateRequirement{Requirement: "OEKO-TEX", RequiredCondition: "Class 1", Brand: "Acme Kids"}
	cert.BuyerID = 1
	require.NoError(t, raw.Create(&cert).Error)

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "targetPrice": 1.9, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/launch", e.ID), nil), http.StatusOK)

	// A new revision of the manual, in force today: the live bid keeps v1.
	doc("QA Manual", "2", now.Format("2006-01-02"), "", "https://files.example/qa2.pdf", true)

	w = sapDo(t, router, authedRequest(issuer, etasiaUser, rbac.RoleSupplier, http.MethodGet,
		fmt.Sprintf("/supplier-portal/bids/%d", e.ID), nil), http.StatusOK)
	var d struct {
		PaymentTerms     string   `json:"paymentTerms"`
		TestRequirements []string `json:"testRequirements"`
		Certificates     []string `json:"certificates"`
		Attachments      []struct {
			Name string `json:"name"`
			URL  string `json:"url"`
			Kind string `json:"kind"`
		} `json:"attachments"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	require.Equal(t, "Wire Transfer (TT)", d.PaymentTerms)
	require.Equal(t, []string{"Shrinkage (Fabric): ±3% · SGS"}, d.TestRequirements)
	require.Equal(t, []string{"OEKO-TEX: Class 1"}, d.Certificates)
	var docs []string
	for _, a := range d.Attachments {
		if a.Kind == "buyerDocument" {
			docs = append(docs, a.Name+" "+a.URL)
		}
	}
	require.Equal(t, []string{"Buyer Manual: QA Manual (v1) https://files.example/qa1.pdf"}, docs)
}
