package models

import (
	"errors"
	"fmt"
	"strings"
	"time"

	"gorm.io/gorm"
)

// Supplier status values. The Add Supplier page's "Save as Draft" saves
// SupplierStatusDraft and "Submit" saves SupplierStatusAdd, which the
// Suppliers List shows as "In Review" until the supplier is approved
// (SupplierStatusActive, "Active"). Same numbering style as Buyer's
// 10_buyer_draft/11_buyer_add.
const (
	SupplierStatusDraft  = "30_supplier_draft"
	SupplierStatusAdd    = "31_supplier_add"
	SupplierStatusActive = "32_supplier_active"
	// SupplierStatusRejected is an external supplier's application sent
	// back by an admin (POST /suppliers/:id/reject). The supplier can edit
	// it on the portal and submit again.
	SupplierStatusRejected = "33_supplier_rejected"
	// SupplierStatusSentForApproval is a pending (SupplierStatusAdd)
	// supplier an Audit user checked and sent on to the CEO
	// (POST /suppliers/:id/send-for-approval); the CEO's
	// POST /suppliers/:id/final-approve moves it to SupplierStatusActive.
	SupplierStatusSentForApproval = "34_supplier_sent_for_approval"
	// SupplierStatusSourceVerified is an external supplier accepted by
	// Source and waiting for Audit.
	SupplierStatusSourceVerified = "35_supplier_source_verified"
)

// Supplier types. Internal suppliers are added by staff on the Add Supplier
// page; external ones signed up themselves on the supplier portal
// (controllers/supplier_portal_controller.go). The server always sets it,
// so no request body can choose or change it.
const (
	SupplierTypeInternal = "internal"
	SupplierTypeExternal = "external"
)

