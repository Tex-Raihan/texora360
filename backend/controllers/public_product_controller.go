package controllers

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/mail"
	"strings"
	"time"

	models "crud-api/model"
	"crud-api/utils"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

var sendPublicQuoteEmail = utils.SendQuoteEmailWithCc

// normalizeEmailList trims, drops empties, and validates each address in a
// recipient list, rejecting the whole list if any entry is malformed.
func normalizeEmailList(emails []string) ([]string, error) {
	normalized := make([]string, 0, len(emails))
	for _, raw := range emails {
		trimmed := strings.TrimSpace(raw)
		if trimmed == "" {
			continue
		}
		address, err := mail.ParseAddress(trimmed)
		if err != nil || !strings.EqualFold(address.Address, trimmed) {
			return nil, fmt.Errorf("invalid email address: %s", trimmed)
		}
		normalized = append(normalized, trimmed)
	}
	return normalized, nil
}

type publicProductResponse struct {
	PublicID             uuid.UUID `json:"publicId"`
	Style                string    `json:"style"`
	ItemDes              string    `json:"itemDes"`
	Images               []string  `json:"images"`
	Fabrics              []string  `json:"fabrics"`
	Colors               []string  `json:"colors"`
	Finish               string    `json:"finish,omitempty"`
	Origin               string    `json:"origin,omitempty"`
	LeadTimeDays         int       `json:"leadTimeDays"`
	MOQ                  int       `json:"moq"`
	Qty                  int       `json:"qty"`
	FOB                  float64   `json:"fob"`
	MasterLCValue        float64   `json:"masterLcValue"`
	UnitPrice            float64   `json:"unitPrice"`
	ProductCO2Kg         float64   `json:"productCo2Kg"`
	IndustryAverageCO2Kg float64   `json:"industryAverageCo2Kg"`
	UpdatedAt            time.Time `json:"updatedAt"`

	// DN cost-sheet inputs, exposed so the client can recompute a live FOB
	// as the requested quantity changes (see calculateDnFob/calculateDnReqCM
	// in the Calculation package). Read-only snapshot of the product's own
	// costing fields plus the SMV-matched efficiency row and active
	// production-cost settings used by the learning-curve simulation.
	SMV                    float64                  `json:"smv"`
	TotalMC                float64                  `json:"totalMC"`
	McCost                 float64                  `json:"mcCost"`
	DirectCost             float64                  `json:"directCost"`
	Finance                float64                  `json:"finance"`
	Commision              float64                  `json:"commision"`
	Pack                   int                      `json:"pack"`
	Plannedline            int                      `json:"plannedline"`
	AdditionalEff          float64                  `json:"additionalEff"`
	MatchedEfficiency      *publicEfficiencyReqData `json:"matchedEfficiency,omitempty"`
	ProductionCostSettings *publicChangeData        `json:"productionCostSettings,omitempty"`
}

type publicEfficiencyReqData struct {
	MinSMV     float64 `json:"minSMV"`
	MaxSMV     float64 `json:"maxSMV"`
	FirstDay   int     `json:"firstDay"`
	SecondDay  int     `json:"secondDay"`
	ThirdDay   int     `json:"thirdDay"`
	FourthDay  int     `json:"fourthDay"`
	FifthDay   int     `json:"fifthDay"`
	SixthDay   int     `json:"sixthDay"`
	SeventhDay int     `json:"seventhDay"`
	EightthDay int     `json:"eightthDay"`
	NinethDay  int     `json:"ninethDay"`
	TenthDay   int     `json:"tenthDay"`
}

type publicChangeData struct {
	DollarRate              float64 `json:"dollarRate"`
	ProdCostMachinePerMonth float64 `json:"prodCostMachinePerMonth"`
	WorkDayMonth            float64 `json:"workDayMonth"`
	WorkHrsDay              float64 `json:"workHrsDay"`
}

// matchedEfficiencyReq returns the efficiency row whose [MinSMV, MaxSMV]
// range contains smv, or nil if none matches.
func matchedEfficiencyReq(db *gorm.DB, smv float64) *publicEfficiencyReqData {
	var row models.EfficiencyReqModel
	if err := db.Where("min_smv <= ? AND max_smv >= ?", smv, smv).First(&row).Error; err != nil {
		return nil
	}
	return &publicEfficiencyReqData{
		MinSMV:     row.MinSMV,
		MaxSMV:     row.MaxSMV,
		FirstDay:   row.FirstDay,
		SecondDay:  row.SecondDay,
		ThirdDay:   row.ThirdDay,
		FourthDay:  row.FourthDay,
		FifthDay:   row.FifthDay,
		SixthDay:   row.SixthDay,
		SeventhDay: row.SeventhDay,
		EightthDay: row.EightthDay,
		NinethDay:  row.NinethDay,
		TenthDay:   row.TenthDay,
	}
}

