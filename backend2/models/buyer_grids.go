package models

import (
	"fmt"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// buyer_grids.go: one struct per repeating grid on the Add Buyer form.
//
// Conventions shared by every grid:
//   - Each row embeds BuyerChildBase (BaseModel + BuyerID), so the registry
//     in buyer_registry.go can re-own rows generically.
//   - Tags are format checks only (omitempty), so a Draft can be saved with
//     half-filled rows. Completeness is BuyerSetup's job when the buyer is activated.
//     The few `required` tags are on columns without which a row means
//     nothing (a brand without a name).
//   - Dates are ISO strings (YYYY-MM-DD, the "isodate" tag), as elsewhere
//     in this package. Currencies are 3-letter codes.
//   - A factory is FactoryID (factories.id) plus Factory, the display name.
//     The name is kept so that a deleted factory still reads correctly.
//   - Columns the form shows as "system generated" are computed by
//     Buyer.ComputeDerived or filled by the controller. Any client value for
//     them is overwritten.

// BuyerChildBase is embedded by every grid row.
type BuyerChildBase struct {
	BaseModel
	BuyerID uint `json:"buyerId" gorm:"index" validate:"required"`
}

func (r *BuyerChildBase) childBase() *BuyerChildBase { return r }

// attachTo turns a row from a request body into a fresh row of b. The id
// and timestamps are cleared; the replace puts back the id and creation
// fields of a stored row that the request keeps (BuyerGrid.Replace). The row
// takes the buyer's owner and group, so that group access and group moves
// cover it.
func (r *BuyerChildBase) attachTo(b *Buyer) {
	r.BaseModel = BaseModel{
		OUId: b.OUId, OUName: b.OUName, OUGid: b.OUGid,
		Visibility:    true,
		CreatedByName: b.UpdatedByName, CreatedByRole: b.UpdatedByRole,
		UpdatedByName: b.UpdatedByName, UpdatedByRole: b.UpdatedByRole,
		Version: 1,
	}
	r.BuyerID = b.ID
}

// ---------------------------------------------------------------------
// Identity & Contacts
// ---------------------------------------------------------------------

// BuyerBrand: Brands information. One buyer has many brands, e.g.
// "Bestseller" -> "Jack & Jones", "Vero Moda".
type BuyerBrand struct {
	BuyerChildBase
	BrandName string `json:"brandName" validate:"required,min=1,max=150"`
	// BrandCode is system-generated: <BuyerCode>-B<NN> (Buyer.AssignBrandCodes).
	BrandCode       string `json:"brandCode" validate:"omitempty,max=40"`
	Department      string `json:"department" validate:"omitempty,max=100"`
	ProductCategory string `json:"productCategory" validate:"omitempty,max=100"`
	LogoURL         string `json:"logoUrl" validate:"omitempty,url"`
	EvidenceURL     string `json:"evidenceUrl" validate:"omitempty,url"`
}

// Contact roles. A contact can hold several roles. Per role and brand, at
// most one contact is primary, so the right person for each document or
// query can be found.
const (
	BuyerContactRolePO              = "PO"
	BuyerContactRoleQuality         = "Quality"
	BuyerContactRoleShipping        = "Shipping"
	BuyerContactRoleAccountsPayable = "AccountsPayable"
	BuyerContactRoleSampling        = "Sampling"
	BuyerContactRoleTechnical       = "Technical"
	BuyerContactRoleCommercial      = "Commercial"
	BuyerContactRoleOther           = "Other"
)

// BuyerContactRoles is every role a contact may hold, in display order.
var BuyerContactRoles = []string{
	BuyerContactRolePO, BuyerContactRoleQuality, BuyerContactRoleShipping,
	BuyerContactRoleAccountsPayable, BuyerContactRoleSampling,
	BuyerContactRoleTechnical, BuyerContactRoleCommercial, BuyerContactRoleOther,
}

// BuyerContact: Contacts information.
type BuyerContact struct {
	BuyerChildBase
	ContactName string `json:"contactName" validate:"omitempty,max=150"`
	Designation string `json:"designation" validate:"omitempty,max=150"`
	Department  string `json:"department" validate:"omitempty,max=100"`
	Email       string `json:"email" validate:"omitempty,email"`
	Telephone   string `json:"telephone" validate:"omitempty,max=40"`
	// Brand narrows the contact to one brand. An empty Brand means all
	// of the buyer's brands.
	Brand       string `json:"brand" validate:"omitempty,max=150"`
	BuyerOffice string `json:"buyerOffice" validate:"omitempty,max=500"`
	// Roles: any of BuyerContactRoles.
	Roles     datatypes.JSONSlice[string] `json:"roles" gorm:"type:jsonb" validate:"-"`
	IsPrimary bool                        `json:"isPrimary"`
}

// HasRole reports whether the contact holds role.
func (c *BuyerContact) HasRole(role string) bool {
	for _, r := range c.Roles {
		if r == role {
			return true
		}
	}
	return false
}

// BuyerShippingDestination: Shipping information.
type BuyerShippingDestination struct {
	BuyerChildBase
	DestinationCountry string `json:"destinationCountry" validate:"required,max=100"`
	DestinationName    string `json:"destinationName" validate:"omitempty,max=150"`
	Address            string `json:"address" validate:"omitempty,max=2000"`
	CityRegion         string `json:"cityRegion" validate:"omitempty,max=150"`
	Postal             string `json:"postal" validate:"omitempty,max=30"`
	Consignee          string `json:"consignee" validate:"omitempty,max=200"`
	PortOrigin         string `json:"portOrigin" validate:"omitempty,max=150"`
	PortDestination    string `json:"portDestination" validate:"omitempty,max=150"`
}

// Document types. The Buyer Manual and the Test Manual are the ones that
// later go to suppliers as bidding and booking attachments
// (ShareWithSuppliers).
const (
	BuyerDocBuyerManual      = "Buyer Manual"
	BuyerDocTestManual       = "Test Manual"
	BuyerDocQualityManual    = "Quality Manual"
	BuyerDocPackagingManual  = "Packaging Manual"
	BuyerDocComplianceManual = "Compliance Manual"
	BuyerDocAgreement        = "Agreement"
	BuyerDocOther            = "Other"
)

// BuyerDocument: Manuals and documents. This replaces the six fixed
// doc_*_url slots on buyers.
type BuyerDocument struct {
	BuyerChildBase
	DocType string `json:"docType" validate:"omitempty,max=60"`
	Title   string `json:"title" validate:"omitempty,max=200"`
	Brand   string `json:"brand" validate:"omitempty,max=150"`
	// DocVersion is the document's own version ("v2.1"). It is not the
	// row's optimistic-lock Version.
	DocVersion    string `json:"docVersion" validate:"omitempty,max=40"`
	IssueDate     string `json:"issueDate" validate:"omitempty,isodate"`
	EffectiveDate string `json:"effectiveDate" validate:"omitempty,isodate"`
	Source        string `json:"source" validate:"omitempty,max=100"`
	FileURL       string `json:"fileUrl" validate:"omitempty,url"`
	// ShareWithSuppliers puts the document on Sourcing price bidding and
	// Booking as an attachment reference.
	ShareWithSuppliers bool `json:"shareWithSuppliers"`
}

// BuyerBusinessInfo: Business information.
type BuyerBusinessInfo struct {
	BuyerChildBase
	BusinessCategory       string `json:"businessCategory" validate:"required,max=100"`
	ProductCategory        string `json:"productCategory" validate:"required,max=100"`
	AnnualBusinessTurnover string `json:"annualBusinessTurnover" validate:"required,max=100"`
	AnnualOrderQuantity    string `json:"annualOrderQuantity" validate:"required,max=100"`
}

// BuyerSizeList: Size list.
type BuyerSizeList struct {
	BuyerChildBase
	Department      string `json:"department" validate:"required,max=60"`
	ProductCategory string `json:"productCategory" validate:"required,max=100"`
	ProductType     string `json:"productType" validate:"required,max=100"`
	// SizeType is a multi-select stored comma-joined ("Alpha, Numeric").
	SizeType string `json:"sizeType" gorm:"size:1023" validate:"required,max=1023"`
}

// ---------------------------------------------------------------------
// Commercial & Finance
// ---------------------------------------------------------------------

// BuyerCurrency: Currency. ReportingCurrency, FxRate, RateDate and
// RateSource are system-generated. They stay empty until an FX source is
// wired in.
type BuyerCurrency struct {
	BuyerChildBase
	Currency          string  `json:"currency" validate:"omitempty,len=3,alpha"`
	FactoryID         *uint   `json:"factoryId" validate:"omitempty,gt=0"`
	Factory           string  `json:"factory" validate:"omitempty,max=150"`
	ReportingCurrency string  `json:"reportingCurrency" validate:"omitempty,len=3,alpha"`
	FxRate            float64 `json:"fxRate" validate:"gte=0"`
	RateDate          string  `json:"rateDate" validate:"omitempty,isodate"`
	RateSource        string  `json:"rateSource" validate:"omitempty,max=100"`
}

// BuyerPaymentTerm: Payment and delivery terms.
type BuyerPaymentTerm struct {
	BuyerChildBase
	FactoryID    *uint  `json:"factoryId" validate:"omitempty,gt=0"`
	Factory      string `json:"factory" validate:"omitempty,max=150"`
	PaymentTerms string `json:"paymentTerms" validate:"omitempty,max=150"`
	// CountDaysFrom is the event the credit days run from, e.g.
	// "Invoice date" or "B/L date".
	CountDaysFrom   string `json:"countDaysFrom" validate:"omitempty,max=60"`
	Incoterm        string `json:"incoterm" validate:"omitempty,max=20"`
	IncotermVersion string `json:"incotermVersion" validate:"omitempty,max=20"`
	NamedPlace      string `json:"namedPlace" validate:"omitempty,max=150"`
	ShippingMode    string `json:"shippingMode" validate:"omitempty,max=40"`
	EvidenceURL     string `json:"evidenceUrl" validate:"omitempty,url"`
	OtherConditions string `json:"otherConditions" validate:"omitempty,max=2000"`
}

// BuyerOtherCharge: Other client-specific charges, e.g. buying commission,
// commercial & finance or bank charges.
type BuyerOtherCharge struct {
	BuyerChildBase
	ChargeType   string  `json:"chargeType" validate:"omitempty,max=100"`
	Rate         float64 `json:"rate" validate:"gte=0"`
	Currency     string  `json:"currency" validate:"omitempty,len=3,alpha"`
	ChargeBasis  string  `json:"chargeBasis" validate:"omitempty,max=60"`
	Brand        string  `json:"brand" validate:"omitempty,max=150"`
	ValidFrom    string  `json:"validFrom" validate:"omitempty,isodate"`
	ValidUntil   string  `json:"validUntil" validate:"omitempty,isodate"`
	FactoryID    *uint   `json:"factoryId" validate:"omitempty,gt=0"`
	Factory      string  `json:"factory" validate:"omitempty,max=150"`
	AgreementURL string  `json:"agreementUrl" validate:"omitempty,url"`
}

// BuyerCommercialExpense: Commercial expenses over a rolling six months.
// ActualCostPerPc = ActualTotal / EligibleOrderPcs (computed).
type BuyerCommercialExpense struct {
	BuyerChildBase
	ExpenseCategory  string  `json:"expenseCategory" validate:"omitempty,max=100"`
	ActualTotal      float64 `json:"actualTotal" validate:"gte=0"`
	EligibleOrderPcs int     `json:"eligibleOrderPcs" validate:"gte=0"`
	ActualCostPerPc  float64 `json:"actualCostPerPc"`
}

// BuyerEarlyPaymentDiscount: Early payment discount.
type BuyerEarlyPaymentDiscount struct {
	BuyerChildBase
	Available          bool    `json:"available"`
	ReceiptDays        int     `json:"receiptDays" validate:"gte=0"`
	ReferenceEvent     string  `json:"referenceEvent" validate:"omitempty,max=60"`
	DiscountPercent    float64 `json:"discountPercent" validate:"gte=0,lte=100"`
	ChargeBasis        string  `json:"chargeBasis" validate:"omitempty,max=60"`
	ValidityConditions string  `json:"validityConditions" validate:"omitempty,max=2000"`
	AgreementURL       string  `json:"agreementUrl" validate:"omitempty,url"`
}

// BuyerDefaultFunding: Default funding. DefaultRate, DayBasis,
// FundingSource, CostPerPc and RateDate are system-generated. They stay
// empty until funding is linked to the facility data.
type BuyerDefaultFunding struct {
	BuyerChildBase
	FactoryID     *uint   `json:"factoryId" validate:"omitempty,gt=0"`
	Factory       string  `json:"factory" validate:"omitempty,max=150"`
	BankFacility  string  `json:"bankFacility" validate:"omitempty,max=150"`
	DefaultRate   float64 `json:"defaultRate" validate:"gte=0"`
	DayBasis      int     `json:"dayBasis" validate:"gte=0"`
	FundingSource string  `json:"fundingSource" validate:"omitempty,max=100"`
	CostPerPc     float64 `json:"costPerPc" validate:"gte=0"`
	RateDate      string  `json:"rateDate" validate:"omitempty,isodate"`
	EvidenceURL   string  `json:"evidenceUrl" validate:"omitempty,url"`
}

// BuyerFacility: Facility (an arrangement with a bank or financer).
type BuyerFacility struct {
	BuyerChildBase
	ArrangementRef string  `json:"arrangementRef" validate:"omitempty,max=100"`
	Institution    string  `json:"institution" validate:"omitempty,max=150"`
	FactoryID      *uint   `json:"factoryId" validate:"omitempty,gt=0"`
	Factory        string  `json:"factory" validate:"omitempty,max=150"`
	LimitAmount    float64 `json:"limitAmount" validate:"gte=0"`
	Currency       string  `json:"currency" validate:"omitempty,len=3,alpha"`
	AdvancePercent float64 `json:"advancePercent" validate:"gte=0,lte=100"`
	Preferred      bool    `json:"preferred"`
	AgreementURL   string  `json:"agreementUrl" validate:"omitempty,url"`
}

// BuyerFacilityCost: Cost and conditions of a facility (by ArrangementRef).
type BuyerFacilityCost struct {
	BuyerChildBase
	ArrangementRef string  `json:"arrangementRef" validate:"omitempty,max=100"`
	InterestRate   float64 `json:"interestRate" validate:"gte=0"`
	FeeAmount      float64 `json:"feeAmount" validate:"gte=0"`
	Currency       string  `json:"currency" validate:"omitempty,len=3,alpha"`
	FeeBasis       string  `json:"feeBasis" validate:"omitempty,max=60"`
	AdvanceTiming  string  `json:"advanceTiming" validate:"omitempty,max=100"`
	ValidFrom      string  `json:"validFrom" validate:"omitempty,isodate"`
	ValidUntil     string  `json:"validUntil" validate:"omitempty,isodate"`
	Conditions     string  `json:"conditions" validate:"omitempty,max=2000"`
}

// BuyerCreditRating: Credit rating.
type BuyerCreditRating struct {
	BuyerChildBase
	Rating       string `json:"rating" validate:"omitempty,max=40"`
	SourceAgency string `json:"sourceAgency" validate:"omitempty,max=150"`
	ReportDate   string `json:"reportDate" validate:"omitempty,isodate"`
	ReviewDate   string `json:"reviewDate" validate:"omitempty,isodate"`
	FactoryID    *uint  `json:"factoryId" validate:"omitempty,gt=0"`
	Factory      string `json:"factory" validate:"omitempty,max=150"`
	ReportURL    string `json:"reportUrl" validate:"omitempty,url"`
	VerifiedBy   string `json:"verifiedBy" validate:"omitempty,max=150"`
}

// BuyerExposure: Exposure. Headroom = ExposureCap - CurrentExposure
// (computed). CurrentExposure is worked out from the payer's open POs when
// the buyer is read (FillCurrentExposures); a value the client sends is
// replaced then.
type BuyerExposure struct {
	BuyerChildBase
	FactoryID         *uint   `json:"factoryId" validate:"omitempty,gt=0"`
	Factory           string  `json:"factory" validate:"omitempty,max=150"`
	ExposureCap       float64 `json:"exposureCap" validate:"gte=0"`
	Currency          string  `json:"currency" validate:"omitempty,len=3,alpha"`
	CurrentExposure   float64 `json:"currentExposure" validate:"gte=0"`
	Headroom          float64 `json:"headroom"`
	ApprovalReference string  `json:"approvalReference" validate:"omitempty,max=150"`
	ReviewDate        string  `json:"reviewDate" validate:"omitempty,isodate"`
}

// BuyerInsurancePolicy: Policy (credit insurance on the buyer).
type BuyerInsurancePolicy struct {
	BuyerChildBase
	PolicyRef      string  `json:"policyRef" validate:"omitempty,max=100"`
	Insurer        string  `json:"insurer" validate:"omitempty,max=150"`
	InsuredFactory string  `json:"insuredFactory" validate:"omitempty,max=150"`
	LimitType      string  `json:"limitType" validate:"omitempty,max=60"`
	BuyerLimit     float64 `json:"buyerLimit" validate:"gte=0"`
	Currency       string  `json:"currency" validate:"omitempty,len=3,alpha"`
	CoverPercent   float64 `json:"coverPercent" validate:"gte=0,lte=100"`
	PolicyURL      string  `json:"policyUrl" validate:"omitempty,url"`
}

// BuyerInsuranceCover: Dates and cover. UsedCover and AvailableCover are
// system-generated (0 until cover use is linked to orders).
type BuyerInsuranceCover struct {
	BuyerChildBase
	PolicyRef         string  `json:"policyRef" validate:"omitempty,max=100"`
	StartDate         string  `json:"startDate" validate:"omitempty,isodate"`
	ExpiryDate        string  `json:"expiryDate" validate:"omitempty,isodate"`
	Deductible        string  `json:"deductible" validate:"omitempty,max=150"`
	Eligibility       string  `json:"eligibility" validate:"omitempty,max=2000"`
	ReportingClaimDue string  `json:"reportingClaimDue" validate:"omitempty,max=150"`
	UsedCover         float64 `json:"usedCover" validate:"gte=0"`
	AvailableCover    float64 `json:"availableCover" validate:"gte=0"`
}

// BuyerInsuranceCharge: Insurance charges.
type BuyerInsuranceCharge struct {
	BuyerChildBase
	ChargeType          string  `json:"chargeType" validate:"omitempty,max=100"`
	Rate                float64 `json:"rate" validate:"gte=0"`
	Currency            string  `json:"currency" validate:"omitempty,len=3,alpha"`
	ChargeBasis         string  `json:"chargeBasis" validate:"omitempty,max=60"`
	BorneBy             string  `json:"borneBy" validate:"omitempty,max=150"`
	FactorySharePercent float64 `json:"factorySharePercent" validate:"gte=0,lte=100"`
	AllocationRule      string  `json:"allocationRule" validate:"omitempty,max=500"`
}

// BuyerBankInfo: Buyer bank information.
type BuyerBankInfo struct {
	BuyerChildBase
	BankName          string `json:"bankName" validate:"required,max=150"`
	BranchName        string `json:"branchName" validate:"omitempty,max=150"`
	AccountHolderName string `json:"accountHolderName" validate:"required,max=150"`
	AccountNumber     string `json:"accountNumber" validate:"required,max=34"`
	SwiftCode         string `json:"swiftCode" validate:"omitempty,swiftcode"`
	Currency          string `json:"currency" validate:"required,len=3,alpha"`
}

// ---------------------------------------------------------------------
// Compliance & Quality
// ---------------------------------------------------------------------

// BuyerCertificateRequirement: Certificates required. This replaces the
// requiredCertificates chip list.
type BuyerCertificateRequirement struct {
	BuyerChildBase
	Requirement       string `json:"requirement" validate:"omitempty,max=150"`
	RequiredCondition string `json:"requiredCondition" validate:"omitempty,max=500"`
	Brand             string `json:"brand" validate:"omitempty,max=150"`
	SpecialRules      string `json:"specialRules" validate:"omitempty,max=2000"`
	EvidenceURL       string `json:"evidenceUrl" validate:"omitempty,url"`
}

// BuyerApprovedFactory: Client-approved factories.
type BuyerApprovedFactory struct {
	BuyerChildBase
	FactoryID     *uint  `json:"factoryId" validate:"omitempty,gt=0"`
	Factory       string `json:"factory" validate:"omitempty,max=150"`
	Brand         string `json:"brand" validate:"omitempty,max=150"`
	ApprovedScope string `json:"approvedScope" validate:"omitempty,max=500"`
	ApprovalDate  string `json:"approvalDate" validate:"omitempty,isodate"`
	ExpiryReview  string `json:"expiryReview" validate:"omitempty,isodate"`
	Restrictions  string `json:"restrictions" validate:"omitempty,max=2000"`
	EvidenceURL   string `json:"evidenceUrl" validate:"omitempty,url"`
}

// BuyerAuditCompliance: Audits. OpenCap and OverdueCap are system-generated:
// they are counts of open and overdue corrective action plans, and stay 0
// until CAP tracking exists.
type BuyerAuditCompliance struct {
	BuyerChildBase
	FactoryID    *uint   `json:"factoryId" validate:"omitempty,gt=0"`
	Factory      string  `json:"factory" validate:"omitempty,max=150"`
	Brand        string  `json:"brand" validate:"omitempty,max=150"`
	AuditName    string  `json:"auditName" validate:"required,max=100"`
	AuditDate    string  `json:"auditDate" validate:"omitempty,isodate"`
	ExpiryDate   string  `json:"expiryDate" validate:"omitempty,isodate"`
	ClientRating string  `json:"clientRating" validate:"omitempty,max=60"`
	AnnualCost   float64 `json:"annualCost" validate:"gte=0"`
	ReportURL    string  `json:"reportUrl" validate:"omitempty,url"`
	OpenCap      int     `json:"openCap" validate:"gte=0"`
	OverdueCap   int     `json:"overdueCap" validate:"gte=0"`
}

// BuyerSamplingRequirement: Sampling requirements. This replaces
// buyer_sample_details. The rows form an ordered chain (Proto -> Fit ->
// ... -> Bulk production). Each stage names up to two prerequisite stages,
// and both must come earlier in the list (validateSamplingOrder). The chain
// is what the cost sheet's TNA plan will be seeded from. It is exposed in
// order-context in Position order.
type BuyerSamplingRequirement struct {
	BuyerChildBase
	SampleStage      string `json:"sampleStage" validate:"omitempty,max=60"`
	Brand            string `json:"brand" validate:"omitempty,max=150"`
	Qty              int    `json:"qty" validate:"gte=0"`
	UOM              string `json:"uom" gorm:"column:uom" validate:"omitempty,max=20"`
	ColorWise        bool   `json:"colorWise"`
	Prerequisite1    string `json:"prerequisite1" validate:"omitempty,max=60"`
	Prerequisite2    string `json:"prerequisite2" validate:"omitempty,max=60"`
	NeededBeforeBulk bool   `json:"neededBeforeBulk"`
	Position         int    `json:"position" validate:"gte=0"`
}

// BuyerTestingRequirement: Testing requirements. ItemCategory is a
// category from the MM list (material master list). EvidenceURL is the
// buyer's test manual, which later goes to suppliers as a bidding
// attachment.
type BuyerTestingRequirement struct {
	BuyerChildBase
	ItemCategory       string `json:"itemCategory" validate:"omitempty,max=100"`
	TestSpecimen       string `json:"testSpecimen" validate:"omitempty,max=150"`
	Brand              string `json:"brand" validate:"omitempty,max=150"`
	AcceptanceCriteria string `json:"acceptanceCriteria" validate:"omitempty,max=2000"`
	StageFrequency     string `json:"stageFrequency" validate:"omitempty,max=150"`
	Lab                string `json:"lab" validate:"omitempty,max=150"`
	EvidenceURL        string `json:"evidenceUrl" validate:"omitempty,url"`
	Instructions       string `json:"instructions" validate:"omitempty,max=2000"`
}

// BuyerQualityAssessment: Quality assessment. IntelRating is
// system-generated (empty until quality intelligence exists).
type BuyerQualityAssessment struct {
	BuyerChildBase
	Brand            string `json:"brand" validate:"omitempty,max=150"`
	AqlLevel         string `json:"aqlLevel" validate:"omitempty,max=30"`
	InitialRating    string `json:"initialRating" validate:"omitempty,max=60"`
	AssessmentReason string `json:"assessmentReason" validate:"omitempty,max=2000"`
	AssessedBy       string `json:"assessedBy" validate:"omitempty,max=150"`
	AssessmentDate   string `json:"assessmentDate" validate:"omitempty,isodate"`
	IntelRating      string `json:"intelRating" validate:"omitempty,max=60"`
}

// BuyerInspectionArrangement: Inspection arrangement.
type BuyerInspectionArrangement struct {
	BuyerChildBase
	Brand               string  `json:"brand" validate:"omitempty,max=150"`
	ConductedBy         string  `json:"conductedBy" validate:"omitempty,max=150"`
	Agency              string  `json:"agency" validate:"omitempty,max=150"`
	CostBorneBy         string  `json:"costBorneBy" validate:"omitempty,max=150"`
	FactorySharePercent float64 `json:"factorySharePercent" validate:"gte=0,lte=100"`
	ManualURL           string  `json:"manualUrl" validate:"omitempty,url"`
}

// Nominated item verification states (VerificationStatus).
const (
	NominationVerified = "verified"
	NominationPending  = "pending"
)

// BuyerNominatedItem: Nominated items. A buyer nominates a supplier for an
// item category from the MM list. The supplier must be on the approved
// supplier list (status 32_supplier_active). "Approved by" is not a
// separate approval: the server copies it from the supplier's own final
// approval (Supplier.ApprovedByName/Role/At) when the row is saved.
type BuyerNominatedItem struct {
	BuyerChildBase
	ItemCategory        string  `json:"itemCategory" validate:"omitempty,max=100"`
	NominatedSupplierID *uint   `json:"nominatedSupplierId" gorm:"index" validate:"required,gt=0"`
	Brand               string  `json:"brand" validate:"omitempty,max=150"`
	CostPerUnit         float64 `json:"costPerUnit" validate:"gte=0"`
	Currency            string  `json:"currency" validate:"omitempty,len=3,alpha"`
	ValidityDate        string  `json:"validityDate" validate:"omitempty,isodate"`
	EvidenceURL         string  `json:"evidenceUrl" validate:"omitempty,url"`

	// Server-filled from the nominated supplier.
	SupplierName       string     `json:"supplierName"`
	ApprovedByName     string     `json:"approvedByName"`
	ApprovedByRole     string     `json:"approvedByRole"`
	ApprovedAt         *time.Time `json:"approvedAt"`
	VerificationStatus string     `json:"verificationStatus"`
}

// FillFromSupplier copies the nominated supplier's identity and approval
// trail onto the row.
func (n *BuyerNominatedItem) FillFromSupplier(s *Supplier) {
	n.SupplierName = s.SupplierName
	n.ApprovedByName, n.ApprovedByRole, n.ApprovedAt = s.ApprovedByName, s.ApprovedByRole, s.ApprovedAt
	n.VerificationStatus = NominationPending
	if s.Status == SupplierStatusActive {
		n.VerificationStatus = NominationVerified
	}
}

// BuyerMaterial: Materials list. It records the buyer's approval or
// nomination of a material, and is the row a Cost Sheet reads. Until the
// grid has catalog pickers, a row is identified by free text
// (MaterialName/Department/ItemCategory/SubCategory) with MaterialID 0.
type BuyerMaterial struct {
	BuyerChildBase
	MaterialID          uint    `json:"materialId" gorm:"index" validate:"omitempty,gt=0"`
	NominatedSupplierID *uint   `json:"nominatedSupplierId,omitempty" validate:"omitempty,gt=0"`
	DefaultPrice        float64 `json:"defaultPrice" validate:"gte=0"`
	Currency            string  `json:"currency" validate:"omitempty,len=3,alpha"`
	Notes               string  `json:"notes" validate:"omitempty,max=2000"`
	IsActive            bool    `json:"isActive" gorm:"default:true;index"`

	MaterialName string `json:"materialName" validate:"omitempty,max=150"`
	Department   string `json:"department" validate:"omitempty,max=100"`
	ItemCategory string `json:"itemCategory" validate:"omitempty,max=100"`
	SubCategory  string `json:"subCategory" validate:"omitempty,max=100"`
	SupplierName string `json:"supplierName" validate:"omitempty,max=150"`

	// CertificateOverrides/TestRequirementOverrides: buyer-specific
	// certificate and test names for this material.
	CertificateOverrides     datatypes.JSON `json:"certificateOverrides,omitempty" gorm:"type:jsonb" validate:"-"`
	TestRequirementOverrides datatypes.JSON `json:"testRequirementOverrides,omitempty" gorm:"type:jsonb" validate:"-"`
}

func (m *BuyerMaterial) Validate() error {
	var identityErr error
	if m.MaterialID == 0 && m.MaterialName == "" {
		identityErr = &ValidationErrors{Errors: []FieldValidationError{{
			Field: "materialId", Tag: "required_without",
			Message: "either materialId or materialName is required",
		}}}
	}
	return mergeValidationErrors(
		validateStruct(m),
		validateJSONStringArray(m.CertificateOverrides, "certificateOverrides"),
		validateJSONStringArray(m.TestRequirementOverrides, "testRequirementOverrides"),
		identityErr,
	)
}

func (m *BuyerMaterial) BeforeCreate(_ *gorm.DB) error { return m.Validate() }
func (m *BuyerMaterial) BeforeUpdate(_ *gorm.DB) error { return m.Validate() }

// BeforeCreate/BeforeUpdate for every other grid: struct tags only.
func (r *BuyerBrand) BeforeCreate(_ *gorm.DB) error                  { return validateStruct(r) }
func (r *BuyerBrand) BeforeUpdate(_ *gorm.DB) error                  { return validateStruct(r) }
func (r *BuyerContact) BeforeCreate(_ *gorm.DB) error                { return r.Validate() }
func (r *BuyerContact) BeforeUpdate(_ *gorm.DB) error                { return r.Validate() }
func (r *BuyerShippingDestination) BeforeCreate(_ *gorm.DB) error    { return validateStruct(r) }
func (r *BuyerShippingDestination) BeforeUpdate(_ *gorm.DB) error    { return validateStruct(r) }
func (r *BuyerDocument) BeforeCreate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerDocument) BeforeUpdate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerBusinessInfo) BeforeCreate(_ *gorm.DB) error           { return validateStruct(r) }
func (r *BuyerBusinessInfo) BeforeUpdate(_ *gorm.DB) error           { return validateStruct(r) }
func (r *BuyerSizeList) BeforeCreate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerSizeList) BeforeUpdate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerCurrency) BeforeCreate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerCurrency) BeforeUpdate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerPaymentTerm) BeforeCreate(_ *gorm.DB) error            { return validateStruct(r) }
func (r *BuyerPaymentTerm) BeforeUpdate(_ *gorm.DB) error            { return validateStruct(r) }
func (r *BuyerOtherCharge) BeforeCreate(_ *gorm.DB) error            { return validateStruct(r) }
func (r *BuyerOtherCharge) BeforeUpdate(_ *gorm.DB) error            { return validateStruct(r) }
func (r *BuyerCommercialExpense) BeforeCreate(_ *gorm.DB) error      { return validateStruct(r) }
func (r *BuyerCommercialExpense) BeforeUpdate(_ *gorm.DB) error      { return validateStruct(r) }
func (r *BuyerEarlyPaymentDiscount) BeforeCreate(_ *gorm.DB) error   { return validateStruct(r) }
func (r *BuyerEarlyPaymentDiscount) BeforeUpdate(_ *gorm.DB) error   { return validateStruct(r) }
func (r *BuyerDefaultFunding) BeforeCreate(_ *gorm.DB) error         { return validateStruct(r) }
func (r *BuyerDefaultFunding) BeforeUpdate(_ *gorm.DB) error         { return validateStruct(r) }
func (r *BuyerFacility) BeforeCreate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerFacility) BeforeUpdate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerFacilityCost) BeforeCreate(_ *gorm.DB) error           { return validateStruct(r) }
func (r *BuyerFacilityCost) BeforeUpdate(_ *gorm.DB) error           { return validateStruct(r) }
func (r *BuyerCreditRating) BeforeCreate(_ *gorm.DB) error           { return validateStruct(r) }
func (r *BuyerCreditRating) BeforeUpdate(_ *gorm.DB) error           { return validateStruct(r) }
func (r *BuyerExposure) BeforeCreate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerExposure) BeforeUpdate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerInsurancePolicy) BeforeCreate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerInsurancePolicy) BeforeUpdate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerInsuranceCover) BeforeCreate(_ *gorm.DB) error         { return validateStruct(r) }
func (r *BuyerInsuranceCover) BeforeUpdate(_ *gorm.DB) error         { return validateStruct(r) }
func (r *BuyerInsuranceCharge) BeforeCreate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerInsuranceCharge) BeforeUpdate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerBankInfo) BeforeCreate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerBankInfo) BeforeUpdate(_ *gorm.DB) error               { return validateStruct(r) }
func (r *BuyerCertificateRequirement) BeforeCreate(_ *gorm.DB) error { return validateStruct(r) }
func (r *BuyerCertificateRequirement) BeforeUpdate(_ *gorm.DB) error { return validateStruct(r) }
func (r *BuyerApprovedFactory) BeforeCreate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerApprovedFactory) BeforeUpdate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerAuditCompliance) BeforeCreate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerAuditCompliance) BeforeUpdate(_ *gorm.DB) error        { return validateStruct(r) }
func (r *BuyerSamplingRequirement) BeforeCreate(_ *gorm.DB) error    { return validateStruct(r) }
func (r *BuyerSamplingRequirement) BeforeUpdate(_ *gorm.DB) error    { return validateStruct(r) }
func (r *BuyerTestingRequirement) BeforeCreate(_ *gorm.DB) error     { return validateStruct(r) }
func (r *BuyerTestingRequirement) BeforeUpdate(_ *gorm.DB) error     { return validateStruct(r) }
func (r *BuyerQualityAssessment) BeforeCreate(_ *gorm.DB) error      { return validateStruct(r) }
func (r *BuyerQualityAssessment) BeforeUpdate(_ *gorm.DB) error      { return validateStruct(r) }
func (r *BuyerInspectionArrangement) BeforeCreate(_ *gorm.DB) error  { return validateStruct(r) }
func (r *BuyerInspectionArrangement) BeforeUpdate(_ *gorm.DB) error  { return validateStruct(r) }
func (r *BuyerNominatedItem) BeforeCreate(_ *gorm.DB) error          { return validateStruct(r) }
func (r *BuyerNominatedItem) BeforeUpdate(_ *gorm.DB) error          { return validateStruct(r) }

