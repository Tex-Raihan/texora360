package fileuploader

// UploadItemImage backs Item.ItemImage (models/item.go) — the item picture
// slot on a cost sheet line. One image per call: the frontend uploads here,
// then PATCHes the returned URL onto the item row.
//
// Like UploadOrderBookStyleImage (orderbook_style_image.go), the image is
// converted to WebP server-side via ConvertImageToWebP (webp.go), so
// Item.ItemImage always points at a .webp regardless of what was picked.
// Unlike the style-image endpoint there is no thumbnail here — the item
// table shows this one image directly.

import (
	"context"
	"io"
	"net/http"
	"path/filepath"
	"strings"

	"backend2/firebase"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

// itemImageMaxSize mirrors maxFileSize (fileuploader.go) — item images go
// through the same 10MB cap as every other upload.
const itemImageMaxSize = maxFileSize

func UploadItemImage(c *gin.Context) {
	if _, ok := authz.ClaimsFromContext(c); !ok {
		httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
		return
	}

	file, header, err := c.Request.FormFile("myFile")
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "missing_file", "error retrieving the file")
		return
	}
	defer file.Close()

	if header.Size > itemImageMaxSize {
		httpx.Fail(c, http.StatusBadRequest, "file_too_large", "file size exceeds the maximum allowed size")
		return
	}

	ext := strings.ToLower(filepath.Ext(header.Filename))
	if !isImageExtension(ext) {
		httpx.Fail(c, http.StatusBadRequest, "file_type_not_allowed", "item image must be a jpg, jpeg, png, or jfif file")
		return
	}

	fileBytes, err := io.ReadAll(file)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "read_failed", "failed to read uploaded file")
		return
	}

	webpBytes, err := ConvertImageToWebP(fileBytes)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "webp_conversion_failed", "failed to convert image to webp")
		return
	}

	baseName := generateAlphanumericFilename(header.Filename)
	// Strip whatever extension generateAlphanumericFilename kept — the
	// stored object is always .webp regardless of the source format.
	baseName = strings.TrimSuffix(baseName, filepath.Ext(baseName))
	newFilename := uuid.New().String() + "_" + baseName

	ctxFb := context.Background()
	storageClient, err := firebase.App.Storage(ctxFb)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "storage_client_failed", "failed to get firebase storage client")
		return
	}
	bucket, err := storageClient.DefaultBucket()
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "bucket_failed", "failed to get default bucket")
		return
	}

	imageURL, err := uploadBytesToFirebase(
		ctxFb, bucket,
		"uploads/items/"+newFilename+".webp",
		"image/webp", webpBytes,
	)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "upload_failed", "failed to upload item image")
		return
	}

	c.JSON(http.StatusOK, gin.H{"url": imageURL})
}
