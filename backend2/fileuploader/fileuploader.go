// Package fileuploader gives backend2 a generic file-upload endpoint to
// Firebase Storage, ported from backend/fileuploader/fileuploader.go. It's
// the missing piece behind buyer document uploads: Buyer.Documents
// (models/buyer.go) only ever stored plain URL strings for its six fixed
// slots (Agreement/Buyer Manual/Testing Manual/Packaging Manual/Compliance
// Manual/Quality Manual) with no endpoint to actually produce one — the
// frontend uploads the file here first, then PATCHes the returned URL onto
// the relevant Buyer.Documents.* field via PATCH /buyers/:id.
package fileuploader

import (
	"bytes"
	"context"
	"fmt"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"io"
	"net/http"
	"path/filepath"
	"regexp"
	"strings"

	"backend2/config"
	"backend2/firebase"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"cloud.google.com/go/storage"
	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

const maxFileSize = 10 << 20 // 10 MB

var allowedFileTypes = map[string]bool{
	".jpg":  true,
	".jpeg": true,
	".png":  true,
	".jfif": true,
	".pdf":  true,
	".txt":  true,
	".xlsx": true,
	".xlsm": true,
	".doc":  true,
	".docx": true,
	".webp": true, 
	".gif": true, 
	".csv": true, 
	".zip": true,
}

// UploadFileToFirebase handles multipart form field "myFile", uploads the
// original bytes (plus 80x80/10x10 thumbnails for images) to Firebase
// Storage, and persists a models.Uploader row so the caller has a
// permanent record of who uploaded what. Returns the hosted URL the
// frontend then saves onto whatever record it belongs to (e.g. one of
// Buyer.Documents' six URL fields).
func UploadFileToFirebase(c *gin.Context) {
	claims, ok := authz.ClaimsFromContext(c)
	if !ok {
		httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
		return
	}

	file, header, err := c.Request.FormFile("myFile")
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "missing_file", "error retrieving the file")
		return
	}
	defer file.Close()

	if header.Size > maxFileSize {
		httpx.Fail(c, http.StatusBadRequest, "file_too_large", "file size exceeds the maximum allowed size")
		return
	}

	ext := strings.ToLower(filepath.Ext(header.Filename))
	if !allowedFileTypes[ext] {
		httpx.Fail(c, http.StatusBadRequest, "file_type_not_allowed", "file type not allowed")
		return
	}

	originalName := generateAlphanumericFilename(header.Filename)
	newFilename := fmt.Sprintf("%d_%s_%s", claims.UserID, uuid.New().String(), originalName)

	fileBytes, err := io.ReadAll(file)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "read_failed", "failed to read uploaded file")
		return
	}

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

	originalObjectPath := "uploads/" + newFilename
	downloadURL, err := uploadBytesToFirebase(ctxFb, bucket, originalObjectPath, header.Header.Get("Content-Type"), fileBytes)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "upload_failed", "failed to upload original file to firebase")
		return
	}

	thumbnailURL := ""
	thumbnailName := ""
	itemThumbnailURL := ""
	itemThumbnailName := ""
	if isImageExtension(ext) {
		thumbnailName = "80x80_" + newFilename
		thumbnailObjectPath := "uploads/80x80/" + thumbnailName

		thumbnailBytes, thumbnailContentType, err := createResizedImage(fileBytes, ext, 80, 80)
		if err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "thumbnail_failed", "failed to create 80x80 image")
			return
		}

		thumbnailURL, err = uploadBytesToFirebase(ctxFb, bucket, thumbnailObjectPath, thumbnailContentType, thumbnailBytes)
		if err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "thumbnail_upload_failed", "failed to upload 80x80 image to firebase")
			return
		}

		itemThumbnailName = "10x10_" + newFilename
		itemThumbnailObjectPath := "uploads/10x10/" + itemThumbnailName

		itemThumbnailBytes, itemThumbnailContentType, err := createResizedImage(fileBytes, ext, 10, 10)
		if err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "thumbnail_failed", "failed to create 10x10 image")
			return
		}

		itemThumbnailURL, err = uploadBytesToFirebase(ctxFb, bucket, itemThumbnailObjectPath, itemThumbnailContentType, itemThumbnailBytes)
		if err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "thumbnail_upload_failed", "failed to upload 10x10 image to firebase")
			return
		}
	}

	uploadRecord := models.Uploader{
		BaseModel: models.BaseModel{
			OUId:          claims.UserID,
			OUName:        claims.Name,
			OUGid:         claims.GroupID,
			CreatedByName: claims.Name,
			CreatedByRole: claims.Role,
		},
		FilePath:          downloadURL,
		FileName:          newFilename,
		ThumbnailPath:     thumbnailURL,
		ThumbnailName:     thumbnailName,
		ItemThumbnailPath: itemThumbnailURL,
		ItemThumbnailName: itemThumbnailName,
	}

	if err := config.DB.Create(&uploadRecord).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "save_failed", "failed to save upload record")
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message":            "file uploaded successfully",
		"filename":           newFilename,
		"url":                downloadURL,
		"original_url":       downloadURL,
		"thumbnail_url":      thumbnailURL,
		"item_thumbnail_url": itemThumbnailURL,
		"upload":             uploadRecord,
	})
}

