package main

import (
	"crud-api/config"
	"crud-api/controllers"
	"crud-api/firebase"
	"crud-api/middleware"
	models "crud-api/model"
	"crud-api/routes"
	"os"
	"strings"
	"time"

	"log"

	"github.com/gin-contrib/cors"
	"github.com/gin-gonic/gin"
	"github.com/joho/godotenv"
)

func init() {
	err := godotenv.Load()
	if err != nil {
		log.Fatal("Error loading .env file")
	}

	// Force the app's local timezone to Asia/Dhaka so time.Now() (and GORM's
	// auto CreatedAt/UpdatedAt) always store Bangladesh time (+06), regardless
	// of the host/container timezone.
	if loc, err := time.LoadLocation("Asia/Dhaka"); err == nil {
		time.Local = loc
	} else {
		log.Printf("⚠️ Could not load Asia/Dhaka timezone: %v", err)
	}
}

func main() {
	config.ConnectDB()
	controllers.InitDashboardService()
	firebase.InitFirebase()
	config.DB.AutoMigrate(&models.Uploader{}, &models.PIData{})
	router := gin.Default()

	// Local development origins are allowed by default. Production/staging
	// frontends can be added as an exact comma-separated allowlist.
	allowedOrigins := []string{"http://localhost:*", "http://127.0.0.1:*"}
	for _, origin := range strings.Split(os.Getenv("CORS_ALLOWED_ORIGINS"), ",") {
		if origin = strings.TrimSpace(origin); origin != "" {
			allowedOrigins = append(allowedOrigins, origin)
		}
	}

	corsConfig := cors.Config{
		AllowOrigins:     allowedOrigins,
		AllowMethods:     []string{"GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS"},
		AllowHeaders:     []string{"Origin", "Content-Type", "Accept", "Authorization", "Cache-Control", "X-Requested-With", "X-Idempotency-Key"},
		ExposeHeaders:    []string{"Content-Length", "Content-Type"},
		AllowCredentials: true,
		AllowWildcard:    true,
		MaxAge:           12 * time.Hour,
	}
	router.Use(cors.New(corsConfig))
	router.Use(middleware.RequestLogger())
	routes.RegisterRoutes(router, config.DB)
	router.Run(":" + os.Getenv("API_PORT"))

}
