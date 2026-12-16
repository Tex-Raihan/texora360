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
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupSupplierRouter wires the supplier routes the way routes.go does,
// permission gates included.
func setupSupplierRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, &models.Supplier{}, &models.SupplierBusinessConfig{},
		&models.SupplierCertification{}, &models.SupplierNomination{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{},
		&rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.GET("/suppliers/summary", controllers.GetSupplierSummaries)
	router.GET("/suppliers/:id", controllers.GetSupplier)
	write := router.Group("")
	write.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierWrite))
	write.POST("/suppliers", controllers.CreateSupplier)
	write.POST("/suppliers/check-taken", controllers.CheckSupplierTaken)
	write.PUT("/suppliers/:id", controllers.UpdateSupplier)
	write.PATCH("/suppliers/:id", controllers.PatchSupplier)
	router.POST("/suppliers/:id/source-review", controllers.SourceReviewSupplier)
	router.POST("/suppliers/:id/send-for-approval", controllers.SendSupplierForApproval)
	router.POST("/suppliers/:id/final-approve", controllers.FinalApproveSupplier)
	router.DELETE("/suppliers/:id", rbac.RequirePermission(rbac.Cache, rbac.PermSupplierDelete), controllers.DeleteSupplier)
	return router, issuer
}

// fullSupplierBody is a submitted Add Supplier form with every red-star
// field filled in and two rows in each grid.
func fullSupplierBody() map[string]any {
	return map[string]any{
		"supplierName": "Acme Mills", "email": "sales@acme.test",
		"phoneCountryCode": "US", "phoneNumber": "+1 212-555-0173",
		"website": "https://acme.test", "employeeCount": 250,
		"country": "Bangladesh", "city": "Dhaka", "factoryType": "Woven",
		"yearEstablished": 1998, "address": "12 Mill Road",
		"status":  models.SupplierStatusAdd,
		"payment": map[string]any{"paymentTerms": "Net 30", "creditDays": 30, "creditLimit": 50000, "currency": "USD"},
		"bank": map[string]any{
			"bankName": "City Bank", "branchName": "Gulshan", "accountHolderName": "Acme Mills Ltd",
			"accountNumber": "0012345678", "swiftCode": "CIBLBDDH", "bankCountry": "Bangladesh", "currency": "USD",
		},
		"documents": map[string]any{
			"tradeLicenseUrl": "https://files.test/tl.pdf", "tinCertificateUrl": "https://files.test/tin.pdf",
			"binVatCertificateUrl": "https://files.test/bin.pdf", "ircCertificateUrl": "https://files.test/irc.pdf",
			"itemCatalogUrl": "https://files.test/cat.pdf", "bankCertificateUrl": "https://files.test/bank.pdf",
			"agreementUrl": "https://files.test/agr.pdf", "factoryAuditUrl": "https://files.test/audit.pdf",
			"businessProfileUrl": "https://files.test/profile.pdf",
		},
		"businessConfigs": []map[string]any{
			{"itemCategory": "Woven", "itemSubCategory": "Shirt", "itemName": "Poplin Shirt", "monthlyCapacityQty": 10000},
			{"itemCategory": "Denim", "itemName": "5-Pocket Jean", "monthlyCapacityQty": 5000},
		},
		"certifications": []map[string]any{
			{"certificateName": "BSCI", "expiryDate": "2027-06-30", "certificateFileUrl": "https://files.test/bsci.pdf"},
			{"certificateName": "OEKO-TEX", "expiryDate": "2027-01-15"},
		},
		"nominations": []map[string]any{
			{"productCategory": "Woven", "buyerName": "Bestseller", "brand": "Jack & Jones", "nominationValidityDate": "2027-12-31"},
		},
	}
}

func createSupplier(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, body map[string]any) models.Supplier {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/suppliers", body))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	return created
}

