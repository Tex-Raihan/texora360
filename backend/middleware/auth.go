package middleware

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
)

var jwtSecret = []byte(os.Getenv("JWT_SECRET"))

func AuthMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		//CRITICAL: Allow OPTIONS requests to pass through without auth
		if c.Request.Method == "OPTIONS" {
			c.Next()
			return
		}

		var tokenStr string

		// Use Authorization header first
		authHeader := c.GetHeader("Authorization")
		if authHeader != "" && strings.HasPrefix(authHeader, "Bearer ") {
			tokenStr = strings.TrimPrefix(authHeader, "Bearer ")
		} else {
			// fallback: cookie
			cookie, err := c.Cookie("jwt_token")
			if err != nil {
				c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
					"error": "Missing authentication cookie",
				})
				return
			}
			tokenStr = cookie
		}

		token, err := jwt.Parse(tokenStr, func(token *jwt.Token) (interface{}, error) {
			if _, ok := token.Method.(*jwt.SigningMethodHMAC); !ok {
				return nil, fmt.Errorf("unexpected signing method")
			}
			return jwtSecret, nil
		})

		if err != nil || !token.Valid {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"error": "Invalid or expired token",
			})
			return
		}

		claims, ok := token.Claims.(jwt.MapClaims)
		if !ok {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"error": "Invalid token claims",
			})
			return
		}

		// Extract userId as string (no UUID parsing)
		userUUIDStr, ok := claims["userId"].(string)
		if !ok {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"error": "Invalid user UUID in token",
			})
			return
		}

		// Fetch user by UUID string to get numeric ID
		var user models.User
		if err := config.DB.Where("user_id = ?", userUUIDStr).First(&user).Error; err != nil {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"error": "User not found",
			})
			return
		}

		// Extract role
		role, ok := claims["role"].(string)
		if !ok {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"error": "Invalid role in token",
			})
			return
		}

		// Debug logging
		fmt.Printf("DEBUG: userId=%s, id=%d, role=%s, name=%s\n", userUUIDStr, user.ID, role, user.Name)

		// Store userId as string, id as uint
		c.Set("userId", userUUIDStr) // string
		c.Set("id", user.ID)         // uint
		c.Set("role", role)
		c.Set("userName", user.Name)

		c.Next()
	}
}

func RequestLogger() gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		c.Next()
		fmt.Printf("Request: %s %s | Status: %d | Duration: %v\n",
			c.Request.Method, c.Request.URL.Path, c.Writer.Status(), time.Since(start))
	}
}
