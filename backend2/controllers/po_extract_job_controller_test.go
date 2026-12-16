package controllers

import (
	"bytes"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
)

func autoExtractJobRouter(userID uint) *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(func(c *gin.Context) {
		c.Set(authz.ClaimsContextKey, &authn.Claims{UserID: userID})
	})
	r.POST("/orderbook/auto-extract/jobs", StartAutoExtractJob)
	r.GET("/orderbook/auto-extract/jobs/:id", GetAutoExtractJob)
	return r
}

func autoExtractUpload(t *testing.T, fileName, content string) *http.Request {
	t.Helper()
	var body bytes.Buffer
	w := multipart.NewWriter(&body)
	part, err := w.CreateFormFile("myFile", fileName)
	if err != nil {
		t.Fatal(err)
	}
	part.Write([]byte(content))
	w.Close()
	req := httptest.NewRequest(http.MethodPost, "/orderbook/auto-extract/jobs", &body)
	req.Header.Set("Content-Type", w.FormDataContentType())
	return req
}

func TestAutoExtractJobRunsInBackgroundAndReportsFailure(t *testing.T) {
	// No key: the extraction fails fast with auto_extract_unavailable, which
	// exercises the whole start -> poll -> finished path without Gemini.
	t.Setenv("GEMINI_API_KEY", "")
	r := autoExtractJobRouter(7)

	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, autoExtractUpload(t, "po.csv", "PO,Size,Qty\nKE1,S,10\n"))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("start: status %d, body %s", rec.Code, rec.Body)
	}
	var started struct {
		JobID string `json:"jobId"`
	}
	json.Unmarshal(rec.Body.Bytes(), &started)
	if started.JobID == "" {
		t.Fatalf("start: no jobId in %s", rec.Body)
	}

	var view struct {
		Status string `json:"status"`
		Error  *struct {
			Code string `json:"code"`
		} `json:"error"`
	}
	deadline := time.Now().Add(5 * time.Second)
	for {
		rec = httptest.NewRecorder()
		r.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/orderbook/auto-extract/jobs/"+started.JobID, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("poll: status %d, body %s", rec.Code, rec.Body)
		}
		json.Unmarshal(rec.Body.Bytes(), &view)
		if view.Status != "running" || time.Now().After(deadline) {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if view.Status != "failed" || view.Error == nil || view.Error.Code != "auto_extract_unavailable" {
		t.Fatalf("poll: got %+v", view)
	}

	// Another user can't read the job.
	rec = httptest.NewRecorder()
	autoExtractJobRouter(8).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/orderbook/auto-extract/jobs/"+started.JobID, nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("other user: status %d", rec.Code)
	}
}

func TestAutoExtractJobRejectsBadFileUpFront(t *testing.T) {
	rec := httptest.NewRecorder()
	autoExtractJobRouter(7).ServeHTTP(rec, autoExtractUpload(t, "po.exe", "x"))
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("status %d, body %s", rec.Code, rec.Body)
	}
}
