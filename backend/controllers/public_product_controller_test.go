package controllers

import (
	"bytes"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"

	models "crud-api/model"
	"crud-api/utils"

	"github.com/gin-gonic/gin"
	"github.com/glebarez/sqlite"
	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

func setupPublicProductTestDB(t *testing.T) *gorm.DB {
	t.Helper()
	db, err := gorm.Open(sqlite.Open(":memory:"), &gorm.Config{})
	if err != nil {
		t.Fatalf("open test database: %v", err)
	}
	if err := db.AutoMigrate(&models.Product{}, &models.Fabric{}, &models.OrderBreak{}, &models.FeasibilityModel{}, &models.QuoteScan{}); err != nil {
		t.Fatalf("migrate test database: %v", err)
	}
	return db
}

func TestSendPublicProductQuote(t *testing.T) {
	db := setupPublicProductTestDB(t)
	publicID := uuid.New()
	product := models.Product{
		BaseModel: models.BaseModel{Visibility: true},
		PublicID:  publicID,
		OrderExtra: models.OrderExtra{
			Moq:       2500,
			PublicMOQ: 3000,
		},
		Order: models.Order{
			Style: "RT5374654",
			Qty:   20000,
			Fob:   6.90,
		},
	}
	if err := db.Create(&product).Error; err != nil {
		t.Fatalf("create product: %v", err)
	}
	if err := db.Create(&models.FeasibilityModel{ProductID: product.ID, ItemDes: "Oxford Shirt"}).Error; err != nil {
		t.Fatalf("create feasibility: %v", err)
	}
	if err := db.Create(&models.Fabric{ProductID: product.ID, Usn: "quote-fabric", FabricName: "Cotton"}).Error; err != nil {
		t.Fatalf("create fabric: %v", err)
	}

	originalSender := sendPublicQuoteEmail
	t.Cleanup(func() { sendPublicQuoteEmail = originalSender })
	var sentTo []string
	var sentCc []string
	var sentQuote utils.QuoteEmailData
	sendPublicQuoteEmail = func(to, cc []string, quote utils.QuoteEmailData) error {
		sentTo = to
		sentCc = cc
		sentQuote = quote
		return nil
	}

	recorder := httptest.NewRecorder()
	context, _ := gin.CreateTestContext(recorder)
	context.Request = httptest.NewRequest(http.MethodPost, "/", bytes.NewBufferString(`{"emailTo":["buyer@example.com"],"emailCC":["manager@example.com"],"quantity":6500}`))
	context.Request.Header.Set("Content-Type", "application/json")
	context.Params = gin.Params{{Key: "public_id", Value: publicID.String()}}
	SendPublicProductQuote(db)(context)

	if recorder.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", recorder.Code, recorder.Body.String())
	}
	if len(sentTo) != 1 || sentTo[0] != "buyer@example.com" || sentQuote.ItemDescription != "Oxford Shirt" || sentQuote.Quantity != 6500 {
		t.Fatalf("unexpected sent quote: to=%q quote=%+v", sentTo, sentQuote)
	}
	if len(sentCc) != 1 || sentCc[0] != "manager@example.com" {
		t.Fatalf("unexpected cc: %q", sentCc)
	}
	if sentQuote.EstimatedOrderValue != 44850 {
		t.Fatalf("unexpected estimated order value: %v", sentQuote.EstimatedOrderValue)
	}
	if sentQuote.MOQ != 2500 {
		t.Fatalf("expected products.moq in email, got %d", sentQuote.MOQ)
	}

	sendPublicQuoteEmail = func([]string, []string, utils.QuoteEmailData) error { return errors.New("smtp unavailable") }
	recorder = httptest.NewRecorder()
	context, _ = gin.CreateTestContext(recorder)
	context.Request = httptest.NewRequest(http.MethodPost, "/", bytes.NewBufferString(`{"emailTo":["buyer@example.com"],"quantity":6500}`))
	context.Request.Header.Set("Content-Type", "application/json")
	context.Params = gin.Params{{Key: "public_id", Value: publicID.String()}}
	SendPublicProductQuote(db)(context)
	if recorder.Code != http.StatusBadGateway {
		t.Fatalf("expected 502 for SMTP failure, got %d", recorder.Code)
	}
}

