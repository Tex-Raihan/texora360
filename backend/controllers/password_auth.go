package controllers

import (
	"crud-api/config"
	"crud-api/model"
	"crud-api/utils"

	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)
//
var jwtSecret = []byte(os.Getenv("JWT_SECRET"))

const (
	accessTokenTTL  = 3 * 24 * time.Hour
	refreshTokenTTL = 30 * 24 * time.Hour
)

func generateAccessToken(user models.User) (string, error) {
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"userId": user.UserId.String(),
		"role":   user.Role,
		"exp":    time.Now().Add(accessTokenTTL).Unix(),
	})
	return token.SignedString(jwtSecret)
}

func hashToken(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func generateRefreshToken(userId string) (string, error) {
	return generateRefreshTokenWithDB(config.DB, userId)
}

func generateRefreshTokenWithDB(db *gorm.DB, userId string) (string, error) {
	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err != nil {
		return "", err
	}
	rawToken := hex.EncodeToString(raw)

	refreshToken := models.RefreshToken{
		UserId:    userId,
		TokenHash: hashToken(rawToken),
		ExpiresAt: time.Now().Add(refreshTokenTTL),
	}
	if err := db.Create(&refreshToken).Error; err != nil {
		return "", err
	}
	return rawToken, nil
}

func Register(c *gin.Context) {
	var input struct {
		Name     string `json:"name"`
		Role     string `json:"role"`
		Email    string `json:"email"`
		Password string `json:"password"`
	}

	if err := c.ShouldBindJSON(&input); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input"})
		return
	}

	input.Email = strings.ToLower(strings.TrimSpace(input.Email))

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
		Name:                input.Name,
		Role:                input.Role,
		Email:               input.Email,
		Password:            string(hashedPassword),
		IsVerified:          false,
		VerificationCode:    code,
		VerificationExpires: expires,
		IsGoogleSignIn:      false,
		BaseModel: models.BaseModel{
			UserId:     userID,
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

	// Send verification email
	baseURL := os.Getenv("WEB_URL")
	inviteURL := baseURL + "/api/verify?code=" + code
	utils.SendVerificationEmail(user.Email, inviteURL)
	fmt.Println("Invite email sent to:", user.Email)

	c.JSON(http.StatusOK, gin.H{"message": "Verification email sent"})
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

	c.SetCookie("jwt_token", tokenString, 3600*24, "/", "localhost", false, true)

	c.JSON(http.StatusOK, gin.H{
		"message":      "Login successful",
		"token":        tokenString,
		"refreshToken": refreshTokenString,
		"role":         user.Role,
		"userId":       user.UserId.String(),
		"name":         user.Name,
		"childIDs":     user.ChildIDs,
	})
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

	hash := hashToken(input.RefreshToken)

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

	c.SetCookie("jwt_token", tokenString, 3600*24, "/", "localhost", false, true)

	c.JSON(http.StatusOK, gin.H{
		"token":        tokenString,
		"refreshToken": newRefreshTokenString,
	})
}

// Logout
func Logout(c *gin.Context) {
	var input struct {
		RefreshToken string `json:"refreshToken"`
	}
	if err := c.ShouldBindJSON(&input); err == nil && input.RefreshToken != "" {
		config.DB.Model(&models.RefreshToken{}).
			Where("token_hash = ?", hashToken(input.RefreshToken)).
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

	// Parse and validate token
	token, err := jwt.Parse(tokenString, func(token *jwt.Token) (interface{}, error) {
		if _, ok := token.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, fmt.Errorf("unexpected signing method")
		}
		return jwtSecret, nil
	})
	if err != nil || !token.Valid {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid token"})
		return
	}

	claims, ok := token.Claims.(jwt.MapClaims)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid token claims"})
		return
	}

	userId, ok := claims["userId"].(string)
	if !ok {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid user ID in token"})
		return
	}

	var user models.User
	if err := config.DB.Where("id = ?", userId).First(&user).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "User not found"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"id":    user.ID,
		"email": user.Email,
		"name":  user.Name,
		"role":  user.Role,
	})
}