// Validate checks the row's tags and that every role is a known one.
func (c *BuyerContact) Validate() error {
	return mergeValidationErrors(validateStruct(c), c.validateRoles())
}

// validateRoles checks that every role is a known one. Buyer.Validate runs
// only this part, not the full row Validate: on create the row's BuyerID
// is still 0, and the row checks its own tags when it is inserted.
func (c *BuyerContact) validateRoles() error {
	var roleErrs []FieldValidationError
	for i, r := range c.Roles {
		if !isBuyerContactRole(r) {
			roleErrs = append(roleErrs, FieldValidationError{
				Field: fmt.Sprintf("roles[%d]", i), Tag: "oneof",
				Message: fmt.Sprintf("unknown contact role %q (allowed: %s)", r, strings.Join(BuyerContactRoles, ", ")),
			})
		}
	}
	if len(roleErrs) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: roleErrs}
}

func isBuyerContactRole(r string) bool {
	for _, known := range BuyerContactRoles {
		if r == known {
			return true
		}
	}
	return false
}

// validateBuyerContacts checks each contact. It also enforces at most one
// primary contact per role and brand. An empty brand means "all brands",
// so it only clashes with another all-brands primary for the same role.
func validateBuyerContacts(contacts []BuyerContact) error {
	var errs []error
	seen := map[string]int{} // role|brand -> first contact index
	for i := range contacts {
		c := &contacts[i]
		errs = append(errs, prefixErrors(c.validateRoles(), fmt.Sprintf("contacts[%d].", i)))
		if !c.IsPrimary {
			continue
		}
		for _, role := range c.Roles {
			key := role + "|" + strings.ToLower(strings.TrimSpace(c.Brand))
			if first, dup := seen[key]; dup {
				brand := c.Brand
				if brand == "" {
					brand = "all brands"
				}
				errs = append(errs, &ValidationErrors{Errors: []FieldValidationError{{
					Field: fmt.Sprintf("contacts[%d].isPrimary", i), Tag: "unique_primary",
					Message: fmt.Sprintf("contacts[%d] and contacts[%d] are both the primary %s contact for %s", first, i, role, brand),
				}}})
				continue
			}
			seen[key] = i
		}
	}
	return mergeValidationErrors(errs...)
}

