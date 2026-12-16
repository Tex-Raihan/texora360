package controllers

import (
	"crypto/rand"
	"encoding/hex"
	"net/http"
	"strconv"
	"strings"
	"time"

	"crud-api/config"
	models "crud-api/model"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
)
//

const costingAccessTTL = 90 * time.Second

// BeginCostingAccess verifies a fresh DN merchant login and creates a
// short-lived code tied to the public product and the authenticated user.
func BeginCostingAccess(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		publicID, err := uuid.Parse(strings.TrimSpace(c.Param("public_id")))
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "Product not found"})
			return
		}

		var input struct {
			Email    string `json:"email"`
			Password string `json:"password"`
		}
		if err := c.ShouldBindJSON(&input); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input"})
			return
		}

		user, status, message := authenticatePasswordUser(db, input.Email, input.Password)
		if message != "" {
			c.JSON(status, gin.H{"error": message})
			return
		}
		if user.Role != "dn_merchant" {
			c.JSON(http.StatusForbidden, gin.H{"error": "Only DN Merchant users can view costing details"})
			return
		}

		var product models.Product
		if err := db.Select("id").Where("public_id = ? AND visibility = ?", publicID, true).First(&product).Error; err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "Product not found"})
			return
		}

		codeBytes := make([]byte, 32)
		if _, err := rand.Read(codeBytes); err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Could not create secure access"})
			return
		}
		code := hex.EncodeToString(codeBytes)
		expiresAt := time.Now().Add(costingAccessTTL)
		access := models.CostingAccess{
			CodeHash:  hashToken(code),
			UserId:    user.UserId.String(),
			ProductID: product.ID,
			ExpiresAt: expiresAt,
		}
		if err := db.Create(&access).Error; err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Could not create secure access"})
			return
		}

		c.JSON(http.StatusOK, gin.H{
			"code":      code,
			"expiresAt": expiresAt.UTC(),
		})
	}
}

// ExchangeCostingAccess consumes the one-time code and returns the same full
// session payload used by the normal scan_qr_mer login.
func ExchangeCostingAccess(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		var input struct {
			Code string `json:"code"`
		}
		if err := c.ShouldBindJSON(&input); err != nil || strings.TrimSpace(input.Code) == "" {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Access code is required"})
			return
		}

		var access models.CostingAccess
		now := time.Now()
		err := db.Transaction(func(tx *gorm.DB) error {
			if err := tx.Where(
				"code_hash = ? AND consumed_at IS NULL AND expires_at > ?",
				hashToken(strings.TrimSpace(input.Code)), now,
			).First(&access).Error; err != nil {
				return err
			}
			result := tx.Model(&models.CostingAccess{}).
				Where("id = ? AND consumed_at IS NULL", access.ID).
				Update("consumed_at", now)
			if result.Error != nil {
				return result.Error
			}
			if result.RowsAffected != 1 {
				return gorm.ErrRecordNotFound
			}
			return nil
		})
		if err != nil {
			c.JSON(http.StatusUnauthorized, gin.H{"error": "This access link is invalid or expired"})
			return
		}

		userID, err := uuid.Parse(access.UserId)
		if err != nil {
			c.JSON(http.StatusUnauthorized, gin.H{"error": "This access link is invalid or expired"})
			return
		}
		var user models.User
		if err := db.Where("user_id = ?", userID).First(&user).Error; err != nil || user.Role != "dn_merchant" {
			c.JSON(http.StatusForbidden, gin.H{"error": "DN Merchant access is required"})
			return
		}

		accessToken, err := generateAccessToken(user)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate token"})
			return
		}
		refreshToken, err := generateRefreshTokenWithDB(db, user.UserId.String())
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to generate refresh token"})
			return
		}

		c.JSON(http.StatusOK, gin.H{
			"token":        accessToken,
			"refreshToken": refreshToken,
			"role":         user.Role,
			"userId":       user.UserId.String(),
			"name":         user.Name,
			"childIDs":     user.ChildIDs,
			"productId":    access.ProductID,
		})
	}
}