// Supplier is the master record behind the frontend's Add Supplier page
// (lib/pages/dev/supplier_list/add_supplier_page.dart). Laid out the same
// way as Buyer (see buyer.go's design notes):
//
//  1. General Information fields are real columns â€” they're what the
//     Suppliers List shows and filters by.
//
//  2. Payment Information, Bank Information and Supplier Documents are
//     single-record blocks on the form (not repeating grids), so they're
//     embedded structs with a column prefix, like Buyer.Documents. Bank
//     Information is one record here, unlike Buyer's BankInfo grid,
//     because the supplier form only collects one account.
//
//  3. Business Configuration, Certification and Nomination Configuration
//     are true repeating grids (add/remove rows), so they're relational
//     tables hanging off SupplierID, same as Buyer's child grids.
//
// VALIDATION: format/length checks always run; the red-star required
// fields are only enforced once the supplier is submitted (any status but
// SupplierStatusDraft), the same rule as Buyer.validateRequiredFields.
type Supplier struct {
	BaseModel

	// General Information
	SupplierName string `json:"supplierName" gorm:"index" validate:"omitempty,min=2,max=150"`
	Email        string `json:"email" validate:"omitempty,email"`
	// PhoneCountryCode is the form's country-code picker (e.g. "US");
	// PhoneNumber is the number as typed. Not e164-validated: the form's
	// own hint ("+1 212-555-0173") contains spaces and dashes.
	PhoneCountryCode string `json:"phoneCountryCode" validate:"omitempty,max=10"`
	PhoneNumber      string `json:"phoneNumber" validate:"omitempty,max=30"`
	Website          string `json:"website" validate:"omitempty,url"`
	EmployeeCount    int    `json:"employeeCount" validate:"gte=0"`
	Country          string `json:"country" gorm:"index" validate:"omitempty,max=100"`
	City             string `json:"city" validate:"omitempty,max=100"`
	FactoryType      string `json:"factoryType" validate:"omitempty,max=100"`
	YearEstablished  int    `json:"yearEstablished" validate:"omitempty,gte=1800,lte=2100"`
	Address          string `json:"address" validate:"omitempty,max=2000"`
	Status           string `json:"status" gorm:"index;default:30_supplier_draft" validate:"omitempty,max=40"`

	// SupplierType is SupplierTypeInternal or SupplierTypeExternal.
	SupplierType string `json:"supplierType" gorm:"type:varchar(20);index;not null;default:internal" validate:"omitempty,oneof=internal external"`
	// PortalUserID is the users row the supplier logs in to the supplier
	// portal with: an external supplier's own sign-up, or the login an
	// internal supplier is invited to once the CEO approves it (nil until
	// then).
	PortalUserID *uint `json:"portalUserId,omitempty" gorm:"uniqueIndex"`
	// PortalInvitedAt is when an internal supplier was last emailed its
	// "Set your password" invite (controllers/supplier_portal_invite.go).
	PortalInvitedAt *time.Time `json:"portalInvitedAt"`
	// RejectionReason is the admin's reason from the last reject, cleared
	// when the supplier submits again.
	RejectionReason string     `json:"rejectionReason" validate:"omitempty,max=2000"`
	SubmittedAt     *time.Time `json:"submittedAt"`
	ReviewedAt      *time.Time `json:"reviewedAt"`

	// An external supplier's Source review: who accepted/rejected it, when,
	// and the reviewer's comment. Set only by POST /suppliers/:id/source-review
	// and cleared when the supplier resubmits. Accepting leaves the status
	// Pending (SupplierStatusAdd) — a pending external supplier with
	// SourceReviewedAt set is what Audit may send for approval; rejecting
	// makes it SupplierStatusRejected.
	SourceReviewedByName string     `json:"sourceReviewedByName"`
	SourceReviewedByRole string     `json:"sourceReviewedByRole"`
	SourceReviewedAt     *time.Time `json:"sourceReviewedAt"`
	SourceComment        string     `json:"sourceComment" validate:"omitempty,max=2000"`

	// The internal approval trail: who (name + role) checked the supplier
	// and sent it for approval, and who gave the final approval. Set only by
	// the send-for-approval / final-approve endpoints.
	CheckedByName  string     `json:"checkedByName"`
	CheckedByRole  string     `json:"checkedByRole"`
	CheckedAt      *time.Time `json:"checkedAt"`
	ApprovedByName string     `json:"approvedByName"`
	ApprovedByRole string     `json:"approvedByRole"`
	ApprovedAt     *time.Time `json:"approvedAt"`

	// Single-record blocks â€” see note 2 above. Nested struct fields are
	// validated by the struct validator's automatic dive.
	Payment   SupplierPayment   `json:"payment" gorm:"embedded;embeddedPrefix:pay_"`
	Bank      SupplierBank      `json:"bank" gorm:"embedded;embeddedPrefix:bank_"`
	Documents SupplierDocuments `json:"documents" gorm:"embedded;embeddedPrefix:doc_"`

	// Repeating grids â€” see note 3 above. No "dive", for the same reason
	// as Buyer's grids: each child validates itself in its own
	// BeforeCreate, after GORM has backfilled SupplierID.
	BusinessConfigs []SupplierBusinessConfig `json:"businessConfigs" gorm:"foreignKey:SupplierID"`
	Certifications  []SupplierCertification  `json:"certifications" gorm:"foreignKey:SupplierID"`
	Nominations     []SupplierNomination     `json:"nominations" gorm:"foreignKey:SupplierID"`
}

func (Supplier) TableName() string { return "suppliers" }

func (s *Supplier) Validate() error {
	structErr := validateStruct(s)

	var requiredErr error
	if s.Status != "" && s.Status != SupplierStatusDraft {
		requiredErr = s.validateRequiredFields()
	}

	return mergeValidationErrors(structErr, requiredErr)
}

// validateRequiredFields mirrors the red-star fields on Add Supplier.
// The Trade License is the only required document. Branch Name, Credit Days
// and Credit Limit are checked by the form only.
func (s *Supplier) validateRequiredFields() error {
	fields := []struct {
		name  string
		value string
	}{
		{"supplierName", s.SupplierName},
		{"email", s.Email},
		{"phoneNumber", s.PhoneNumber},
		{"website", s.Website},
		{"country", s.Country},
		{"city", s.City},
		{"factoryType", s.FactoryType},
		{"address", s.Address},
		{"payment.paymentTerms", s.Payment.PaymentTerms},
		{"payment.currency", s.Payment.Currency},
		{"bank.bankName", s.Bank.BankName},
		{"bank.accountHolderName", s.Bank.AccountHolderName},
		{"bank.accountNumber", s.Bank.AccountNumber},
		{"bank.swiftCode", s.Bank.SwiftCode},
		{"bank.bankCountry", s.Bank.BankCountry},
		{"bank.currency", s.Bank.Currency},
		{"documents.tradeLicenseUrl", s.Documents.TradeLicenseURL},
	}
	errs := make([]FieldValidationError, 0)
	required := func(name string) {
		errs = append(errs, FieldValidationError{Field: name, Tag: "required", Message: name + " is required"})
	}
	for _, field := range fields {
		if strings.TrimSpace(field.value) == "" {
			required(field.name)
		}
	}
	if s.EmployeeCount <= 0 {
		required("employeeCount")
	}
	if s.YearEstablished <= 0 {
		required("yearEstablished")
	}
	if len(s.BusinessConfigs) == 0 {
		required("businessConfigs")
	}
	if len(s.Certifications) == 0 {
		required("certifications")
	}
	if len(errs) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: errs}
}