// validateSamplingOrder checks that every prerequisite names a stage that
// comes earlier (by Position) in the same list. That keeps the chain
// acyclic. Positions are filled by Buyer.ComputeDerived before this runs.
func validateSamplingOrder(rows []BuyerSamplingRequirement) error {
	firstAt := map[string]int{} // stage (lower-case) -> lowest position
	for _, r := range rows {
		k := strings.ToLower(strings.TrimSpace(r.SampleStage))
		if k == "" {
			continue
		}
		if p, ok := firstAt[k]; !ok || r.Position < p {
			firstAt[k] = r.Position
		}
	}
	var out []FieldValidationError
	for i, r := range rows {
		for n, pre := range []string{r.Prerequisite1, r.Prerequisite2} {
			k := strings.ToLower(strings.TrimSpace(pre))
			if k == "" {
				continue
			}
			if p, ok := firstAt[k]; !ok || p >= r.Position {
				out = append(out, FieldValidationError{
					Field: fmt.Sprintf("samplingRequirements[%d].prerequisite%d", i, n+1), Tag: "prerequisite_order",
					Message: fmt.Sprintf("prerequisite %q must be a sample stage listed before %q", pre, r.SampleStage),
				})
			}
		}
	}
	if len(out) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: out}
}

// prefixErrors prefixes every field name in a ValidationErrors with p.
// Any other error passes through unchanged.
func prefixErrors(err error, p string) error {
	ve, ok := AsValidationErrors(err)
	if !ok {
		return err
	}
	out := make([]FieldValidationError, len(ve.Errors))
	for i, e := range ve.Errors {
		e.Field = p + e.Field
		out[i] = e
	}
	return &ValidationErrors{Errors: out}
}

