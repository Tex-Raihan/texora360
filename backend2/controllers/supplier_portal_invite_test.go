package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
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

// Internal suppliers — created by Source, never signed up — get a supplier
// portal login when the CEO approves them: a "Set your password" invite,
// which Source can also send or resend from Supplier Details.

type portalMail struct{ email, link string }

func setupInviteRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer, chan portalMail, chan portalMail) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	gdb := testutil.SetupDB(t, &models.User{}, &models.RefreshToken{},
		&models.Supplier{}, &models.SupplierBusinessConfig{},
		&models.SupplierCertification{}, &models.SupplierNomination{}, &models.Activity{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{},
		&rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{}, &rbac.RolePermissionTemplate{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))
	t.Setenv("SUPPLIER_WEB_URL", "https://supplier.test/")

	invites, resets := make(chan portalMail, 8), make(chan portalMail, 8)
	t.Cleanup(controllers.StubSupplierInviteEmails(
		func(email, link string) { invites <- portalMail{email, link} },
		func(email, link string) { resets <- portalMail{email, link} },
	))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	controllers.InitAuth(issuer)
	router := gin.New()
	router.POST("/login", controllers.Login)
	router.POST("/reset_password", controllers.ResetPassword)
	router.POST("/forget_password", controllers.ForgotPassword)
	portal := router.Group("/supplier-portal")
	portal.Use(authz.AuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	portal.GET("/me", controllers.GetMySupplier)
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	write := staff.Group("")
	write.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierWrite))
	write.POST("/suppliers", controllers.CreateSupplier)
	write.PATCH("/suppliers/:id", controllers.PatchSupplier)
	write.POST("/suppliers/:id/portal-invite", controllers.SendSupplierPortalInvite)
	review := staff.Group("")
	review.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierApprove))
	review.POST("/suppliers/:id/final-approve", controllers.FinalApproveSupplier)
	return router, issuer, invites, resets
}

// waitMail is the next email sent on ch (they go out off the request path).
func waitMail(t *testing.T, ch chan portalMail) portalMail {
	t.Helper()
	select {
	case m := <-ch:
		return m
	case <-time.After(2 * time.Second):
		t.Fatal("no email was sent")
		return portalMail{}
	}
}

func requireNoMail(t *testing.T, ch chan portalMail) {
	t.Helper()
	select {
	case m := <-ch:
		t.Fatalf("unexpected supplier email sent to %s", m.email)
	case <-time.After(100 * time.Millisecond):
	}
}

// tokenOf is the one-time token in a set-password link.
func tokenOf(t *testing.T, link string) string {
	t.Helper()
	require.True(t, strings.HasPrefix(link, "https://supplier.test/index.html#/supplier/set-password?token="), link)
	u, err := url.Parse(strings.Replace(link, "#", "", 1))
	require.NoError(t, err)
	token := u.Query().Get("token")
	require.NotEmpty(t, token)
	return token
}

