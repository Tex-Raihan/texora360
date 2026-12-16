package controllers

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"math/big"
	"net/http"
	"net/mail"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
	"backend2/utils"
)

// supplier_portal_controller.go backs the external supplier's own sign-up
// flow (frontend module lib/external_supplier/): sign up, verify the
// email with a 6-digit code, then fill in General and Commercial
// information on their own supplier row and submit it for review. Staff
// approve or reject it with POST /suppliers/:id/approve|reject
// (supplier_controller.go).
//
// A supplier's login is a users row with role rbac.RoleSupplier, linked from
// suppliers.portal_user_id. The /supplier-portal routes never take an id:
// they always act on the row linked to the caller, so a supplier can only
// ever reach its own application.

const (
	supplierOtpTTL            = 10 * time.Minute
	supplierOtpResendCooldown = time.Minute
	supplierOtpMaxAttempts    = 5
	supplierMinPasswordLength = 6
)

// newSupplierOtp makes a fresh 6-digit code. A var so tests can pin it
// (export_test.go).
var newSupplierOtp = func() string {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		panic(fmt.Sprintf("crypto/rand failed: %v", err))
	}
	return fmt.Sprintf("%06d", n.Int64())
}

// hashSupplierOtp is what users.verification_code stores for a supplier
// code: never the code itself.
func hashSupplierOtp(code string) string {
	sum := sha256.Sum256([]byte(code))
	return hex.EncodeToString(sum[:])
}

// supplierLoginURL is the supplier login page, linked from the approval
// email. It's the supplier app's /supplier/login route (texora_supplier's
// lib/supplier_paths.dart), which hands over to the static login page, so
// the link survives that page's file moving.
//
// The supplier app is deployed apart from the staff app (supplierPortalURL).
func supplierLoginURL() string {
	return supplierPortalURL() + "/index.html#/supplier/login"
}

// sendMailAsync sends one email off the request path and logs a failure,
// since the request has already succeeded by then.
func sendMailAsync(what string, send func() error) {
	go func() {
		if err := send(); err != nil {
			log.Printf("%s email failed: %v", what, err)
		}
	}()
}

// sendSupplierOtpEmail delivers a supplier's code. A var so tests can stub
// the SMTP send (export_test.go).
var sendSupplierOtpEmail = utils.SendSupplierOtpEmail

// supplierOtpEmailFailed is the answer when the code was saved but its email
// could not be sent. Signing up again (or resending) with the same email
// issues a new code, so the supplier can simply retry.
const supplierOtpEmailFailed = "We couldn't send the verification email. Please try again in a minute."

// sendSupplierOtp emails a supplier's new code and waits for the result, so
// the sign-up page can say when it didn't go out instead of showing a
// "code sent" that never arrives. The SMTP error itself is only logged.
//
// Local development (AUTH_DISABLED=true, which already switches every token
// check off) also prints the code to the terminal and carries on even if the
// email fails, so sign-up can be tested without a reachable inbox. Codes are
// never logged otherwise.
func sendSupplierOtp(email, code string) error {
	dev := authz.AuthDisabled()
	if dev {
		log.Printf("🔑 DEV (%s=true) supplier verification code for %s: %s", authz.AuthDisabledEnv, email, code)
	}
	if err := sendSupplierOtpEmail(email, code, supplierOtpTTL); err != nil {
		log.Printf("supplier OTP email to %s failed: %v", email, err)
		if dev {
			return nil
		}
		return err
	}
	return nil
}

// duplicateSupplierError: other suppliers already have these of the name,
// email and phone number. fields holds their JSON names.
type duplicateSupplierError struct{ fields []string }

var duplicateFieldLabels = map[string]string{
	"supplierName": "supplier name",
	"email":        "email",
	"phoneNumber":  "phone number",
}

func (e *duplicateSupplierError) Error() string {
	labels := make([]string, len(e.fields))
	for i, f := range e.fields {
		labels[i] = duplicateFieldLabels[f]
	}
	return "A supplier with this " + strings.Join(labels, ", ") + " is already registered."
}

// failTakenFields answers 409 with one entry per taken field, so the form
// can show each message under its own input.
func failTakenFields(c *gin.Context, code, message string, fields []string) {
	c.JSON(http.StatusConflict, gin.H{
		"error":  gin.H{"code": code, "message": message},
		"errors": takenFieldErrors(fields),
	})
}

