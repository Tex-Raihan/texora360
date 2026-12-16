package controllers

import (
	"errors"
	"net/http"
	"net/url"
	"path"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// fabric_review_document_controller.go is the Fabric Review Details page's
// "Supporting documents" card (models.FabricReviewDocument): the CAD user
// adds rows with the + button, types each one's document type/name and
// uploads its file; the upload date and uploader are stamped by the server.
// The rows are saved as they are edited and become read-only once the page's
// Submit (POST /fabric-reviews/:id/submit) has been pressed.
//
//	GET    /fabric-reviews/:id/documents          {items, editable}
//	POST   /fabric-reviews/:id/documents          {documentName?, fileUrl?, fileName?, fileSize?} — add a row
//	PATCH  /fabric-reviews/:id/documents/:docId   same fields, each optional — rename / attach / replace / clear the file
//	DELETE /fabric-reviews/:id/documents/:docId   remove a row
//
// The file is uploaded first through POST /upload/firebase (field
// "myFile"); its "url" is sent here as fileUrl, with the original file name
// and size the card shows. fileUrl "" on a PATCH removes the file.
//
// Reading needs view on the cost sheet, changing needs patch, like the
// review's own submit (loadFabricReviewLine). Every change answers 409
// fabric_review_submitted once the line has been submitted.

// fabricDocumentNameMaxLen caps a row's document type/name and file name.
const fabricDocumentNameMaxLen = 255

// FabricReviewDocumentsDTO is the card: its rows in the order they were
// added, and whether the caller may still change them (patch on the sheet
// and the line not submitted yet).
type FabricReviewDocumentsDTO struct {
	Items    []models.FabricReviewDocument `json:"items"`
	Editable bool                          `json:"editable"`
}

// FabricReviewDocumentRequest is the body of the POST and PATCH. On a PATCH
// a field left out is kept.
type FabricReviewDocumentRequest struct {
	DocumentName *string `json:"documentName"`
	FileURL      *string `json:"fileUrl"`
	FileName     *string `json:"fileName"`
	FileSize     *int64  `json:"fileSize"`
}

var errFabricDocumentNotFound = errors.New("fabric review document not found")

// GetFabricReviewDocuments handles GET /api/v0.1/fabric-reviews/:id/documents.
func GetFabricReviewDocuments(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	item, _, canEdit, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	out, err := loadFabricReviewDocuments(config.DB.WithContext(c.Request.Context()), item.ID, canEdit)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// CreateFabricReviewDocument handles POST /api/v0.1/fabric-reviews/:id/documents
// — the + button. Every field is optional, so a blank row can be added and
// filled in afterwards. Answers 201 with the row.
func CreateFabricReviewDocument(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req FabricReviewDocumentRequest
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	item, _, canEdit, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	if !canEdit {
		forbidCostSheetAction(c)
		return
	}
	name, err := callerName(c, claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	doc := models.FabricReviewDocument{ItemID: item.ID, CostSheetID: item.CostSheetID, CreatedByID: claims.UserID}
	if code, msg := req.apply(&doc, claims.UserID, name, time.Now()); code != "" {
		httpx.Fail(c, http.StatusBadRequest, code, msg)
		return
	}
	err = config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := ensureFabricReviewOpen(tx, item.ID); err != nil {
			return err
		}
		return tx.Create(&doc).Error
	})
	if writeFabricDocumentError(c, err) {
		return
	}
	c.JSON(http.StatusCreated, doc)
}

// UpdateFabricReviewDocument handles PATCH
// /api/v0.1/fabric-reviews/:id/documents/:docId — renames the row and/or
// attaches, replaces or (fileUrl "") removes its file. Answers with the row.
func UpdateFabricReviewDocument(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	docID, ok := parseDocIDParam(c)
	if !ok {
		return
	}
	var req FabricReviewDocumentRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	item, _, canEdit, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	if !canEdit {
		forbidCostSheetAction(c)
		return
	}
	name, err := callerName(c, claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	var doc models.FabricReviewDocument
	var badCode, badMsg string
	err = config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := ensureFabricReviewOpen(tx, item.ID); err != nil {
			return err
		}
		if err := takeFabricReviewDocument(tx, item.ID, docID, &doc); err != nil {
			return err
		}
		if badCode, badMsg = req.apply(&doc, claims.UserID, name, time.Now()); badCode != "" {
			return nil
		}
		return tx.Save(&doc).Error
	})
	if writeFabricDocumentError(c, err) {
		return
	}
	if badCode != "" {
		httpx.Fail(c, http.StatusBadRequest, badCode, badMsg)
		return
	}
	c.JSON(http.StatusOK, doc)
}

// DeleteFabricReviewDocument handles DELETE
// /api/v0.1/fabric-reviews/:id/documents/:docId. Answers 204.
func DeleteFabricReviewDocument(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	docID, ok := parseDocIDParam(c)
	if !ok {
		return
	}
	item, _, canEdit, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	if !canEdit {
		forbidCostSheetAction(c)
		return
	}
	err := config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := ensureFabricReviewOpen(tx, item.ID); err != nil {
			return err
		}
		var doc models.FabricReviewDocument
		if err := takeFabricReviewDocument(tx, item.ID, docID, &doc); err != nil {
			return err
		}
		return tx.Delete(&doc).Error
	})
	if writeFabricDocumentError(c, err) {
		return
	}
	c.Status(http.StatusNoContent)
}

