package controllers

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// nominationSections are the cost sheet sections a nomination pick may be
// asked for.
var nominationSections = map[string]bool{
	string(models.ItemCategoryFabric): true, string(models.ItemCategoryTrim): true,
	string(models.ItemCategoryPacking): true, string(models.ItemCategoryMis): true,
	string(models.ItemCategoryOther): true,
}

// nominationPickDTO is one asked-for line's pick.
type nominationPickDTO struct {
	Section  string `json:"section"`
	Category string `json:"category"`
	models.NominationPick
}

// GetBuyerNominationPicks handles GET
// /api/v0.1/buyers/:id/nomination-picks?brand=&date=&item=section:category
// (item repeated): for each item, what the buyer's Nominated items say for
// a line of that section and category (category may be empty: the
// section's material-group and ALL rules): the one nominated supplier
// (type single), or the several the merchandiser picks from (multiple).
// Cost Details' Add popups pre-fill Source and Developer Supplier from it.
func GetBuyerNominationPicks(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireBuyerAccess(c, claims, id) {
		return
	}
	date := strings.TrimSpace(c.Query("date"))
	if date == "" {
		date = time.Now().Format("2006-01-02")
	} else if _, err := time.Parse("2006-01-02", date); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_date", "date must be YYYY-MM-DD")
		return
	}
	rows, err := models.LoadBuyerNominations(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	brand := strings.TrimSpace(c.Query("brand"))
	out := []nominationPickDTO{}
	for _, item := range c.QueryArray("item") {
		section, category, _ := strings.Cut(item, ":")
		section, category = strings.ToLower(strings.TrimSpace(section)), strings.TrimSpace(category)
		if !nominationSections[section] {
			httpx.Fail(c, http.StatusBadRequest, "invalid_item",
				"item must be section:category, section one of fabric, trim, packing, mis, other")
			return
		}
		t := models.NominationTarget{Section: models.ItemCategory(section), Brand: brand, Date: date}
		if category != "" {
			t.Categories = []string{category}
		}
		pick, _ := models.PickNomination(rows, t)
		if pick.Suppliers == nil {
			pick.Suppliers = []models.NominationCandidate{}
		}
		out = append(out, nominationPickDTO{Section: section, Category: category, NominationPick: pick})
	}
	c.JSON(http.StatusOK, gin.H{"picks": out})
}

// supplierBuyerNominationDTO is one buyer nominated item naming a supplier.
type supplierBuyerNominationDTO struct {
	NominationID       uint    `json:"nominationId"`
	BuyerID            uint    `json:"buyerId"`
	BuyerCode          string  `json:"buyerCode"`
	BuyerName          string  `json:"buyerName"`
	ItemCategory       string  `json:"itemCategory"`
	Brand              string  `json:"brand"`
	CostPerUnit        float64 `json:"costPerUnit"`
	Currency           string  `json:"currency"`
	ValidityDate       string  `json:"validityDate"`
	EvidenceURL        string  `json:"evidenceUrl"`
	VerificationStatus string  `json:"verificationStatus"`
	// Expired is true once the validity date has passed: the nomination no
	// longer picks the supplier.
	Expired bool `json:"expired"`
	// NominationType is "single" when the buyer nominates only this
	// supplier for the item and brand, "multiple" when it nominates others
	// too (SupplierCount in all), and "" when the row doesn't nominate
	// (expired, or the supplier isn't on the approved list).
	NominationType string `json:"nominationType" gorm:"-"`
	SupplierCount  int    `json:"supplierCount" gorm:"-"`
}

// supplierDeclaredNominationDTO is a nomination the supplier declared itself
// (the portal's Nomination Configuration, free text): not linked to a buyer
// yet, so it nominates nothing.
type supplierDeclaredNominationDTO struct {
	ID                     uint   `json:"id"`
	ProductCategory        string `json:"productCategory"`
	ProductSubCategory     string `json:"productSubCategory"`
	BuyerName              string `json:"buyerName"`
	Brand                  string `json:"brand"`
	NominationLetterURL    string `json:"nominationLetterUrl"`
	NominationValidityDate string `json:"nominationValidityDate"`
}