func takenFieldErrors(fields []string) []models.FieldValidationError {
	errs := make([]models.FieldValidationError, len(fields))
	for i, f := range fields {
		errs[i] = models.FieldValidationError{
			Field: f, Tag: "taken",
			Message: "This " + duplicateFieldLabels[f] + " already exists",
		}
	}
	return errs
}

// CheckSupplierTaken handles POST /api/v0.1/suppliers/check-taken: which of
// the name, email and phone number another supplier already has. The Add
// Supplier form asks before its required fields are all filled in, which a
// save could not. id is the supplier being edited, 0 for a new one.
func CheckSupplierTaken(c *gin.Context) {
	var req struct {
		ID               uint   `json:"id"`
		SupplierName     string `json:"supplierName"`
		Email            string `json:"email"`
		PhoneCountryCode string `json:"phoneCountryCode"`
		PhoneNumber      string `json:"phoneNumber"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	fields := []string{}
	err := checkDuplicateInternalSupplier(config.DB, req.SupplierName, req.Email,
		req.PhoneCountryCode, req.PhoneNumber, req.ID)
	var dup *duplicateSupplierError
	if errors.As(err, &dup) {
		fields = dup.fields
	} else if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"errors": takenFieldErrors(fields)})
}

// supplierNameKey is a name as duplicates are compared: lower-cased, with
// runs of spaces collapsed, so "Meghna  Knit" and "meghna knit" match.
func supplierNameKey(s string) string {
	return strings.ToLower(strings.Join(strings.Fields(s), " "))
}

// supplierPhoneKey is a phone number's digits only, so "+880 1711-000000"
// and "8801711000000" match. Empty when there are no digits. Only the last
// 10 digits count, so the same number written with or without its country
// code or leading 0 ("+880 1552426055" and "01552426055") matches too, as
// does one entered under another country in the picker.
func supplierPhoneKey(s string) string {
	var b strings.Builder
	for _, r := range s {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	digits := b.String()
	const keep = 10
	if len(digits) > keep {
		return digits[len(digits)-keep:]
	}
	return digits
}

// checkDuplicateSupplier returns a *duplicateSupplierError when another live
// supplier (any type, any status but rejected) already has name, email or
// phone.
// ownUserID is the caller's own portal login: its row is skipped, so retrying
// a sign-up or saving your own details never counts as a duplicate. Pass 0
// for a brand-new sign-up.
func checkDuplicateSupplier(tx *gorm.DB, name, email, countryCode, phone string, ownUserID uint) error {
	q := tx
	if ownUserID != 0 {
		q = q.Where("portal_user_id IS NULL OR portal_user_id <> ?", ownUserID)
	}
	return findDuplicateSupplier(q, name, email, countryCode, phone)
}

// checkDuplicateInternalSupplier is checkDuplicateSupplier for a staff save,
// where the row to skip is the supplier itself: an internal supplier has no
// portal login until it is approved. ownID is that row's id (a new one included).
func checkDuplicateInternalSupplier(tx *gorm.DB, name, email, countryCode, phone string, ownID uint) error {
	q := tx
	if ownID != 0 {
		q = q.Where("id <> ?", ownID)
	}
	return findDuplicateSupplier(q, name, email, countryCode, phone)
}

// findDuplicateSupplier looks for name, email and phone among the suppliers
// q leaves, and reports every one that is taken.
func findDuplicateSupplier(q *gorm.DB, name, email, countryCode, phone string) error {
	nameKey, phoneKey := supplierNameKey(name), supplierPhoneKey(phone)
	emailKey := strings.ToLower(strings.TrimSpace(email))
	if nameKey == "" && emailKey == "" && phoneKey == "" {
		return nil
	}
	var others []models.Supplier
	q = q.Select("id", "supplier_name", "email", "phone_country_code", "phone_number").
		Where("status <> ?", models.SupplierStatusRejected)
	if err := q.Find(&others).Error; err != nil {
		return err
	}
	var nameTaken, emailTaken, phoneTaken bool
	for _, o := range others {
		nameTaken = nameTaken || nameKey != "" && supplierNameKey(o.SupplierName) == nameKey
		emailTaken = emailTaken || emailKey != "" && strings.ToLower(strings.TrimSpace(o.Email)) == emailKey
		phoneTaken = phoneTaken || phoneKey != "" && supplierPhoneKey(o.PhoneNumber) == phoneKey
	}
	var fields []string
	if nameTaken {
		fields = append(fields, "supplierName")
	}
	if emailTaken {
		fields = append(fields, "email")
	}
	if phoneTaken {
		fields = append(fields, "phoneNumber")
	}
	if len(fields) == 0 {
		return nil
	}
	return &duplicateSupplierError{fields}
}

type supplierRegisterRequest struct {
	SupplierName     string `json:"supplierName"`
	Email            string `json:"email"`
	PhoneCountryCode string `json:"phoneCountryCode"`
	PhoneNumber      string `json:"phoneNumber"`
	Password         string `json:"password"`
	ConfirmPassword  string `json:"confirmPassword"`
	AcceptTerms      bool   `json:"acceptTerms"`
}

// validate trims the request and checks what the sign-up page itself
// requires, as 422 field errors in the same shape as model validation.
func (r *supplierRegisterRequest) validate() error {
	r.SupplierName = strings.TrimSpace(r.SupplierName)
	r.Email = strings.ToLower(strings.TrimSpace(r.Email))
	r.PhoneCountryCode = strings.TrimSpace(r.PhoneCountryCode)
	r.PhoneNumber = strings.TrimSpace(r.PhoneNumber)

	errs := make([]models.FieldValidationError, 0)
	fail := func(field, tag, message string) {
		errs = append(errs, models.FieldValidationError{Field: field, Tag: tag, Message: message})
	}
	// users.name caps at maxUserNameLength, and the supplier name is also
	// the login's display name.
	if n := utf8.RuneCountInString(r.SupplierName); n < 2 || n > maxUserNameLength {
		fail("supplierName", "len", fmt.Sprintf("supplierName must be 2 to %d characters", maxUserNameLength))
	}
	if addr, err := mail.ParseAddress(r.Email); err != nil || addr.Address != r.Email {
		fail("email", "email", "email must be a valid email address")
	}
	if r.PhoneNumber == "" {
		fail("phoneNumber", "required", "phoneNumber is required")
	}
	if len(r.Password) < supplierMinPasswordLength {
		fail("password", "min", fmt.Sprintf("password must be at least %d characters", supplierMinPasswordLength))
	}
	if r.Password != r.ConfirmPassword {
		fail("confirmPassword", "eqfield", "passwords do not match")
	}
	if !r.AcceptTerms {
		fail("acceptTerms", "required", "the terms and conditions must be accepted")
	}
	if len(errs) == 0 {
		return nil
	}
	return &models.ValidationErrors{Errors: errs}
}

// SupplierRegister handles POST /api/v0.1/supplier/register (public): it
// creates the supplier's login (role Supplier, unverified) and its external
// draft supplier row in one transaction, then emails a 6-digit code.
//
// Signing up again with the email of an account that never verified sends
// a fresh code (and takes the new password/name), so a supplier who lost the
// first code can simply retry. Any other existing account is a 409.
func SupplierRegister(c *gin.Context) {
	var req supplierRegisterRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if err := req.validate(); err != nil {
		writeServiceError(c, err)
		return
	}

	hashed, err := bcrypt.GenerateFromPassword([]byte(req.Password), 14)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "internal_error", "failed to process password")
		return
	}
	code := newSupplierOtp()
	expires := time.Now().Add(supplierOtpTTL)

	// Unscoped: a deleted account still holds its email (users.email is
	// unique), so it has to answer 409 here rather than fail the insert.
	var existing models.User
	err = config.DB.Unscoped().Where("email = ?", req.Email).Take(&existing).Error
	switch {
	case err == nil:
		if existing.DeletedAt.Valid || existing.Role != rbac.RoleSupplier || existing.IsVerified {
			// Any taken name or phone is reported along with the email. The
			// account's own supplier is not skipped: it is the one holding them.
			fields := []string{"email"}
			var other *duplicateSupplierError
			if errors.As(checkDuplicateSupplier(config.DB, req.SupplierName, "",
				req.PhoneCountryCode, req.PhoneNumber, 0), &other) {
				fields = append(fields, other.fields...)
			}
			failTakenFields(c, "email_taken", "an account with this email already exists", fields)
			return
		}
		// UpdateColumns: the hooks would validate the empty Model() struct.
		err = config.DB.Transaction(func(tx *gorm.DB) error {
			if err := checkDuplicateSupplier(tx, req.SupplierName, req.Email, req.PhoneCountryCode, req.PhoneNumber, existing.ID); err != nil {
				return err
			}
			if err := tx.Model(&models.User{}).Where("id = ?", existing.ID).UpdateColumns(map[string]any{
				"name": req.SupplierName, "password": string(hashed),
				"verification_code": hashSupplierOtp(code), "verification_expires": expires,
				"verification_attempts": 0,
			}).Error; err != nil {
				return err
			}
			return tx.Model(&models.Supplier{}).Where("portal_user_id = ?", existing.ID).UpdateColumns(map[string]any{
				"supplier_name": req.SupplierName, "phone_country_code": req.PhoneCountryCode,
				"phone_number": req.PhoneNumber,
			}).Error
		})
	case errors.Is(err, gorm.ErrRecordNotFound):
		err = config.DB.Transaction(func(tx *gorm.DB) error {
			if err := checkDuplicateSupplier(tx, req.SupplierName, req.Email, req.PhoneCountryCode, req.PhoneNumber, 0); err != nil {
				return err
			}
			user := models.User{
				UserId:              uuid.New(),
				Name:                req.SupplierName,
				Role:                rbac.RoleSupplier,
				Email:               req.Email,
				Password:            string(hashed),
				IsVerified:          false,
				VerificationCode:    hashSupplierOtp(code),
				VerificationExpires: expires,
				BaseModel:           models.BaseModel{Visibility: true},
			}
			if err := tx.Create(&user).Error; err != nil {
				return err
			}
			userID := user.ID
			supplier := models.Supplier{
				SupplierName:     req.SupplierName,
				Email:            req.Email,
				PhoneCountryCode: req.PhoneCountryCode,
				PhoneNumber:      req.PhoneNumber,
				Status:           models.SupplierStatusDraft,
				SupplierType:     models.SupplierTypeExternal,
				PortalUserID:     &userID,
			}
			// The supplier owns its own row, outside every staff group.
			supplier.SetOrigin(dbmodel.Origin{UserID: user.ID, Name: user.Name})
			return tx.Create(&supplier).Error
		})
	}
	var dup *duplicateSupplierError
	if errors.As(err, &dup) {
		failTakenFields(c, "duplicate_supplier",
			dup.Error()+" If this is your company, sign in with your existing account.", dup.fields)
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}

	// The account is saved either way: registering again with this email
	// (still unverified) issues a fresh code, which is the retry.
	if err := sendSupplierOtp(req.Email, code); err != nil {
		httpx.Fail(c, http.StatusServiceUnavailable, "email_unavailable", supplierOtpEmailFailed)
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Verification code sent", "email": req.Email})
}

// findUnverifiedSupplierUser loads the supplier login for email that still
// has to verify it; found=false for anything else.
func findUnverifiedSupplierUser(email string) (models.User, bool, error) {
	var user models.User
	err := config.DB.Where("email = ? AND role = ?", strings.ToLower(strings.TrimSpace(email)), rbac.RoleSupplier).
		Take(&user).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return user, false, nil
	}
	if err != nil {
		return user, false, err
	}
	return user, !user.IsVerified, nil
}

// SupplierVerifyOtp handles POST /api/v0.1/supplier/verify-otp {email, otp}
// (public). The right code verifies the email and logs the supplier in (the
// /login response, plus supplierId), so the General Information step can
// save straight away. Wrong guesses are counted; after
// supplierOtpMaxAttempts the code is dead and a resend is needed.
func SupplierVerifyOtp(c *gin.Context) {
	var req struct {
		Email string `json:"email"`
		Otp   string `json:"otp"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	user, ok, err := findUnverifiedSupplierUser(req.Email)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if !ok || user.VerificationCode == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_code", "invalid or expired code")
		return
	}
	if user.VerificationAttempts >= supplierOtpMaxAttempts {
		httpx.Fail(c, http.StatusTooManyRequests, "too_many_attempts", "too many wrong codes; request a new one")
		return
	}
	if time.Now().After(user.VerificationExpires) {
		httpx.Fail(c, http.StatusBadRequest, "code_expired", "the code has expired; request a new one")
		return
	}

	given := hashSupplierOtp(strings.TrimSpace(req.Otp))
	if subtle.ConstantTimeCompare([]byte(given), []byte(user.VerificationCode)) != 1 {
		// UpdateColumn: a bare counter bump, no hooks or updated_at.
		if err := config.DB.Model(&models.User{}).Where("id = ?", user.ID).
			UpdateColumn("verification_attempts", gorm.Expr("verification_attempts + 1")).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		if user.VerificationAttempts+1 >= supplierOtpMaxAttempts {
			httpx.Fail(c, http.StatusTooManyRequests, "too_many_attempts", "too many wrong codes; request a new one")
			return
		}
		httpx.Fail(c, http.StatusBadRequest, "invalid_code", "invalid or expired code")
		return
	}

	now := time.Now()
	if err := config.DB.Model(&models.User{}).Where("id = ?", user.ID).UpdateColumns(map[string]any{
		"is_verified": true, "email_verified_at": now, "verification_code": "",
		"verification_attempts": 0, "must_reset_password": false,
	}).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if err := config.DB.First(&user, user.ID).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	writeLoginResponse(c, user, "Email verified")
}

