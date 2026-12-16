package models

import "gorm.io/gorm"

// buyer_registry.go: the single list of a buyer's grids. Preload, the PUT
// replace, the section saves, group moves (controllers/access_controller.go)
// and AutoMigrate (config/database.go) all go through BuyerGrids. Adding a
// grid is therefore a struct in buyer_grids.go, a slice field on Buyer and
// one line here.

// BuyerGrid describes one repeating grid of the buyer form.
type BuyerGrid struct {
	// Key is the grid's JSON key on Buyer, e.g. "contacts".
	Key string
	// Field is the Go field name on Buyer, which is the Preload name.
	Field string
	// Section is the form section the grid belongs to (BuyerSection*).
	Section string

	model   func() any
	replace func(tx *gorm.DB, b *Buyer) error
	copy    func(dst, src *Buyer)
	count   func(b *Buyer) int
}

// Model returns a new zero row of the grid, for AutoMigrate and deletes.
func (g BuyerGrid) Model() any { return g.model() }

// Replace makes the grid's stored rows exactly b's rows. A row carrying the
// id of one of b's stored rows updates it in place and keeps its id. Other
// rows are inserted, and stored rows that are left out are soft-deleted.
func (g BuyerGrid) Replace(tx *gorm.DB, b *Buyer) error { return g.replace(tx, b) }

// Copy sets dst's rows of this grid to src's.
func (g BuyerGrid) Copy(dst, src *Buyer) { g.copy(dst, src) }

// Count is the number of rows b holds in this grid.
func (g BuyerGrid) Count(b *Buyer) int { return g.count(b) }

// buyerRow is a grid row: it embeds BuyerChildBase.
type buyerRow interface {
	attachTo(b *Buyer)
	childBase() *BuyerChildBase
}

func buyerGrid[T any, PT interface {
	*T
	buyerRow
}](key, field, section string, rows func(b *Buyer) *[]T) BuyerGrid {
	return BuyerGrid{
		Key: key, Field: field, Section: section,
		model: func() any { return new(T) },
		replace: func(tx *gorm.DB, b *Buyer) error {
			// Rows keep their id across saves (spec: stable child-row
			// identities), so that orders can point at a brand row. An
			// incoming row whose id is one of b's stored rows updates that
			// row. Any other row is inserted as new. Stored rows that are
			// left out are deleted.
			var stored []T
			if err := tx.Where("buyer_id = ?", b.ID).Find(&stored).Error; err != nil {
				return err
			}
			prev := make(map[uint]BaseModel, len(stored))
			for i := range stored {
				base := PT(&stored[i]).childBase()
				prev[base.ID] = base.BaseModel
			}

			list := rows(b)
			kept := make([]uint, 0, len(*list))
			var updates []*T
			for i := range *list {
				row := PT(&(*list)[i])
				id := row.childBase().ID
				row.attachTo(b)
				old, ok := prev[id]
				if !ok || id == 0 {
					continue
				}
				delete(prev, id) // a repeated id updates the row only once
				base := row.childBase()
				base.ID = id
				base.CreatedAt = old.CreatedAt
				base.CreatedByName, base.CreatedByRole = old.CreatedByName, old.CreatedByRole
				base.Version = old.Version + 1
				kept = append(kept, id)
				updates = append(updates, &(*list)[i])
			}

			gone := tx.Where("buyer_id = ?", b.ID)
			if len(kept) > 0 {
				gone = gone.Where("id NOT IN ?", kept)
			}
			if err := gone.Delete(new(T)).Error; err != nil {
				return err
			}
			for _, row := range updates {
				if err := tx.Where("buyer_id = ?", b.ID).Select("*").Omit("deleted_at").Updates(row).Error; err != nil {
					return err
				}
			}

			var fresh []T
			for i := range *list {
				if PT(&(*list)[i]).childBase().ID == 0 {
					fresh = append(fresh, (*list)[i])
				}
			}
			if len(fresh) == 0 {
				return nil
			}
			if err := tx.Create(&fresh).Error; err != nil {
				return err
			}
			// Hand the new rows (with their ids) back to b, in order.
			n := 0
			for i := range *list {
				if PT(&(*list)[i]).childBase().ID == 0 {
					(*list)[i] = fresh[n]
					n++
				}
			}
			return nil
		},
		copy:  func(dst, src *Buyer) { *rows(dst) = *rows(src) },
		count: func(b *Buyer) int { return len(*rows(b)) },
	}
}