func TestSupplier_SourceCanEditSubmittedExternalOutsideGroup(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	group := rbac.Group{Name: "Source team", Kind: rbac.GroupKindMerchant, IsActive: true}
	require.NoError(t, config.DB.Create(&group).Error)
	var sourceRole rbac.Role
	require.NoError(t, config.DB.Where("name = ?", "Source").First(&sourceRole).Error)
	require.NoError(t, config.DB.Create(&rbac.GroupMember{UserID: 8, GroupID: group.ID, RoleID: sourceRole.ID}).Error)

	for _, tc := range []struct {
		name, supplierType string
		want               int
	}{
		{"external", models.SupplierTypeExternal, http.StatusOK},
		{"internal", models.SupplierTypeInternal, http.StatusForbidden},
	} {
		t.Run(tc.name, func(t *testing.T) {
			body := fullSupplierBody()
			body["supplierName"] = "Original " + tc.name
			body["email"] = tc.name + "@example.test"
			body["phoneNumber"] = "+1 212-555-" + map[string]string{"external": "0101", "internal": "0102"}[tc.name]
			created := createSupplier(t, router, issuer, body)
			require.NoError(t, config.DB.Model(&models.Supplier{}).Where("id = ?", created.ID).
				Updates(map[string]any{"supplier_type": tc.supplierType, "ou_id": 99, "ou_gid": 0}).Error)
			body["supplierName"] = "Edited " + tc.name
			body["supplierType"] = tc.supplierType
			w := httptest.NewRecorder()
			router.ServeHTTP(w, versionedRequest(issuer, 8, "Source User", "Source", http.MethodPut,
				"/suppliers/"+strconv.FormatUint(uint64(created.ID), 10), created.Version, body))
			require.Equal(t, tc.want, w.Code, w.Body.String())
		})
	}
}

func TestSupplier_CreateStoresEveryGrid(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	created := createSupplier(t, router, issuer, fullSupplierBody())

	require.Equal(t, "Acme Mills", created.SupplierName)
	require.Equal(t, uint(7), created.OUId)
	require.Equal(t, 1, created.Version)
	require.Equal(t, "CIBLBDDH", created.Bank.SwiftCode)
	require.Equal(t, "Net 30", created.Payment.PaymentTerms)
	require.Equal(t, "https://files.test/tl.pdf", created.Documents.TradeLicenseURL)
	require.Len(t, created.BusinessConfigs, 2)
	require.Len(t, created.Certifications, 2)
	require.Len(t, created.Nominations, 1)
	require.Equal(t, created.ID, created.BusinessConfigs[0].SupplierID)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/suppliers/summary", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var rows []dto.SupplierSummaryDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)
	require.Equal(t, dto.SupplierSummaryDTO{
		ID: created.ID, Version: 1, SupplierName: "Acme Mills", Email: "sales@acme.test",
		PhoneNumber: "+1 212-555-0173", EmployeeCount: 250, Country: "Bangladesh",
		FactoryType: "Woven", Status: models.SupplierStatusAdd, SupplierType: models.SupplierTypeInternal,
	}, rows[0])
}

// Save as Draft may leave red-star fields empty; Submit may not.
func TestSupplier_RequiredFieldsOnlyOnSubmit(t *testing.T) {
	router, issuer := setupSupplierRouter(t)

	draft := createSupplier(t, router, issuer, map[string]any{
		"supplierName": "Half Done Ltd", "status": models.SupplierStatusDraft,
	})
	require.Equal(t, models.SupplierStatusDraft, draft.Status)

	// Drafts remain discoverable in the Supplier List so they can be resumed.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, "/suppliers/summary?status="+models.SupplierStatusDraft, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var drafts []dto.SupplierSummaryDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &drafts))
	require.Len(t, drafts, 1)
	require.Equal(t, draft.ID, drafts[0].ID)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/suppliers", map[string]any{
		"supplierName": "Half Done Ltd", "status": models.SupplierStatusAdd,
	}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	for _, field := range []string{"email", "bank.swiftCode", "documents.tradeLicenseUrl", "businessConfigs", "certifications"} {
		require.Contains(t, w.Body.String(), field)
	}
	require.NotContains(t, w.Body.String(), "generalBondLicenseUrl", "General Bond License is optional")

	// Submitting the incomplete draft by PATCH is rejected the same way.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/suppliers/1",
		map[string]any{"status": models.SupplierStatusAdd}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
}

