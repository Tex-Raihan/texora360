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

	"crud-api/config"
	"crud-api/firebase"
	models "crud-api/model"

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
	".PNG":  true,
	".Pdf":  true,
}

func UploadFileToFirebase(ctx *gin.Context) {
	fmt.Println("File Upload Endpoint Hit")

	file, header, err := ctx.Request.FormFile("myFile")
	if err != nil {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "Error retrieving the file"})
		return
	}
	defer file.Close()

	if header.Size > maxFileSize {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "File size exceeds the maximum allowed size"})
		return
	}

	ext := strings.ToLower(filepath.Ext(header.Filename))
	if !allowedFileTypes[ext] {
		ctx.JSON(http.StatusBadRequest, gin.H{"error": "File type not allowed"})
		return
	}

	idValue, exists := ctx.Get("id")
	if !exists {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User DB ID not found"})
		return
	}

	userIDUint, ok := idValue.(uint)
	if !ok {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid DB ID format"})
		return
	}

	userUUIDValue, exists := ctx.Get("userId")
	if !exists {
		ctx.JSON(http.StatusUnauthorized, gin.H{"error": "User UUID not found"})
		return
	}

	userUUIDStr, ok := userUUIDValue.(string)
	if !ok {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Invalid user UUID format"})
		return
	}

	userUUID, err := uuid.Parse(userUUIDStr)
	if err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to parse user UUID"})
		return
	}

	originalName := generateAlphanumericFilename(header.Filename)
	newFilename := fmt.Sprintf("%d_%s_%s", userIDUint, uuid.New().String(), originalName)

	fileBytes, err := io.ReadAll(file)
	if err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to read uploaded file"})
		return
	}

	ctxFb := context.Background()
	storageClient, err := firebase.App.Storage(ctxFb)
	if err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to get Firebase storage client"})
		return
	}

	bucket, err := storageClient.DefaultBucket()
	if err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to get default bucket"})
		return
	}

	originalObjectPath := "uploads/" + newFilename
	downloadURL, err := uploadBytesToFirebase(ctxFb, bucket, originalObjectPath, header.Header.Get("Content-Type"), fileBytes)
	if err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to upload original file to Firebase"})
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
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to create 80x80 image"})
			return
		}

		thumbnailURL, err = uploadBytesToFirebase(ctxFb, bucket, thumbnailObjectPath, thumbnailContentType, thumbnailBytes)
		if err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to upload 80x80 image to Firebase"})
			return
		}

		itemThumbnailName = "10x10_" + newFilename
		itemThumbnailObjectPath := "uploads/10x10/" + itemThumbnailName

		itemThumbnailBytes, itemThumbnailContentType, err := createResizedImage(fileBytes, ext, 10, 10)
		if err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to create 10x10 image"})
			return
		}

		itemThumbnailURL, err = uploadBytesToFirebase(ctxFb, bucket, itemThumbnailObjectPath, itemThumbnailContentType, itemThumbnailBytes)
		if err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to upload 10x10 image to Firebase"})
			return
		}
	}

	uploadRecord := models.Uploader{
		BaseModel: models.BaseModel{
			UserId: userUUID,
		},
		FilePath:          downloadURL,
		FileName:          newFilename,
		ThumbnailPath:     thumbnailURL,
		ThumbnailName:     thumbnailName,
		ItemThumbnailPath: itemThumbnailURL,
		ItemThumbnailName: itemThumbnailName,
	}

	if err := config.DB.Create(&uploadRecord).Error; err != nil {
		ctx.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to save upload record"})
		return
	}

	ctx.JSON(http.StatusOK, gin.H{
		"message":            "File uploaded successfully",
		"filename":           newFilename,
		"url":                downloadURL,
		"original_url":       downloadURL,
		"thumbnail_url":      thumbnailURL,
		"item_thumbnail_url": itemThumbnailURL,
		"upload":             uploadRecord,
	})
}

func GetUploadsByUser(c *gin.Context) {
	userId := c.MustGet("userId").(string)

	var uploads []models.Uploader
	if err := config.DB.Where("user_id = ?", userId).Find(&uploads).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Could not fetch uploads"})
		return
	}

	c.JSON(http.StatusOK, uploads)
}

func generateAlphanumericFilename(filename string) string {
	ext := filepath.Ext(filename)
	name := filename[:len(filename)-len(ext)]

	reg, err := regexp.Compile("[^a-zA-Z0-9]+")
	if err != nil {
		fmt.Println("Error compiling regular expression:", err)
		return ""
	}

	alphanumericName := reg.ReplaceAllString(name, "")
	return alphanumericName + ext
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