// BuyerGrids lists every grid in form order.
var BuyerGrids = []BuyerGrid{
	// Identity & Contacts
	buyerGrid[BuyerBrand]("brands", "Brands", BuyerSectionIdentity, func(b *Buyer) *[]BuyerBrand { return &b.Brands }),
	buyerGrid[BuyerContact]("contacts", "Contacts", BuyerSectionIdentity, func(b *Buyer) *[]BuyerContact { return &b.Contacts }),
	buyerGrid[BuyerShippingDestination]("shippingDestinations", "ShippingDestinations", BuyerSectionIdentity, func(b *Buyer) *[]BuyerShippingDestination { return &b.ShippingDestinations }),
	buyerGrid[BuyerDocument]("documents", "Documents", BuyerSectionIdentity, func(b *Buyer) *[]BuyerDocument { return &b.Documents }),
	buyerGrid[BuyerBusinessInfo]("businessInfo", "BusinessInfo", BuyerSectionIdentity, func(b *Buyer) *[]BuyerBusinessInfo { return &b.BusinessInfo }),
	buyerGrid[BuyerSizeList]("sizeList", "SizeList", BuyerSectionIdentity, func(b *Buyer) *[]BuyerSizeList { return &b.SizeList }),

	// Commercial & Finance
	buyerGrid[BuyerCurrency]("currencies", "Currencies", BuyerSectionFinance, func(b *Buyer) *[]BuyerCurrency { return &b.Currencies }),
	buyerGrid[BuyerPaymentTerm]("paymentTerms", "PaymentTerms", BuyerSectionFinance, func(b *Buyer) *[]BuyerPaymentTerm { return &b.PaymentTerms }),
	buyerGrid[BuyerOtherCharge]("otherCharges", "OtherCharges", BuyerSectionFinance, func(b *Buyer) *[]BuyerOtherCharge { return &b.OtherCharges }),
	buyerGrid[BuyerCommercialExpense]("commercialExpenses", "CommercialExpenses", BuyerSectionFinance, func(b *Buyer) *[]BuyerCommercialExpense { return &b.CommercialExpenses }),
	buyerGrid[BuyerEarlyPaymentDiscount]("earlyPaymentDiscounts", "EarlyPaymentDiscounts", BuyerSectionFinance, func(b *Buyer) *[]BuyerEarlyPaymentDiscount { return &b.EarlyPaymentDiscounts }),
	buyerGrid[BuyerDefaultFunding]("defaultFundings", "DefaultFundings", BuyerSectionFinance, func(b *Buyer) *[]BuyerDefaultFunding { return &b.DefaultFundings }),
	buyerGrid[BuyerFacility]("facilities", "Facilities", BuyerSectionFinance, func(b *Buyer) *[]BuyerFacility { return &b.Facilities }),
	buyerGrid[BuyerFacilityCost]("facilityCosts", "FacilityCosts", BuyerSectionFinance, func(b *Buyer) *[]BuyerFacilityCost { return &b.FacilityCosts }),
	buyerGrid[BuyerCreditRating]("creditRatings", "CreditRatings", BuyerSectionFinance, func(b *Buyer) *[]BuyerCreditRating { return &b.CreditRatings }),
	buyerGrid[BuyerExposure]("exposures", "Exposures", BuyerSectionFinance, func(b *Buyer) *[]BuyerExposure { return &b.Exposures }),
	buyerGrid[BuyerInsurancePolicy]("insurancePolicies", "InsurancePolicies", BuyerSectionFinance, func(b *Buyer) *[]BuyerInsurancePolicy { return &b.InsurancePolicies }),
	buyerGrid[BuyerInsuranceCover]("insuranceCovers", "InsuranceCovers", BuyerSectionFinance, func(b *Buyer) *[]BuyerInsuranceCover { return &b.InsuranceCovers }),
	buyerGrid[BuyerInsuranceCharge]("insuranceCharges", "InsuranceCharges", BuyerSectionFinance, func(b *Buyer) *[]BuyerInsuranceCharge { return &b.InsuranceCharges }),
	buyerGrid[BuyerBankInfo]("bankInfo", "BankInfo", BuyerSectionFinance, func(b *Buyer) *[]BuyerBankInfo { return &b.BankInfo }),

	// Compliance & Quality
	buyerGrid[BuyerCertificateRequirement]("certificateRequirements", "CertificateRequirements", BuyerSectionCompliance, func(b *Buyer) *[]BuyerCertificateRequirement { return &b.CertificateRequirements }),
	buyerGrid[BuyerApprovedFactory]("approvedFactories", "ApprovedFactories", BuyerSectionCompliance, func(b *Buyer) *[]BuyerApprovedFactory { return &b.ApprovedFactories }),
	buyerGrid[BuyerAuditCompliance]("auditCompliance", "AuditCompliance", BuyerSectionCompliance, func(b *Buyer) *[]BuyerAuditCompliance { return &b.AuditCompliance }),
	buyerGrid[BuyerSamplingRequirement]("samplingRequirements", "SamplingRequirements", BuyerSectionCompliance, func(b *Buyer) *[]BuyerSamplingRequirement { return &b.SamplingRequirements }),
	buyerGrid[BuyerTestingRequirement]("testingRequirements", "TestingRequirements", BuyerSectionCompliance, func(b *Buyer) *[]BuyerTestingRequirement { return &b.TestingRequirements }),
	buyerGrid[BuyerQualityAssessment]("qualityAssessments", "QualityAssessments", BuyerSectionCompliance, func(b *Buyer) *[]BuyerQualityAssessment { return &b.QualityAssessments }),
	buyerGrid[BuyerInspectionArrangement]("inspectionArrangements", "InspectionArrangements", BuyerSectionCompliance, func(b *Buyer) *[]BuyerInspectionArrangement { return &b.InspectionArrangements }),
	buyerGrid[BuyerNominatedItem]("nominatedItems", "NominatedItems", BuyerSectionCompliance, func(b *Buyer) *[]BuyerNominatedItem { return &b.NominatedItems }),
	buyerGrid[BuyerMaterial]("materials", "Materials", BuyerSectionCompliance, func(b *Buyer) *[]BuyerMaterial { return &b.Materials }),
}

