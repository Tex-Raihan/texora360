package controllers

import (
	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/rbac"
	"backend2/models"
	"backend2/utils"
	"bytes"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

const (
	AccessTokenTTL  = 3 * 24 * time.Hour
	refreshTokenTTL = 30 * 24 * time.Hour
)

// tokenIssuer is the one authn.TokenIssuer every handler in this package
// uses to issue/parse access tokens — set once via InitAuth from main.go,
// built from JWT_SECRET. Previously this package and middleware/auth.go
// each declared their own `var jwtSecret = []byte(os.Getenv("JWT_SECRET"))`
// independently; this is the single place that reads the secret now.
var tokenIssuer *authn.TokenIssuer

// InitAuth wires the shared token issuer. Must be called once at startup
// (see main.go) before any auth endpoint is hit.
func InitAuth(issuer *authn.TokenIssuer) {
	tokenIssuer = issuer
}

// Issuer exposes the shared token issuer to routes/routes.go, which needs
// it to build authz.AuthMiddleware for the protected route group.
func Issuer() *authn.TokenIssuer { return tokenIssuer }

// apiVersion mirrors routes.RegisterRoutes: the route prefix is
// /api/<VERSION> from the environment, defaulting to v0.1. Links mailed out
// from here have to agree with it.
func apiVersion() string {
	if version := strings.TrimSpace(os.Getenv("VERSION")); version != "" {
		return version
	}
	return "v0.1"
}

func generateAccessToken(user models.User) (string, error) {
	return tokenIssuer.IssueAccessToken(authn.IssueClaims{
		UserID:  user.ID,
		UUID:    user.UserId.String(),
		Name:    user.Name,
		Role:    user.Role,
		GroupID: user.GroupID,
	})
}

func generateRefreshToken(userId string) (string, error) {
	return generateRefreshTokenWithDB(config.DB, userId)
}

func generateRefreshTokenWithDB(db *gorm.DB, userId string) (string, error) {
	rawToken, err := authn.NewRefreshToken()
	if err != nil {
		return "", err
	}

	refreshToken := models.RefreshToken{
		UserId:    userId,
		TokenHash: authn.HashRefreshToken(rawToken),
		ExpiresAt: time.Now().Add(refreshTokenTTL),
	}
	if err := db.Create(&refreshToken).Error; err != nil {
		return "", err
	}
	return rawToken, nil
}

// defaultRegisterRole is the role every self-registered user starts with.
const defaultRegisterRole = "Merchandiser"

// maxUserNameLength matches the max on models.User.Name.
const maxUserNameLength = 100

func Register(c *gin.Context) {
	var input struct {
		Name     string `json:"name"`
		Email    string `json:"email"`
		Password string `json:"password"`
	}

	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input"})
		return
	}

	input.Name = strings.TrimSpace(input.Name)
	input.Email = strings.ToLower(strings.TrimSpace(input.Email))

	// Checked here rather than left to User.Validate in BeforeCreate, which
	// would surface a missing name as a generic 500.
	if input.Name == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Name is required"})
		return
	}
	if utf8.RuneCountInString(input.Name) > maxUserNameLength {
		c.JSON(http.StatusBadRequest, gin.H{"error": fmt.Sprintf("Name must be at most %d characters", maxUserNameLength)})
		return
	}

	// Check if user already exists
	var existingUser models.User
	if err := config.DB.Where("email = ?", input.Email).First(&existingUser).Error; err == nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "User already exists"})
		return
	}

	// Proceed with registration
	hashedPassword, _ := bcrypt.GenerateFromPassword([]byte(input.Password), 14)
	code := uuid.New().String()
	expires := time.Now().Add(15 * time.Minute)
	userID := uuid.New()

	user := models.User{
		UserId: userID,
		Name:   input.Name,
		// Never trust a client-supplied role on self-registration: it would
		// let anyone pick ADMIN. New accounts get the least-privileged seeded
		// role; an admin promotes them after verification.
		Role:                defaultRegisterRole,
		Email:               input.Email,
		Password:            string(hashedPassword),
		IsVerified:          false,
		VerificationCode:    code,
		VerificationExpires: expires,
		IsGoogleSignIn:      false,
		BaseModel: models.BaseModel{
			Visibility: true,
		},
	}

	if err := config.DB.Create(&user).Error; err != nil {
		// Optional: log or return detailed DB error for debugging
		fmt.Println("DB error during registration:", err)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to register user"})
		return
	}

	if err := config.DB.Save(&user).Error; err != nil {
		fmt.Println("Failed to save user token:", err)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to save user token"})
		return
	}

	// Send verification email. The link has to carry the API version
	// segment: routes.go mounts every route under /api/<VERSION>, so the
	// unversioned "/api/verify?code=..." this used to build 404'd, leaving
	// every self-registered account permanently unverified.
	utils.SendVerificationEmail(user.Email, verificationURL(code))
	fmt.Println("Invite email sent to:", user.Email)

	c.JSON(http.StatusOK, gin.H{"message": "Verification email sent"})
}