// GetUploadsByUser lists every upload the caller has made — the same list
// the frontend could re-hydrate a Document Management tab from without a
// fresh upload.
func GetUploadsByUser(c *gin.Context) {
	claims, ok := authz.ClaimsFromContext(c)
	if !ok {
		httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
		return
	}

	var uploads []models.Uploader
	if err := config.DB.Where("ou_id = ?", claims.UserID).Find(&uploads).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "fetch_failed", "could not fetch uploads")
		return
	}

	c.JSON(http.StatusOK, uploads)
}

func generateAlphanumericFilename(filename string) string {
	ext := filepath.Ext(filename)
	name := filename[:len(filename)-len(ext)]

	reg := regexp.MustCompile(`[^a-zA-Z0-9]+`)
	return reg.ReplaceAllString(name, "") + ext
}

func uploadBytesToFirebase(ctx context.Context, bucket *storage.BucketHandle, objectPath, contentType string, payload []byte) (string, error) {
	token := uuid.New().String()

	wc := bucket.Object(objectPath).NewWriter(ctx)
	wc.ObjectAttrs.Metadata = map[string]string{
		"firebaseStorageDownloadTokens": token,
	}
	if contentType != "" {
		wc.ContentType = contentType
	}

	if _, err := io.Copy(wc, bytes.NewReader(payload)); err != nil {
		_ = wc.Close()
		return "", err
	}
	if err := wc.Close(); err != nil {
		return "", err
	}

	_ = bucket.Object(objectPath).ACL().Set(ctx, storage.AllUsers, storage.RoleReader)

	encodedObjectPath := strings.ReplaceAll(objectPath, "/", "%2F")
	return fmt.Sprintf(
		"https://firebasestorage.googleapis.com/v0/b/%s/o/%s?alt=media&token=%s",
		firebase.StorageBucketName,
		encodedObjectPath,
		token,
	), nil
}

func isImageExtension(ext string) bool {
	switch strings.ToLower(ext) {
	case ".jpg", ".jpeg", ".png", ".jfif":
		return true
	default:
		return false
	}
}

func createResizedImage(fileBytes []byte, ext string, width, height int) ([]byte, string, error) {
	srcImage, _, err := image.Decode(bytes.NewReader(fileBytes))
	if err != nil {
		return nil, "", err
	}

	resized := resizeImageNearest(srcImage, width, height)
	var output bytes.Buffer

	if strings.ToLower(ext) == ".png" {
		if err := png.Encode(&output, resized); err != nil {
			return nil, "", err
		}
		return output.Bytes(), "image/png", nil
	}

	if err := jpeg.Encode(&output, resized, &jpeg.Options{Quality: 85}); err != nil {
		return nil, "", err
	}
	return output.Bytes(), "image/jpeg", nil
}

func resizeImageNearest(src image.Image, width, height int) *image.RGBA {
	dst := image.NewRGBA(image.Rect(0, 0, width, height))
	srcBounds := src.Bounds()
	srcWidth := srcBounds.Dx()
	srcHeight := srcBounds.Dy()

	if srcWidth == 0 || srcHeight == 0 {
		return dst
	}

	for y := 0; y < height; y++ {
		srcY := srcBounds.Min.Y + (y * srcHeight / height)
		for x := 0; x < width; x++ {
			srcX := srcBounds.Min.X + (x * srcWidth / width)
			dst.Set(x, y, color.RGBAModel.Convert(src.At(srcX, srcY)))
		}
	}

	return dst
}