// activeChangeSettings returns the most recently updated production-cost
// settings row, or nil if none exists.
func activeChangeSettings(db *gorm.DB) *publicChangeData {
	var row models.ChangeModel
	if err := db.Order("updated_at DESC").First(&row).Error; err != nil {
		return nil
	}
	return &publicChangeData{
		DollarRate:              row.DollarRate,
		ProdCostMachinePerMonth: row.ProdCostMachinePerMonth,
		WorkDayMonth:            row.WorkDayMonth,
		WorkHrsDay:              row.WorkHrsDay,
	}
}

func preloadPublicProductRelations(db *gorm.DB) *gorm.DB {
	return db.
		Preload("Fabrics", func(tx *gorm.DB) *gorm.DB {
			return tx.Select("id", "product_id", "fabric_name", "construction", "gsm").Order("created_at ASC")
		}).
		Preload("Feasibility", func(tx *gorm.DB) *gorm.DB {
			return tx.Select("id", "product_id", "item_des").Order("created_at ASC")
		}).
		Preload("OrderBreak", func(tx *gorm.DB) *gorm.DB {
			return tx.Select("id", "product_id", "color").Order("created_at ASC")
		})
}

// loadPublicProduct resolves the public ID to its frozen product row. Published
// rows intentionally contain only Product fields, so their Fabrics,
// Feasibility, and OrderBreak records still belong to the original parent.
// Reuse those relations when the public ID belongs to such a published row.
func loadPublicProduct(db *gorm.DB, publicID uuid.UUID) (models.Product, error) {
	var product models.Product
	if err := preloadPublicProductRelations(db).
		Where("public_id = ? AND visibility = ?", publicID, true).
		First(&product).Error; err != nil {
		return models.Product{}, err
	}

	parentID, found, err := publishedParentID(db, product.ID)
	if err != nil || !found {
		return product, err
	}

	var parent models.Product
	if err := preloadPublicProductRelations(db).
		Where("id = ? AND visibility = ?", parentID, true).
		First(&parent).Error; err != nil {
		if err == gorm.ErrRecordNotFound {
			return product, nil
		}
		return models.Product{}, err
	}

	if len(product.Fabrics) == 0 {
		product.Fabrics = parent.Fabrics
	}
	if len(product.Feasibility) == 0 {
		product.Feasibility = parent.Feasibility
	}
	if len(product.OrderBreak) == 0 {
		product.OrderBreak = parent.OrderBreak
	}
	return product, nil
}

func publishedParentID(db *gorm.DB, childID uint) (uint, bool, error) {
	if db.Dialector.Name() == "postgres" {
		var parent models.Product
		err := db.Select("id").
			Where("visibility = ? AND child_id @> to_jsonb(?::int)", true, childID).
			First(&parent).Error
		if err == gorm.ErrRecordNotFound {
			return 0, false, nil
		}
		return parent.ID, err == nil, err
	}

	// SQLite is used by controller tests and has no PostgreSQL jsonb operator.
	var candidates []models.Product
	if err := db.Select("id", "child_id").Where("visibility = ?", true).Find(&candidates).Error; err != nil {
		return 0, false, err
	}
	for _, candidate := range candidates {
		var childIDs []uint
		if err := json.Unmarshal(candidate.ChildID, &childIDs); err != nil {
			continue
		}
		for _, candidateChildID := range childIDs {
			if candidateChildID == childID {
				return candidate.ID, true, nil
			}
		}
	}
	return 0, false, nil
}

