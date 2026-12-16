package controllers

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"
	"unicode/utf8"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/poextract"
	"backend2/models"
)

const maxPoExtractFileSize = 15 << 20 // 15 MB — Gemini's inline request limit is 20 MB after base64

// Binary files go to Gemini as-is; text files (CSV the frontend converted
// from an Excel sheet, or plain text) go as a text part.
var poExtractMimeTypes = map[string]string{
	".pdf":  "application/pdf",
	".png":  "image/png",
	".jpg":  "image/jpeg",
	".jpeg": "image/jpeg",
	".webp": "image/webp",
}

var poExtractTextTypes = map[string]bool{".csv": true, ".txt": true}

// AutoExtractPoSheet handles POST /orderbook/auto-extract — the New Order
// page's "Auto Extract" button (internal/poextract). Multipart fields:
// "myFile" (the PO sheet), plus optional "sizes" and "destinations" as
// JSON string arrays: the size popup's options and the selected buyer's
// shipping destinations, which the model maps its answers onto. Optional
// "buyerName" (plus "buyerBrands", a JSON string array) is the selected
// buyer; the response's buyerMatch then says whether the file is theirs.
// Nothing is stored; the response only pre-fills the form for the user to
// review.
//
// This waits for Gemini inside the request, which on a large sheet can
// outlast a reverse proxy's read timeout; the app uses the job endpoints
// below (StartAutoExtractJob / GetAutoExtractJob) instead.
func AutoExtractPoSheet(c *gin.Context) {
	req, ok := parseAutoExtractRequest(c)
	if !ok {
		return
	}
	out, failure := runAutoExtract(c.Request.Context(), req)
	if failure != nil {
		failure.write(c)
		return
	}
	httpx.OK(c, out)
}

// autoExtractRequest is everything runAutoExtract needs, read out of the
// multipart request up front so the extraction can run after the request
// has finished (the job endpoints).
type autoExtractRequest struct {
	fileName   string
	in         poextract.Input
	buyerID    uint
	excludeIDs []uint
}

// autoExtractFailure is an error response runAutoExtract wants written.
type autoExtractFailure struct {
	Status  int    `json:"-"`
	Code    string `json:"code"`
	Message string `json:"message"`
}

func (f *autoExtractFailure) write(c *gin.Context) {
	httpx.Fail(c, f.Status, f.Code, f.Message)
}

// parseAutoExtractRequest validates and reads the multipart request. On a
// bad request it writes the 400 itself and returns false.
func parseAutoExtractRequest(c *gin.Context) (*autoExtractRequest, bool) {
	file, header, err := c.Request.FormFile("myFile")
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "missing_file", "error retrieving the file")
		return nil, false
	}
	defer file.Close()

	if header.Size > maxPoExtractFileSize {
		httpx.Fail(c, http.StatusBadRequest, "file_too_large", "file size exceeds 15 MB")
		return nil, false
	}

	ext := strings.ToLower(filepath.Ext(header.Filename))
	mimeType, isBinary := poExtractMimeTypes[ext]
	if !isBinary && !poExtractTextTypes[ext] {
		httpx.Fail(c, http.StatusBadRequest, "file_type_not_allowed",
			"upload a PDF, Excel, CSV or image (PNG/JPG/WebP) PO sheet")
		return nil, false
	}

	data, err := io.ReadAll(io.LimitReader(file, maxPoExtractFileSize+1))
	if err != nil || len(data) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "missing_file", "the file is empty or unreadable")
		return nil, false
	}

	req := &autoExtractRequest{
		fileName: header.Filename,
		in: poextract.Input{
			AllowedSizes:        jsonStringList(c.PostForm("sizes")),
			AllowedDestinations: jsonStringList(c.PostForm("destinations")),
			ExpectedBuyer:       strings.TrimSpace(c.PostForm("buyerName")),
			ExpectedBuyerBrands: jsonStringList(c.PostForm("buyerBrands")),
		},
	}
	if isBinary {
		req.in.Data, req.in.MimeType = data, mimeType
	} else {
		if !utf8.Valid(data) {
			httpx.Fail(c, http.StatusBadRequest, "file_type_not_allowed", "the text file is not UTF-8")
			return nil, false
		}
		req.in.Text = string(data)
	}
	if buyerID, err := strconv.ParseUint(strings.TrimSpace(c.PostForm("buyerId")), 10, 64); err == nil && buyerID > 0 {
		req.buyerID = uint(buyerID)
		req.excludeIDs = jsonUintList(c.PostForm("excludeIds"))
		if !loadExtractBuyerHints(c, req) {
			return nil, false
		}
	}
	return req, true
}