func (s *Supplier) BeforeCreate(_ *gorm.DB) error { return s.Validate() }
func (s *Supplier) BeforeUpdate(_ *gorm.DB) error { return s.Validate() }

// SupplierPayment is the Payment Information block.
type SupplierPayment struct {
	PaymentTerms string  `json:"paymentTerms" validate:"omitempty,max=60"`
	CreditDays   int     `json:"creditDays" validate:"gte=0"`
	CreditLimit  float64 `json:"creditLimit" validate:"gte=0"`
	Currency     string  `json:"currency" validate:"omitempty,len=3,alpha"`
}

// SupplierBank is the Bank Information block.
type SupplierBank struct {
	BankName          string `json:"bankName" validate:"omitempty,max=150"`
	BranchName        string `json:"branchName" validate:"omitempty,max=150"`
	AccountHolderName string `json:"accountHolderName" validate:"omitempty,max=150"`
	AccountNumber     string `json:"accountNumber" validate:"omitempty,bankaccount"`
	SwiftCode         string `json:"swiftCode" validate:"omitempty,swiftcode"`
	BankCountry       string `json:"bankCountry" validate:"omitempty,max=100"`
	Currency          string `json:"currency" validate:"omitempty,len=3,alpha"`
}

// SupplierDocuments holds the Supplier Documents section's ten fixed
// upload slots â€” hosted URLs from the uploader, same as BuyerDocuments.
type SupplierDocuments struct {
	TradeLicenseURL       string `json:"tradeLicenseUrl" validate:"omitempty,url"`
	TinCertificateURL     string `json:"tinCertificateUrl" validate:"omitempty,url"`
	BinVatCertificateURL  string `json:"binVatCertificateUrl" validate:"omitempty,url"`
	IrcCertificateURL     string `json:"ircCertificateUrl" validate:"omitempty,url"`
	GeneralBondLicenseURL string `json:"generalBondLicenseUrl" validate:"omitempty,url"`
	ItemCatalogURL        string `json:"itemCatalogUrl" validate:"omitempty,url"`
	BankCertificateURL    string `json:"bankCertificateUrl" validate:"omitempty,url"`
	AgreementURL          string `json:"agreementUrl" validate:"omitempty,url"`
	FactoryAuditURL       string `json:"factoryAuditUrl" validate:"omitempty,url"`
	BusinessProfileURL    string `json:"businessProfileUrl" validate:"omitempty,url"`
}

// SupplierBusinessConfig: Business Configuration grid rows — one item
// family a supplier supplies. A supplier has as many rows as it has items,
// across as many categories as it likes.
//
// ItemCategory is a cost sheet section code (fabric, trim, packing, mis,
// other). ItemSubCategory is the family within it, from the same lists the
// cost sheet's own forms use: a fabric category (Knit Fabric, Woven Fabric
// …) for fabric, a material master list category (Main Label, Zipper …)
// for trims, and the item name itself for Value Addition / Other Charge.
// ItemType narrows it to one type (Rib, Woven …); empty means any type.
// ItemName is generated from those by the forms, for display — a row from
// before the families existed keeps the name its supplier typed, and is
// matched by it (internal/sourcing/invites.go).
type SupplierBusinessConfig struct {
	BaseModel
	SupplierID         uint   `json:"supplierId" gorm:"index" validate:"required"`
	ItemCategory       string `json:"itemCategory" validate:"required,max=100"`
	ItemSubCategory    string `json:"itemSubCategory" validate:"omitempty,max=100"`
	ItemType           string `json:"itemType" validate:"omitempty,max=100"`
	ItemName           string `json:"itemName" validate:"required,max=150"`
	MonthlyCapacityQty int    `json:"monthlyCapacityQty" validate:"gte=0"`
	// Unit of MonthlyCapacityQty, from the cost sheet's unit of measure
	// list (Yard, KG, Piece (PC) …). Optional: rows from before it have none.
	Unit string `json:"unit" validate:"omitempty,max=50"`
}