func TestGetPublicProductReturnsWhitelistedData(t *testing.T) {
	db := setupPublicProductTestDB(t)
	publicID := uuid.New()
	product := models.Product{
		BaseModel: models.BaseModel{Visibility: true}, PublicID: publicID,
		Order: models.Order{
			Style:         "RT5374654",
			Item:          "Long Sleeve Shirt",
			Qty:           20000,
			OrderLead:     60,
			ImagePath1:    datatypes.JSON(`["https://cdn.example.com/shirt-front.jpg"]`),
			ThumbnailPath: "https://cdn.example.com/shirt-thumbnail.jpg",
			Fob:           6.90,
			Buyer:         "must-not-leak",
		},
		OrderExtra: models.OrderExtra{
			ImagePath2:   "https://cdn.example.com/shirt-back.jpg",
			PublicOrigin: "Bangladesh",
			Moq:          1800,
			PublicMOQ:    3000,
		},
	}
	if err := db.Create(&product).Error; err != nil {
		t.Fatalf("create product: %v", err)
	}
	fabricsToCreate := []models.Fabric{
		{ProductID: product.ID, Usn: "fabric-1", FabricName: "100% Cotton", BaseModel: models.BaseModel{Visibility: false}},
		{ProductID: product.ID, Usn: "fabric-2", FabricName: "Polyester Lining", BaseModel: models.BaseModel{Visibility: true}},
		{ProductID: product.ID, Usn: "fabric-3", FabricName: "100% Cotton", BaseModel: models.BaseModel{Visibility: true}},
	}
	for index := range fabricsToCreate {
		if err := db.Create(&fabricsToCreate[index]).Error; err != nil {
			t.Fatalf("create fabric: %v", err)
		}
	}
	if err := db.Create(&models.FeasibilityModel{
		ProductID: product.ID,
		ItemDes:   "MENS CHINO PANT",
		BaseModel: models.BaseModel{Visibility: false},
	}).Error; err != nil {
		t.Fatalf("create feasibility: %v", err)
	}
	if err := db.Create(&models.OrderBreak{ProductID: product.ID, Color: "Passion Plum", BaseModel: models.BaseModel{Visibility: true}}).Error; err != nil {
		t.Fatalf("create order break: %v", err)
	}

	gin.SetMode(gin.TestMode)
	recorder := httptest.NewRecorder()
	context, _ := gin.CreateTestContext(recorder)
	context.Params = gin.Params{{Key: "public_id", Value: publicID.String()}}
	GetPublicProduct(db)(context)

	if recorder.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", recorder.Code, recorder.Body.String())
	}
	var response map[string]any
	if err := json.Unmarshal(recorder.Body.Bytes(), &response); err != nil {
		t.Fatalf("decode response: %v", err)
	}
	if response["style"] != "RT5374654" {
		t.Fatalf("unexpected style: %v", response["style"])
	}
	if response["unitPrice"] != 6.9 {
		t.Fatalf("expected FOB fallback price, got %v", response["unitPrice"])
	}
	if response["itemDes"] != "MENS CHINO PANT" {
		t.Fatalf("unexpected itemDes: %v", response["itemDes"])
	}
	if response["qty"] != float64(20000) || response["fob"] != 6.9 {
		t.Fatalf("unexpected quantity/FOB: qty=%v fob=%v", response["qty"], response["fob"])
	}
	if response["masterLcValue"] != 138000.0 {
		t.Fatalf("expected FOB * qty master LC value, got %v", response["masterLcValue"])
	}
	images, ok := response["images"].([]any)
	if !ok || len(images) != 2 ||
		images[0] != "https://cdn.example.com/shirt-front.jpg" ||
		images[1] != "https://cdn.example.com/shirt-back.jpg" {
		t.Fatalf("expected only full-size product images, got %#v", response["images"])
	}
	if response["moq"] != float64(1800) {
		t.Fatalf("expected products.moq, got %v", response["moq"])
	}
	fabrics, ok := response["fabrics"].([]any)
	if !ok || len(fabrics) != 2 || fabrics[0] != "100% Cotton" || fabrics[1] != "Polyester Lining" {
		t.Fatalf("expected fabric-name array, got %#v", response["fabrics"])
	}
	if _, exists := response["buyer"]; exists {
		t.Fatal("public response leaked buyer")
	}
	if _, exists := response["id"]; exists {
		t.Fatal("public response leaked internal id")
	}
}

