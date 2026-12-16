package middleware

import (
	"fmt"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
)

func VersionMiddleware(currentVersion string) gin.HandlerFunc {
    return func(c *gin.Context) {
        path := c.Request.URL.Path

        // Extract version from path (expects /api/vX.X/...)
        parts := strings.Split(strings.TrimPrefix(path, "/"), "/")

        // parts[0] = "api", parts[1] = version segment
        if len(parts) < 2 || !strings.HasPrefix(parts[1], "v") {
            c.AbortWithStatusJSON(http.StatusBadRequest, gin.H{
                "error":   "missing_version",
                "message": "API version is missing from the URL.",
                "current": currentVersion,
            })
            return
        }

        requestedVersion := parts[1]
        if requestedVersion != currentVersion {
            c.AbortWithStatusJSON(http.StatusGone, gin.H{
                "error":   "version_mismatch",
                "message": fmt.Sprintf("Version mismatch detected. You requested '%s' but current version is '%s'. Please refresh the page.", requestedVersion, currentVersion),
                "current": currentVersion,
            })
            return
        }

        c.Next()
    }
}