// verificationURL is the link a verification email carries: GET /verify
// with the account's one-time code.
func verificationURL(code string) string {
	return fmt.Sprintf("%s/verify?code=%s", publicAPIBase(), url.QueryEscape(code))
}

func publicAPIBase() string {
	if base := strings.TrimRight(strings.TrimSpace(os.Getenv("API_PUBLIC_URL")), "/"); base != "" {
		return base
	}
	baseURL := strings.TrimRight(strings.TrimSpace(os.Getenv("WEB_URL")), "/")
	return fmt.Sprintf("%s/api/%s", baseURL, apiVersion())
}

func VerifyEmail(c *gin.Context) {
	code := c.Query("code")

	var user models.User
	if err := config.DB.Where("verification_code = ?", code).First(&user).Error; err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid or expired code"})
		return
	}

	if time.Now().After(user.VerificationExpires) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Code expired"})
		return
	}

	user.IsVerified = true
	user.VerificationCode = ""
	config.DB.Save(&user)

	c.JSON(http.StatusOK, gin.H{"message": "Email verified successfully"})
}

// /
func Login(c *gin.Context) {
	var input struct {
		Email    string `json:"email"`
		Password string `json:"password"`
	}

	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input"})
		return
	}

	user, status, message := authenticatePasswordUser(config.DB, input.Email, input.Password)
	if message != "" {
		c.JSON(status, gin.H{"error": message})
		return
	}

	writeLoginResponse(c, user, "Login successful")
}

// writeLoginResponse issues a fresh access + refresh token pair for user and
// writes the /login response body. Shared with the supplier sign-up's OTP
// verification (supplier_portal_controller.go), which logs the supplier in
// as soon as their email is verified.
func writeLoginResponse(c *gin.Context, user models.User, message string) {
	tokenString, err := generateAccessToken(user)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate token"})
		return
	}

	refreshTokenString, err := generateRefreshToken(user.UserId.String())
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate refresh token"})
		return
	}

	permissions, ok := userPermissionCodes(c, user)
	if !ok {
		return
	}

	c.SetCookie("jwt_token", tokenString, 3600*24, "/", "localhost", false, true)

	body := gin.H{
		"message":      message,
		"token":        tokenString,
		"refreshToken": refreshTokenString,
		"role":         user.Role,
		"userId":       user.UserId.String(),
		"name":         user.Name,
		"childIDs":     user.ChildIDs,
		"permissions":  permissions,
	}
	addSupplierID(body, user)
	c.JSON(http.StatusOK, body)
}

// addSupplierID adds "supplierId" (the suppliers row the account logs in
// for) to an auth response when user is an external supplier, so the
// portal knows which application it is editing.
func addSupplierID(body gin.H, user models.User) {
	if user.Role != rbac.RoleSupplier {
		return
	}
	var supplier models.Supplier
	if err := config.DB.Select("id").Where("portal_user_id = ?", user.ID).Take(&supplier).Error; err == nil {
		body["supplierId"] = supplier.ID
	}
}

// userPermissionCodes is the template codes user's role switches on
// (rbac.EffectivePermissionCodes) — sent with /login, /refresh and /me so the
// frontend can show or hide pages and actions with can('code'). Writes a 500
// and returns false when they can't be read.
func userPermissionCodes(c *gin.Context, user models.User) ([]string, bool) {
	// The role's codes with the user's own overrides (User Permission page).
	codes, err := rbac.EffectivePermissionCodesForUser(c.Request.Context(), config.DB, user.Role, user.ID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to load permissions"})
		return nil, false
	}
	return codes, true
}

