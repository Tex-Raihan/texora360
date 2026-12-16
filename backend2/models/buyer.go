package models

import (
	"fmt"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// Buyer is the buyer master record: the legal buying entity a merchant
// trades with. Every section of the Add Buyer form hangs off BuyerID, in
// the same way CostSheet's child grids hang off CostSheetID.
//
// Layout:
//
//   - Client identity is a set of plain columns on this table, because a
//     buyer list searches and filters on these fields.
//   - Every other section of the form is a repeating grid with its own table
//     (models/buyer_grids.go). The grids are listed once in BuyerGrids
//     (models/buyer_registry.go), which drives preload, the PUT replace, the
//     section saves, group moves and AutoMigrate. That keeps those code paths
//     in step as grids are added.
//   - Status is a small state machine (models/buyer_status.go): Draft ->
//     Active <-> Inactive. There is no approval step: a merchant or admin
//     activates the buyer. The status fields below are owned by the server:
//     a PUT or PATCH body cannot set them.
//   - The minimum setup a buyer needs before it can be activated, and before
//     Order Book and Costing may select it, lives in one place:
//     BuyerSetup (models/buyer_readiness.go).
//
// Entities: BuyerGroup is the commercial group (e.g. "Bestseller"). This
// record is the legal buying entity (ClientLegalName, RegistrationNo,
// TaxID). BillToBuyerID / PayerBuyerID optionally point at another buyer
// in the same group that is invoiced or that pays. The payer supplies the
// payment terms and carries the credit exposure for an order. Nil means
// this buyer itself (see PayerID / BillToID).
//
// VALIDATION: the Buyer struct and every grid row have a Validate() method
// and BeforeCreate/BeforeUpdate hooks that call it. Row-level checks are
// format checks only, so a Draft can always be saved half-filled. Whether
// the setup is complete is decided by BuyerSetup, when the buyer is activated.
type Buyer struct {
	BaseModel

	// BuyerCode is the unique Texora360 Buyer ID, BY-<id padded to 4>.
	// It is assigned in AfterCreate and never changes. It is separate from
	// VendorCodeAtBuyer, which is the code the buyer gives us.
	BuyerCode string `json:"buyerCode" gorm:"uniqueIndex:ux_buyers_buyer_code,where:deleted_at IS NULL AND buyer_code <> ''" validate:"omitempty,max=20"`

	// --- Client identity ---
	ClientType      string `json:"clientType" validate:"omitempty,max=60"`
	ClientLegalName string `json:"clientLegalName" gorm:"index" validate:"omitempty,max=200"`
	// BuyerName is the display name. Order Book, PO and projection hooks and
	// the Order Book import read buyers.buyer_name, so the column keeps its
	// name.
	BuyerName         string `json:"buyerName" gorm:"index" validate:"required,min=2,max=150"`
	Label             string `json:"label" validate:"omitempty,max=150"`
	BuyerGroup        string `json:"buyerGroup" gorm:"index" validate:"omitempty,max=100"`
	Country           string `json:"country" validate:"omitempty,max=100"`
	Region            string `json:"region" validate:"omitempty,max=100"`
	RegistrationNo    string `json:"registrationNo" gorm:"index" validate:"omitempty,max=100"`
	TaxID             string `json:"taxId" gorm:"column:tax_id;index" validate:"omitempty,max=100"`
	VendorCodeAtBuyer string `json:"vendorCodeAtBuyer" validate:"omitempty,max=60"`
	ManagementTeam    string `json:"managementTeam" validate:"omitempty,max=150"`
	Website           string `json:"website" validate:"omitempty,url"`
	RegisteredAddress string `json:"registeredAddress" validate:"omitempty,max=2000"`
	BillingAddress    string `json:"billingAddress" validate:"omitempty,max=2000"`
	// BillingSameAsRegistered mirrors the form's "same as registered
	// address" tick. When it is set, BillingAddress is kept equal to
	// RegisteredAddress on save.
	BillingSameAsRegistered bool   `json:"billingSameAsRegistered"`
	BuyerPictureURL         string `json:"buyerPictureUrl" validate:"omitempty,url"`

	// --- Entities (see the type comment) ---
	BillToBuyerID *uint `json:"billToBuyerId" validate:"omitempty,gt=0"`
	PayerBuyerID  *uint `json:"payerBuyerId" validate:"omitempty,gt=0"`

	// --- Status (server-owned) ---
	// Draft -> Active -> Inactive, set by activate / deactivate; see
	// buyer_status.go. There is no approval step.
	Status string `json:"status" gorm:"index;default:10_buyer_draft" validate:"omitempty,max=40"`

	InactiveReason    string     `json:"inactiveReason" validate:"omitempty,max=2000"`
	DeactivatedByName string     `json:"deactivatedByName"`
	DeactivatedAt     *time.Time `json:"deactivatedAt"`

	// SectionOwners maps a section key (BuyerSectionIdentity, ...) to the
	// user responsible for completing it. A section without an entry falls
	// back to its default owner role (see buyer_readiness.go).
	SectionOwners datatypes.JSONType[map[string]BuyerSectionOwner] `json:"sectionOwners" gorm:"type:jsonb" validate:"-"`

	// --- Repeating grids (models/buyer_grids.go) ---
	// "dive" is omitted on purpose: each row validates itself in its own
	// BeforeCreate, once its BuyerID has been set.
	Brands                  []BuyerBrand                  `json:"brands" gorm:"foreignKey:BuyerID"`
	Contacts                []BuyerContact                `json:"contacts" gorm:"foreignKey:BuyerID"`
	ShippingDestinations    []BuyerShippingDestination    `json:"shippingDestinations" gorm:"foreignKey:BuyerID"`
	Documents               []BuyerDocument               `json:"documents" gorm:"foreignKey:BuyerID"`
	BusinessInfo            []BuyerBusinessInfo           `json:"businessInfo" gorm:"foreignKey:BuyerID"`
	SizeList                []BuyerSizeList               `json:"sizeList" gorm:"foreignKey:BuyerID"`
	Currencies              []BuyerCurrency               `json:"currencies" gorm:"foreignKey:BuyerID"`
	PaymentTerms            []BuyerPaymentTerm            `json:"paymentTerms" gorm:"foreignKey:BuyerID"`
	OtherCharges            []BuyerOtherCharge            `json:"otherCharges" gorm:"foreignKey:BuyerID"`
	CommercialExpenses      []BuyerCommercialExpense      `json:"commercialExpenses" gorm:"foreignKey:BuyerID"`
	EarlyPaymentDiscounts   []BuyerEarlyPaymentDiscount   `json:"earlyPaymentDiscounts" gorm:"foreignKey:BuyerID"`
	DefaultFundings         []BuyerDefaultFunding         `json:"defaultFundings" gorm:"foreignKey:BuyerID"`
	Facilities              []BuyerFacility               `json:"facilities" gorm:"foreignKey:BuyerID"`
	FacilityCosts           []BuyerFacilityCost           `json:"facilityCosts" gorm:"foreignKey:BuyerID"`
	CreditRatings           []BuyerCreditRating           `json:"creditRatings" gorm:"foreignKey:BuyerID"`
	Exposures               []BuyerExposure               `json:"exposures" gorm:"foreignKey:BuyerID"`
	InsurancePolicies       []BuyerInsurancePolicy        `json:"insurancePolicies" gorm:"foreignKey:BuyerID"`
	InsuranceCovers         []BuyerInsuranceCover         `json:"insuranceCovers" gorm:"foreignKey:BuyerID"`
	InsuranceCharges        []BuyerInsuranceCharge        `json:"insuranceCharges" gorm:"foreignKey:BuyerID"`
	BankInfo                []BuyerBankInfo               `json:"bankInfo" gorm:"foreignKey:BuyerID"`
	CertificateRequirements []BuyerCertificateRequirement `json:"certificateRequirements" gorm:"foreignKey:BuyerID"`
	ApprovedFactories       []BuyerApprovedFactory        `json:"approvedFactories" gorm:"foreignKey:BuyerID"`
	AuditCompliance         []BuyerAuditCompliance        `json:"auditCompliance" gorm:"foreignKey:BuyerID"`
	SamplingRequirements    []BuyerSamplingRequirement    `json:"samplingRequirements" gorm:"foreignKey:BuyerID"`
	TestingRequirements     []BuyerTestingRequirement     `json:"testingRequirements" gorm:"foreignKey:BuyerID"`
	QualityAssessments      []BuyerQualityAssessment      `json:"qualityAssessments" gorm:"foreignKey:BuyerID"`
	InspectionArrangements  []BuyerInspectionArrangement  `json:"inspectionArrangements" gorm:"foreignKey:BuyerID"`
	NominatedItems          []BuyerNominatedItem          `json:"nominatedItems" gorm:"foreignKey:BuyerID"`
	// Materials: the buyer's approved/nominated material list, which a Cost
	// Sheet reads by BuyerID to fill its material picker.
	Materials []BuyerMaterial `json:"materials" gorm:"foreignKey:BuyerID"`

	// renamed: set by BeforeUpdate when the save changes BuyerName, so
	// AfterUpdate carries the new name to its copies (buyer_integrity.go).
	renamed bool
}

func (Buyer) TableName() string { return "buyers" }

// BuyerCodeFor is the Texora360 Buyer ID for a buyer id: BY-0007.
func BuyerCodeFor(id uint) string { return fmt.Sprintf("BY-%04d", id) }

// PayerID is the buyer that pays for this buyer's orders. That buyer
// supplies the payment terms and carries the credit exposure.
func (b *Buyer) PayerID() uint {
	if b.PayerBuyerID != nil && *b.PayerBuyerID != 0 {
		return *b.PayerBuyerID
	}
	return b.ID
}

// BillToID is the buyer that is invoiced.
func (b *Buyer) BillToID() uint {
	if b.BillToBuyerID != nil && *b.BillToBuyerID != 0 {
		return *b.BillToBuyerID
	}
	return b.ID
}

// Validate runs the struct tags plus the cross-row rules that tags can't
// express. Those rules are primary contacts and the sampling prerequisite
// order. Every error is merged into one ValidationErrors, so the frontend
// gets the full list in one round trip.
func (b *Buyer) Validate() error {
	return mergeValidationErrors(
		validateStruct(b),
		validateBuyerContacts(b.Contacts),
		validateSamplingOrder(b.SamplingRequirements),
	)
}

func (b *Buyer) BeforeCreate(_ *gorm.DB) error {
	b.Normalize()
	return b.Validate()
}

func (b *Buyer) BeforeUpdate(tx *gorm.DB) error {
	b.Normalize()
	if err := b.Validate(); err != nil {
		return err
	}
	return b.noteRename(tx)
}

// AfterCreate assigns the Buyer ID once the row has its id. This covers
// every creation path: the Add Buyer form, the Order Book import and seeds.
func (b *Buyer) AfterCreate(tx *gorm.DB) error {
	if b.BuyerCode != "" {
		return nil
	}
	b.BuyerCode = BuyerCodeFor(b.ID)
	// By id, not Model(b): an update of b would also save its loaded grids,
	// which the registry stores (ReplaceBuyerGrids) after the code is set.
	return tx.Model(&Buyer{}).Where("id = ?", b.ID).UpdateColumn("buyer_code", b.BuyerCode).Error
}

// Normalize tidies what the client sent before it is validated and stored:
// it trims identity fields, defaults the status, mirrors the billing address
// and computes the derived grid columns.
func (b *Buyer) Normalize() {
	b.BuyerName = strings.TrimSpace(b.BuyerName)
	b.ClientLegalName = strings.TrimSpace(b.ClientLegalName)
	b.RegistrationNo = strings.TrimSpace(b.RegistrationNo)
	b.TaxID = strings.TrimSpace(b.TaxID)
	if b.Status == "" {
		b.Status = BuyerStatusDraft
	}
	if b.BillingSameAsRegistered {
		b.BillingAddress = b.RegisteredAddress
	}
	b.ComputeDerived()
}

// ComputeDerived fills the grid columns the form shows as "system
// generated" and that can be worked out from the row itself. A value the
// client sent for one of them is overwritten.
func (b *Buyer) ComputeDerived() {
	for i := range b.CommercialExpenses {
		e := &b.CommercialExpenses[i]
		e.ActualCostPerPc = 0
		if e.EligibleOrderPcs > 0 {
			e.ActualCostPerPc = roundTo(e.ActualTotal/float64(e.EligibleOrderPcs), 4)
		}
	}
	for i := range b.Exposures {
		e := &b.Exposures[i]
		e.Headroom = roundTo(e.ExposureCap-e.CurrentExposure, 2)
	}
	for i := range b.SamplingRequirements {
		if b.SamplingRequirements[i].Position == 0 {
			b.SamplingRequirements[i].Position = i + 1
		}
	}
}

// AssignBrandCodes gives every brand without a code the next free
// <BuyerCode>-B<NN>. A code the client sends back is kept, so codes stay
// stable across PUTs even though the PUT recreates the rows. It needs
// BuyerCode, so on create it runs after AfterCreate.
func (b *Buyer) AssignBrandCodes() {
	if b.BuyerCode == "" {
		return
	}
	prefix := b.BuyerCode + "-B"
	next := 1
	for _, br := range b.Brands {
		var n int
		if strings.HasPrefix(br.BrandCode, prefix) {
			if _, err := fmt.Sscanf(strings.TrimPrefix(br.BrandCode, prefix), "%d", &n); err == nil && n >= next {
				next = n + 1
			}
		}
	}
	for i := range b.Brands {
		if strings.TrimSpace(b.Brands[i].BrandCode) == "" {
			b.Brands[i].BrandCode = fmt.Sprintf("%s%02d", prefix, next)
			next++
		}
	}
}

// ActiveMaterials filters b.Materials down to active nominations, which is
// the set a Cost Sheet's material picker should offer.
func (b *Buyer) ActiveMaterials() []BuyerMaterial {
	var out []BuyerMaterial
	for _, m := range b.Materials {
		if m.IsActive {
			out = append(out, m)
		}
	}
	return out
}

// BuyerSectionOwner is the person assigned to complete one form section.
type BuyerSectionOwner struct {
	UserID uint   `json:"userId"`
	Name   string `json:"name"`
	Role   string `json:"role"`
}

func roundTo(v float64, places int) float64 {
	p := 1.0
	for i := 0; i < places; i++ {
		p *= 10
	}
	if v < 0 {
		return -float64(int64(-v*p+0.5)) / p
	}
	return float64(int64(v*p+0.5)) / p
}

// MergeValidationErrors combines several Validate results into one
// ValidationErrors (nil when all are nil). It is exported for controllers
// that add their own database-backed checks to a model's.
func MergeValidationErrors(errs ...error) error { return mergeValidationErrors(errs...) }