// GetProductForCostingAccess loads a product the same way GetByID does
// (full preload), but additionally handles the case where id refers to a
// published *child* row. PublishProduct deliberately creates child rows
// without Fabrics/Trims/Packing/Mis/Other/ItemSets/OrderBreak — they're
// frozen id/order snapshots, not full costing copies. The dn_merchant
// costing-access flow (QR scan -> BeginCostingAccess -> ExchangeCostingAccess)
// resolves the product by the QR's public_id, which belongs to the child row,
// so without this fallback those tables render empty even though the real
// costing detail lives on the original parent product. Kept as its own route
// (not merged into base_controller.go's GetByID) so the generic product
// create/update/get path used by DN/CS costing stays untouched.
//
// GET /products/:id/costing-view
func GetProductForCostingAccess(c *gin.Context) {
	idParam := c.Param("id")
	productID, err := strconv.Atoi(idParam)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid product ID"})
		return
	}

	var product models.Product
	query := preloadProductRelationsForCostingAccess(config.DB)
	if err := query.Where("id = ? AND visibility = ?", productID, true).First(&product).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Product not found"})
		return
	}

	if len(product.Fabrics) == 0 && len(product.Trims) == 0 && len(product.Packing) == 0 &&
		len(product.Mis) == 0 && len(product.Other) == 0 && len(product.ItemSets) == 0 &&
		len(product.OrderBreak) == 0 {

		var parent models.Product
		found := config.DB.
			Where("visibility = ? AND child_id @> to_jsonb(?::int)", true, productID).
			First(&parent).Error == nil

		if found {
			var parentDetail models.Product
			if err := preloadProductRelationsForCostingAccess(config.DB).
				Where("id = ?", parent.ID).
				First(&parentDetail).Error; err == nil {
				product.Fabrics = parentDetail.Fabrics
				product.Trims = parentDetail.Trims
				product.Packing = parentDetail.Packing
				product.Mis = parentDetail.Mis
				product.Other = parentDetail.Other
				product.ItemSets = parentDetail.ItemSets
				product.OrderBreak = parentDetail.OrderBreak
				product.Feasibility = parentDetail.Feasibility
				product.FeasibilitySub = parentDetail.FeasibilitySub
			}
		}
	}

	c.JSON(http.StatusOK, product)
}

// preloadProductRelationsForCostingAccess mirrors preloadProductRelations in
// base_controller.go. Duplicated (rather than exported/reused) to keep this
// costing-access read path fully independent of base_controller.go.
func preloadProductRelationsForCostingAccess(query *gorm.DB) *gorm.DB {
	return query.
		Preload("Fabrics", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Fabrics.SupplierDataModel", "category = ?", "fabric").
		Preload("Fabrics.PIList").
		Preload("Fabrics.PIData").
		Preload("Fabrics.CadInformationModel").
		Preload("Fabrics.IeInformationModel").
		Preload("Trims", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Trims.SupplierDataModel", "category IN ?", []string{"trim", "stitching trim"}).
		Preload("Trims.PIList").
		Preload("Trims.PIData").
		Preload("Trims.CadInformationModel").
		Preload("Trims.IeInformationModel").
		Preload("Packing", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Packing.SupplierDataModel", "category = ?", "packing").
		Preload("Packing.PIList").
		Preload("Packing.PIData").
		Preload("Packing.CadInformationModel").
		Preload("Packing.IeInformationModel").
		Preload("Mis", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Mis.SupplierDataModel", "category IN ?", []string{"mis", "subcontracting"}).
		Preload("Mis.PIList").
		Preload("Mis.PIData").
		Preload("Mis.CadInformationModel").
		Preload("Mis.IeInformationModel").
		Preload("Other", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Other.SupplierDataModel", "category IN ?", []string{"other", "other charge"}).
		Preload("Other.PIList").
		Preload("Other.PIData").
		Preload("Other.CadInformationModel").
		Preload("Other.IeInformationModel").
		Preload("ItemSets", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("OrderBreak", func(db *gorm.DB) *gorm.DB {
			return db.Order("created_at ASC")
		}).
		Preload("Feasibility").
		Preload("FeasibilitySub")
}