func TestSupplierPortalInvite_InternalSupplierSignsInOnceApproved(t *testing.T) {
	router, issuer, invites, resets := setupInviteRouter(t)
	staff := func(method, path string, body any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 1, "ADMIN", method, path, body))
		return w
	}
	body := fullSupplierBody()
	body["email"] = "Sales@Acme.test"
	body["status"] = models.SupplierStatusDraft

	// Saving a draft creates neither a portal login nor an email.
	w := staff(http.MethodPost, "/suppliers", body)
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.Nil(t, created.PortalUserID)
	path := fmt.Sprintf("/suppliers/%d", created.ID)
	requireNoMail(t, invites)

	// Not yet approved: no invite.
	w = staff(http.MethodPost, path+"/portal-invite", nil)
	require.Equal(t, http.StatusConflict, w.Code)
	require.Contains(t, w.Body.String(), "not_approved")

	// The CEO approves it: it is invited.
	require.NoError(t, config.DB.Model(&models.Supplier{}).Where("id = ?", created.ID).
		Update("status", models.SupplierStatusSentForApproval).Error)
	w = staff(http.MethodPost, path+"/final-approve", nil)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	invite := waitMail(t, invites)
	require.Equal(t, "sales@acme.test", invite.email)
	token := tokenOf(t, invite.link)

	var approved models.Supplier
	require.NoError(t, config.DB.First(&approved, created.ID).Error)
	require.NotNil(t, approved.PortalUserID)
	require.NotNil(t, approved.PortalInvitedAt)
	var login models.User
	require.NoError(t, config.DB.First(&login, *approved.PortalUserID).Error)
	require.Equal(t, rbac.RoleSupplier, login.Role)
	require.Equal(t, "sales@acme.test", login.Email)

	// The supplier sets its password with the link, then signs in.
	w = postPublic(router, "/reset_password", map[string]any{
		"token": token, "password": "secret12", "retypePassword": "secret12",
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	w = postPublic(router, "/login", map[string]any{"email": "sales@acme.test", "password": "secret12"})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var session struct {
		Token string `json:"token"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &session))
	req := httptest.NewRequest(http.MethodGet, "/supplier-portal/me", nil)
	req.Header.Set("Authorization", "Bearer "+session.Token)
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var me models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &me))
	require.Equal(t, created.ID, me.ID)
	require.Equal(t, models.SupplierTypeInternal, me.SupplierType)

	// Resend: the same login, a new link.
	w = staff(http.MethodPost, path+"/portal-invite", nil)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	resent := waitMail(t, invites)
	require.NotEqual(t, token, tokenOf(t, resent.link))
	var after models.Supplier
	require.NoError(t, config.DB.First(&after, created.ID).Error)
	require.Equal(t, *approved.PortalUserID, *after.PortalUserID)

	// Source changes the email: the sign-in address follows.
	w = staff(http.MethodPatch, path, map[string]any{"email": "orders@acme.test"})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.NoError(t, config.DB.First(&login, *approved.PortalUserID).Error)
	require.Equal(t, "orders@acme.test", login.Email)

	// Forgot password: the supplier portal's own page, whatever the case typed.
	w = postPublic(router, "/forget_password", map[string]any{"email": "ORDERS@acme.test"})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	reset := waitMail(t, resets)
	require.Equal(t, "orders@acme.test", reset.email)
	tokenOf(t, reset.link)
}

func TestSupplierPortalInvite_Refusals(t *testing.T) {
	router, issuer, invites, _ := setupInviteRouter(t)
	staff := func(method, path string, body any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 1, "ADMIN", method, path, body))
		return w
	}
	seed := func(email, kind, status string) models.Supplier {
		t.Helper()
		// Raw, past the full-application validation a non-draft row needs.
		require.NoError(t, config.DB.Exec(
			`INSERT INTO suppliers (supplier_name, email, supplier_type, status, ou_id, version) VALUES (?, ?, ?, ?, 1, 1)`,
			"Mill "+email, email, kind, status).Error)
		var s models.Supplier
		require.NoError(t, config.DB.Order("id DESC").First(&s).Error)
		return s
	}
	invite := func(s models.Supplier) *httptest.ResponseRecorder {
		return staff(http.MethodPost, fmt.Sprintf("/suppliers/%d/portal-invite", s.ID), nil)
	}

	external := seed("ext@mill.test", models.SupplierTypeExternal, models.SupplierStatusActive)
	w := invite(external)
	require.Equal(t, http.StatusConflict, w.Code)
	require.Contains(t, w.Body.String(), "not_internal")

	noEmail := seed("", models.SupplierTypeInternal, models.SupplierStatusActive)
	w = invite(noEmail)
	require.Equal(t, http.StatusBadRequest, w.Code)
	require.Contains(t, w.Body.String(), "email_required")

	// The email is a staff account's.
	staffUser := models.User{Name: "Rahim", Email: "rahim@texora.test", Role: "Source"}
	require.NoError(t, config.DB.Create(&staffUser).Error)
	clash := seed("rahim@texora.test", models.SupplierTypeInternal, models.SupplierStatusActive)
	w = invite(clash)
	require.Equal(t, http.StatusConflict, w.Code)
	require.Contains(t, w.Body.String(), "email_in_use")

	// …and the CEO's approval still stands without the invite.
	// A supplier's email must be its own, so the seeded row goes first.
	require.NoError(t, config.DB.Delete(&models.Supplier{}, clash.ID).Error)
	body := fullSupplierBody()
	body["email"] = "rahim@texora.test"
	w = staff(http.MethodPost, "/suppliers", body)
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var pending models.Supplier
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &pending))
	require.NoError(t, config.DB.Model(&models.Supplier{}).Where("id = ?", pending.ID).
		Update("status", models.SupplierStatusSentForApproval).Error)
	w = staff(http.MethodPost, fmt.Sprintf("/suppliers/%d/final-approve", pending.ID), nil)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var stored models.Supplier
	require.NoError(t, config.DB.First(&stored, pending.ID).Error)
	require.Equal(t, models.SupplierStatusActive, stored.Status)
	require.Nil(t, stored.PortalUserID)
	select {
	case m := <-invites:
		t.Fatalf("no invite should go out, got one to %s", m.email)
	case <-time.After(200 * time.Millisecond):
	}
}
