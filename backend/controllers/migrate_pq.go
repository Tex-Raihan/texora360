package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"net/http"
	"sort"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func ReInsertPriceQuotations() gin.HandlerFunc {
	return func(ctx *gin.Context) {

		// --- Step 1: Load group items ---
		var groupItems []models.GroupItem
		if err := config.DB.
			Where("deleted_at IS NULL").
			Find(&groupItems).Error; err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "failed to load group items: " + err.Error()})
			return
		}

		// exclude pending, 7xx, 8xx
		shouldInclude := func(itemStatus string) bool {
			if itemStatus == "" || itemStatus == "pending" {
				return false
			}
			if len(itemStatus) >= 1 && (itemStatus[0] == '7' || itemStatus[0] == '8') {
				return false
			}
			return true
		}

		var filteredItems []models.GroupItem
		for _, gi := range groupItems {
			if shouldInclude(gi.ItemStatus) {
				filteredItems = append(filteredItems, gi)
			}
		}

		if len(filteredItems) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "no eligible group items", "inserted": 0})
			return
		}

		// --- Step 2: Load suppliers → name:id map ---
		var suppliers []models.Supplier
		if err := config.DB.
			Where("deleted_at IS NULL").
			Find(&suppliers).Error; err != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": "failed to load suppliers: " + err.Error()})
			return
		}

		supplierNameToID := make(map[string]int)
		for _, s := range suppliers {
			trimmedName := strings.TrimSpace(s.Name)
			if _, exists := supplierNameToID[trimmedName]; !exists {
				supplierNameToID[trimmedName] = int(s.ID)
			}
		}

		// --- Step 3: Load supplier_data_models by FK ---
		var fabricSuppliers, trimSuppliers, packingSuppliers, misSuppliers, otherSuppliers []models.SupplierDataModel

		config.DB.Where("fabric_id IS NOT NULL AND deleted_at IS NULL").Find(&fabricSuppliers)
		config.DB.Where("trim_id IS NOT NULL AND deleted_at IS NULL").Find(&trimSuppliers)
		config.DB.Where("packing_id IS NOT NULL AND deleted_at IS NULL").Find(&packingSuppliers)
		config.DB.Where("mis_id IS NOT NULL AND deleted_at IS NULL").Find(&misSuppliers)
		config.DB.Where("other_id IS NOT NULL AND deleted_at IS NULL").Find(&otherSuppliers)

		fabricSDM := make(map[uint][]models.SupplierDataModel)
		for _, s := range fabricSuppliers {
			if s.FabricID != nil {
				fabricSDM[*s.FabricID] = append(fabricSDM[*s.FabricID], s)
			}
		}
		trimSDM := make(map[uint][]models.SupplierDataModel)
		for _, s := range trimSuppliers {
			if s.TrimID != nil {
				trimSDM[*s.TrimID] = append(trimSDM[*s.TrimID], s)
			}
		}
		packingSDM := make(map[uint][]models.SupplierDataModel)
		for _, s := range packingSuppliers {
			if s.PackingID != nil {
				packingSDM[*s.PackingID] = append(packingSDM[*s.PackingID], s)
			}
		}
		misSDM := make(map[uint][]models.SupplierDataModel)
		for _, s := range misSuppliers {
			if s.MisID != nil {
				misSDM[*s.MisID] = append(misSDM[*s.MisID], s)
			}
		}
		otherSDM := make(map[uint][]models.SupplierDataModel)
		for _, s := range otherSuppliers {
			if s.OtherID != nil {
				otherSDM[*s.OtherID] = append(otherSDM[*s.OtherID], s)
			}
		}

		// --- Step 4: Load source item tables ---
		var fabrics []models.Fabric
		var trims []models.Trim
		var packings []models.Packing
		var misList []models.Mis
		var others []models.Other

		config.DB.Where("deleted_at IS NULL").Find(&fabrics)
		config.DB.Where("deleted_at IS NULL").Find(&trims)
		config.DB.Where("deleted_at IS NULL").Find(&packings)
		config.DB.Where("deleted_at IS NULL").Find(&misList)
		config.DB.Where("deleted_at IS NULL").Find(&others)

		fabricMap := make(map[uint]models.Fabric)
		for _, f := range fabrics {
			fabricMap[f.ID] = f
		}
		trimMap := make(map[uint]models.Trim)
		for _, t := range trims {
			trimMap[t.ID] = t
		}
		packingMap := make(map[uint]models.Packing)
		for _, pk := range packings {
			packingMap[pk.ID] = pk
		}
		misMap := make(map[uint]models.Mis)
		for _, m := range misList {
			misMap[m.ID] = m
		}
		otherMap := make(map[uint]models.Other)
		for _, o := range others {
			otherMap[o.ID] = o
		}

		// --- Step 5: itemDates with correct types ---
		type itemDates struct {
			OrderNo           datatypes.JSON
			UnorderNo         datatypes.JSON
			AuditSubmitDate   string
			CeoApproveDate    string
			AuditSendBackDate string
			CeoSendBackDate   string
		}

		getItemDates := func(category models.GroupItemCategory, itemId uint) itemDates {
			switch category {
			case models.GroupItemCategoryFabric:
				if f, ok := fabricMap[itemId]; ok {
					return itemDates{
						OrderNo:           f.OrderNo,
						UnorderNo:         f.UnorderNo,
						AuditSubmitDate:   f.AuditSubmitDate,
						CeoApproveDate:    f.CeoApproveDate,
						AuditSendBackDate: f.AuditSendBackDate,
						CeoSendBackDate:   f.CeoSendBackDate,
					}
				}
			case models.GroupItemCategoryStitchingTrim:
				if t, ok := trimMap[itemId]; ok {
					return itemDates{
						OrderNo:           t.OrderNo,
						UnorderNo:         t.UnorderNo,
						AuditSubmitDate:   t.AuditSubmitDate,
						CeoApproveDate:    t.CeoApproveDate,
						AuditSendBackDate: t.AuditSendBackDate,
						CeoSendBackDate:   t.CeoSendBackDate,
					}
				}
			case models.GroupItemCategoryPacking:
				if pk, ok := packingMap[itemId]; ok {
					return itemDates{
						OrderNo:           pk.OrderNo,
						UnorderNo:         pk.UnorderNo,
						AuditSubmitDate:   pk.AuditSubmitDate,
						CeoApproveDate:    pk.CeoApproveDate,
						AuditSendBackDate: pk.AuditSendBackDate,
						CeoSendBackDate:   pk.CeoSendBackDate,
					}
				}
			case models.GroupItemCategorySubcontracting:
				if m, ok := misMap[itemId]; ok {
					return itemDates{
						OrderNo:           m.OrderNo,
						UnorderNo:         m.UnorderNo,
						AuditSubmitDate:   m.AuditSubmitDate,
						CeoApproveDate:    m.CeoApproveDate,
						AuditSendBackDate: m.AuditSendBackDate,
						CeoSendBackDate:   m.CeoSendBackDate,
					}
				}
			case models.GroupItemCategoryOtherCharge:
				if o, ok := otherMap[itemId]; ok {
					return itemDates{
						OrderNo:           o.OrderNo,
						UnorderNo:         o.UnorderNo,
						AuditSubmitDate:   o.AuditSubmitDate,
						CeoApproveDate:    o.CeoApproveDate,
						AuditSendBackDate: o.AuditSendBackDate,
						CeoSendBackDate:   o.CeoSendBackDate,
					}
				}
			}
			return itemDates{}
		}

		getSDMForItem := func(category models.GroupItemCategory, itemId uint) []models.SupplierDataModel {
			switch category {
			case models.GroupItemCategoryFabric:
				return fabricSDM[itemId]
			case models.GroupItemCategoryStitchingTrim:
				return trimSDM[itemId]
			case models.GroupItemCategoryPacking:
				return packingSDM[itemId]
			case models.GroupItemCategorySubcontracting:
				return misSDM[itemId]
			case models.GroupItemCategoryOtherCharge:
				return otherSDM[itemId]
			}
			return nil
		}

		// Key: category|item|description|last_order_no_list (sorted)
		type pqGroupKey struct {
			Category    string
			Item        string
			Description string
			LastOrders  string // sorted, joined
		}

		// Load existing pq_ids to reuse
		var existingPQs []models.PriceQuotation
		config.DB.Select("pq_id, category, item, description, order_no").
			Where("deleted_at IS NULL AND pq_id > 0").
			Find(&existingPQs)

		existingPQIdMap := make(map[string]int) // key → pq_id
		for _, pq := range existingPQs {
			lastOrders := extractLastOrderList(pq.OrderNo)
			key := buildPQGroupKey(string(pq.Category), pq.Item, pq.Description, lastOrders)
			if _, exists := existingPQIdMap[key]; !exists {
				existingPQIdMap[key] = pq.PQId
			}
		}

		// Get current max pq_id
		var maxPQId int
		config.DB.Model(&models.PriceQuotation{}).
			Select("COALESCE(MAX(pq_id), 0)").
			Row().Scan(&maxPQId)

		newPQIdMap := make(map[string]int) // key → assigned pq_id

		// --- Step 6: Build PQ rows ---
		seen := make(map[string]models.PriceQuotation)

		for _, gi := range filteredItems {
			sdmList := getSDMForItem(gi.Category, uint(gi.ItemId))
			if len(sdmList) == 0 {
				continue
			}

			dates := getItemDates(gi.Category, uint(gi.ItemId))

			orderNo := dates.OrderNo
			if len(orderNo) == 0 || string(orderNo) == "null" {
				orderNo = datatypes.JSON(`[[]]`)
			}
			unorderNo := dates.UnorderNo
			if len(unorderNo) == 0 || string(unorderNo) == "null" {
				unorderNo = datatypes.JSON(`[[]]`)
			}

			//resolve pq_id for this group
			lastOrderList := extractLastOrderList(dates.OrderNo)
			groupKey := buildPQGroupKey(string(gi.Category), gi.Item, gi.Description, lastOrderList)

			assignedPQId, exists := newPQIdMap[groupKey]
			if !exists {
				// check existing in DB first
				if dbPQId, found := existingPQIdMap[groupKey]; found {
					assignedPQId = dbPQId
				} else {
					maxPQId++
					assignedPQId = maxPQId
				}
				newPQIdMap[groupKey] = assignedPQId
			}

			for _, sdm := range sdmList {
				trimmedSupplierName := strings.TrimSpace(sdm.Name)
				supplierID := supplierNameToID[trimmedSupplierName]

				key := fmt.Sprintf("%d|%d|%s|%s|%s|%d",
					gi.ID, gi.ItemId, gi.Category, gi.Item, gi.Description, supplierID)

				pq := models.PriceQuotation{
					PQId:             assignedPQId,
					CSId:             gi.CSId,
					GroupId:          int(gi.ID),
					ItemId:           gi.ItemId,
					Category:         string(gi.Category),
					Item:             gi.Item,
					Description:      gi.Description,
					Usn:              sdm.Usn,
					Supplier:         trimmedSupplierName,
					SupplierId:       supplierID,
					Qty:              sdm.Qty,
					Uom:              sdm.Uom,
					SupOfferPrice:    sdm.SupOfferPrice,
					OfferPrice:       sdm.OfferPrice,
					TotalValue:       sdm.TotalValue,
					Remarks:          sdm.Remarks,
					PriceReceiveDate: sdm.PriceReceiveDate,
					Comment:          sdm.Comment,
					Role:             sdm.Role,
					Target:           sdm.Target,
					CeoComment:       sdm.CeoComment,
					QualityRequi:     sdm.QualityRequi,
					TestRequi:        sdm.TestRequi,
					CertificateRequi: sdm.CertificateRequi,
					NominatedStatus:  sdm.NominatedStatus,
					BuyerReqDocs:     sdm.BuyerReqDocs,
					TraceabilityDocs: sdm.TraceabilityDocs,
					RepeatedItems:    sdm.RepeatedItems,
					RepeatedStyle:    sdm.RepeatedStyle,
					UserRole:         sdm.UserRole,
					UserName:         sdm.UserName,
					DeliveryDate:     sdm.DeliveryDate,
					Rating:           sdm.Rating,
					AuditPrice:       sdm.AuditPrice,
					AuditComment:     sdm.AuditComment,
					ApprovedPrice:    sdm.ApprovedPrice,
					Status:           gi.ItemStatus,

					// from source item table
					OrderNo:           orderNo,
					UnorderNo:         unorderNo,
					AuditSubmitDate:   dates.AuditSubmitDate,
					CeoApproveDate:    dates.CeoApproveDate,
					AuditSendBackDate: dates.AuditSendBackDate,
					CeoSendBackDate:   dates.CeoSendBackDate,

					UploadMaterialPhoto:     sdm.UploadMaterialPhoto,
					UploadBuyerCom:          sdm.UploadBuyerCom,
					UploadDataSheet:         sdm.UploadDataSheet,
					UploadDevBooking:        sdm.UploadDevBooking,
					UploadItemsRef:          sdm.UploadItemsRef,
					UploadQuotationImageUrl: sdm.UploadQuotationImageUrl,

					BaseModel: models.BaseModel{UserId: gi.UserId, Visibility: true},
				}
				seen[key] = pq

			}
		}

		if len(seen) == 0 {
			ctx.JSON(http.StatusOK, gin.H{"message": "no price quotations to insert", "inserted": 0})
			return
		}

		pqItems := make([]models.PriceQuotation, 0, len(seen))
		for _, v := range seen {
			pqItems = append(pqItems, v)
		}

		result := config.DB.Clauses(clause.OnConflict{
			Columns: []clause.Column{
				{Name: "cs_id"},
				{Name: "group_id"},
				{Name: "item_id"},
				{Name: "category"},
				{Name: "item"},
				{Name: "description"},
				{Name: "supplier_id"},
			},
			DoUpdates: clause.Assignments(func() map[string]interface{} {
				m := map[string]interface{}{}
				for _, col := range []string{
					"pq_id", "status", "supplier", "supplier_id", "usn",
					"qty", "uom", "sup_offer_price", "offer_price",
					"total_value", "remarks", "price_receive_date",
					"comment", "role", "target", "ceo_comment",
					"quality_requi", "test_requi", "certificate_requi",
					"nominated_status", "buyer_req_docs", "traceability_docs",
					"repeated_items", "repeated_style", "user_role", "user_name",
					"delivery_date", "rating", "audit_price", "audit_comment",
					"approved_price", "audit_submit_date", "ceo_approve_date",
					"audit_send_back_date", "ceo_send_back_date",
					"upload_material_photo", "upload_buyer_com", "upload_data_sheet",
					"upload_dev_booking", "upload_items_ref", "upload_quotation_image_url",
					"updated_at",
				} {
					m[col] = gorm.Expr("EXCLUDED." + col)
				}
				// 👇 force jsonb columns explicitly
				m["order_no"] = gorm.Expr("EXCLUDED.order_no")
				m["unorder_no"] = gorm.Expr("EXCLUDED.unorder_no")
				return m
			}()),
		}).CreateInBatches(pqItems, 100)

		if result.Error != nil {
			ctx.JSON(http.StatusInternalServerError, gin.H{"error": result.Error.Error()})
			return
		}

		ctx.JSON(http.StatusOK, gin.H{
			"inserted":    result.RowsAffected,
			"total_built": len(pqItems),
		})
	}
}