// Table names are spelled out for the grids added by migration 0067, so
// the migration's CREATE/DROP TABLE statements and GORM can't disagree on a
// plural.
func (BuyerContact) TableName() string                { return "buyer_contacts" }
func (BuyerDocument) TableName() string               { return "buyer_documents" }
func (BuyerCurrency) TableName() string               { return "buyer_currencies" }
func (BuyerPaymentTerm) TableName() string            { return "buyer_payment_terms" }
func (BuyerOtherCharge) TableName() string            { return "buyer_other_charges" }
func (BuyerCommercialExpense) TableName() string      { return "buyer_commercial_expenses" }
func (BuyerEarlyPaymentDiscount) TableName() string   { return "buyer_early_payment_discounts" }
func (BuyerDefaultFunding) TableName() string         { return "buyer_default_fundings" }
func (BuyerFacility) TableName() string               { return "buyer_facilities" }
func (BuyerFacilityCost) TableName() string           { return "buyer_facility_costs" }
func (BuyerCreditRating) TableName() string           { return "buyer_credit_ratings" }
func (BuyerExposure) TableName() string               { return "buyer_exposures" }
func (BuyerInsurancePolicy) TableName() string        { return "buyer_insurance_policies" }
func (BuyerInsuranceCover) TableName() string         { return "buyer_insurance_covers" }
func (BuyerInsuranceCharge) TableName() string        { return "buyer_insurance_charges" }
func (BuyerCertificateRequirement) TableName() string { return "buyer_certificate_requirements" }
func (BuyerApprovedFactory) TableName() string        { return "buyer_approved_factories" }
func (BuyerSamplingRequirement) TableName() string    { return "buyer_sampling_requirements" }
func (BuyerTestingRequirement) TableName() string     { return "buyer_testing_requirements" }
func (BuyerQualityAssessment) TableName() string      { return "buyer_quality_assessments" }
func (BuyerInspectionArrangement) TableName() string  { return "buyer_inspection_arrangements" }
func (BuyerNominatedItem) TableName() string          { return "buyer_nominated_items" }
