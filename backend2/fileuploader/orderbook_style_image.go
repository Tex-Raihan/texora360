package fileuploader

// UploadOrderBookStyleImage backs OrderBook.StyleImages/
// StyleImageThumbnails (models/orderbook.go) — the New Order form's style
// image upload slot, capped at 2 images per order. This endpoint uploads
// exactly one image per call; the frontend calls it up to twice and then
// PATCHes both resulting URL arrays onto the OrderBook row in one request
// (OrderBook.Validate rejects more than 2 entries either way, so the cap is
// enforced server-side too, not just by the form).
//
// Unlike the generic UploadFileToFirebase (fileuploader.go), every image
// here is converted to WebP before upload — both the full image and its
// thumbnail — via ConvertImageToWebP/CreateWebPThumbnail (webp.go).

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

const orderBookStyleImageThumbSize = 200

// orderBookImageMaxSize mirrors maxFileSize (fileuploader.go) — style
// images go through the same 10MB cap as every other upload.
const orderBookImageMaxSize = maxFileSize

func UploadOrderBookStyleImage(c *gin.Context) {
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

	if header.Size > orderBookImageMaxSize {
		httpx.Fail(c, http.StatusBadRequest, "file_too_large", "file size exceeds the maximum allowed size")
		return
	}

	ext := strings.ToLower(filepath.Ext(header.Filename))
	if !isImageExtension(ext) {
		httpx.Fail(c, http.StatusBadRequest, "file_type_not_allowed", "style image must be a jpg, jpeg, png, or jfif file")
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

	thumbnailBytes, err := CreateWebPThumbnail(fileBytes, orderBookStyleImageThumbSize, orderBookStyleImageThumbSize)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "thumbnail_failed", "failed to create style image thumbnail")
		return
	}

	baseName := generateAlphanumericFilename(header.Filename)
	// Strip whatever extension generateAlphanumericFilename kept — both
	// outputs are always .webp regardless of the source format.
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
		"uploads/orderbook/"+newFilename+".webp",
		"image/webp", webpBytes,
	)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "upload_failed", "failed to upload style image")
		return
	}

	thumbnailURL, err := uploadBytesToFirebase(
		ctxFb, bucket,
		"uploads/orderbook/thumbnails/"+newFilename+".webp",
		"image/webp", thumbnailBytes,
	)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "thumbnail_upload_failed", "failed to upload style image thumbnail")
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"url":          imageURL,
		"thumbnailUrl": thumbnailURL,
	})
}