func authenticatePasswordUser(db *gorm.DB, email, password string) (models.User, int, string) {
	email = strings.ToLower(strings.TrimSpace(email))
	if email == "" || password == "" {
		return models.User{}, http.StatusBadRequest, "Email and password are required"
	}

	var user models.User
	if err := db.Where("email = ?", email).First(&user).Error; err != nil {
		return models.User{}, http.StatusUnauthorized, "User not found"
	}
	if !user.IsVerified {
		return models.User{}, http.StatusUnauthorized, "Verify your email first"
	}
	if user.IsGoogleSignIn {
		return models.User{}, http.StatusUnauthorized, "Please login using Google Sign-In"
	}
	if err := bcrypt.CompareHashAndPassword([]byte(user.Password), []byte(password)); err != nil {
		return models.User{}, http.StatusUnauthorized, "Invalid password"
	}

	return user, http.StatusOK, ""
}

// RefreshAccessToken - exchange a valid refresh token for a new access token
func RefreshAccessToken(c *gin.Context) {
	var input struct {
		RefreshToken string `json:"refreshToken"`
	}

	if err := c.ShouldBindJSON(&input); err != nil || input.RefreshToken == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input"})
		return
	}

	hash := authn.HashRefreshToken(input.RefreshToken)

	var stored models.RefreshToken
	if err := config.DB.Where("token_hash = ? AND revoked = false AND expires_at > ?", hash, time.Now()).First(&stored).Error; err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid or expired refresh token"})
		return
	}

	var user models.User
	if err := config.DB.Where("user_id = ?", stored.UserId).First(&user).Error; err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "User not found"})
		return
	}

	tokenString, err := generateAccessToken(user)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate token"})
		return
	}

	// Rotate: revoke the used refresh token and issue a new one
	config.DB.Model(&stored).Update("revoked", true)
	newRefreshTokenString, err := generateRefreshToken(user.UserId.String())
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate refresh token"})
		return
	}

	// Re-read on every refresh, so a role edited on the Role Permission page
	// reaches a signed-in user without a fresh login.
	permissions, ok := userPermissionCodes(c, user)
	if !ok {
		return
	}

	c.SetCookie("jwt_token", tokenString, 3600*24, "/", "localhost", false, true)

	body := gin.H{
		"token":        tokenString,
		"refreshToken": newRefreshTokenString,
		"role":         user.Role,
		"permissions":  permissions,
	}
	addSupplierID(body, user)
	c.JSON(http.StatusOK, body)
}

// Logout
func Logout(c *gin.Context) {
	var input struct {
		RefreshToken string `json:"refreshToken"`
	}
	if err := c.ShouldBindJSON(&input); err == nil && input.RefreshToken != "" {
		config.DB.Model(&models.RefreshToken{}).
			Where("token_hash = ?", authn.HashRefreshToken(input.RefreshToken)).
			Update("revoked", true)
	}

	c.SetCookie("jwt_token", "", -1, "/", "localhost", false, true)
	c.JSON(http.StatusOK, gin.H{"message": "Logged out successfully"})
}

// GetCurrentUser - Get user details from JWT token
func GetCurrentUser(c *gin.Context) {
	var tokenString string

	// Try to get the token from the Authorization header
	authHeader := c.GetHeader("Authorization")
	if authHeader != "" && strings.HasPrefix(authHeader, "Bearer ") {
		tokenString = strings.TrimPrefix(authHeader, "Bearer ")
	} else {
		// Fallback to cookie
		cookie, err := c.Cookie("jwt_token")
		if err != nil {
			c.JSON(http.StatusUnauthorized, gin.H{"error": "No token provided"})
			return
		}
		tokenString = cookie
	}

	// Parse and validate token. This used to hand-roll jwt.Parse +
	// MapClaims here (duplicating the same logic as generateAccessToken and
	// the old middleware/auth.go) and then look up the user via
	// `Where("id = ?", userId)` with userId being the *uuid string* from
	// the claims — a pre-existing bug, since `id` is the numeric primary
	// key and would never match a uuid string. tokenIssuer.ParseAccessToken
	// gives us the numeric UserID directly, so the lookup below is by
	// primary key and actually works.
	claims, err := tokenIssuer.ParseAccessToken(tokenString)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid token"})
		return
	}

	var user models.User
	if err := config.DB.First(&user, claims.UserID).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "User not found"})
		return
	}

	permissions, ok := userPermissionCodes(c, user)
	if !ok {
		return
	}

	body := gin.H{
		"id":          user.ID,
		"email":       user.Email,
		"name":        user.Name,
		"role":        user.Role,
		"permissions": permissions,
	}
	addSupplierID(body, user)
	c.JSON(http.StatusOK, body)
}

