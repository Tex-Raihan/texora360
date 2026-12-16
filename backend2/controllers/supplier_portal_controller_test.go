package controllers_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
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

const testSupplierOtp = "424242"

// setupPortalRouter wires the supplier sign-up, portal and staff supplier
// routes the way routes.go does, role and permission gates included. The
// sign-up code email is stubbed to succeed; no SMTP_* env is set, so every
// other email fails fast in the background.
func setupPortalRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, &models.User{}, &models.RefreshToken{},
		&models.Supplier{}, &models.SupplierBusinessConfig{},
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
	router.POST("/login", controllers.Login)
	router.POST("/supplier/register", controllers.SupplierRegister)
	router.POST("/supplier/verify-otp", controllers.SupplierVerifyOtp)
	router.POST("/supplier/resend-otp", controllers.SupplierResendOtp)

	portal := router.Group("/supplier-portal")
	portal.Use(authz.AuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	portal.GET("/me", controllers.GetMySupplier)
	portal.PATCH("/me/general", controllers.PatchMySupplierGeneral)
	portal.PUT("/me/commercial", controllers.PutMySupplierCommercial)
	portal.POST("/me/submit", controllers.SubmitMySupplier)

	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/suppliers/summary", controllers.GetSupplierSummaries)
	staff.GET("/suppliers/:id", controllers.GetSupplier)
	write := staff.Group("")
	write.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierWrite))
	write.POST("/suppliers", controllers.CreateSupplier)
	write.PUT("/suppliers/:id", controllers.UpdateSupplier)
	write.PATCH("/suppliers/:id", controllers.PatchSupplier)
	staff.DELETE("/suppliers/:id", rbac.RequirePermission(rbac.Cache, rbac.PermSupplierDelete), controllers.DeleteSupplier)
	review := staff.Group("")
	review.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierApprove))
	review.POST("/suppliers/:id/approve", controllers.ApproveSupplier)
	review.POST("/suppliers/:id/reject", controllers.RejectSupplier)
	review.POST("/suppliers/:id/source-review", controllers.SourceReviewSupplier)
	review.POST("/suppliers/:id/send-for-approval", controllers.SendSupplierForApproval)
	review.POST("/suppliers/:id/final-approve", controllers.FinalApproveSupplier)
	return router, issuer
}

func postPublic(router *gin.Engine, path string, body any) *httptest.ResponseRecorder {
	b, _ := json.Marshal(body)
	req := httptest.NewRequest(http.MethodPost, path, bytes.NewReader(b))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w
}

func serve(router *gin.Engine, req *http.Request) *httptest.ResponseRecorder {
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w
}

func registerBody(name, email string) map[string]any {
	return map[string]any{
		"supplierName": name, "email": email, "phoneCountryCode": "BD", "phoneNumber": testPhoneFor(email),
		"password": "secret123", "confirmPassword": "secret123", "acceptTerms": true,
	}
}

// portalSupplier is a signed-up, verified external supplier.
type portalSupplier struct {
	userID     uint
	supplierID uint
	token      string
}