func VerifyPriceQuotations() gin.HandlerFunc {
	return func(ctx *gin.Context) {

		// --- PQ counts by category ---
		type CategoryCount struct {
			Category string `json:"category"`
			Count    int    `json:"count"`
		}

		var pqCounts []CategoryCount
		config.DB.Model(&models.PriceQuotation{}).
			Select("category, COUNT(*) as count").
			Where("deleted_at IS NULL").
			Group("category").
			Scan(&pqCounts)

		// --- Group item counts (eligible only) ---
		var groupItemCounts []CategoryCount
		config.DB.Model(&models.GroupItem{}).
			Select("category, COUNT(*) as count").
			Where("deleted_at IS NULL").
			Where("item_status != 'pending' AND item_status != ''").
			Where("LEFT(item_status, 1) NOT IN ('7', '8')").
			Group("category").
			Scan(&groupItemCounts)

		// --- SDM counts by category ---
		type SDMCount struct {
			Category string `json:"category"`
			Count    int    `json:"count"`
		}

		var sdmFabric, sdmTrim, sdmPacking, sdmMis, sdmOther int64

		config.DB.Raw(`SELECT COUNT(*) FROM supplier_data_models s
    JOIN fabrics i ON i.id = s.fabric_id AND i.deleted_at IS NULL
    WHERE s.deleted_at IS NULL`).Scan(&sdmFabric)

		config.DB.Raw(`SELECT COUNT(*) FROM supplier_data_models s
    JOIN trims i ON i.id = s.trim_id AND i.deleted_at IS NULL
    WHERE s.deleted_at IS NULL`).Scan(&sdmTrim)

		config.DB.Raw(`SELECT COUNT(*) FROM supplier_data_models s
    JOIN packings i ON i.id = s.packing_id AND i.deleted_at IS NULL
    WHERE s.deleted_at IS NULL`).Scan(&sdmPacking)

		config.DB.Raw(`SELECT COUNT(*) FROM supplier_data_models s
    JOIN mis i ON i.id = s.mis_id AND i.deleted_at IS NULL
    WHERE s.deleted_at IS NULL`).Scan(&sdmMis)

		config.DB.Raw(`SELECT COUNT(*) FROM supplier_data_models s
    JOIN others i ON i.id = s.other_id AND i.deleted_at IS NULL
    WHERE s.deleted_at IS NULL`).Scan(&sdmOther)

		// --- Supplier match check: PQ rows where supplier_id = 0 ---
		var unmatchedSuppliers int64
		config.DB.Model(&models.PriceQuotation{}).
			Where("deleted_at IS NULL AND supplier_id = 0").
			Count(&unmatchedSuppliers)

		// --- Sample unmatched supplier names ---
		type UnmatchedRow struct {
			Supplier string `json:"supplier"`
			Count    int    `json:"count"`
		}
		var unmatchedRows []UnmatchedRow
		config.DB.Model(&models.PriceQuotation{}).
			Select("supplier, COUNT(*) as count").
			Where("deleted_at IS NULL AND supplier_id = 0").
			Group("supplier").
			Order("count DESC").
			Limit(10).
			Scan(&unmatchedRows)

		// --- Group items with no PQ inserted ---
		type MissingPQ struct {
			CSId     int    `json:"csId"`
			Category string `json:"category"`
			Item     string `json:"item"`
			Status   string `json:"itemStatus"`
		}
		var missingPQ []MissingPQ
		config.DB.Raw(`
			SELECT gi.cs_id, gi.category, gi.item, gi.item_status
			FROM group_items gi
			WHERE gi.deleted_at IS NULL
			  AND gi.item_status != 'pending'
			  AND gi.item_status != ''
			  AND LEFT(gi.item_status, 1) NOT IN ('7', '8')
			  AND NOT EXISTS (
			    SELECT 1 FROM price_quotations pq
			    WHERE pq.deleted_at IS NULL
			      AND pq.group_id = gi.id
			  )
			LIMIT 20
		`).Scan(&missingPQ)

		// --- Total counts ---
		var totalPQ, totalGroupItems int64
		config.DB.Model(&models.PriceQuotation{}).Where("deleted_at IS NULL").Count(&totalPQ)
		config.DB.Model(&models.GroupItem{}).Where("deleted_at IS NULL").Count(&totalGroupItems)

		ctx.JSON(http.StatusOK, gin.H{
			"total": gin.H{
				"price_quotations": totalPQ,
				"group_items":      totalGroupItems,
			},
			"pq_by_category":                   pqCounts,
			"eligible_group_items_by_category": groupItemCounts,
			"sdm_counts": gin.H{
				"fabric":  sdmFabric,
				"trim":    sdmTrim,
				"packing": sdmPacking,
				"mis":     sdmMis,
				"other":   sdmOther,
			},
			"supplier_match": gin.H{
				"unmatched_count": unmatchedSuppliers,
				"unmatched_names": unmatchedRows,
			},
			"group_items_missing_pq": missingPQ,
		})
	}
}

func extractLastOrderList(orderNoJSON datatypes.JSON) []string {
	if len(orderNoJSON) == 0 {
		return []string{}
	}
	var data [][]string
	if err := json.Unmarshal(orderNoJSON, &data); err != nil || len(data) == 0 {
		return []string{}
	}
	last := data[len(data)-1]
	// handle empty last list
	if len(last) == 0 {
		return []string{}
	}
	sorted := make([]string, len(last))
	copy(sorted, last)
	sort.Strings(sorted)
	return sorted
}

func buildPQGroupKey(category, item, description string, lastOrders []string) string {
	return fmt.Sprintf("%s|%s|%s|%s",
		strings.ToLower(strings.TrimSpace(category)),
		strings.TrimSpace(item),
		strings.TrimSpace(description),
		strings.Join(lastOrders, ","),
	)
}