func TestSupplier_StatusTransitionsCannotSkipApproval(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	body := fullSupplierBody()
	body["status"] = models.SupplierStatusDraft
	created := createSupplier(t, router, issuer, body)
	path := "/suppliers/" + itoa(created.ID)

	// Neither PATCH nor PUT may jump directly to an approval-owned status.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Audit", http.MethodPatch, path,
		map[string]any{"status": models.SupplierStatusActive}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "status_locked")

	put := fullSupplierBody()
	put["status"] = models.SupplierStatusActive
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Audit", http.MethodPut, path, put))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "status_locked")

	// Draft -> pending is the only ordinary status transition.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, path,
		map[string]any{"status": models.SupplierStatusAdd}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Audit owns pending -> sent-for-approval; other roles are forbidden.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, path+"/send-for-approval", nil))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Audit", http.MethodPost, path+"/send-for-approval", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var checked models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &checked))
	require.Equal(t, models.SupplierStatusSentForApproval, checked.Status)

	// Once pending, an ordinary edit cannot regress the status to draft.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Audit", http.MethodPatch, path,
		map[string]any{"status": models.SupplierStatusDraft}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

func TestSupplier_PatchMergesAndConflicts(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, fullSupplierBody())
	path := "/suppliers/1"

	// Alice (v1) renames the supplier -> v2.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Alice", "ADMIN", http.MethodPatch, path, 1,
		map[string]any{"supplierName": "Acme Global"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Bob (still v1) edits a different field: merged -> v3, both survive,
	// and the grids are left alone.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodPatch, path, 1,
		map[string]any{"city": "Chittagong"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, "1", w.Header().Get("X-Merged-From"))
	var merged models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &merged))
	require.Equal(t, "Acme Global", merged.SupplierName)
	require.Equal(t, "Chittagong", merged.City)
	require.Equal(t, 3, merged.Version)
	require.Len(t, merged.BusinessConfigs, 2)

	// Bob (v1) now renames it too: Alice already did -> conflict.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodPatch, path, 1,
		map[string]any{"supplierName": "Acme Intl"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Equal(t, 3, decodeConflict(t, w).Details.CurrentVersion)
}

func TestSupplier_PutReplacesGrids(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, fullSupplierBody())

	body := fullSupplierBody()
	body["businessConfigs"] = []map[string]any{
		{"itemCategory": "Knit", "itemName": "Polo", "monthlyCapacityQty": 8000},
	}
	body["nominations"] = []map[string]any{}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPut, "/suppliers/1", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var updated models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &updated))
	require.Len(t, updated.BusinessConfigs, 1)
	require.Equal(t, "Polo", updated.BusinessConfigs[0].ItemName)
	require.Empty(t, updated.Nominations)
	require.Len(t, updated.Certifications, 2)
	require.Equal(t, 2, updated.Version)
}

func TestSupplier_DeleteNeedsDeletePermission(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, fullSupplierBody())

	// Merchandiser holds supplier:write only.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodDelete, "/suppliers/1", nil))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "ADMIN", http.MethodDelete, "/suppliers/1", nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "ADMIN", http.MethodGet, "/suppliers/1", nil))
	require.Equal(t, http.StatusNotFound, w.Code, w.Body.String())
}

