package main

import (
	"backend2/config"
	"backend2/controllers"
	"backend2/firebase"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/otp"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/middleware"
	"backend2/routes"
	"context"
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

// initOTP turns on the email one-time-code sign-in (/auth/request-otp,
// /auth/verify-otp). It is opt-in: with OTP_HMAC_SECRET unset the two
// endpoints answer 503. A secret that is set but unusable stops the server —
// silently running with a weak key is worse than not starting.
func initOTP(jwtSecret string) {
	secret := os.Getenv("OTP_HMAC_SECRET")
	if secret == "" {
		log.Println("OTP_HMAC_SECRET is not set: email code sign-in is disabled")
		return
	}
	if secret == jwtSecret {
		log.Fatal("OTP_HMAC_SECRET must differ from JWT_SECRET")
	}
	svc, err := otp.New(config.DB, otp.Config{Secret: []byte(secret)})
	if err != nil {
		log.Fatalf("OTP_HMAC_SECRET is unusable: %v", err)
	}
	controllers.InitOTP(svc, otp.DefaultResendCooldown)
}

func main() {
	config.ConnectDB()
	firebase.InitFirebase()

	// One TokenIssuer, one place that reads JWT_SECRET — see
	// controllers.InitAuth's doc comment for what this replaces.
	jwtSecret := os.Getenv("JWT_SECRET")
	if jwtSecret == "" {
		log.Fatal("JWT_SECRET environment variable is required")
	}
	controllers.InitAuth(authn.NewTokenIssuer(jwtSecret, controllers.AccessTokenTTL))
	initOTP(jwtSecret)

	// Role/Permission/Group/Assignment (requirement #4) — see
	// internal/rbac. Loaded once at boot; RolePermissionRepo.Grant/Revoke
	// callers must call rbac.Cache.Reload afterward (Phase 5's rbac admin
	// endpoints do this).
	if err := rbac.InitCache(context.Background(), config.DB); err != nil {
		log.Fatalf("failed to load RBAC permission cache: %v", err)
	}

	router := gin.Default()

	// gin trusts every proxy by default, which lets a client choose its own
	// c.ClientIP() with an X-Forwarded-For header and so sidestep per-IP rate
	// limits. Behind a reverse proxy, list its address(es) here; unset keeps
	// gin's existing behaviour.
	if proxies := strings.TrimSpace(os.Getenv("TRUSTED_PROXIES")); proxies != "" {
		list := []string{}
		for _, p := range strings.Split(proxies, ",") {
			if p = strings.TrimSpace(p); p != "" {
				list = append(list, p)
			}
		}
		if err := router.SetTrustedProxies(list); err != nil {
			log.Fatalf("invalid TRUSTED_PROXIES: %v", err)
		}
	}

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
		AllowHeaders:     []string{"Origin", "Content-Type", "Accept", "Authorization", "Cache-Control", "X-Requested-With", "X-Idempotency-Key", "If-Match"},
		ExposeHeaders:    []string{"Content-Length", "Content-Type", "X-Merged-From", "X-Record-Version"},
		AllowCredentials: true,
		AllowWildcard:    true,
		MaxAge:           12 * time.Hour,
	}
	router.Use(cors.New(corsConfig))
	router.Use(middleware.RequestLogger())

	controllers.InitSSE(sse.NewHub())
	// Scheduled bidding events go live, and live ones close, on their
	// dates: checked every minute.
	go func() {
		ticker := time.NewTicker(time.Minute)
		defer ticker.Stop()
		for range ticker.C {
			if err := controllers.AdvanceBidding(); err != nil {
				log.Printf("bidding advance failed: %v", err)
			}
		}
	}()
	routes.RegisterRoutes(router, config.DB)
	router.Run(":" + os.Getenv("API_PORT"))

}
