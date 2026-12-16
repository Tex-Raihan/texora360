// Package httpx defines the one JSON error/response shape every backend2
// handler should use going forward. backend2's controllers previously each
// picked their own ad-hoc shape (gin.H{"error": ...}, gin.H{"errors": [...]}
// for validation failures, raw models with no envelope for others) —
// callers had to special-case every endpoint. This gives them exactly one.
// Ported from backend3's internal/platform/httpx, unchanged.
package httpx

import "github.com/gin-gonic/gin"

// ErrorBody is the JSON body of every non-2xx response.
type ErrorBody struct {
	Error struct {
		Code    string `json:"code"`
		Message string `json:"message"`
	} `json:"error"`
	// Details carries structured, code-specific data (e.g. the conflicting
	// fields and latest record of a version_conflict). Omitted when empty.
	Details any `json:"details,omitempty"`
}

// Fail writes a JSON error response with the given status, a short stable
// machine-readable code (e.g. "invalid_credentials", "not_found"), and a
// human-readable message. It does not call c.Abort() itself — callers that
// need to stop the middleware chain should follow with return/c.Abort() as
// appropriate for gin's control flow.
func Fail(c *gin.Context, status int, code string, message string) {
	body := ErrorBody{}
	body.Error.Code = code
	body.Error.Message = message
	c.JSON(status, body)
}

// FailWithDetails is Fail plus a structured details payload.
func FailWithDetails(c *gin.Context, status int, code, message string, details any) {
	body := ErrorBody{Details: details}
	body.Error.Code = code
	body.Error.Message = message
	c.JSON(status, body)
}

// OK writes a 200 JSON response with the given payload.
func OK(c *gin.Context, payload any) {
	c.JSON(200, payload)
}

// Created writes a 201 JSON response with the given payload.
func Created(c *gin.Context, payload any) {
	c.JSON(201, payload)
}
