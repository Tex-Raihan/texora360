package controllers

import (
	"crud-api/config"
	"crud-api/model"
	"net/http"
    "time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/golang-jwt/jwt/v5"
)


func GoogleAuthHandler(c *gin.Context) {	
	var incomingData map[string]interface{}

	// 1. Bind incoming JSON
	if err := c.ShouldBindJSON(&incomingData); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid JSON", "details": err.Error()})
		return
	}

	receivedJson, ok := incomingData["received_json"].(map[string]interface{})
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Missing received_json"})
		return
	}

	email, _ := receivedJson["email"].(string)

	// 2. Check if user already exists
	var user models.User
	if err := config.DB.Where("email = ?", email).First(&user).Error; err == nil {
		// User exists → Generate JWT
		token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
			"userId": user.UserId.String(),
			"exp":    time.Now().Add(time.Hour * 72).Unix(),
		})

		tokenString, err := token.SignedString(jwtSecret)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate token"})
			return
		}

		c.SetCookie("jwt_token", tokenString, 3600*24, "/", "localhost", false, true)

		c.JSON(http.StatusOK, gin.H{
			"message": "Login successful",
			"token":   tokenString,
			// "user":    user,
		})
		return
	}

	// 3. Create new user
	userUUID := uuid.New()

	newUser := models.User{
		BaseModel: models.BaseModel{
			Visibility: true,
			UserId:     userUUID,
		},
		GOOGLE_CLIENT_ID:    receivedJson["id"].(*string),
		Email:          email,
		Name:           receivedJson["name"].(string),
		ImageURL:       receivedJson["photo_url"].(string),
		IsGoogleSignIn: true,
		Role:           "User",
		Status:         "active",
		Address:        "",
		PhoneNumber:    "",
	}

	if err := config.DB.Create(&newUser).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to create user", "details": err.Error()})
		return
	}

	// 4. Generate JWT for new user
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"userId": newUser.UserId.String(),
		"exp":    time.Now().Add(time.Hour * 72).Unix(),
	})

	tokenString, err := token.SignedString(jwtSecret)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate token"})
		return
	}

	c.SetCookie("jwt_token", tokenString, 3600*24, "/", "localhost", false, true)

	c.JSON(http.StatusCreated, gin.H{
		"message": "User created and signed in successfully",
		"token":   tokenString,
		// "user":    newUser,
	})
}