// apply validates req onto doc. Attaching a file (a non-empty fileUrl)
// stamps the upload date and uploader; fileUrl "" clears the file. It
// returns the error code and message for a 400, or "".
func (req FabricReviewDocumentRequest) apply(doc *models.FabricReviewDocument, userID uint, userName string, now time.Time) (string, string) {
	if req.DocumentName != nil {
		n := strings.TrimSpace(*req.DocumentName)
		if len([]rune(n)) > fabricDocumentNameMaxLen {
			return "invalid_document_name", "documentName must be at most " + strconv.Itoa(fabricDocumentNameMaxLen) + " characters"
		}
		doc.DocumentName = n
	}

	if req.FileURL != nil {
		raw := strings.TrimSpace(*req.FileURL)
		if raw == "" {
			doc.FileURL, doc.FileName, doc.FileSize = "", "", 0
			doc.UploadedAt, doc.UploadedByID, doc.UploadedByName = nil, 0, ""
			return "", ""
		}
		u, err := url.Parse(raw)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			return "invalid_file_url", "fileUrl must be an http(s) URL from POST /upload/firebase"
		}
		doc.FileURL = raw
		doc.FileName, doc.FileSize = fileNameFromURL(u), 0
		at := now
		doc.UploadedAt, doc.UploadedByID, doc.UploadedByName = &at, userID, userName
	}

	if req.FileName != nil || req.FileSize != nil {
		if doc.FileURL == "" {
			return "missing_file_url", "fileName and fileSize need a fileUrl"
		}
	}
	if req.FileName != nil {
		if n := strings.TrimSpace(*req.FileName); n != "" {
			if len([]rune(n)) > fabricDocumentNameMaxLen {
				return "invalid_file_name", "fileName must be at most " + strconv.Itoa(fabricDocumentNameMaxLen) + " characters"
			}
			doc.FileName = n
		}
	}
	if req.FileSize != nil {
		if *req.FileSize < 0 {
			return "invalid_file_size", "fileSize cannot be negative"
		}
		doc.FileSize = *req.FileSize
	}
	return "", ""
}

// fileNameFromURL is the last path segment of an uploaded file's URL (a
// Firebase download URL escapes its object path into one segment).
func fileNameFromURL(u *url.URL) string {
	p := u.Path
	if unescaped, err := url.PathUnescape(u.EscapedPath()); err == nil {
		p = unescaped
	}
	name := path.Base(p)
	if name == "." || name == "/" {
		return ""
	}
	if r := []rune(name); len(r) > fabricDocumentNameMaxLen {
		name = string(r[:fabricDocumentNameMaxLen])
	}
	return name
}

// ensureFabricReviewOpen fails with errFabricReviewSubmitted once fabric
// line itemID's review has been submitted.
func ensureFabricReviewOpen(tx *gorm.DB, itemID uint) error {
	submitted, err := fabricReviewSubmitted(tx, itemID)
	if err != nil {
		return err
	}
	if submitted {
		return errFabricReviewSubmitted
	}
	return nil
}

func fabricReviewSubmitted(db *gorm.DB, itemID uint) (bool, error) {
	var n int64
	err := db.Model(&models.FabricReview{}).
		Where("item_id = ? AND submitted_at IS NOT NULL", itemID).Count(&n).Error
	return n > 0, err
}

func takeFabricReviewDocument(tx *gorm.DB, itemID, docID uint, doc *models.FabricReviewDocument) error {
	err := tx.Where("id = ? AND item_id = ?", docID, itemID).Take(doc).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return errFabricDocumentNotFound
	}
	return err
}

// loadFabricReviewDocuments is the card for fabric line itemID; canEdit is
// patch on the sheet.
func loadFabricReviewDocuments(db *gorm.DB, itemID uint, canEdit bool) (FabricReviewDocumentsDTO, error) {
	out := FabricReviewDocumentsDTO{Items: []models.FabricReviewDocument{}}
	if err := db.Where("item_id = ?", itemID).Order("id ASC").Find(&out.Items).Error; err != nil {
		return out, err
	}
	submitted, err := fabricReviewSubmitted(db, itemID)
	if err != nil {
		return out, err
	}
	out.Editable = canEdit && !submitted
	return out, nil
}

// writeFabricDocumentError answers err, if any, and reports whether it did.
func writeFabricDocumentError(c *gin.Context, err error) bool {
	switch {
	case err == nil:
		return false
	case errors.Is(err, errFabricReviewSubmitted):
		httpx.Fail(c, http.StatusConflict, "fabric_review_submitted", "this fabric line is already submitted; its documents can no longer be changed")
	case errors.Is(err, errFabricDocumentNotFound):
		httpx.Fail(c, http.StatusNotFound, "not_found", "document not found")
	default:
		writeServiceError(c, err)
	}
	return true
}

func parseDocIDParam(c *gin.Context) (uint, bool) {
	id, err := strconv.ParseUint(c.Param("docId"), 10, 64)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "docId must be a positive integer")
		return 0, false
	}
	return uint(id), true
}