// signUpSupplier registers email and verifies it with the pinned code.
func signUpSupplier(t *testing.T, router *gin.Engine, name, email string) portalSupplier {
	t.Helper()
	w := postPublic(router, "/supplier/register", registerBody(name, email))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = postPublic(router, "/supplier/verify-otp", map[string]any{"email": email, "otp": testSupplierOtp})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var resp struct {
		Token      string `json:"token"`
		Role       string `json:"role"`
		SupplierID uint   `json:"supplierId"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &resp))
	require.Equal(t, rbac.RoleSupplier, resp.Role)
	require.NotZero(t, resp.SupplierID)

	var user models.User
	require.NoError(t, config.DB.Where("email = ?", email).First(&user).Error)
	return portalSupplier{userID: user.ID, supplierID: resp.SupplierID, token: resp.Token}
}

// portalRequest is a request carrying the supplier's own access token.
func portalRequest(s portalSupplier, method, path string, body any) *http.Request {
	var reader *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		reader = bytes.NewReader(b)
	} else {
		reader = bytes.NewReader(nil)
	}
	req := httptest.NewRequest(method, path, reader)
	req.Header.Set("Authorization", "Bearer "+s.token)
	req.Header.Set("Content-Type", "application/json")
	return req
}

// generalBody and commercialBody split fullSupplierBody into the portal's
// two steps.
func generalBody() map[string]any {
	full := fullSupplierBody()
	out := map[string]any{"businessProfileUrl": "https://files.test/profile.pdf"}
	for _, k := range []string{"supplierName", "phoneCountryCode", "phoneNumber", "website", "employeeCount",
		"country", "city", "factoryType", "yearEstablished", "address"} {
		out[k] = full[k]
	}
	return out
}

func commercialBody() map[string]any {
	full := fullSupplierBody()
	docs := full["documents"].(map[string]any)
	delete(docs, "businessProfileUrl")
	return map[string]any{
		"payment": full["payment"], "bank": full["bank"], "documents": docs,
		"businessConfigs": full["businessConfigs"], "certifications": full["certifications"],
		"nominations": full["nominations"],
	}
}

func decodeSupplier(t *testing.T, w *httptest.ResponseRecorder) models.Supplier {
	t.Helper()
	var s models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &s), w.Body.String())
	return s
}

func TestSupplierPortal_RegisterCreatesExternalDraft(t *testing.T) {
	router, issuer := setupPortalRouter(t)

	w := postPublic(router, "/supplier/register", registerBody("  Delta Knit  ", "Sales@Delta.test"))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var user models.User
	require.NoError(t, config.DB.Where("email = ?", "sales@delta.test").First(&user).Error)
	require.Equal(t, rbac.RoleSupplier, user.Role)
	require.False(t, user.IsVerified)
	require.NotEmpty(t, user.VerificationCode)
	require.NotEqual(t, testSupplierOtp, user.VerificationCode, "the code is stored hashed")

	var supplier models.Supplier
	require.NoError(t, config.DB.Where("portal_user_id = ?", user.ID).First(&supplier).Error)
	require.Equal(t, "Delta Knit", supplier.SupplierName)
	require.Equal(t, models.SupplierTypeExternal, supplier.SupplierType)
	require.Equal(t, models.SupplierStatusDraft, supplier.Status)
	require.Equal(t, user.ID, supplier.OUId, "the supplier owns its own row")

	// Unverified accounts can't log in yet.
	w = postPublic(router, "/login", map[string]any{"email": "sales@delta.test", "password": "secret123"})
	require.Equal(t, http.StatusUnauthorized, w.Code, w.Body.String())

	// Staff can tell external suppliers from internal ones.
	createSupplier(t, router, issuer, fullSupplierBody())
	for typ, want := range map[string]string{"external": "Delta Knit", "internal": "Acme Mills"} {
		w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodGet, "/suppliers/summary?type="+typ, nil))
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		var rows []dto.SupplierSummaryDTO
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
		require.Len(t, rows, 1, typ)
		require.Equal(t, want, rows[0].SupplierName)
		require.Equal(t, typ, rows[0].SupplierType)
	}
	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodGet, "/suppliers/summary?type=vendor", nil))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
}

func TestSupplierPortal_RegisterValidationAndDuplicates(t *testing.T) {
	router, _ := setupPortalRouter(t)

	bad := registerBody("Delta Knit", "sales@delta.test")
	bad["confirmPassword"] = "different"
	bad["acceptTerms"] = false
	w := postPublic(router, "/supplier/register", bad)
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "confirmPassword")
	require.Contains(t, w.Body.String(), "acceptTerms")

	// Signing up again before verifying just sends a new code.
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/register", registerBody("Delta Knit", "sales@delta.test")).Code)
	again := registerBody("Delta Knitwear", "sales@delta.test")
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/register", again).Code)
	var users, suppliers int64
	config.DB.Model(&models.User{}).Count(&users)
	config.DB.Model(&models.Supplier{}).Count(&suppliers)
	require.Equal(t, int64(1), users)
	require.Equal(t, int64(1), suppliers)
	var supplier models.Supplier
	require.NoError(t, config.DB.First(&supplier).Error)
	require.Equal(t, "Delta Knitwear", supplier.SupplierName)

	// Once verified, the email is taken.
	require.Equal(t, http.StatusOK,
		postPublic(router, "/supplier/verify-otp", map[string]any{"email": "sales@delta.test", "otp": testSupplierOtp}).Code)
	w = postPublic(router, "/supplier/register", registerBody("Delta Knit", "sales@delta.test"))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

func TestSupplierPortal_OtpAttemptsResendAndLogin(t *testing.T) {
	router, _ := setupPortalRouter(t)
	email := "sales@delta.test"
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/register", registerBody("Delta Knit", email)).Code)

	wrong := map[string]any{"email": email, "otp": "000000"}
	for i := 1; i < 5; i++ {
		w := postPublic(router, "/supplier/verify-otp", wrong)
		require.Equal(t, http.StatusBadRequest, w.Code, "attempt %d: %s", i, w.Body.String())
	}
	w := postPublic(router, "/supplier/verify-otp", wrong)
	require.Equal(t, http.StatusTooManyRequests, w.Code, w.Body.String())
	// Even the right code is dead now.
	right := map[string]any{"email": email, "otp": testSupplierOtp}
	require.Equal(t, http.StatusTooManyRequests, postPublic(router, "/supplier/verify-otp", right).Code)

	// A resend straight away is too soon; a minute later it works and
	// resets the attempt count.
	w = postPublic(router, "/supplier/resend-otp", map[string]any{"email": email})
	require.Equal(t, http.StatusTooManyRequests, w.Code, w.Body.String())
	require.NoError(t, config.DB.Model(&models.User{}).Where("email = ?", email).
		UpdateColumn("verification_expires", time.Now().Add(8*time.Minute)).Error)
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/resend-otp", map[string]any{"email": email}).Code)
	// Unknown emails get the same answer.
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/resend-otp", map[string]any{"email": "nobody@x.test"}).Code)

	w = postPublic(router, "/supplier/verify-otp", right)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var verified struct {
		Token      string `json:"token"`
		SupplierID uint   `json:"supplierId"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &verified))
	me := portalSupplier{token: verified.Token}
	w = serve(router, portalRequest(me, http.MethodGet, "/supplier-portal/me", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, verified.SupplierID, decodeSupplier(t, w).ID)

	// The normal login works from now on, with supplierId.
	w = postPublic(router, "/login", map[string]any{"email": email, "password": "secret123"})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), `"supplierId":`)
	// The code can't be reused.
	require.Equal(t, http.StatusBadRequest, postPublic(router, "/supplier/verify-otp", right).Code)
}

