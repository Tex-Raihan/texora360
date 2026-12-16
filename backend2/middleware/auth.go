package middleware

import (
	"os"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/logging"
)

// requestLog is the structured logger RequestLogger writes to. Reads
// LOG_LEVEL once at package init (empty/unrecognized falls back to "info" —
// see logging.New).
var requestLog = logging.New(os.Getenv("LOG_LEVEL"))

// RequestLogger replaces the old fmt.Printf-based request line (and the old
// AuthMiddleware's stray `fmt.Printf("DEBUG: userId=%s, id=%d, role=%s,
// name=%s\n", ...)`, logging a user's identity on every authenticated
// request) with structured slog JSON — no user identity, tokens, or
// passwords are ever logged.
//
// The old AuthMiddleware() itself is gone from this file entirely: it was
// never actually wired into any route (routes/routes.go's protected group
// was written but commented out — see that file), and is superseded by
// internal/platform/authz.AuthMiddleware, which reads claims straight from
// the token instead of doing a DB lookup by UUID on every request.
func RequestLogger() gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		c.Next()
		requestLog.Info("request",
			"method", c.Request.Method,
			"path", c.Request.URL.Path,
			"status", c.Writer.Status(),
			"duration", time.Since(start).String(),
		)
	}
}