func ForgotPassword(c *gin.Context) {
	var input struct {
		Email string `json:"email" binding:"required,email"`
	}
	bodyBytes, err := io.ReadAll(c.Request.Body)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Failed to read request body"})
		return
	}

	// Debug raw input
	println("Raw JSON:", string(bodyBytes))

	// Restore body so ShouldBindJSON can use it
	c.Request.Body = io.NopCloser(bytes.NewBuffer(bodyBytes))

	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid email format"})
		return
	}

	// Check if user exists. Emails are stored lowercase (Register lowercases
	// them, as the supplier portal does), so the typed one is too.
	var user models.User
	if err := config.DB.Where("email = ?", strings.ToLower(strings.TrimSpace(input.Email))).First(&user).Error; err != nil {
		// Don't reveal whether user exists or not for security
		c.JSON(http.StatusOK, gin.H{"message": "If the email exists, a password reset link has been sent"})
		return
	}

	// Generate password reset token
	resetToken := uuid.New().String()
	resetExpires := time.Now().Add(30 * time.Minute) // Token expires in 30 minutes

	// Update user with reset token and expiry
	user.PasswordResetToken = resetToken
	user.PasswordResetExpires = resetExpires

	if err := config.DB.Save(&user).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to process request"})
		return
	}

	// Send password reset email asynchronously. A supplier resets its password
	// on the supplier portal's own page, not the staff app's.
	baseURL := os.Getenv("WEB_URL")
	resetURL := getRoleBasedResetURL(baseURL, user.Role, resetToken)
	if user.Role == rbac.RoleSupplier {
		resetURL = supplierSetPasswordURL(resetToken)
	}
	go sendPasswordResetEmail(user.Email, resetURL)

	c.JSON(http.StatusOK, gin.H{"message": "If the email exists, a password reset link has been sent"})
}

// Helper function to generate role-based reset URLs
func getRoleBasedResetURL(baseURL, role, token string) string {
	var rolePath string

	switch role {
	case "Merchandiser":
		rolePath = "/merchant"
	case "Audit":
		rolePath = "/audit"
	case "IE":
		rolePath = "/ie"
	case "CEO":
		rolePath = "/ceo"
	case "CAD":
		rolePath = "/cad"
	case "Source":
		rolePath = "/sourcing"
	default:
		rolePath = ""
	}

	return baseURL + rolePath + "/#/activate?token=" + token
}

func ResetPassword(c *gin.Context) {
	var req models.AcceptInviteRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input. Password must be at least 6 characters"})
		return
	}

	if req.Password != req.RetypePassword {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Passwords do not match"})
		return
	}

	// if ok, msg := isPasswordStrong(req.Password); !ok {
	//     c.JSON(http.StatusBadRequest, gin.H{"error": msg})
	//     return
	// }

	// Find user by reset token
	var user models.User
	if err := config.DB.Where("password_reset_token = ?", req.Token).First(&user).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid or expired invite token"})
			return
		}
		log.Printf("DB lookup error: %v", err)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Database error"})
		return
	}

	// Check if token is expired
	if time.Now().After(user.PasswordResetExpires) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Reset token has expired"})
		return
	}

	// Hash the new password
	hashedPassword, err := bcrypt.GenerateFromPassword([]byte(req.Password), 14)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to process password"})
		return
	}

	// Update user password and clear reset token
	user.Password = string(hashedPassword)
	user.PasswordResetToken = ""
	user.PasswordResetExpires = time.Time{} // Set to zero time

	if err := config.DB.Save(&user).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update password"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"message": "Password reset successfully"})
}