// supplierBuyerNominationsDTO is a supplier's nominations: the buyers'
// rows naming it, by buyer name, and the ones it declared itself.
type supplierBuyerNominationsDTO struct {
	Nominations []supplierBuyerNominationDTO    `json:"nominations"`
	Declared    []supplierDeclaredNominationDTO `json:"declared"`
}

// loadSupplierBuyerNominations is supplierID's supplierBuyerNominationsDTO.
func loadSupplierBuyerNominations(db *gorm.DB, supplierID uint) (supplierBuyerNominationsDTO, error) {
	out := supplierBuyerNominationsDTO{}
	if err := db.Table("buyer_nominated_items AS n").
		Joins("JOIN buyers AS b ON b.id = n.buyer_id AND b.deleted_at IS NULL").
		Where("n.deleted_at IS NULL AND n.nominated_supplier_id = ?", supplierID).
		Select(`n.id AS nomination_id, n.buyer_id, b.buyer_code, b.buyer_name, n.item_category, n.brand,
			n.cost_per_unit, n.currency, n.validity_date, n.evidence_url, n.verification_status`).
		Order("LOWER(b.buyer_name) ASC, n.id ASC").Scan(&out.Nominations).Error; err != nil {
		return out, err
	}
	var status string
	if err := db.Model(&models.Supplier{}).Select("status").Where("id = ?", supplierID).
		Scan(&status).Error; err != nil {
		return out, err
	}
	approved := status == models.SupplierStatusActive
	today := time.Now().Format("2006-01-02")

	// How many suppliers each of these buyers nominates per item and brand:
	// the live rows of approved suppliers.
	counts := map[string]int{}
	if approved && len(out.Nominations) > 0 {
		buyerIDs := make([]uint, 0, len(out.Nominations))
		for _, n := range out.Nominations {
			buyerIDs = append(buyerIDs, n.BuyerID)
		}
		var rows []models.BuyerNominatedItem
		if err := db.Where("buyer_id IN ? AND nominated_supplier_id IN (?)", buyerIDs,
			db.Model(&models.Supplier{}).Select("id").Where("status = ?", models.SupplierStatusActive)).
			Find(&rows).Error; err != nil {
			return out, err
		}
		live := rows[:0]
		for _, n := range rows {
			if models.NominationLive(n, today) {
				live = append(live, n)
			}
		}
		counts = models.CountNominatedSuppliers(live)
	}
	for i := range out.Nominations {
		n := &out.Nominations[i]
		n.Expired = n.ValidityDate != "" && n.ValidityDate < today
		if approved && !n.Expired {
			n.SupplierCount = counts[models.NominationShareKey(n.BuyerID, n.ItemCategory, n.Brand)]
			n.NominationType = models.NominationType(n.SupplierCount)
		}
	}
	if err := db.Model(&models.SupplierNomination{}).Where("supplier_id = ?", supplierID).
		Order("id ASC").Find(&out.Declared).Error; err != nil {
		return out, err
	}
	if out.Nominations == nil {
		out.Nominations = []supplierBuyerNominationDTO{}
	}
	if out.Declared == nil {
		out.Declared = []supplierDeclaredNominationDTO{}
	}
	return out, nil
}