func TestGetPublicProductUsesPublishedParentsRelations(t *testing.T) {
	db := setupPublicProductTestDB(t)
	parent := models.Product{
		BaseModel: models.BaseModel{Visibility: true},
		PublicID:  uuid.New(),
		Order:     models.Order{Item: "Parent item should not replace the snapshot"},
	}
	if err := db.Create(&parent).Error; err != nil {
		t.Fatalf("create parent product: %v", err)
	}
	child := models.Product{
		BaseModel: models.BaseModel{Visibility: true},
		PublicID:  uuid.New(),
		Order:     models.Order{Style: "SNAPSHOT", Item: "Frozen snapshot item"},
		OrderExtra: models.OrderExtra{
			PublicFinish: "Enzyme Wash",
		},
	}
	if err := db.Create(&child).Error; err != nil {
		t.Fatalf("create published child: %v", err)
	}
	childIDs, _ := json.Marshal([]uint{child.ID})
	if err := db.Model(&parent).UpdateColumn("child_id", childIDs).Error; err != nil {
		t.Fatalf("link published child: %v", err)
	}
	if err := db.Create(&models.Fabric{
		ProductID:  parent.ID,
		Usn:        "parent-fabric",
		FabricName: "Organic Cotton",
	}).Error; err != nil {
		t.Fatalf("create parent fabric: %v", err)
	}
	// Visibility is deliberately false: relation rows are valid product data
	// even when that generic BaseModel flag was never explicitly set.
	if err := db.Create(&models.OrderBreak{
		ProductID: parent.ID,
		Color:     "Ocean Blue",
		BaseModel: models.BaseModel{Visibility: false},
	}).Error; err != nil {
		t.Fatalf("create parent order break: %v", err)
	}
	if err := db.Create(&models.FeasibilityModel{
		ProductID: parent.ID,
		ItemDes:   "Parent feasibility description",
	}).Error; err != nil {
		t.Fatalf("create parent feasibility: %v", err)
	}

	recorder := httptest.NewRecorder()
	context, _ := gin.CreateTestContext(recorder)
	context.Params = gin.Params{{Key: "public_id", Value: child.PublicID.String()}}
	GetPublicProduct(db)(context)

	if recorder.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", recorder.Code, recorder.Body.String())
	}
	var response map[string]any
	if err := json.Unmarshal(recorder.Body.Bytes(), &response); err != nil {
		t.Fatalf("decode response: %v", err)
	}
	if response["style"] != "SNAPSHOT" || response["finish"] != "Enzyme Wash" {
		t.Fatalf("expected frozen child fields, got style=%v finish=%v", response["style"], response["finish"])
	}
	if response["itemDes"] != "Parent feasibility description" {
		t.Fatalf("expected parent feasibility description, got %v", response["itemDes"])
	}
	if fabrics := response["fabrics"].([]any); len(fabrics) != 1 || fabrics[0] != "Organic Cotton" {
		t.Fatalf("expected parent fabric, got %#v", response["fabrics"])
	}
	if colors := response["colors"].([]any); len(colors) != 1 || colors[0] != "Ocean Blue" {
		t.Fatalf("expected parent color regardless of visibility default, got %#v", response["colors"])
	}
}

func TestGetPublicProductReturnsZeroMOQWhenProductsMOQIsMissing(t *testing.T) {
	db := setupPublicProductTestDB(t)
	publicID := uuid.New()
	product := models.Product{
		BaseModel: models.BaseModel{Visibility: true},
		PublicID:  publicID,
		Order:     models.Order{Style: "NO-MOQ"},
		OrderExtra: models.OrderExtra{
			PublicMOQ: 3000,
		},
	}
	if err := db.Create(&product).Error; err != nil {
		t.Fatalf("create product: %v", err)
	}

	recorder := httptest.NewRecorder()
	context, _ := gin.CreateTestContext(recorder)
	context.Params = gin.Params{{Key: "public_id", Value: publicID.String()}}
	GetPublicProduct(db)(context)

	if recorder.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", recorder.Code, recorder.Body.String())
	}
	var response map[string]any
	if err := json.Unmarshal(recorder.Body.Bytes(), &response); err != nil {
		t.Fatalf("decode response: %v", err)
	}
	if response["moq"] != float64(0) {
		t.Fatalf("expected missing products.moq to remain zero, got %v", response["moq"])
	}
}

func TestGetPublicProductHidesInvisibleAndInvalidProducts(t *testing.T) {
	db := setupPublicProductTestDB(t)
	product := models.Product{BaseModel: models.BaseModel{Visibility: false}, PublicID: uuid.New(), Order: models.Order{Style: "PRIVATE"}}
	if err := db.Create(&product).Error; err != nil {
		t.Fatalf("create product: %v", err)
	}
	for _, publicID := range []string{product.PublicID.String(), "not-a-uuid"} {
		recorder := httptest.NewRecorder()
		context, _ := gin.CreateTestContext(recorder)
		context.Params = gin.Params{{Key: "public_id", Value: publicID}}
		GetPublicProduct(db)(context)
		if recorder.Code != http.StatusNotFound {
			t.Fatalf("expected 404 for %q, got %d", publicID, recorder.Code)
		}
	}
}
