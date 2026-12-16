package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"fmt"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm/clause"
)

func ReInsertGroupItems() gin.HandlerFunc {
	return func(ctx *gin.Context) {

		var products []models.Product
		if err := config.DB.
			Where("status IN ?", []string{"400_cs_ceo_approved", "520_pi_add_cs"}).
			Where("deleted_at IS NULL").
			Preload("Fabrics").
			Preload("Trims").
			Preload("Packing").
			Preload("Mis").
			Preload("Other").
			Find(&products).Error; err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}

		resolveStatus := func(itemStatus string) (status string, resolvedItemStatus string) {
			if len(itemStatus) >= 1 && itemStatus[0] == '5' {
				resolvedItemStatus = "600_pq_fixing"
			} else {
				resolvedItemStatus = itemStatus
			}
			if resolvedItemStatus == "600_pq_fixing" {
				status = "submitted"
			} else {
				status = "working_on"
			}
			return
		}

		// raw counts before dedup
		rawCount := map[string]int{
			"fabric": 0, "trim": 0, "packing": 0, "mis": 0, "other": 0,
		}
		for _, p := range products {
			rawCount["fabric"] += len(p.Fabrics)
			rawCount["trim"] += len(p.Trims)
			rawCount["packing"] += len(p.Packing)
			rawCount["mis"] += len(p.Mis)
			rawCount["other"] += len(p.Other)
		}

		// dedup map — key: cs_id|category|item|description
		seen := make(map[string]models.GroupItem)

		addItem := func(key string, gi models.GroupItem) {
			if existing, ok := seen[key]; ok {
				if gi.ItemStatus > existing.ItemStatus {
					seen[key] = gi
				}
			} else {
				seen[key] = gi
			}
		}

		for _, p := range products {

			// --- Fabrics ---
			// Fabric has no description field, use empty string
			for _, f := range p.Fabrics {
				status, itemStatus := resolveStatus(f.Status)
				key := fmt.Sprintf("%d|%s|%s|", p.ID, models.GroupItemCategoryFabric, f.FabricName)
				addItem(key, models.GroupItem{
					CSId:         int(p.ID),
					ItemId:       int(f.ID),
					Category:     models.GroupItemCategoryFabric,
					Item:         strings.TrimSpace(f.FabricName),
					Usn:          strings.TrimSpace(f.Usn),
					Description:  strings.TrimSpace(""),
					OrderNo:      p.OrderNo,
					Quantity:     float32(f.TotalReq),
					QuantityUnit: f.Um,
					Consumption:  float32(f.Yy),
					Price:        float32(f.Price),
					Amount:       float32(f.TotalProjectedAmount),
					Buyer:        p.Buyer,
					Source:       f.Source,
					Style:        p.Style,
					Submitdate:   p.Submitdate,
					Pcddate:      p.Pcddate,
					Shipdate:     p.Shipment,
					Status:       status,
					ItemStatus:   itemStatus,
					BaseModel:    models.BaseModel{UserId: p.UserId, Visibility: true},
				})
			}

			// --- Trims ---
			for _, t := range p.Trims {
				status, itemStatus := resolveStatus(t.Status)
				key := fmt.Sprintf("%d|%s|%s|%s", p.ID, models.GroupItemCategoryStitchingTrim, t.Item, t.Description)
				addItem(key, models.GroupItem{
					CSId:        int(p.ID),
					ItemId:      int(t.ID),
					Category:    models.GroupItemCategoryStitchingTrim,
					Item:        strings.TrimSpace(t.Item),
					Usn:         strings.TrimSpace(t.Usn),
					Description: strings.TrimSpace(t.Description),
					OrderNo:      p.OrderNo,
					Quantity:     float32(t.TotalReq),
					QuantityUnit: t.Um,
					Consumption:  float32(t.Yy),
					Price:        float32(t.Price),
					Amount:       float32(t.TotalProjectedAmount),
					Buyer:        p.Buyer,
					Source:       t.Source,
					Style:        p.Style,
					Submitdate:   p.Submitdate,
					Pcddate:      p.Pcddate,
					Shipdate:     p.Shipment,
					Status:       status,
					ItemStatus:   itemStatus,
					BaseModel:    models.BaseModel{UserId: p.UserId, Visibility: true},
				})
			}

			// --- Packing ---
			for _, pk := range p.Packing {
				status, itemStatus := resolveStatus(pk.Status)
				key := fmt.Sprintf("%d|%s|%s|%s", p.ID, models.GroupItemCategoryPacking, pk.Item, pk.Description)
				addItem(key, models.GroupItem{
					CSId:         int(p.ID),
					ItemId:       int(pk.ID),
					Category:     models.GroupItemCategoryPacking,
					Usn:          pk.Usn,
					Item:         pk.Item,
					Description:  pk.Description,
					OrderNo:      p.OrderNo,
					Quantity:     float32(pk.TotalReq),
					QuantityUnit: pk.Um,
					Consumption:  float32(pk.Yy),
					Price:        float32(pk.Price),
					Amount:       float32(pk.TotalProjectedAmount),
					Buyer:        p.Buyer,
					Source:       pk.Source,
					Style:        p.Style,
					Submitdate:   p.Submitdate,
					Pcddate:      p.Pcddate,
					Shipdate:     p.Shipment,
					Status:       status,
					ItemStatus:   itemStatus,
					BaseModel:    models.BaseModel{UserId: p.UserId, Visibility: true},
				})
			}

			// --- Mis (Subcontracting) ---
			for _, m := range p.Mis {
				status, itemStatus := resolveStatus(m.Status)
				key := fmt.Sprintf("%d|%s|%s|%s", p.ID, models.GroupItemCategorySubcontracting, m.ItemType, m.Description)
				addItem(key, models.GroupItem{
					CSId:         int(p.ID),
					ItemId:       int(m.ID),
					Category:     models.GroupItemCategorySubcontracting,
					Usn:          m.Usn,
					Item:         m.ItemType,
					Description:  m.Description,
					OrderNo:      p.OrderNo,
					Quantity:     float32(m.TotalReq),
					QuantityUnit: m.Um,
					Consumption:  float32(m.Yy),
					Price:        float32(m.Price),
					Amount:       float32(m.TotalProjectedAmount),
					Buyer:        p.Buyer,
					Source:       m.Source,
					Style:        p.Style,
					Submitdate:   p.Submitdate,
					Pcddate:      p.Pcddate,
					Shipdate:     p.Shipment,
					Status:       status,
					ItemStatus:   itemStatus,
					BaseModel:    models.BaseModel{UserId: p.UserId, Visibility: true},
				})
			}

			// --- Other Charge ---
			for _, o := range p.Other {
				status, itemStatus := resolveStatus(o.Status)
				key := fmt.Sprintf("%d|%s|%s|%s", p.ID, models.GroupItemCategoryOtherCharge, o.ItemType, o.Description)
				addItem(key, models.GroupItem{
					CSId:         int(p.ID),
					ItemId:       int(o.ID),
					Category:     models.GroupItemCategoryOtherCharge,
					Usn:          o.Usn,
					Item:         o.ItemType,
					Description:  o.Description,
					OrderNo:      p.OrderNo,
					Quantity:     float32(o.TotalReq),
					QuantityUnit: o.Um,
					Consumption:  float32(o.Yy),
					Price:        float32(o.Price),
					Amount:       float32(o.TotalProjectedAmount),
					Buyer:        p.Buyer,
					Source:       o.Source,
					Style:        p.Style,
					Submitdate:   p.Submitdate,
					Pcddate:      p.Pcddate,
					Shipdate:     p.Shipment,
					Status:       status,
					ItemStatus:   itemStatus,
					BaseModel:    models.BaseModel{UserId: p.UserId, Visibility: true},
				})
			}
		}

		if len(seen) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "no items to insert", "inserted": 0})
			return
		}

		// convert dedup map to slice
		groupItems := make([]models.GroupItem, 0, len(seen))
		for _, v := range seen {
			groupItems = append(groupItems, v)
		}

		// ✅ categoryCount AFTER seen is populated
		categoryCount := make(map[models.GroupItemCategory]int)
		for _, v := range seen {
			categoryCount[v.Category]++
		}

		result := config.DB.Clauses(clause.OnConflict{
			Columns: []clause.Column{
				{Name: "cs_id"},
				{Name: "category"},
				{Name: "item"},
				{Name: "description"},
			},
			DoUpdates: clause.AssignmentColumns([]string{
				"item_id",
				"usn", "quantity", "quantity_unit", "consumption",
				"price", "amount", "item_status", "status", "updated_at",
			}),
		}).CreateInBatches(groupItems, 100)

		if result.Error != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": result.Error.Error()})
			return
		}

		ctx.JSON(http.StatusOK, gin.H{
			"inserted": result.RowsAffected,
			"raw": gin.H{
				"fabric":  rawCount["fabric"],
				"trim":    rawCount["trim"],
				"packing": rawCount["packing"],
				"mis":     rawCount["mis"],
				"other":   rawCount["other"],
				"total":   rawCount["fabric"] + rawCount["trim"] + rawCount["packing"] + rawCount["mis"] + rawCount["other"],
			},
			"after_dedup": gin.H{
				"fabric":         categoryCount[models.GroupItemCategoryFabric],
				"stitching_trim": categoryCount[models.GroupItemCategoryStitchingTrim],
				"packing":        categoryCount[models.GroupItemCategoryPacking],
				"subcontracting": categoryCount[models.GroupItemCategorySubcontracting],
				"other_charge":   categoryCount[models.GroupItemCategoryOtherCharge],
				"total":          len(seen),
			},
		})
	}
}