// GetSupplierBuyerNominations handles GET
// /api/v0.1/suppliers/:id/buyer-nominations: the buyers that nominate the
// supplier (their Nominated items rows naming it, by buyer name, each with
// whether the supplier is the buyer's single or one of multiple nominated
// suppliers for that item), and the nominations the supplier declared
// itself that no one has linked to a buyer yet.
func GetSupplierBuyerNominations(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}
	out, err := loadSupplierBuyerNominations(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// supplierBuyerNominationInput is one row of the supplier page's
// Nomination Configuration grid: a buyer nominating the supplier.
type supplierBuyerNominationInput struct {
	// NominationID is the row being kept; 0 adds one.
	NominationID uint    `json:"nominationId"`
	BuyerID      uint    `json:"buyerId"`
	ItemCategory string  `json:"itemCategory"`
	Brand        string  `json:"brand"`
	CostPerUnit  float64 `json:"costPerUnit"`
	Currency     string  `json:"currency"`
	ValidityDate string  `json:"validityDate"`
	EvidenceURL  string  `json:"evidenceUrl"`
	// DeclaredID is the supplier-declared nomination this row links to the
	// buyer: it is removed from the declared ones.
	DeclaredID uint `json:"declaredId"`
}

// ReplaceSupplierBuyerNominations handles PUT
// /api/v0.1/suppliers/:id/buyer-nominations: the supplier page's side of
// the buyers' Nominated items. The body's rows become the supplier's
// nominations across buyers: rows with a nominationId are updated, rows
// without one added and the supplier's rows the body leaves out removed.
// They are the very rows the buyers' profiles list. Each touched buyer's
// version moves on, so a buyer form opened earlier is asked to reload
// rather than overwrite them. Only a supplier on the approved supplier list
// may be nominated, as on the buyer's side. The rows are the buyers': the
// caller needs to see the supplier and to reach each buyer (with
// buyer:write, as on the buyer's side), not to edit the supplier itself
// (an external supplier's row belongs to its own login).
func ReplaceSupplierBuyerNominations(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if !requireSupplierAccess(c, claims, id) {
		return
	}
	var req struct {
		Nominations []supplierBuyerNominationInput `json:"nominations"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var supplier models.Supplier
	if err := config.DB.Select("id", "supplier_name", "status", "approved_by_name", "approved_by_role", "approved_at").
		Take(&supplier, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if len(req.Nominations) > 0 && supplier.Status != models.SupplierStatusActive {
		httpx.Fail(c, http.StatusConflict, "supplier_not_approved",
			"only a supplier on the approved supplier list can be nominated")
		return
	}

	buyerIDs := make([]uint, 0, len(req.Nominations))
	for _, in := range req.Nominations {
		if in.BuyerID != 0 {
			buyerIDs = append(buyerIDs, in.BuyerID)
		}
	}
	var buyers []models.Buyer
	if len(buyerIDs) > 0 {
		if err := config.DB.Preload("Brands").
			Select("id", "buyer_name", "ou_id", "ou_name", "ou_gid").
			Where("id IN ?", buyerIDs).Find(&buyers).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}
	byID := make(map[uint]*models.Buyer, len(buyers))
	for i := range buyers {
		b := &buyers[i]
		if !groupRowVisible(c, claims, b.OUId, b.OUGid) {
			forbidCostSheetAction(c)
			return
		}
		byID[b.ID] = b
	}

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		var stored []models.BuyerNominatedItem
		if err := tx.Where("nominated_supplier_id = ?", id).Find(&stored).Error; err != nil {
			return err
		}
		existing := make(map[uint]models.BuyerNominatedItem, len(stored))
		for _, n := range stored {
			existing[n.ID] = n
		}
		var declared []models.SupplierNomination
		if err := tx.Select("id").Where("supplier_id = ?", id).Find(&declared).Error; err != nil {
			return err
		}
		declaredIDs := make(map[uint]bool, len(declared))
		for _, d := range declared {
			declaredIDs[d.ID] = true
		}

		rows, errs := supplierNominationRows(req.Nominations, byID, existing, declaredIDs)
		if len(errs) > 0 {
			return &models.ValidationErrors{Errors: errs}
		}

		touched := map[uint]bool{}
		kept := map[uint]bool{}
		for i := range rows {
			row := &rows[i]
			in := req.Nominations[i]
			b := byID[row.BuyerID]
			row.OUId, row.OUName, row.OUGid = b.OUId, b.OUName, b.OUGid
			row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
			sid := id
			row.NominatedSupplierID = &sid
			row.FillFromSupplier(&supplier)
			touched[row.BuyerID] = true
			if row.ID != 0 {
				kept[row.ID] = true
				touched[existing[row.ID].BuyerID] = true
				row.Version++
				if err := tx.Save(row).Error; err != nil {
					return err
				}
			} else {
				row.Visibility, row.Version = true, 1
				row.CreatedByName, row.CreatedByRole = claims.Name, claims.Role
				if err := tx.Create(row).Error; err != nil {
					return err
				}
			}
			if in.DeclaredID != 0 {
				if err := tx.Delete(&models.SupplierNomination{}, in.DeclaredID).Error; err != nil {
					return err
				}
			}
		}
		for _, n := range stored {
			if kept[n.ID] {
				continue
			}
			if err := tx.Delete(&models.BuyerNominatedItem{}, n.ID).Error; err != nil {
				return err
			}
			touched[n.BuyerID] = true
		}
		// The change history, and review flags for what changed (#1918).
		var after []models.BuyerNominatedItem
		if err := tx.Where("nominated_supplier_id = ?", id).Find(&after).Error; err != nil {
			return err
		}
		if err := models.RecordNominationChanges(tx, stored, after, models.NominationActor{
			Name: claims.Name, Role: claims.Role, Via: models.NominationViaSupplier,
		}); err != nil {
			return err
		}
		if len(touched) == 0 {
			return nil
		}
		ids := make([]uint, 0, len(touched))
		for b := range touched {
			ids = append(ids, b)
		}
		return tx.Model(&models.Buyer{}).Where("id IN ?", ids).UpdateColumns(map[string]any{
			"version":         gorm.Expr("version + 1"),
			"updated_by_name": claims.Name,
			"updated_by_role": claims.Role,
			"updated_at":      time.Now(),
		}).Error
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := loadSupplierBuyerNominations(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// supplierNominationRows checks the grid's rows and turns them into
// nominated items (an existing row keeps its stored fields): each names a
// buyer (in buyers), an Item / process, a brand of that buyer or none, and
// at most once a buyer + item + brand; nominationId and declaredId must be
// the supplier's own.
func supplierNominationRows(in []supplierBuyerNominationInput, buyers map[uint]*models.Buyer,
	existing map[uint]models.BuyerNominatedItem, declared map[uint]bool) ([]models.BuyerNominatedItem, []models.FieldValidationError) {
	var errs []models.FieldValidationError
	fail := func(i int, field, tag, msg string) {
		errs = append(errs, models.FieldValidationError{
			Field: "nominations[" + strconv.Itoa(i) + "]." + field, Tag: tag, Message: msg})
	}
	rows := make([]models.BuyerNominatedItem, len(in))
	seen := map[string]bool{}
	seenDeclared := map[uint]bool{}
	for i, n := range in {
		row := &rows[i]
		if n.NominationID != 0 {
			stored, ok := existing[n.NominationID]
			if !ok {
				fail(i, "nominationId", "exists", "the nomination is not one of this supplier's")
				continue
			}
			*row = stored
		}
		b, ok := buyers[n.BuyerID]
		if !ok {
			if n.BuyerID == 0 {
				fail(i, "buyerId", "required", "a buyer is required")
			} else {
				fail(i, "buyerId", "exists", "the buyer does not exist")
			}
			continue
		}
		row.BuyerID = n.BuyerID
		row.ItemCategory = strings.TrimSpace(n.ItemCategory)
		if row.ItemCategory == "" {
			fail(i, "itemCategory", "required", "an item / process is required")
		}
		row.Brand = strings.TrimSpace(n.Brand)
		if row.Brand != "" {
			brand := ""
			for _, br := range b.Brands {
				if strings.EqualFold(strings.TrimSpace(br.BrandName), row.Brand) {
					brand = strings.TrimSpace(br.BrandName)
				}
			}
			if brand == "" {
				fail(i, "brand", "buyer_brand", "the brand must be one of "+b.BuyerName+"'s brands")
			}
			row.Brand = brand
		}
		row.ValidityDate = strings.TrimSpace(n.ValidityDate)
		if row.ValidityDate != "" {
			if _, err := time.Parse("2006-01-02", row.ValidityDate); err != nil {
				fail(i, "validityDate", "isodate", "the validity must be a date (YYYY-MM-DD)")
			}
		}
		row.Currency = strings.ToUpper(strings.TrimSpace(n.Currency))
		row.CostPerUnit = n.CostPerUnit
		if row.CostPerUnit < 0 {
			fail(i, "costPerUnit", "gte", "the cost per unit can't be negative")
		}
		row.EvidenceURL = strings.TrimSpace(n.EvidenceURL)
		if n.DeclaredID != 0 && (!declared[n.DeclaredID] || seenDeclared[n.DeclaredID]) {
			fail(i, "declaredId", "exists", "the declared nomination is not one of this supplier's")
		}
		seenDeclared[n.DeclaredID] = true
		if row.ItemCategory != "" {
			key := models.NominationShareKey(row.BuyerID, row.ItemCategory, row.Brand)
			if seen[key] {
				fail(i, "itemCategory", "unique", b.BuyerName+" already nominates the supplier for this item and brand")
			}
			seen[key] = true
		}
	}
	return rows, errs
}