// A code email that can't be sent is a 503, not a "code sent" that never
// arrives — and the supplier can retry straight away.
func TestSupplierPortal_OtpEmailFailureIsReported(t *testing.T) {
	router, _ := setupPortalRouter(t)
	t.Setenv(authz.AuthDisabledEnv, "false") // dev mode would let it through
	email := "sales@epsilon.test"
	sendErr := errors.New("535 authentication failed")
	var sends int
	t.Cleanup(controllers.StubSupplierOtpEmail(func(string, string, time.Duration) error {
		sends++
		return sendErr
	}))

	w := postPublic(router, "/supplier/register", registerBody("Epsilon Wear", email))
	require.Equal(t, http.StatusServiceUnavailable, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "email_unavailable")
	// The account is kept, unverified, so registering again is the retry.
	var user models.User
	require.NoError(t, config.DB.Where("email = ?", email).First(&user).Error)
	require.False(t, user.IsVerified)
	require.Equal(t, http.StatusServiceUnavailable, postPublic(router, "/supplier/register", registerBody("Epsilon Wear", email)).Code)

	// A failed resend leaves the code and cooldown as they were, so another
	// resend isn't refused as too soon once the email works again.
	require.NoError(t, config.DB.Model(&models.User{}).Where("email = ?", email).
		UpdateColumn("verification_expires", time.Now().Add(8*time.Minute)).Error)
	require.NoError(t, config.DB.Where("email = ?", email).First(&user).Error)
	w = postPublic(router, "/supplier/resend-otp", map[string]any{"email": email})
	require.Equal(t, http.StatusServiceUnavailable, w.Code, w.Body.String())
	var after models.User
	require.NoError(t, config.DB.Where("email = ?", email).First(&after).Error)
	require.Equal(t, user.VerificationCode, after.VerificationCode)
	require.WithinDuration(t, user.VerificationExpires, after.VerificationExpires, time.Second)

	sendErr = nil
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/resend-otp", map[string]any{"email": email}).Code)
	require.Equal(t, 4, sends)
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/verify-otp", map[string]any{"email": email, "otp": testSupplierOtp}).Code)
}