// GetPublicProduct returns only fields approved for the unauthenticated
// hang-tag client view. It deliberately does not serialize models.Product.
func GetPublicProduct(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		publicID, err := uuid.Parse(strings.TrimSpace(c.Param("public_id")))
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "product not found"})
			return
		}

		product, err := loadPublicProduct(db, publicID)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "product not found"})
			return
		}

		unitPrice := product.PublicUnitPrice
		if unitPrice <= 0 {
			unitPrice = product.Fob
		}

		itemDes := strings.TrimSpace(product.Item)
		for _, feasibility := range product.Feasibility {
			if value := strings.TrimSpace(feasibility.ItemDes); value != "" {
				itemDes = value
				break
			}
		}

		response := publicProductResponse{
			PublicID:             product.PublicID,
			Style:                strings.TrimSpace(product.Style),
			ItemDes:              itemDes,
			Images:               uniqueNonEmpty(append(decodeImagePaths(product.ImagePath1), product.ImagePath2)...),
			Fabrics:              make([]string, 0, len(product.Fabrics)),
			Colors:               make([]string, 0, len(product.OrderBreak)),
			Finish:               strings.TrimSpace(product.PublicFinish),
			Origin:               strings.TrimSpace(product.PublicOrigin),
			LeadTimeDays:         product.OrderLead,
			MOQ:                  productTableMOQ(product),
			Qty:                  product.Qty,
			FOB:                  product.Fob,
			MasterLCValue:        product.Fob * float64(product.Qty),
			UnitPrice:            unitPrice,
			ProductCO2Kg:         product.ProductCO2Kg,
			IndustryAverageCO2Kg: product.IndustryAverageCO2Kg,
			UpdatedAt:            product.UpdatedAt,

			SMV:                    product.SMV,
			TotalMC:                product.TotalMC,
			McCost:                 product.McCost,
			DirectCost:             product.DirectCost,
			Finance:                product.Finance,
			Commision:              product.Commision,
			Pack:                   product.Pack,
			Plannedline:            product.Plannedline,
			AdditionalEff:          product.AdditionalEff,
			MatchedEfficiency:      matchedEfficiencyReq(db, product.SMV),
			ProductionCostSettings: activeChangeSettings(db),
		}

		for _, fabric := range product.Fabrics {
			name := strings.TrimSpace(fabric.FabricName)
			if name == "" {
				continue
			}
			if !containsString(response.Fabrics, name) {
				response.Fabrics = append(response.Fabrics, name)
			}
		}
		for _, breakdown := range product.OrderBreak {
			color := strings.TrimSpace(breakdown.Color)
			if color != "" && !containsString(response.Colors, color) {
				response.Colors = append(response.Colors, color)
			}
		}

		c.Header("Cache-Control", "public, max-age=60")
		c.Header("X-Content-Type-Options", "nosniff")
		c.JSON(http.StatusOK, response)
	}
}

func SendPublicProductQuote(db *gorm.DB) gin.HandlerFunc {
	type request struct {
		EmailTo  []string `json:"emailTo" binding:"required,min=1"`
		EmailCC  []string `json:"emailCC"`
		Quantity int      `json:"quantity" binding:"required"`
		Fob      float64  `json:"fob"`
		EstValue float64  `json:"estValue"`
	}

	return func(c *gin.Context) {
		publicID, err := uuid.Parse(strings.TrimSpace(c.Param("public_id")))
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "product not found"})
			return
		}

		var input request
		if err := c.ShouldBindJSON(&input); err != nil || input.Quantity < 1 || input.Quantity > 1000000000 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "valid email and quantity are required"})
			return
		}
		input.EmailTo, err = normalizeEmailList(input.EmailTo)
		if err != nil || len(input.EmailTo) == 0 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "invalid email address"})
			return
		}
		input.EmailCC, err = normalizeEmailList(input.EmailCC)
		if err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "invalid cc email address"})
			return
		}

		product, err := loadPublicProduct(db, publicID)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "product not found"})
			return
		}

		itemDes := strings.TrimSpace(product.Item)
		for _, feasibility := range product.Feasibility {
			if value := strings.TrimSpace(feasibility.ItemDes); value != "" {
				itemDes = value
				break
			}
		}
		fabrics := make([]string, 0, len(product.Fabrics))
		for _, fabric := range product.Fabrics {
			if name := strings.TrimSpace(fabric.FabricName); name != "" && !containsString(fabrics, name) {
				fabrics = append(fabrics, name)
			}
		}
		colors := make([]string, 0, len(product.OrderBreak))
		for _, breakdown := range product.OrderBreak {
			if color := strings.TrimSpace(breakdown.Color); color != "" && !containsString(colors, color) {
				colors = append(colors, color)
			}
		}
		unitPrice := product.PublicUnitPrice
		if unitPrice <= 0 {
			unitPrice = product.Fob
		}
		// The client sends its own DN-recalculated fob/estValue (computed
		// live from the same costing fields this endpoint's sibling,
		// GetPublicProduct, exposes). Fall back to the server-side
		// unitPrice*quantity estimate whenever the client omits them so the
		// email/record always has a value.
		fob := input.Fob
		if fob <= 0 {
			fob = unitPrice
		}
		estimatedOrderValue := input.EstValue
		if estimatedOrderValue <= 0 {
			estimatedOrderValue = fob * float64(input.Quantity)
		}
		productImages := uniqueNonEmpty(append(decodeImagePaths(product.ImagePath1), product.ImagePath2, product.ThumbnailPath)...)
		productImageURL := ""
		if len(productImages) > 0 {
			productImageURL = productImages[0]
		}
		if err := sendPublicQuoteEmail(input.EmailTo, input.EmailCC, utils.QuoteEmailData{
			Style:                strings.TrimSpace(product.Style),
			ItemDescription:      itemDes,
			Fabrics:              fabrics,
			Finish:               strings.TrimSpace(product.PublicFinish),
			Origin:               strings.TrimSpace(product.PublicOrigin),
			Colors:               colors,
			LeadTimeDays:         product.OrderLead,
			Quantity:             input.Quantity,
			MOQ:                  productTableMOQ(product),
			UnitPrice:            fob,
			EstimatedOrderValue:  estimatedOrderValue,
			ProductCO2Kg:         product.ProductCO2Kg,
			IndustryAverageCO2Kg: product.IndustryAverageCO2Kg,
			ProductImageURL:      productImageURL,
			UpdatedAt:            product.UpdatedAt,
		}); err != nil {
			c.JSON(http.StatusBadGateway, gin.H{"error": "could not send quote email"})
			return
		}

		recordQuoteScan(db, c, product.ID, itemDes, strings.TrimSpace(product.Style), input.EmailTo, input.EmailCC, input.Quantity, fob, estimatedOrderValue)

		c.JSON(http.StatusOK, gin.H{"message": fmt.Sprintf("quote sent to %s", strings.Join(input.EmailTo, ", "))})
	}
}