// SupplierResendOtp handles POST /api/v0.1/supplier/resend-otp {email}
// (public): a fresh code for a supplier that hasn't verified yet, at most
// once per supplierOtpResendCooldown. An unknown email gets the same 200,
// so the endpoint doesn't reveal which emails have accounts.
func SupplierResendOtp(c *gin.Context) {
	var req struct {
		Email string `json:"email"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	const sent = "If the account exists and is not verified, a new code has been sent"

	user, ok, err := findUnverifiedSupplierUser(req.Email)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	if !ok {
		c.JSON(http.StatusOK, gin.H{"message": sent})
		return
	}
	// The last code was sent supplierOtpTTL before it expires.
	if lastSent := user.VerificationExpires.Add(-supplierOtpTTL); time.Since(lastSent) < supplierOtpResendCooldown {
		httpx.Fail(c, http.StatusTooManyRequests, "resend_too_soon", "wait a minute before requesting another code")
		return
	}

	code := newSupplierOtp()
	if err := config.DB.Model(&models.User{}).Where("id = ?", user.ID).UpdateColumns(map[string]any{
		"verification_code": hashSupplierOtp(code), "verification_expires": time.Now().Add(supplierOtpTTL),
		"verification_attempts": 0,
	}).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if err := sendSupplierOtp(user.Email, code); err != nil {
		// Put the previous code back: it still works if the supplier has it,
		// and the resend cooldown (measured from verification_expires)
		// doesn't block an immediate retry of an email that never went out.
		if err := config.DB.Model(&models.User{}).Where("id = ?", user.ID).UpdateColumns(map[string]any{
			"verification_code": user.VerificationCode, "verification_expires": user.VerificationExpires,
			"verification_attempts": user.VerificationAttempts,
		}).Error; err != nil {
			log.Printf("supplier OTP: restoring the previous code after a failed email: %v", err)
		}
		httpx.Fail(c, http.StatusServiceUnavailable, "email_unavailable", supplierOtpEmailFailed)
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": sent})
}

// errApplicationLocked: the supplier tried to change or resubmit an
// application that is in review or already active.
var errApplicationLocked = errors.New("the application can't be changed while it is in review or active")

// supplierEditable reports whether the supplier may still change its own
// application: while it's a draft, or after a reject.
func supplierEditable(s *models.Supplier) bool {
	return s.Status == models.SupplierStatusDraft || s.Status == models.SupplierStatusRejected
}

// loadMySupplier loads the caller's own supplier row, grids included.
func loadMySupplier(claims *authn.Claims) (models.Supplier, error) {
	var supplier models.Supplier
	err := preloadSupplier(config.DB).Where("portal_user_id = ?", claims.UserID).First(&supplier).Error
	return supplier, err
}

// saveMySupplier is the shared load -> check -> overlay -> versioned save
// for every portal write: apply changes the loaded row (returning an error
// aborts the save), keys are the fields it changed (nil for a whole-row
// write), and withChildren, when set, also reconciles the three grids. It
// answers the request itself on any failure and reports success.
func saveMySupplier(c *gin.Context, action string, keys []string, withChildren bool,
	apply func(s *models.Supplier) error) (models.Supplier, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return models.Supplier{}, false
	}
	ctx, info, ok := writeContext(c, claims)
	if !ok {
		return models.Supplier{}, false
	}

	var supplier models.Supplier
	var beforeJSON []byte
	err := dbmodel.WithRetry(func() error {
		var err error
		if supplier, err = loadMySupplier(claims); err != nil {
			return err
		}
		if !supplierEditable(&supplier) {
			return errApplicationLocked
		}
		current := supplier.Version
		beforeJSON = activity.Snapshot(&supplier)
		if err := apply(&supplier); err != nil {
			return err
		}
		return config.DB.Transaction(func(tx *gorm.DB) error {
			if err := dbmodel.SaveVersioned[models.Supplier](ctx, tx, supplierResource, &supplier, current, keys); err != nil {
				return err
			}
			if withChildren {
				return replaceSupplierChildren(tx, &supplier)
			}
			return nil
		})
	})
	if errors.Is(err, errApplicationLocked) {
		httpx.Fail(c, http.StatusConflict, "application_locked", err.Error())
		return models.Supplier{}, false
	}
	var dup *duplicateSupplierError
	if errors.As(err, &dup) {
		failTakenFields(c, "duplicate_supplier", dup.Error(), dup.fields)
		return models.Supplier{}, false
	}
	if err != nil {
		writeServiceError(c, supplierConflictRecord(ctx, supplier.ID, err))
		return models.Supplier{}, false
	}

	if err := preloadSupplier(config.DB).First(&supplier, supplier.ID).Error; err != nil {
		writeServiceError(c, err)
		return models.Supplier{}, false
	}
	setMergedHeader(c, info)
	publishResourceChange("supplier", supplier.ID, 0, action, dto.ToSupplierSummaryDTO(supplier))
	logRequestActivity(c, activityEntry{
		EntityType: supplierResource, EntityID: supplier.ID,
		Action: action, BeforeJSON: beforeJSON, After: &supplier, ChangedKeys: keys,
		OwnerID: supplier.OUId, OwnerGroupID: supplier.OUGid, RecordVersion: supplier.Version,
	})
	return supplier, true
}

// GetMySupplier handles GET /api/v0.1/supplier-portal/me: the caller's own
// supplier row with every grid, status and rejection reason included.
func GetMySupplier(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	supplier, err := loadMySupplier(claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, supplier)
}

// supplierGeneralRequest is the General Information step: pointers, so an
// omitted field is left unchanged. The email is the login and can't be
// changed here.
type supplierGeneralRequest struct {
	SupplierName       *string `json:"supplierName"`
	PhoneCountryCode   *string `json:"phoneCountryCode"`
	PhoneNumber        *string `json:"phoneNumber"`
	Website            *string `json:"website"`
	EmployeeCount      *int    `json:"employeeCount"`
	Country            *string `json:"country"`
	City               *string `json:"city"`
	FactoryType        *string `json:"factoryType"`
	YearEstablished    *int    `json:"yearEstablished"`
	Address            *string `json:"address"`
	BusinessProfileURL *string `json:"businessProfileUrl"`
}

// applyTo overlays the request and returns the keys it set.
func (r *supplierGeneralRequest) applyTo(s *models.Supplier) []string {
	keys := []string{}
	setString := func(key string, dst *string, src *string) {
		if src != nil {
			*dst = strings.TrimSpace(*src)
			keys = append(keys, key)
		}
	}
	setString("supplierName", &s.SupplierName, r.SupplierName)
	setString("phoneCountryCode", &s.PhoneCountryCode, r.PhoneCountryCode)
	setString("phoneNumber", &s.PhoneNumber, r.PhoneNumber)
	setString("website", &s.Website, r.Website)
	setString("country", &s.Country, r.Country)
	setString("city", &s.City, r.City)
	setString("factoryType", &s.FactoryType, r.FactoryType)
	setString("address", &s.Address, r.Address)
	setString("documents", &s.Documents.BusinessProfileURL, r.BusinessProfileURL)
	if r.EmployeeCount != nil {
		s.EmployeeCount = *r.EmployeeCount
		keys = append(keys, "employeeCount")
	}
	if r.YearEstablished != nil {
		s.YearEstablished = *r.YearEstablished
		keys = append(keys, "yearEstablished")
	}
	return keys
}

// PatchMySupplierGeneral handles PATCH /api/v0.1/supplier-portal/me/general
// — saves the General Information step on the caller's draft.
func PatchMySupplierGeneral(c *gin.Context) {
	var req supplierGeneralRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	// The keys are only known once applied, so they are worked out from a
	// throwaway overlay first; SaveVersioned needs them up front.
	keys := req.applyTo(&models.Supplier{})
	supplier, ok := saveMySupplier(c, activity.ActionPatch, keys, false, func(s *models.Supplier) error {
		oldName, oldEmail, oldPhone := s.SupplierName, s.Email, s.PhoneNumber
		req.applyTo(s)
		// Only a changed name or phone is checked, so a supplier that already
		// shares one is not locked out of saving its other details.
		if s.SupplierName == oldName && s.Email == oldEmail && s.PhoneNumber == oldPhone {
			return nil
		}
		var own uint
		if s.PortalUserID != nil {
			own = *s.PortalUserID
		}
		return checkDuplicateSupplier(config.DB, s.SupplierName, s.Email, s.PhoneCountryCode, s.PhoneNumber, own)
	})
	if ok {
		c.JSON(http.StatusOK, supplier)
	}
}

// supplierCommercialRequest is the Commercial Information step, replaced as
// a whole: payment, bank, documents and the three grids.
type supplierCommercialRequest struct {
	Payment         models.SupplierPayment          `json:"payment"`
	Bank            models.SupplierBank             `json:"bank"`
	Documents       models.SupplierDocuments        `json:"documents"`
	BusinessConfigs []models.SupplierBusinessConfig `json:"businessConfigs"`
	Certifications  []models.SupplierCertification  `json:"certifications"`
	Nominations     []models.SupplierNomination     `json:"nominations"`
}

// PutMySupplierCommercial handles PUT /api/v0.1/supplier-portal/me/commercial
// — saves the Commercial Information step on the caller's draft, the grids
// reconciled to exactly the rows sent. The business profile was uploaded
// on the General Information step, so an empty one here keeps it.
func PutMySupplierCommercial(c *gin.Context) {
	var req supplierCommercialRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	keys := []string{"payment", "bank", "documents", "businessConfigs", "certifications", "nominations"}
	supplier, ok := saveMySupplier(c, activity.ActionUpdate, keys, true, func(s *models.Supplier) error {
		docs := req.Documents
		if docs.BusinessProfileURL == "" {
			docs.BusinessProfileURL = s.Documents.BusinessProfileURL
		}
		s.Payment, s.Bank, s.Documents = req.Payment, req.Bank, docs
		s.BusinessConfigs, s.Certifications, s.Nominations = req.BusinessConfigs, req.Certifications, req.Nominations
		return models.ValidateBusinessConfigs(req.BusinessConfigs)
	})
	if ok {
		c.JSON(http.StatusOK, supplier)
	}
}

// SubmitMySupplier handles POST /api/v0.1/supplier-portal/me/submit: the
// caller's draft (or rejected) application goes in for review
// (31_supplier_add). Moving off draft runs the model's full required-field
// check, so an incomplete application is a 422 listing what's missing.
func SubmitMySupplier(c *gin.Context) {
	keys := []string{"status", "submittedAt", "rejectionReason",
		"sourceReviewedByName", "sourceReviewedByRole", "sourceReviewedAt", "sourceComment"}
	supplier, ok := saveMySupplier(c, activity.ActionPatch, keys, false, func(s *models.Supplier) error {
		now := time.Now()
		s.Status = models.SupplierStatusAdd
		s.SubmittedAt = &now
		s.RejectionReason = ""
		// A resubmission goes back to Source for a fresh review.
		s.SourceReviewedByName, s.SourceReviewedByRole, s.SourceReviewedAt = "", "", nil
		s.SourceComment = ""
		return nil
	})
	if !ok {
		return
	}
	email, name := supplier.Email, supplier.SupplierName
	sendMailAsync("supplier submitted", func() error { return utils.SendSupplierSubmittedEmail(email, name) })
	c.JSON(http.StatusOK, supplier)
}