// With AUTH_DISABLED=true (local development) a failed code email doesn't
// stop sign-up: the code is in the server log instead.
func TestSupplierPortal_OtpEmailFailureInDevStillSignsUp(t *testing.T) {
	router, _ := setupPortalRouter(t)
	t.Setenv(authz.AuthDisabledEnv, "true")
	t.Cleanup(controllers.StubSupplierOtpEmail(func(string, string, time.Duration) error {
		return errors.New("mailbox unreachable")
	}))
	email := "sales@zeta.test"

	w := postPublic(router, "/supplier/register", registerBody("Zeta Denim", email))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	w = postPublic(router, "/supplier/verify-otp", map[string]any{"email": email, "otp": testSupplierOtp})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
}

func TestSupplierPortal_RolesStayOnTheirOwnRoutes(t *testing.T) {
	router, issuer := setupPortalRouter(t)
	s := signUpSupplier(t, router, "Delta Knit", "sales@delta.test")

	for _, path := range []string{"/suppliers/summary", "/suppliers/1"} {
		w := serve(router, portalRequest(s, http.MethodGet, path, nil))
		require.Equal(t, http.StatusForbidden, w.Code, path)
	}
	w := serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodGet, "/supplier-portal/me", nil))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
}

func TestSupplierPortal_SuppliersOnlySeeTheirOwnRow(t *testing.T) {
	router, _ := setupPortalRouter(t)
	a := signUpSupplier(t, router, "Delta Knit", "a@delta.test")
	b := signUpSupplier(t, router, "Echo Mills", "b@echo.test")

	w := serve(router, portalRequest(a, http.MethodPatch, "/supplier-portal/me/general", map[string]any{"city": "Gazipur"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, "Gazipur", decodeSupplier(t, w).City)

	w = serve(router, portalRequest(b, http.MethodGet, "/supplier-portal/me", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	mine := decodeSupplier(t, w)
	require.Equal(t, b.supplierID, mine.ID)
	require.Equal(t, "Echo Mills", mine.SupplierName)
	require.Empty(t, mine.City)
}

func TestSupplierPortal_SubmitReviewAndResubmit(t *testing.T) {
	router, issuer := setupPortalRouter(t)
	s := signUpSupplier(t, router, "Delta Knit", "sales@delta.test")
	path := func(action string) string { return "/suppliers/" + itoa(s.supplierID) + "/" + action }

	w := serve(router, portalRequest(s, http.MethodPatch, "/supplier-portal/me/general", generalBody()))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Commercial information is still missing.
	w = serve(router, portalRequest(s, http.MethodPost, "/supplier-portal/me/submit", nil))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "bank.bankName")

	w = serve(router, portalRequest(s, http.MethodPut, "/supplier-portal/me/commercial", commercialBody()))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	saved := decodeSupplier(t, w)
	require.Len(t, saved.BusinessConfigs, 2)
	require.Equal(t, "https://files.test/profile.pdf", saved.Documents.BusinessProfileURL, "kept from the general step")

	w = serve(router, portalRequest(s, http.MethodPost, "/supplier-portal/me/submit", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	submitted := decodeSupplier(t, w)
	require.Equal(t, models.SupplierStatusAdd, submitted.Status)
	require.NotNil(t, submitted.SubmittedAt)

	// Locked while in review.
	w = serve(router, portalRequest(s, http.MethodPatch, "/supplier-portal/me/general", map[string]any{"city": "Gazipur"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	// Reviewing needs supplier:approve, which Merchandiser lacks.
	w = serve(router, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, path("approve"), nil))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPost, path("reject"), map[string]any{"reason": " "}))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPost, path("reject"),
		map[string]any{"reason": "Trade license is expired"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	rejected := decodeSupplier(t, w)
	require.Equal(t, models.SupplierStatusRejected, rejected.Status)
	require.Equal(t, "Trade license is expired", rejected.RejectionReason)

	// The supplier sees why, fixes it and submits again.
	w = serve(router, portalRequest(s, http.MethodGet, "/supplier-portal/me", nil))
	require.Equal(t, "Trade license is expired", decodeSupplier(t, w).RejectionReason)
	w = serve(router, portalRequest(s, http.MethodPut, "/supplier-portal/me/commercial", commercialBody()))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	w = serve(router, portalRequest(s, http.MethodPost, "/supplier-portal/me/submit", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Empty(t, decodeSupplier(t, w).RejectionReason)

	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPost, path("approve"), nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	approved := decodeSupplier(t, w)
	require.Equal(t, models.SupplierStatusActive, approved.Status)
	require.NotNil(t, approved.ReviewedAt)

	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPost, path("approve"), nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	w = serve(router, portalRequest(s, http.MethodPost, "/supplier-portal/me/submit", nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

func TestSupplierPortal_ExternalApprovalUsesEveryStatus(t *testing.T) {
	router, issuer := setupPortalRouter(t)
	s := signUpSupplier(t, router, "Flow Mills", "flow@mills.test")
	base := "/suppliers/" + itoa(s.supplierID)

	w := serve(router, portalRequest(s, http.MethodPatch, "/supplier-portal/me/general", generalBody()))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	w = serve(router, portalRequest(s, http.MethodPut, "/supplier-portal/me/commercial", commercialBody()))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	w = serve(router, portalRequest(s, http.MethodPost, "/supplier-portal/me/submit", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, models.SupplierStatusAdd, decodeSupplier(t, w).Status)

	// Source is the only role that can move an external submission to 35.
	w = serve(router, authedRequest(issuer, 7, "Audit", http.MethodPost, base+"/source-review",
		map[string]any{"decision": "accept"}))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = serve(router, authedRequest(issuer, 7, "Source", http.MethodPost, base+"/source-review",
		map[string]any{"decision": "accept", "comment": "Documents verified"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, models.SupplierStatusSourceVerified, decodeSupplier(t, w).Status)

	// Audit moves 35 -> 34; Source cannot take the Audit step.
	w = serve(router, authedRequest(issuer, 7, "Source", http.MethodPost, base+"/send-for-approval", nil))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = serve(router, authedRequest(issuer, 7, "Audit", http.MethodPost, base+"/send-for-approval", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, models.SupplierStatusSentForApproval, decodeSupplier(t, w).Status)

	// CEO alone performs the final 34 -> 32 transition.
	w = serve(router, authedRequest(issuer, 7, "Audit", http.MethodPost, base+"/final-approve", nil))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	w = serve(router, authedRequest(issuer, 7, "CEO", http.MethodPost, base+"/final-approve", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, models.SupplierStatusActive, decodeSupplier(t, w).Status)
}

// Staff can't change a supplier's type, or move an external supplier's
// status around review.
func TestSupplier_TypeAndExternalStatusAreServerOwned(t *testing.T) {
	router, issuer := setupPortalRouter(t)

	body := fullSupplierBody()
	body["supplierType"] = models.SupplierTypeExternal
	internal := createSupplier(t, router, issuer, body)
	require.Equal(t, models.SupplierTypeInternal, internal.SupplierType)
	require.Nil(t, internal.PortalUserID)

	w := serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPost, "/suppliers/"+itoa(internal.ID)+"/approve", nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "not_external")

	s := signUpSupplier(t, router, "Delta Knit", "sales@delta.test")
	ext := "/suppliers/" + itoa(s.supplierID)

	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPatch, ext,
		map[string]any{"status": models.SupplierStatusActive}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	// Other fields are still editable by staff.
	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPatch, ext, map[string]any{"city": "Dhaka"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	put := fullSupplierBody()
	put["supplierType"] = models.SupplierTypeInternal
	put["status"] = models.SupplierStatusActive
	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPut, ext, put))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "status_locked")
}

func TestSupplier_DeleteRemovesGridsAndPortalLogin(t *testing.T) {
	router, issuer := setupPortalRouter(t)
	s := signUpSupplier(t, router, "Delta Knit", "sales@delta.test")
	w := serve(router, portalRequest(s, http.MethodPut, "/supplier-portal/me/commercial", commercialBody()))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	w = serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodDelete, "/suppliers/"+itoa(s.supplierID), nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())

	var configs int64
	config.DB.Model(&models.SupplierBusinessConfig{}).Where("supplier_id = ?", s.supplierID).Count(&configs)
	require.Zero(t, configs, "grid rows are soft-deleted with the supplier")
	var users int64
	config.DB.Model(&models.User{}).Where("id = ?", s.userID).Count(&users)
	require.Zero(t, users, "the portal login is soft-deleted")

	w = postPublic(router, "/login", map[string]any{"email": "sales@delta.test", "password": "secret123"})
	require.Equal(t, http.StatusUnauthorized, w.Code, w.Body.String())
	// The deleted account still holds the email.
	w = postPublic(router, "/supplier/register", registerBody("Delta Knit", "sales@delta.test"))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

// testPhoneFor gives every test email its own phone number, since a phone
// already registered by another supplier is refused at sign-up.
func testPhoneFor(email string) string {
	sum := 0
	for i, r := range email {
		sum += (i + 1) * int(r)
	}
	return fmt.Sprintf("+880 1711-%06d", sum%1000000)
}

// A second sign-up with a supplier name or phone that is already registered
// is refused, whatever the case or spacing; your own retry is not.
func TestSupplierPortal_DuplicateNameOrPhoneIsRefused(t *testing.T) {
	router, _ := setupPortalRouter(t)
	require.Equal(t, http.StatusOK,
		postPublic(router, "/supplier/register", registerBody("Meghna Knit Fabrics Ltd (Demo)", "a@meghna.test")).Code)

	// Same name, different email: refused, even with other case and spaces.
	w := postPublic(router, "/supplier/register", registerBody("  meghna  KNIT fabrics ltd (demo) ", "b@meghna.test"))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "duplicate_supplier")

	// Same phone, different name and email: refused.
	other := registerBody("Another Mill", "c@another.test")
	other["phoneNumber"] = "8801711 000 111"
	first := registerBody("First Mill", "d@first.test")
	first["phoneNumber"] = "+880-1711-000111"
	require.Equal(t, http.StatusOK, postPublic(router, "/supplier/register", first).Code)
	w = postPublic(router, "/supplier/register", other)
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	// The same, still unverified, sign-up retried with its own name is fine.
	require.Equal(t, http.StatusOK,
		postPublic(router, "/supplier/register", registerBody("Meghna Knit Fabrics Ltd (Demo)", "a@meghna.test")).Code)

	// A different name and phone is fine.
	require.Equal(t, http.StatusOK,
		postPublic(router, "/supplier/register", registerBody("Brand New Co", "e@brandnew.test")).Code)
}

// A supplier can't rename itself to another supplier's name or take its phone.
func TestSupplierPortal_GeneralStepRefusesDuplicate(t *testing.T) {
	router, _ := setupPortalRouter(t)
	signUpSupplier(t, router, "Alpha Mill", "a@alpha.test")
	b := signUpSupplier(t, router, "Beta Mill", "b@beta.test")

	for _, body := range []string{`{"supplierName":"ALPHA mill"}`, `{"phoneNumber":"` + testPhoneFor("a@alpha.test") + `"}`} {
		req := httptest.NewRequest(http.MethodPatch, "/supplier-portal/me/general", strings.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", "Bearer "+b.token)
		w := serve(router, req)
		require.Equal(t, http.StatusConflict, w.Code, body+": "+w.Body.String())
	}
	// Its own details still save.
	req := httptest.NewRequest(http.MethodPatch, "/supplier-portal/me/general", strings.NewReader(`{"city":"Dhaka"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+b.token)
	require.Equal(t, http.StatusOK, serve(router, req).Code)
}

// Signing up again with a verified supplier's details reports the email, the
// name and the phone number, each for its own field.
func TestSupplierPortal_SignUpListsEveryTakenField(t *testing.T) {
	router, _ := setupPortalRouter(t)
	signUpSupplier(t, router, "Shanto", "shanto@mill.test")

	same := registerBody(" shanto ", "SHANTO@mill.test")
	same["phoneNumber"] = testPhoneFor("shanto@mill.test")
	w := postPublic(router, "/supplier/register", same)
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	for _, message := range []string{
		"This email already exists",
		"This supplier name already exists",
		"This phone number already exists",
	} {
		require.Contains(t, w.Body.String(), message)
	}

	// A new email with the same name and phone lists those two.
	body := registerBody("Shanto", "other@mill.test")
	body["phoneNumber"] = testPhoneFor("shanto@mill.test")
	w = postPublic(router, "/supplier/register", body)
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "This supplier name already exists")
	require.Contains(t, w.Body.String(), "This phone number already exists")
	require.NotContains(t, w.Body.String(), "This email already exists")
}
