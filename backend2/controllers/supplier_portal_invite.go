package controllers

import (
	"errors"
	"log"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
	"backend2/utils"
)

// supplier_portal_invite.go gives internal suppliers — the ones Source
// creates on the staff Add Supplier page, which never sign up — a login to
// the supplier portal (texora_supplier), like the one external suppliers make
// for themselves. The portal opens only for a CEO-approved supplier, so the
// invite goes out when the CEO approves it (FinalApproveSupplier), and Source
// can send or resend it from Supplier Details (POST /suppliers/:id/portal-invite).
//
// The invite creates (or reuses) a Supplier-role users row for the supplier's
// email, linked by suppliers.portal_user_id, with a one-time token in
// password_reset_token: the emailed link opens the portal's "Set your
// password" page, which posts it to POST /reset_password. Nobody else ever
// knows the password.

// portalInviteTTL is how long an invite's "Set your password" link works.
const portalInviteTTL = 7 * 24 * time.Hour

var (
	errInviteNotApproved = errors.New("the supplier must be approved by the CEO before it can sign in to the portal")
	errInviteNotInternal = errors.New("external suppliers sign up to the portal themselves")
	errInviteNoEmail     = errors.New("add the supplier's email first: the invite is sent there")
	errInviteEmailInUse  = errors.New("this email already belongs to another account; change the supplier's email first")
)

// sendSupplierInviteEmail delivers an invite, and sendPasswordResetEmail
// ForgotPassword's link. Vars so tests can stub SMTP.
var (
	sendSupplierInviteEmail = utils.SendSupplierInviteEmail
	sendPasswordResetEmail  = utils.SendPasswordResetEmail
)

// supplierPortalURL is the supplier app's address: SUPPLIER_WEB_URL, else
// WEB_URL (the staff app) until that is set.
func supplierPortalURL() string {
	base := strings.TrimSpace(os.Getenv("SUPPLIER_WEB_URL"))
	if base == "" {
		base = os.Getenv("WEB_URL")
	}
	return strings.TrimSuffix(base, "/")
}

// supplierSetPasswordURL is the supplier app's "Set your password" route for
// token (texora_supplier's SupplierPaths.setPassword), which hands over to the
// static page — so the link survives that page's file moving.
func supplierSetPasswordURL(token string) string {
	return supplierPortalURL() + "/index.html#/supplier/set-password?token=" + url.QueryEscape(token)
}

// invitePortalUser gives supplier s its portal login, or refreshes the
// invite of the one it has: a new one-time token, valid portalInviteTTL, and
// s.PortalInvitedAt = now. It answers the token to email.
func invitePortalUser(tx *gorm.DB, s *models.Supplier, now time.Time) (string, error) {
	if s.SupplierType == models.SupplierTypeExternal {
		return "", errInviteNotInternal
	}
	if s.Status != models.SupplierStatusActive {
		return "", errInviteNotApproved
	}
	email := strings.ToLower(strings.TrimSpace(s.Email))
	if email == "" {
		return "", errInviteNoEmail
	}

	// The address must not be another account's (staff, or another
	// supplier's), deleted ones included: the unique index covers them too.
	var taken []models.User
	if err := tx.Unscoped().Select("id").Where("LOWER(email) = ?", email).Find(&taken).Error; err != nil {
		return "", err
	}
	for _, u := range taken {
		if s.PortalUserID == nil || u.ID != *s.PortalUserID {
			return "", errInviteEmailInUse
		}
	}

	token := uuid.NewString()
	expires := now.Add(portalInviteTTL)
	var userID uint
	if s.PortalUserID != nil {
		// A resend: the same login, with the supplier's current email.
		userID = *s.PortalUserID
		if err := tx.Model(&models.User{}).Where("id = ?", userID).UpdateColumns(map[string]any{
			"email": email, "password_reset_token": token, "password_reset_expires": expires,
		}).Error; err != nil {
			return "", err
		}
	} else {
		user := models.User{
			UserId:               uuid.New(),
			Name:                 truncate(strings.TrimSpace(s.SupplierName), maxUserNameLength),
			Email:                email,
			Role:                 rbac.RoleSupplier,
			IsVerified:           true, // Source vouched for the address; setting the password proves it
			PasswordResetToken:   token,
			PasswordResetExpires: expires,
			MustResetPassword:    false,
		}
		user.Visibility = true
		if err := tx.Create(&user).Error; err != nil {
			return "", err
		}
		userID = user.ID
	}

	if err := tx.Model(&models.Supplier{}).Where("id = ?", s.ID).UpdateColumns(map[string]any{
		"portal_user_id": userID, "portal_invited_at": now,
	}).Error; err != nil {
		return "", err
	}
	s.PortalUserID, s.PortalInvitedAt = &userID, &now
	return token, nil
}

