package fileuploader

import (
	"fmt"
	"io"
	"net/http"
	"net/url"
	"path"
	"strings"
	"time"

	"backend2/firebase"
	"backend2/internal/platform/httpx"

	"github.com/gin-gonic/gin"
)

const maxDownloadSize = 50 << 20 // 50 MB

var downloadClient = &http.Client{Timeout: 60 * time.Second}

// DownloadFile handles GET /files/download?url=<hosted file URL> — streams
// one of our own Firebase Storage files back with Content-Disposition:
// attachment. Firebase download URLs send no CORS headers, so a web client
// can't fetch them itself, and a cross-origin <a download> just opens the
// file instead of saving it; going through here makes it a real download.
//
// Only URLs pointing at this app's own bucket are accepted, so this can't
// be used to fetch arbitrary hosts.
func DownloadFile(c *gin.Context) { streamOwnFile(c, "attachment") }

// ViewFile handles GET /files/view?url=<hosted file URL> — the same stream
// with Content-Disposition: inline and no caching, for the app's in-page
// attachment viewer (Order Book PO sheet / sales contract): the app renders
// the bytes itself (PDF pages, Excel grid, image, text) and offers no
// download action. Same own-bucket restriction as DownloadFile.
func ViewFile(c *gin.Context) { streamOwnFile(c, "inline") }

func streamOwnFile(c *gin.Context, disposition string) {
	raw := c.Query("url")
	target, ok := ownStorageURL(raw)
	if !ok {
		httpx.Fail(c, http.StatusBadRequest, "invalid_url", "url must be a file hosted by this app")
		return
	}

	req, err := http.NewRequestWithContext(c.Request.Context(), http.MethodGet, target.String(), nil)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_url", "invalid url")
		return
	}
	resp, err := downloadClient.Do(req)
	if err != nil {
		httpx.Fail(c, http.StatusBadGateway, "download_failed", "could not fetch file")
		return
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		httpx.Fail(c, http.StatusBadGateway, "download_failed", fmt.Sprintf("storage returned %d", resp.StatusCode))
		return
	}
	if resp.ContentLength > maxDownloadSize {
		httpx.Fail(c, http.StatusRequestEntityTooLarge, "file_too_large", "file is too large to download")
		return
	}

	contentType := resp.Header.Get("Content-Type")
	if contentType == "" {
		contentType = "application/octet-stream"
	}
	c.Header("Content-Type", contentType)
	c.Header("Content-Disposition", fmt.Sprintf("%s; filename=%q", disposition, storageFileName(target)))
	if disposition == "inline" {
		c.Header("Cache-Control", "no-store")
	}
	if resp.ContentLength > 0 {
		c.Header("Content-Length", fmt.Sprint(resp.ContentLength))
	}
	c.Status(http.StatusOK)
	_, _ = io.Copy(c.Writer, io.LimitReader(resp.Body, maxDownloadSize))
}

// ownStorageURL parses raw and reports whether it is a Firebase Storage
// download URL for this app's bucket (the form uploadBytesToFirebase builds).
// IsOwnFileURL reports whether raw is a file this app hosts — what a client
// may store as an attachment link.
func IsOwnFileURL(raw string) bool {
	_, ok := ownStorageURL(raw)
	return ok
}

func ownStorageURL(raw string) (*url.URL, bool) {
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "https" || u.Host != "firebasestorage.googleapis.com" || u.User != nil {
		return nil, false
	}
	bucket := firebase.StorageBucketName
	if bucket == "" || !strings.HasPrefix(u.EscapedPath(), "/v0/b/"+bucket+"/o/") {
		return nil, false
	}
	return u, true
}

// storageFileName is the object's own file name, without its folders.
func storageFileName(u *url.URL) string {
	name := path.Base(u.Path)
	if name == "" || name == "." || name == "/" {
		return "download"
	}
	return name
}