// loadExtractBuyerHints replaces the client's buyerName, buyerBrands and
// destinations form fields with the buyer's own name, brands and shipping
// destinations, once the caller is shown to have access to that buyer. The
// form fields are only used when no buyerId is sent. Extracting books
// nothing, so the buyer doesn't have to be selectable. On failure it writes
// the error response itself and returns false.
func loadExtractBuyerHints(c *gin.Context, req *autoExtractRequest) bool {
	claims, ok := requireClaims(c)
	if !ok || !requireBuyerAccess(c, claims, req.buyerID) {
		return false
	}
	var b models.Buyer
	if err := config.DB.Preload("Brands").Preload("ShippingDestinations").First(&b, req.buyerID).Error; err != nil {
		writeServiceError(c, err)
		return false
	}
	req.in.ExpectedBuyer = b.BuyerName
	req.in.ExpectedBuyerBrands = make([]string, 0, len(b.Brands))
	for _, brand := range b.Brands {
		if name := strings.TrimSpace(brand.BrandName); name != "" {
			req.in.ExpectedBuyerBrands = append(req.in.ExpectedBuyerBrands, name)
		}
	}
	req.in.AllowedDestinations = make([]string, 0, len(b.ShippingDestinations))
	for _, d := range b.ShippingDestinations {
		if country := strings.TrimSpace(d.DestinationCountry); country != "" {
			req.in.AllowedDestinations = append(req.in.AllowedDestinations, country)
		}
	}
	return true
}

// runAutoExtract reads the sheet with Gemini and runs the duplicate-PO
// check. It doesn't touch the gin context, so it can run in a goroutine.
func runAutoExtract(ctx context.Context, req *autoExtractRequest) (*autoExtractResponse, *autoExtractFailure) {
	result, err := poextract.Extract(ctx, req.in)
	if errors.Is(err, poextract.ErrNotConfigured) {
		return nil, &autoExtractFailure{http.StatusServiceUnavailable, "auto_extract_unavailable",
			"Auto Extract is not configured yet (GEMINI_API_KEY is not set on the server)"}
	}
	if err != nil {
		log.Printf("auto extract %q: %v", req.fileName, err)
		return nil, &autoExtractFailure{http.StatusBadGateway, "auto_extract_failed",
			"could not read the PO sheet — please try again or fill the form manually"}
	}

	// Same duplicate check as a manual save (models.FindDuplicatePo), run
	// right after the file is read and before anything reaches the form:
	// with "buyerId" set, every extracted PO number another live PO of that
	// buyer already holds comes back under "duplicates", naming that PO and
	// who created it. The save itself still refuses them (409 duplicate_po).
	out := &autoExtractResponse{Result: result, Duplicates: []poDuplicateResult{}}
	if req.buyerID > 0 && result != nil {
		numbers := make([]string, 0, len(result.PurchaseOrders))
		for _, po := range result.PurchaseOrders {
			numbers = append(numbers, po.PoNumber)
		}
		dups, err := findPoDuplicates(config.DB, req.buyerID, numbers, req.excludeIDs)
		if err != nil {
			log.Printf("auto extract %q: duplicate check: %v", req.fileName, err)
			return nil, &autoExtractFailure{http.StatusInternalServerError, "duplicate_check_failed",
				"could not check the extracted PO numbers for duplicates — please try again"}
		}
		out.Duplicates = dups
	}
	return out, nil
}

// autoExtractResponse is poextract.Result plus the duplicate check.
type autoExtractResponse struct {
	*poextract.Result
	Duplicates []poDuplicateResult `json:"duplicates"`
}

// jsonUintList decodes a JSON number array form field, ignoring anything
// malformed.
func jsonUintList(raw string) []uint {
	var values []uint
	if raw == "" || json.Unmarshal([]byte(raw), &values) != nil {
		return nil
	}
	return values
}

// jsonStringList decodes a JSON string array form field, ignoring anything
// malformed — the hints are optional.
func jsonStringList(raw string) []string {
	var values []string
	if raw == "" || json.Unmarshal([]byte(raw), &values) != nil {
		return nil
	}
	return values
}
