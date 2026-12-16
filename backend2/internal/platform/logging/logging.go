// Package logging sets up backend2's structured logger. backend2's old
// middleware/auth.go and RequestLogger left debug fmt.Printf lines logging
// userId/id/role/name and every request line to stdout unstructured; this
// uses log/slog everywhere instead, and never logs tokens, passwords, or
// other credentials.
package logging

import (
	"log/slog"
	"os"
)

// New builds a slog.Logger writing JSON to stdout at the given level
// ("debug", "info", "warn", "error" — unrecognized values fall back to
// "info"). JSON output regardless of environment: local dev can still read
// it fine, and it's what every log aggregator expects in production.
func New(level string) *slog.Logger {
	var lvl slog.Level
	switch level {
	case "debug":
		lvl = slog.LevelDebug
	case "warn":
		lvl = slog.LevelWarn
	case "error":
		lvl = slog.LevelError
	default:
		lvl = slog.LevelInfo
	}

	handler := slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: lvl})
	return slog.New(handler)
}