func (b *SupplierBusinessConfig) Validate() error               { return validateStruct(b) }
func (b *SupplierBusinessConfig) BeforeCreate(_ *gorm.DB) error { return b.Validate() }
func (b *SupplierBusinessConfig) BeforeUpdate(_ *gorm.DB) error { return b.Validate() }

// ErrDuplicateBusinessConfig: two Business Configuration rows name the same
// item.
var ErrDuplicateBusinessConfig = errors.New("the same item is listed twice in the business configuration")

// businessKey is s lower-cased with runs of spaces collapsed, as items are
// matched.
func businessKey(s string) string {
	return strings.ToLower(strings.Join(strings.Fields(s), " "))
}

// ValidateBusinessConfigs reports ErrDuplicateBusinessConfig, naming the
// rows, when two rows overlap (BusinessConfigsOverlap).
func ValidateBusinessConfigs(rows []SupplierBusinessConfig) error {
	for j := range rows {
		for i := 0; i < j; i++ {
			if BusinessConfigsOverlap(&rows[i], &rows[j]) {
				return fmt.Errorf("%w: row %d repeats row %d (%s)",
					ErrDuplicateBusinessConfig, j+1, i+1, rows[j].ItemName)
			}
		}
	}
	return nil
}

// businessType is a row's type for matching: "" for any type ("Any" is
// how the forms show it).
func businessType(t string) string {
	if t = businessKey(t); t == "any" {
		return ""
	}
	return t
}

// BusinessConfigsOverlap reports whether two Business Configuration rows
// name the same item, ignoring case and spacing: the same category and
// sub-category with the same type — or with any type on either side, since
// "Any" covers every type — or, for two rows without a sub-category (saved
// before the families), the same category and item name.
func BusinessConfigsOverlap(a, b *SupplierBusinessConfig) bool {
	if businessKey(a.ItemCategory) != businessKey(b.ItemCategory) {
		return false
	}
	subA, subB := businessKey(a.ItemSubCategory), businessKey(b.ItemSubCategory)
	if subA == "" || subB == "" {
		return subA == subB && businessKey(a.ItemName) == businessKey(b.ItemName)
	}
	if subA != subB {
		return false
	}
	typeA, typeB := businessType(a.ItemType), businessType(b.ItemType)
	return typeA == "" || typeB == "" || typeA == typeB
}

// SupplierCertification: Certification grid rows.
type SupplierCertification struct {
	BaseModel
	SupplierID         uint   `json:"supplierId" gorm:"index" validate:"required"`
	CertificateName    string `json:"certificateName" validate:"required,max=150"`
	ExpiryDate         string `json:"expiryDate" validate:"omitempty,isodate"`
	CertificateFileURL string `json:"certificateFileUrl" validate:"omitempty,url"`
}

func (c *SupplierCertification) Validate() error               { return validateStruct(c) }
func (c *SupplierCertification) BeforeCreate(_ *gorm.DB) error { return c.Validate() }
func (c *SupplierCertification) BeforeUpdate(_ *gorm.DB) error { return c.Validate() }

// SupplierNomination: Nomination Configuration grid rows â€” which buyer/
// brand has nominated this supplier for a product category.
type SupplierNomination struct {
	BaseModel
	SupplierID             uint   `json:"supplierId" gorm:"index" validate:"required"`
	ProductCategory        string `json:"productCategory" validate:"omitempty,max=100"`
	ProductSubCategory     string `json:"productSubCategory" validate:"omitempty,max=100"`
	BuyerName              string `json:"buyerName" validate:"omitempty,max=150"`
	Brand                  string `json:"brand" validate:"omitempty,max=150"`
	NominationLetterURL    string `json:"nominationLetterUrl" validate:"omitempty,url"`
	NominationValidityDate string `json:"nominationValidityDate" validate:"omitempty,isodate"`
}

func (n *SupplierNomination) Validate() error               { return validateStruct(n) }
func (n *SupplierNomination) BeforeCreate(_ *gorm.DB) error { return n.Validate() }
func (n *SupplierNomination) BeforeUpdate(_ *gorm.DB) error { return n.Validate() }