// recordQuoteScan persists a successful "Email Me" send for merchant-facing
// reporting. Failures here must never fail the request — the email already
// went out — so errors are only logged.
func recordQuoteScan(db *gorm.DB, c *gin.Context, productID uint, itemName, style string, emailTo, emailCC []string, qty int, fob, estimatedOrderValue float64) {
	now := time.Now()
	emailToJSON, err := json.Marshal(emailTo)
	if err != nil {
		emailToJSON = []byte("[]")
	}
	emailCCJSON, err := json.Marshal(emailCC)
	if err != nil {
		emailCCJSON = []byte("[]")
	}
	primaryEmail := ""
	if len(emailTo) > 0 {
		primaryEmail = emailTo[0]
	}
	scan := models.QuoteScan{
		ProductID:           productID,
		ItemName:            itemName,
		Style:               style,
		Email:               primaryEmail,
		EmailTo:             datatypes.JSON(emailToJSON),
		EmailCC:             datatypes.JSON(emailCCJSON),
		Location:            utils.LookupIPLocation(c.ClientIP()),
		Qty:                 qty,
		Fob:                 fob,
		EstimatedOrderValue: estimatedOrderValue,
		ScannedAt:           now,
		CreatedAt:           now,
	}
	if err := db.Create(&scan).Error; err != nil {
		fmt.Println("failed to record quote scan:", err)
	}
}

// GetEmailAsset serves the fixed brand/icon images embedded into quote
// emails (logo, fabric/finish/color/origin/lead-time icons, CO2 art). Emails
// reference these by absolute URL instead of inlining them as base64
// data: URIs, since Gmail and other clients strip data: URIs from <img src>.
func GetEmailAsset(c *gin.Context) {
	name := strings.TrimSpace(c.Param("name"))
	data, ok := utils.EmailAssetFiles[name]
	if !ok {
		c.JSON(http.StatusNotFound, gin.H{"error": "asset not found"})
		return
	}
	c.Header("Cache-Control", "public, max-age=31536000, immutable")
	c.Data(http.StatusOK, "image/png", data)
}

// decodeImagePaths unmarshals ImagePath1's jsonb array of image URLs,
// tolerating the empty/null column left by rows created before it became
// an array.
func decodeImagePaths(raw datatypes.JSON) []string {
	if len(raw) == 0 {
		return nil
	}
	var paths []string
	if err := json.Unmarshal(raw, &paths); err != nil {
		return nil
	}
	return paths
}

func uniqueNonEmpty(values ...string) []string {
	result := make([]string, 0, len(values))
	for _, value := range values {
		value = strings.TrimSpace(value)
		if value != "" && !containsString(result, value) {
			result = append(result, value)
		}
	}
	return result
}

func containsString(values []string, target string) bool {
	for _, value := range values {
		if value == target {
			return true
		}
	}
	return false
}

func productTableMOQ(product models.Product) int {
	if product.Moq <= 0 {
		return 0
	}
	return int(product.Moq)
}
