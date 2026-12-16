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
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupBuyerRouter wires every buyer route the way routes.go does, behind
// real auth and the buyer:write gate. There is no approval step: a merchant
// activates and deactivates buyers (buyer:write).
func setupBuyerRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	gdb := testutil.SetupDB(t, append(models.BuyerModels(),
		&models.Supplier{}, &models.SupplierNomination{}, &models.User{}, &models.Activity{},
		// What a nomination change flags for review reads these (#1918).
		&models.CostSheet{}, &models.Item{}, &models.OrderBook{}, &models.BiddingEvent{}, &models.BiddingEventItem{}, &models.PI{},
		// What a buyer delete, rename and exposure read (#1856).
		&models.PoOrderBook{}, &models.OrderProjection{}, &models.FeasibilityModel{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{},
		&rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	r := gin.New()
	r.Use(authz.AuthMiddleware(issuer))
	r.GET("/buyers/summary", controllers.GetBuyerSummaries)
	r.POST("/buyers/check-duplicates", controllers.CheckBuyerDuplicates)
	r.GET("/buyers/:id", controllers.GetBuyer)
	r.GET("/buyers/:id/setup", controllers.GetBuyerSetup)
	r.GET("/buyers/:id/order-context", controllers.GetBuyerOrderContext)
	r.GET("/buyers/:id/costing-defaults", controllers.GetBuyerCostingDefaults)
	w := r.Group("", rbac.RequirePermission(rbac.Cache, rbac.PermBuyerWrite))
	w.POST("/buyers", controllers.CreateBuyer)
	w.PUT("/buyers/:id", controllers.UpdateBuyer)
	w.PATCH("/buyers/:id", controllers.PatchBuyer)
	w.DELETE("/buyers/:id", controllers.DeleteBuyer)
	w.PUT("/buyers/:id/sections/:section", controllers.UpdateBuyerSection)
	w.PUT("/buyers/:id/section-owners", controllers.UpdateBuyerSectionOwners)
	w.POST("/buyers/:id/activate", controllers.ActivateBuyer)
	w.POST("/buyers/:id/deactivate", controllers.DeactivateBuyer)
	return r, issuer
}

// asMerchant is the actor who sets buyers up and activates them.
func asMerchant(issuer *authn.TokenIssuer, method, path string, version int, body any) *http.Request {
	return versionedRequest(issuer, 7, "Mina", "Merchandiser", method, path, version, body)
}

func decodeBuyer(t *testing.T, w *httptest.ResponseRecorder) dto.BuyerDetailDTO {
	t.Helper()
	var out dto.BuyerDetailDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	return out
}

func errorFields(t *testing.T, w *httptest.ResponseRecorder) []string {
	t.Helper()
	var body struct {
		Errors []models.FieldValidationError `json:"errors"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &body), w.Body.String())
	out := make([]string, 0, len(body.Errors))
	for _, e := range body.Errors {
		out = append(out, e.Field)
	}
	return out
}

// identityBody is a buyer with Identity & Contacts complete, but no Commercial
// & Finance setup.
func identityBody(name, group, taxID string) map[string]any {
	return map[string]any{
		"clientType": "Brand owner", "clientLegalName": name + " GmbH", "buyerName": name, "label": "Key Account",
		"buyerGroup": group, "country": "Germany", "region": "Europe", "registeredAddress": "1 Hauptstr, Berlin",
		"billingSameAsRegistered": true, "taxId": taxID,
		"brands": []map[string]any{{"brandName": name + " Kids"}, {"brandName": name + " Men"}},
		"contacts": []map[string]any{
			{"contactName": "Pia", "email": "pia@acme.test", "roles": []string{"PO", "Shipping"}, "isPrimary": true},
			{"contactName": "Ola", "email": "ola@acme.test", "roles": []string{"AccountsPayable"}, "isPrimary": true},
		},
		"shippingDestinations": []map[string]any{{"destinationCountry": "Germany", "consignee": "Acme DC"}},
		"sizeList":             []map[string]any{{"department": "Kids", "productCategory": "Tops", "productType": "Tee", "sizeType": "Alpha"}},
	}
}

func financeBody() map[string]any {
	return map[string]any{
		"currencies":   []map[string]any{{"currency": "EUR"}},
		"paymentTerms": []map[string]any{{"paymentTerms": "60 days", "countDaysFrom": "Invoice date", "incoterm": "FOB"}},
	}
}

// readyBody is a buyer meeting the whole minimum setup.
func readyBody(name, group, taxID string) map[string]any {
	b := identityBody(name, group, taxID)
	for k, v := range financeBody() {
		b[k] = v
	}
	return b
}

func TestBuyer_CreateSectionsActivateDeactivate(t *testing.T) {
	r, issuer := setupBuyerRouter(t)

	// Create: always a Draft, whatever status is sent; it gets a Buyer ID
	// and brand codes, and its setup lists what's missing.
	body := identityBody("Acme", "Acme Group", "DE-111")
	body["status"] = models.BuyerStatusActive
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))
	require.Equal(t, models.BuyerStatusDraft, created.Status)
	require.Equal(t, "BY-0001", created.BuyerCode)
	require.Equal(t, "BY-0001-B01", created.Brands[0].BrandCode)
	require.Equal(t, "BY-0001-B02", created.Brands[1].BrandCode)
	require.Equal(t, "1 Hauptstr, Berlin", created.BillingAddress)
	require.False(t, created.Setup.CanActivate)
	require.True(t, created.Setup.Sections[0].Complete, "%+v", created.Setup.Sections[0].Missing)
	require.False(t, created.Setup.Sections[1].Complete)
	path := fmt.Sprintf("/buyers/%d", created.ID)

	// Activating now ("Add Now") is refused with the missing Commercial &
	// Finance items; the buyer stays a Draft.
	w := do(t, r, asMerchant(issuer, http.MethodPost, path+"/activate", 0, nil), http.StatusUnprocessableEntity)
	require.ElementsMatch(t, []string{"currencies", "paymentTerms"}, errorFields(t, w))

	// Finance and the merchant save their own sections from the same
	// version: different sections merge.
	do(t, r, versionedRequest(issuer, 9, "Farah", "ACC_SAP", http.MethodPut, path+"/sections/commercial_finance",
		created.Version, financeBody()), http.StatusOK)
	merchantEdit := identityBody("Acme", "Acme Group", "DE-111")
	merchantEdit["region"] = "Western Europe"
	w = do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/identity_contacts", created.Version, merchantEdit), http.StatusOK)
	require.Equal(t, fmt.Sprint(created.Version), w.Header().Get("X-Merged-From"))
	merged := decodeBuyer(t, w)
	require.Equal(t, "Western Europe", merged.Region)
	require.Len(t, merged.PaymentTerms, 1, "the finance save survived the merchant's")
	require.True(t, merged.Setup.CanActivate, "%+v", merged.Setup.Missing)

	// No approval: the merchant activates it straight to Active.
	active := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, path+"/activate", 0, nil), http.StatusOK))
	require.Equal(t, models.BuyerStatusActive, active.Status)
	require.Equal(t, "11_buyer_add", active.Status)
	require.True(t, active.Setup.Selectable)
	do(t, r, asMerchant(issuer, http.MethodPost, path+"/activate", 0, nil), http.StatusConflict)

	var selectable []dto.BuyerSummaryDTO
	require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet, "/buyers/summary?selectable=true", 0, nil), http.StatusOK).Body.Bytes(), &selectable))
	require.Len(t, selectable, 1)
	require.Equal(t, "Pia", selectable[0].ContactPersonName, "the summary's contact is the primary PO contact")
	require.Equal(t, "Acme Kids", selectable[0].Brand)
	require.Equal(t, "Active", selectable[0].StatusLabel)

	// An Active buyer can't be deleted, nor its status patched.
	do(t, r, asMerchant(issuer, http.MethodDelete, path, 0, nil), http.StatusConflict)
	do(t, r, asMerchant(issuer, http.MethodPatch, path, 0, map[string]any{"status": models.BuyerStatusDraft}), http.StatusBadRequest)

	// Deactivate needs a reason; an Inactive buyer isn't selectable.
	do(t, r, asMerchant(issuer, http.MethodPost, path+"/deactivate", 0, map[string]any{}), http.StatusUnprocessableEntity)
	inactive := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, path+"/deactivate", 0, map[string]any{"reason": "Stopped trading"}), http.StatusOK))
	require.Equal(t, models.BuyerStatusInactive, inactive.Status)
	require.Equal(t, "Stopped trading", inactive.InactiveReason)
	require.Equal(t, "Mina", inactive.DeactivatedByName)
	require.False(t, inactive.Setup.Selectable)
	do(t, r, asMerchant(issuer, http.MethodPost, path+"/deactivate", 0, map[string]any{"reason": "again"}), http.StatusConflict)

	var summaries []dto.BuyerSummaryDTO
	require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet, "/buyers/summary?status="+models.BuyerStatusInactive, 0, nil), http.StatusOK).Body.Bytes(), &summaries))
	require.Len(t, summaries, 1)
	require.Equal(t, "Stopped trading", summaries[0].InactiveReason)

	reactivated := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, path+"/activate", 0, nil), http.StatusOK))
	require.Equal(t, models.BuyerStatusActive, reactivated.Status)
	require.Empty(t, reactivated.InactiveReason)
	require.Empty(t, reactivated.DeactivatedByName)
}

// A section save changes only the keys its body sends: saving just the
// contacts keeps the identity fields and brands, and a grid left out keeps
// its rows.
func TestBuyer_SectionSaveKeepsWhatItDoesNotSend(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme", "Acme Group", "")), http.StatusCreated))
	path := fmt.Sprintf("/buyers/%d", created.ID)

	contacts := map[string]any{"contacts": []map[string]any{
		{"contactName": "Pia", "roles": []string{"PO"}, "isPrimary": true},
		{"contactName": "Ola", "roles": []string{"AccountsPayable"}, "isPrimary": true},
		{"contactName": "Sam", "roles": []string{"Quality"}},
	}}
	saved := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/identity_contacts", created.Version, contacts), http.StatusOK))
	require.Len(t, saved.Contacts, 3)
	require.Equal(t, "Acme", saved.BuyerName)
	require.Equal(t, "Acme GmbH", saved.ClientLegalName)
	require.Equal(t, "Germany", saved.Country)
	require.Len(t, saved.Brands, 2)
	require.Equal(t, created.Brands[1].BrandCode, saved.Brands[1].BrandCode)
	require.Len(t, saved.ShippingDestinations, 1)

	// Nothing of the section in the body: refused, not an empty save.
	do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/commercial_finance", 0, map[string]any{"buyerName": "x"}), http.StatusBadRequest)

	do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/commercial_finance", 0, financeBody()), http.StatusOK)
	saved = decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/commercial_finance", 0,
		map[string]any{"currencies": []map[string]any{{"currency": "USD"}}}), http.StatusOK))
	require.Equal(t, "USD", saved.Currencies[0].Currency)
	require.Len(t, saved.PaymentTerms, 1, "payment terms weren't sent, so they stay")

	active := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, path+"/activate", 0, nil), http.StatusOK))
	require.Equal(t, models.BuyerStatusActive, active.Status)
}

func TestBuyer_PutReplacesGridsAndKeepsServerFields(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, readyBody("Acme", "G", "")), http.StatusCreated))
	path := fmt.Sprintf("/buyers/%d", created.ID)

	body := readyBody("Acme", "G", "")
	body["status"] = models.BuyerStatusActive
	body["buyerCode"] = "HACKED"
	body["brands"] = []map[string]any{
		{"brandName": "Acme Kids", "brandCode": created.Brands[0].BrandCode},
		{"brandName": "Acme Home"},
	}
	body["contacts"] = []map[string]any{{"contactName": "Pia", "roles": []string{"PO"}, "isPrimary": true}}
	updated := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPut, path, created.Version, body), http.StatusOK))
	require.Equal(t, models.BuyerStatusDraft, updated.Status)
	require.Equal(t, created.BuyerCode, updated.BuyerCode)
	require.Len(t, updated.Brands, 2)
	require.Equal(t, "BY-0001-B01", updated.Brands[0].BrandCode, "a code sent back is kept")
	require.Equal(t, "BY-0001-B02", updated.Brands[1].BrandCode)
	require.Len(t, updated.Contacts, 1)
	require.Contains(t, fieldsOf(updated.Setup.Missing), "contacts", "no primary Accounts Payable contact any more")

	// Two primary PO contacts for the same brand are refused.
	body["contacts"] = []map[string]any{
		{"contactName": "Pia", "roles": []string{"PO"}, "isPrimary": true},
		{"contactName": "Ole", "roles": []string{"PO"}, "isPrimary": true},
	}
	w := do(t, r, asMerchant(issuer, http.MethodPut, path, updated.Version, body), http.StatusUnprocessableEntity)
	require.Contains(t, errorFields(t, w), "contacts[1].isPrimary")

	// A Draft can be deleted.
	do(t, r, asMerchant(issuer, http.MethodDelete, path, 0, nil), http.StatusNoContent)
}

func fieldsOf(errs []models.FieldValidationError) []string {
	out := make([]string, 0, len(errs))
	for _, e := range errs {
		out = append(out, e.Field)
	}
	return out
}

func TestBuyer_Duplicates(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme Apparel", "G", "DE-123 456")), http.StatusCreated)

	check := func(q map[string]any) (out struct {
		PossibleDuplicates []dto.BuyerDuplicateDTO `json:"possibleDuplicates"`
		BlocksSave         bool                    `json:"blocksSave"`
	}) {
		w := do(t, r, asMerchant(issuer, http.MethodPost, "/buyers/check-duplicates", 0, q), http.StatusOK)
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		return out
	}
	byName := check(map[string]any{"clientLegalName": "ACME APPAREL G.m.b.H.", "country": "germany"})
	require.Len(t, byName.PossibleDuplicates, 1)
	require.Equal(t, []string{models.BuyerMatchLegalName}, byName.PossibleDuplicates[0].MatchedOn)
	require.False(t, byName.BlocksSave, "a name match is only a warning")

	byTax := check(map[string]any{"country": "Germany", "taxId": "de123456"})
	require.True(t, byTax.BlocksSave)
	require.Empty(t, check(map[string]any{"clientLegalName": "Acme Apparel GmbH", "country": "France"}).PossibleDuplicates)
	require.Empty(t, check(map[string]any{"id": 1, "clientLegalName": "Acme Apparel GmbH", "country": "Germany"}).PossibleDuplicates,
		"a buyer doesn't match itself")

	// Saving a second buyer with that tax ID in the same country is refused;
	// in another country it isn't.
	dup := identityBody("Acme Two", "G", "DE123456")
	w := do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, dup), http.StatusConflict)
	require.Contains(t, w.Body.String(), "duplicate_buyer")
	dup["country"] = "Austria"
	do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, dup), http.StatusCreated)
}

func TestBuyer_NominatedItemsTakeTheSupplierApproval(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	approvedAt := time.Date(2026, 11, 17, 9, 0, 0, 0, time.UTC)
	noHooks := config.DB.Session(&gorm.Session{SkipHooks: true})
	require.NoError(t, noHooks.Create(&models.Supplier{SupplierName: "Zip Co", Status: models.SupplierStatusActive,
		ApprovedByName: "Manoj Dimri", ApprovedByRole: "CEO", ApprovedAt: &approvedAt}).Error)
	require.NoError(t, noHooks.Create(&models.Supplier{SupplierName: "Draft Co", Status: models.SupplierStatusDraft}).Error)

	body := identityBody("Acme", "G", "")
	body["nominatedItems"] = []map[string]any{{"itemCategory": "Zipper", "nominatedSupplierId": 2, "approvedByName": "Me"}}
	w := do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusUnprocessableEntity)
	require.Equal(t, []string{"nominatedItems[0].nominatedSupplierId"}, errorFields(t, w))

	body["nominatedItems"] = []map[string]any{{"itemCategory": "Zipper", "nominatedSupplierId": 1, "approvedByName": "Me", "costPerUnit": 0.12, "currency": "USD"}}
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))
	require.Len(t, created.NominatedItems, 1)
	n := created.NominatedItems[0]
	require.Equal(t, "Zip Co", n.SupplierName)
	require.Equal(t, "Manoj Dimri", n.ApprovedByName, "taken from the supplier, not the body")
	require.Equal(t, "CEO", n.ApprovedByRole)
	require.NotNil(t, n.ApprovedAt)
	require.True(t, approvedAt.Equal(*n.ApprovedAt))
	require.Equal(t, models.NominationVerified, n.VerificationStatus)
}

func TestBuyer_PayerEntityAndOrderContext(t *testing.T) {
	r, issuer := setupBuyerRouter(t)

	// The group's paying entity, Active, with its own payment terms.
	payerBody := readyBody("Acme Holding", "Acme Group", "")
	payerBody["paymentTerms"] = []map[string]any{{"paymentTerms": "90 days", "incoterm": "FOB"}}
	payerBody["exposures"] = []map[string]any{{"exposureCap": 1000, "currentExposure": 250, "currency": "EUR"}}
	payer := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, payerBody), http.StatusCreated))
	// The current exposure is worked out from open POs (none yet), not
	// taken from the body (#1856).
	require.Equal(t, 0.0, payer.Exposures[0].CurrentExposure)
	require.Equal(t, 1000.0, payer.Exposures[0].Headroom)

	// A payer must be in the same buyer group.
	other := readyBody("Other", "Other Group", "")
	other["payerBuyerId"] = payer.ID
	w := do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, other), http.StatusUnprocessableEntity)
	require.Equal(t, []string{"payerBuyerId"}, errorFields(t, w))

	body := readyBody("Acme Retail", "Acme Group", "")
	body["payerBuyerId"] = payer.ID
	body["samplingRequirements"] = []map[string]any{
		{"sampleStage": "Proto", "qty": 2},
		{"sampleStage": "Fit", "qty": 3, "prerequisite1": "Proto"},
	}
	body["documents"] = []map[string]any{
		{"docType": models.BuyerDocBuyerManual, "fileUrl": "https://files.test/manual.pdf", "shareWithSuppliers": true},
		{"docType": models.BuyerDocAgreement, "fileUrl": "https://files.test/agreement.pdf"},
	}
	retail := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))

	// While the payer is still a Draft, the buyer's finance setup isn't
	// complete.
	require.Contains(t, fieldsOf(retail.Setup.Missing), "payerBuyerId")
	require.NoError(t, config.DB.Model(&models.Buyer{}).Where("id = ?", payer.ID).
		UpdateColumn("status", models.BuyerStatusActive).Error)
	setup := struct {
		CanActivate bool `json:"canActivate"`
	}{}
	require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d/setup", retail.ID), 0, nil), http.StatusOK).Body.Bytes(), &setup))
	require.True(t, setup.CanActivate)

	var oc dto.BuyerOrderContextDTO
	require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet,
		fmt.Sprintf("/buyers/%d/order-context", retail.ID), 0, nil), http.StatusOK).Body.Bytes(), &oc))
	require.Equal(t, retail.ID, oc.Buyer.ID)
	require.Equal(t, retail.ID, oc.BillTo.ID, "no bill-to entity: the buyer itself")
	require.Equal(t, payer.ID, oc.Payer.ID)
	require.Equal(t, payer.ID, oc.PaymentTermsFrom.ID)
	require.Equal(t, payer.ID, oc.CreditExposureFrom.ID)
	require.Equal(t, "90 days", oc.PaymentTerms[0].PaymentTerms, "the payer's terms apply")
	require.Len(t, oc.Exposures, 1)
	require.Equal(t, "Pia", oc.PrimaryContacts[models.BuyerContactRolePO].ContactName)
	require.Equal(t, "Ola", oc.PrimaryContacts[models.BuyerContactRoleAccountsPayable].ContactName)
	require.Len(t, oc.SamplingPlan, 2)
	require.Equal(t, "Fit", oc.SamplingPlan[1].SampleStage)
	require.Len(t, oc.SupplierDocuments, 1)
	// #1850: the Add PO page picks the destination, and shows its
	// consignee, from these.
	require.Len(t, oc.ShippingDestinations, 1)
	require.Equal(t, "Germany", oc.ShippingDestinations[0].DestinationCountry)
	require.Equal(t, "Acme DC", oc.ShippingDestinations[0].Consignee)
	require.False(t, oc.Selectable, "still a Draft")
}

func TestBuyer_SectionOwners(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	require.NoError(t, config.DB.Session(&gorm.Session{SkipHooks: true}).
		Create(&models.User{Name: "Farah", Role: "ACC_SAP", Email: "farah@test"}).Error)
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme", "G", "")), http.StatusCreated))
	path := fmt.Sprintf("/buyers/%d/section-owners", created.ID)

	do(t, r, asMerchant(issuer, http.MethodPut, path, 0, map[string]any{"nope": map[string]any{"userId": 1}}), http.StatusUnprocessableEntity)
	updated := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPut, path, 0,
		map[string]any{models.BuyerSectionFinance: map[string]any{"userId": 1, "name": "ignored"}}), http.StatusOK))
	finance := updated.Setup.Sections[1]
	require.NotNil(t, finance.Owner)
	require.Equal(t, "Farah", finance.Owner.Name)
	require.Equal(t, "ACC_SAP", finance.OwnerRole)

	cleared := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPut, path, 0,
		map[string]any{models.BuyerSectionFinance: nil}), http.StatusOK))
	require.Nil(t, cleared.Setup.Sections[1].Owner)
}

// #1852: a cost sheet's defaults come from its buyer: the payer's payment
// term, and the Commercial + Finance / Buying Commission percentages from
// the buyer's other charges (free-text charge type, matched by keyword).
func TestBuyer_CostingDefaults(t *testing.T) {
	r, issuer := setupBuyerRouter(t)

	payerBody := readyBody("Acme Holding", "Acme Group", "")
	payerBody["paymentTerms"] = []map[string]any{
		{"paymentTerms": "TT 60 days", "countDaysFrom": "Invoice date", "incoterm": "FOB"},
		{"paymentTerms": "LC at sight", "factory": "Factory B"},
	}
	payer := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, payerBody), http.StatusCreated))
	require.NoError(t, config.DB.Model(&models.Buyer{}).Where("id = ?", payer.ID).
		UpdateColumn("status", models.BuyerStatusActive).Error)

	body := readyBody("Acme Retail", "Acme Group", "")
	body["payerBuyerId"] = payer.ID
	body["otherCharges"] = []map[string]any{
		{"chargeType": "Buying commission", "rate": 5, "chargeBasis": "% of value"},
		{"chargeType": "Commercial & Finance", "rate": 3},
		{"chargeType": "Testing fee", "rate": 0.2, "currency": "USD", "chargeBasis": "Per piece"},
		{"chargeType": "Buying commission", "rate": 9, "validUntil": "2020-01-31"},
	}
	retail := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))

	get := func(query string) dto.BuyerCostingDefaultsDTO {
		var out dto.BuyerCostingDefaultsDTO
		require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet,
			fmt.Sprintf("/buyers/%d/costing-defaults%s", retail.ID, query), 0, nil), http.StatusOK).Body.Bytes(), &out))
		return out
	}

	d := get("?factory=Factory%20A")
	require.Equal(t, retail.ID, d.BuyerID)
	require.Equal(t, payer.ID, d.PaymentTermsFrom.ID, "payment terms come from the payer")
	require.Equal(t, "TT 60 days · from Invoice date · FOB", d.PayTerm)
	require.NotNil(t, d.CommercialPercent)
	require.Equal(t, 3.0, *d.CommercialPercent)
	require.NotNil(t, d.BuyingCommissionPercent)
	require.Equal(t, 5.0, *d.BuyingCommissionPercent, "the expired 9% doesn't apply")
	require.Len(t, d.Charges, 3)
	applied := map[string]string{}
	for _, c := range d.Charges {
		applied[c.ChargeType] = c.AppliedAs
	}
	require.Equal(t, map[string]string{
		"Buying commission":    "buyingCommissionPercent",
		"Commercial & Finance": "commercialPercent",
		"Testing fee":          "",
	}, applied)

	require.Equal(t, "LC at sight", get("?factory=factory%20b").PayTerm)
	// On a day the 9% was still valid both apply; the first entered wins.
	require.Equal(t, 5.0, *get("?date=2020-01-15").BuyingCommissionPercent)
	do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d/costing-defaults?date=9/12/2026", retail.ID), 0, nil), http.StatusBadRequest)
}