// mailPortalInvite emails s its invite link, off the request path.
func mailPortalInvite(s *models.Supplier, token string) {
	email, name, link := strings.ToLower(strings.TrimSpace(s.Email)), s.SupplierName, supplierSetPasswordURL(token)
	sendMailAsync("supplier portal invite", func() error {
		return sendSupplierInviteEmail(email, name, link)
	})
}

// inviteApprovedInternalSupplier is the CEO approval's invite: an internal
// supplier with an email and no login yet gets one. A failure (the email is
// another account's, say) doesn't undo the approval — it is logged, and
// Source sends the invite from Supplier Details once it is fixed.
func inviteApprovedInternalSupplier(s *models.Supplier) {
	if s.SupplierType != models.SupplierTypeInternal || s.PortalUserID != nil || strings.TrimSpace(s.Email) == "" {
		return
	}
	var token string
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		token, err = invitePortalUser(tx, s, time.Now())
		return err
	})
	if err != nil {
		log.Printf("supplier %d: portal invite on approval not sent: %v", s.ID, err)
		return
	}
	mailPortalInvite(s, token)
}

// SendSupplierPortalInvite handles POST /api/v0.1/suppliers/:id/portal-invite
// — "Send portal invite" / "Resend invite" on Supplier Details, for an
// approved internal supplier (supplier:write).
func SendSupplierPortalInvite(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}
	var supplier models.Supplier
	var token string
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&supplier, id).Error; err != nil {
			return err
		}
		var err error
		token, err = invitePortalUser(tx, &supplier, time.Now())
		return err
	})
	switch {
	case errors.Is(err, errInviteNoEmail):
		httpx.Fail(c, http.StatusBadRequest, "email_required", err.Error())
		return
	case errors.Is(err, errInviteNotApproved):
		httpx.Fail(c, http.StatusConflict, "not_approved", err.Error())
		return
	case errors.Is(err, errInviteNotInternal):
		httpx.Fail(c, http.StatusConflict, "not_internal", err.Error())
		return
	case errors.Is(err, errInviteEmailInUse):
		httpx.Fail(c, http.StatusConflict, "email_in_use", err.Error())
		return
	case err != nil:
		writeServiceError(c, err)
		return
	}
	mailPortalInvite(&supplier, token)

	var updated models.Supplier
	if err := preloadSupplier(config.DB).First(&updated, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: updated.ID, Action: activity.ActionUpdate,
		After: gin.H{"portalInvitedAt": updated.PortalInvitedAt}, Message: claims.Name +
			" sent " + updated.SupplierName + " its supplier portal invite",
		OwnerID: updated.OUId, OwnerGroupID: updated.OUGid, RecordVersion: updated.Version,
	})
	c.JSON(http.StatusOK, updated)
}

// syncPortalLoginEmail keeps the email of supplier s's portal login, when it
// has one, the same as the supplier's own: Source changing the email moves
// the sign-in address too. Refused when the new address is another account's.
func syncPortalLoginEmail(tx *gorm.DB, s *models.Supplier) error {
	if s.PortalUserID == nil {
		return nil
	}
	email := strings.ToLower(strings.TrimSpace(s.Email))
	if email == "" {
		return nil
	}
	var taken int64
	if err := tx.Unscoped().Model(&models.User{}).
		Where("LOWER(email) = ? AND id <> ?", email, *s.PortalUserID).Count(&taken).Error; err != nil {
		return err
	}
	if taken > 0 {
		return errInviteEmailInUse
	}
	return tx.Model(&models.User{}).Where("id = ? AND LOWER(email) <> ?", *s.PortalUserID, email).
		UpdateColumn("email", email).Error
}