// BuyerGridModels returns a zero row of every grid, e.g. for AutoMigrate or
// testutil.SetupDB.
func BuyerGridModels() []any {
	out := make([]any, 0, len(BuyerGrids))
	for _, g := range BuyerGrids {
		out = append(out, g.Model())
	}
	return out
}

// BuyerModels is the Buyer table plus every grid table, and the nominated
// items' change history and review flags.
func BuyerModels() []any {
	return append([]any{&Buyer{}, &BuyerNominationChange{}, &NominationReviewFlag{}}, BuyerGridModels()...)
}

// PreloadBuyerGrids adds a Preload for every grid to db. Sampling rows are
// loaded in position order.
func PreloadBuyerGrids(db *gorm.DB) *gorm.DB {
	for _, g := range BuyerGrids {
		if g.Key == "samplingRequirements" {
			db = db.Preload(g.Field, func(tx *gorm.DB) *gorm.DB { return tx.Order("position ASC, id ASC") })
			continue
		}
		db = db.Preload(g.Field, func(tx *gorm.DB) *gorm.DB { return tx.Order("id ASC") })
	}
	return db
}

// ReplaceBuyerGrids replaces the stored rows of the grids named by keys
// (their JSON keys) with b's rows. Pass nil to replace every grid. Keys
// that aren't grids are ignored. A change to the nominated items is
// recorded (RecordNominationChanges), as made by b's UpdatedBy (or, on a
// new buyer, CreatedBy).
func ReplaceBuyerGrids(tx *gorm.DB, b *Buyer, keys []string) error {
	want := map[string]bool{}
	for _, k := range keys {
		want[k] = true
	}
	for _, g := range BuyerGrids {
		if keys != nil && !want[g.Key] {
			continue
		}
		if g.Key != "nominatedItems" {
			if err := g.Replace(tx, b); err != nil {
				return err
			}
			continue
		}
		var before, after []BuyerNominatedItem
		if err := tx.Where("buyer_id = ?", b.ID).Find(&before).Error; err != nil {
			return err
		}
		if err := g.Replace(tx, b); err != nil {
			return err
		}
		if err := tx.Where("buyer_id = ?", b.ID).Find(&after).Error; err != nil {
			return err
		}
		actor := NominationActor{Name: b.UpdatedByName, Role: b.UpdatedByRole, Via: NominationViaBuyer}
		if actor.Name == "" {
			actor.Name, actor.Role = b.CreatedByName, b.CreatedByRole
		}
		if err := RecordNominationChanges(tx, before, after, actor); err != nil {
			return err
		}
	}
	return nil
}
