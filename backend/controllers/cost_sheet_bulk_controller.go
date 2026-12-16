package controllers

import (
	"fmt"
	"net/http"
	"strings"
	"time"

	models "crud-api/model"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type BulkApproveCostSheetRequest struct {
	ProductIDs  []uint `json:"productIds" binding:"required"`
	Comment     string `json:"comment"`
	ApproveDate string `json:"approveDate"`
	CeoUserName string `json:"ceoUserName"`
}

func BulkApproveCostSheets(db *gorm.DB) gin.HandlerFunc {
	return func(ctx *gin.Context) {
		var req BulkApproveCostSheetRequest
		if err := ctx.ShouldBindJSON(&req); err != nil {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
			return
		}
		if len(req.ProductIDs) == 0 {
			ctx.JSON(http.StatusBadRequest, gin.H{"error": "productIds is required"})
			return
		}

		approveDate := req.ApproveDate
		if approveDate == "" {
			approveDate = time.Now().UTC().Format(time.RFC3339)
		}
		ceoUserName := strings.TrimSpace(req.CeoUserName)
		if ceoUserName == "" {
			ceoUserName = strings.TrimSpace(getUserMetadata(ctx).UserName)
		}

		tx := db.Begin()
		if tx.Error != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": tx.Error.Error()})
			return
		}

		successIDs := []uint{}
		failed := []gin.H{}

		for i, productID := range req.ProductIDs {
			savePoint := fmt.Sprintf("cs_approve_%d", i)
			tx.SavePoint(savePoint)

			if err := approveOneCostSheet(tx, productID, req.Comment, approveDate, ceoUserName); err != nil {
				tx.RollbackTo(savePoint)
				failed = append(failed, gin.H{
					"id":    productID,
					"error": err.Error(),
				})
				continue
			}

			successIDs = append(successIDs, productID)
		}

		if err := tx.Commit().Error; err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}

		ctx.JSON(http.StatusOK, gin.H{
			"successIds":  successIDs,
			"failed":      failed,
			"approved":    len(successIDs),
			"failedCount": len(failed),
		})
	}
}

func approveOneCostSheet(tx *gorm.DB, productID uint, comment, approveDate, ceoUserName string) error {
	var product models.Product
	if err := preloadProductRelations(tx).
		Where("id = ?", productID).
		First(&product).Error; err != nil {
		return err
	}

	if err := tx.Model(&models.Product{}).
		Where("id = ?", productID).
		Updates(map[string]interface{}{
			"status":                 "400_cs_ceo_approved",
			"comment":                comment,
			"submitdate":             approveDate,
			"ceo_submit_date":        approveDate,
			"ceo_user_comment_name":  ceoUserName,
			"ceo_user_name":          ceoUserName,
			"updated_at":             time.Now(),
		}).Error; err != nil {
		return err
	}

	return createGroupItemsForProduct(tx, product, approveDate)
}

func createGroupItemsForProduct(tx *gorm.DB, product models.Product, approveDate string) error {
	groupItems := make([]models.GroupItem, 0)
	add := func(item models.GroupItem) {
		if item.Item == "" && item.Description == "" {
			return
		}
		groupItems = append(groupItems, item)
	}

	base := func() models.GroupItem {
		item := models.GroupItem{
			CSId:       int(product.ID),
			OrderNo:    product.OrderNo,
			Buyer:      product.Buyer,
			Style:      product.Style,
			Pcddate:    product.Pcddate,
			Submitdate: approveDate,
			Shipdate:   product.Shipment,
			Status:     "working_on",
			ItemStatus: "pending",
		}
		item.UserId = product.UserId
		return item
	}

	for _, item := range product.Fabrics {
		gi := base()
		qty := float32(item.TotalReq)
		price := float32(item.Price)
		gi.ItemId = int(item.ID)
		gi.Category = models.GroupItemCategoryFabric
		gi.Usn = item.Usn
		gi.Item = item.FabricName
		gi.Description = strings.TrimSpace(item.Construction + " " + item.Count)
		gi.Quantity = qty
		gi.QuantityUnit = item.Um
		gi.Consumption = float32(item.Yy)
		gi.Price = price
		gi.Amount = qty * price
		gi.Source = item.Source
		add(gi)
	}

	for _, item := range product.Trims {
		gi := base()
		qty := float32(item.TotalReq)
		price := float32(item.Price)
		gi.ItemId = int(item.ID)
		gi.Category = models.GroupItemCategoryStitchingTrim
		gi.Usn = item.Usn
		gi.Item = item.Item
		gi.Description = item.Description
		gi.Quantity = qty
		gi.QuantityUnit = item.Um
		gi.Consumption = float32(item.Yy)
		gi.Price = price
		gi.Amount = qty * price
		gi.Source = item.Source
		add(gi)
	}

	for _, item := range product.Packing {
		gi := base()
		qty := float32(item.TotalReq)
		price := float32(item.Price)
		gi.ItemId = int(item.ID)
		gi.Category = models.GroupItemCategoryPacking
		gi.Usn = item.Usn
		gi.Item = item.Item
		gi.Description = item.Description
		gi.Quantity = qty
		gi.QuantityUnit = item.Um
		gi.Consumption = float32(item.Yy)
		gi.Price = price
		gi.Amount = qty * price
		gi.Source = item.Source
		add(gi)
	}

	for _, item := range product.Mis {
		gi := base()
		qty := float32(item.TotalReq)
		price := float32(item.Price)
		gi.ItemId = int(item.ID)
		gi.Category = models.GroupItemCategorySubcontracting
		gi.Usn = item.Usn
		gi.Item = item.ItemType
		gi.Description = item.Description
		gi.Quantity = qty
		gi.QuantityUnit = item.Um
		gi.Consumption = float32(item.Yy)
		gi.Price = price
		gi.Amount = qty * price
		gi.Source = item.Source
		add(gi)
	}

	for _, item := range product.Other {
		gi := base()
		qty := float32(item.TotalReq)
		price := float32(item.Price)
		gi.ItemId = int(item.ID)
		gi.Category = models.GroupItemCategoryOtherCharge
		gi.Usn = item.Usn
		gi.Item = item.ItemType
		gi.Description = item.Description
		gi.Quantity = qty
		gi.QuantityUnit = item.Um
		gi.Consumption = float32(item.Yy)
		gi.Price = price
		gi.Amount = qty * price
		gi.Source = item.Source
		add(gi)
	}

	if len(groupItems) == 0 {
		return nil
	}

	return tx.Clauses(clause.OnConflict{
		Columns: []clause.Column{
			{Name: "cs_id"},
			{Name: "category"},
			{Name: "item"},
			{Name: "description"},
		},
		DoUpdates: clause.AssignmentColumns([]string{
			"item_id",
			"order_no",
			"usn",
			"quantity",
			"quantity_unit",
			"consumption",
			"price",
			"amount",
			"buyer",
			"source",
			"style",
			"submitdate",
			"pcddate",
			"shipdate",
			"status",
			"item_status",
			"user_id",
			"updated_at",
		}),
	}).Create(&groupItems).Error
}
