package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

// PublishProduct duplicates the product's own row (Order + OrderExtra data)
// into a brand new row in the products table, then appends that new row's id
// to the original product's ChildID array. The new row's own id is the child
// id; further edits should target the latest entry in ChildID (see
// ResolveEditTargetID), leaving the original and earlier child rows frozen
// as historical snapshots. Each call is a deliberate action — every request
// creates one new child row, by design; the same product may be published
// multiple times.
//
// POST /products/:id/publish
type publishProductRequest struct {
	Status string `json:"status"`
}

func PublishProduct(c *gin.Context) {
	idParam := c.Param("id")
	productID, err := strconv.Atoi(idParam)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid product ID"})
		return
	}

	// Status is decided by the frontend's status map (see statusMap in
	// cost_product_model.dart), not hardcoded here — the backend just
	// persists whatever status the client sends for this publish action.
	var req publishProductRequest
	_ = c.ShouldBindJSON(&req)
	if req.Status == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "status is required"})
		return
	}

	var child models.Product

	// Session identity of the user pressing Publish — carried onto the new
	// child row the same way BaseController.Create stamps it (see
	// base_controller.go), since this hand-written handler bypasses that path.
	var userID uuid.UUID
	if uidStr, exists := c.Get("userId"); exists {
		if parsed, err := uuid.Parse(uidStr.(string)); err == nil {
			userID = parsed
		}
	}
	userName, _ := c.Get("userName")
	role, _ := c.Get("role")

	txErr := config.DB.Transaction(func(tx *gorm.DB) error {
		var parent models.Product
		if err := tx.First(&parent, productID).Error; err != nil {
			return err
		}

		child = models.Product{
			Order:      parent.Order,
			OrderExtra: parent.OrderExtra,
			Activities: parent.Activities,
			// Reset identity fields so this is inserted as a genuinely new
			// row — BaseModel's ID/CreatedAt/UpdatedAt are left zero-valued
			// for GORM to populate, and PublicID must not collide with the
			// parent's unique index. Visibility is forced true so this
			// child's public_id always resolves on the cost_qr hang-tag
			// page — published child snapshots must never be hidden.
			PublicID: uuid.New(),
		}
		child.Visibility = true
		child.Order.Status = req.Status
		child.UserId = userID
		if name, ok := userName.(string); ok {
			child.CreatedByName = name
		}
		if r, ok := role.(string); ok {
			child.CreatedByRole = r
		}
		if err := tx.Omit(
			"Fabrics", "Trims", "Packing", "Mis", "Other", "ItemSets",
			"OrderBreak", "Feasibility", "FeasibilitySub", "AssignedUsers",
		).Create(&child).Error; err != nil {
			return err
		}

		return tx.Model(&models.Product{}).
			Where("id = ?", productID).
			UpdateColumn("child_id", gorm.Expr("child_id || to_jsonb(?::int)", child.ID)).
			Error
	})

	if txErr != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to publish product", "message": txErr.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"success":   true,
		"childId":   child.ID,
		"productId": productID,
	})
}

type latestPublicIDsRequest struct {
	ProductIDs []uint `json:"productIds" binding:"required"`
}

// GetLatestPublicIDs resolves, for each requested product, the PublicID of
// its most recently published child snapshot (last entry of ChildID). Used
// exclusively by the hang-tag/QR print flow so a printed code always points
// at a frozen snapshot rather than the ever-editable parent row. Products
// that have never been published (including legacy 100_cs_draft-style rows
// with no PublicID of their own) are simply omitted from the response.
//
// POST /products/latest-public-ids
func GetLatestPublicIDs(c *gin.Context) {
	var req latestPublicIDsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "productIds is required"})
		return
	}

	var products []models.Product
	if err := config.DB.
		Select("id", "child_id").
		Where("id IN ?", req.ProductIDs).
		Find(&products).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to load products", "message": err.Error()})
		return
	}

	ptrs := make([]*models.Product, len(products))
	for i := range products {
		ptrs[i] = &products[i]
	}
	if err := models.PopulateLatestPublicIDs(config.DB, ptrs); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to resolve latest public ids", "message": err.Error()})
		return
	}

	result := make(map[uint]string, len(products))
	for _, p := range products {
		if p.LatestPublicID != nil {
			result[p.ID] = p.LatestPublicID.String()
		}
	}

	c.JSON(http.StatusOK, gin.H{"latestPublicIds": result})
}