// Staff cannot add a second supplier with the same name or phone, nor rename
// one onto another's.
func TestSupplier_DuplicateNameOrPhoneIsRefused(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, fullSupplierBody())

	send := func(method, path string, version int, body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		if version == 0 {
			router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", method, path, body))
		} else {
			router.ServeHTTP(w, versionedRequest(issuer, 7, "Alice", "ADMIN", method, path, version, body))
		}
		return w
	}
	refused := func(w *httptest.ResponseRecorder) {
		t.Helper()
		require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
		require.Contains(t, w.Body.String(), "duplicate_supplier")
	}

	// Same name, other case and spaces.
	sameName := fullSupplierBody()
	sameName["supplierName"] = "  ACME   mills "
	sameName["phoneNumber"] = "999 000 111"
	refused(send(http.MethodPost, "/suppliers", 0, sameName))

	// Same phone, written differently, even as a draft.
	refused(send(http.MethodPost, "/suppliers", 0, map[string]any{
		"supplierName": "Other Mills", "status": models.SupplierStatusDraft,
		"phoneCountryCode": "US", "phoneNumber": "1 (212) 555 0173",
	}))

	second := createSupplier(t, router, issuer, map[string]any{
		"supplierName": "Second Mills", "status": models.SupplierStatusDraft,
		"phoneCountryCode": "US", "phoneNumber": "555 222",
	})
	require.Equal(t, uint(2), second.ID)

	refused(send(http.MethodPatch, "/suppliers/2", 1, map[string]any{"supplierName": "acme mills"}))

	full := fullSupplierBody()
	full["status"] = models.SupplierStatusDraft
	refused(send(http.MethodPut, "/suppliers/2", 1, full))

	// Its own name, and other details, still save.
	w := send(http.MethodPatch, "/suppliers/2", 1, map[string]any{"supplierName": "SECOND Mills", "city": "Dhaka"})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
}

// A taken name, email and phone are each reported, so the form can mark them.
func TestSupplier_TakenFieldsAreListed(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, fullSupplierBody())

	post := func(body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/suppliers", body))
		require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
		return w
	}

	body := fullSupplierBody()
	body["email"] = "SALES@acme.test"
	all := post(body).Body.String()
	for _, message := range []string{
		"This supplier name already exists",
		"This email already exists",
		"This phone number already exists",
	} {
		require.Contains(t, all, message)
	}

	// Only the email clashes: only it is listed.
	email := post(map[string]any{
		"supplierName": "Different Co", "email": "sales@acme.test", "status": models.SupplierStatusDraft,
	}).Body.String()
	require.Contains(t, email, "This email already exists")
	require.NotContains(t, email, "supplier name already exists")
}

// The form's check reports taken values without the rest of the supplier.
func TestSupplier_CheckTaken(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, fullSupplierBody())

	check := func(body map[string]any) string {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/suppliers/check-taken", body))
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		return w.Body.String()
	}
	taken := check(map[string]any{"supplierName": "acme MILLS", "email": "sales@acme.test"})
	require.Contains(t, taken, "This supplier name already exists")
	require.Contains(t, taken, "This email already exists")
	require.NotContains(t, taken, "phone number already exists")

	require.JSONEq(t, `{"errors":[]}`, check(map[string]any{"supplierName": "Brand New"}))
	// A supplier's own values are not taken from itself.
	require.JSONEq(t, `{"errors":[]}`, check(map[string]any{"id": 1, "supplierName": "Acme Mills"}))
}

// The same number is taken whichever country the picker says and however it
// is written: with its country code, with a leading 0, or with spaces.
func TestSupplier_PhoneMatchesAcrossCountryAndFormat(t *testing.T) {
	router, issuer := setupSupplierRouter(t)
	createSupplier(t, router, issuer, map[string]any{
		"supplierName": "Shanto", "status": models.SupplierStatusDraft,
		"phoneCountryCode": "BD", "phoneNumber": "01552426055",
	})
	for _, number := range []string{"01552426055", "+880 1552-426055", "1552426055"} {
		for _, country := range []string{"BD", "US"} {
			w := httptest.NewRecorder()
			router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/suppliers/check-taken",
				map[string]any{"phoneCountryCode": country, "phoneNumber": number}))
			require.Equal(t, http.StatusOK, w.Code, w.Body.String())
			require.Contains(t, w.Body.String(), "This phone number already exists", country+" "+number)
		}
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/suppliers/check-taken",
		map[string]any{"phoneCountryCode": "US", "phoneNumber": "01552426056"}))
	require.JSONEq(t, `{"errors":[]}`, w.Body.String())
}
