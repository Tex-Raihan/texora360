package dto

import "backend2/models"

// BuyerSummaryDTO is the lightweight shape for the buyer index/list page
// and the New Order form's buyer picker. It is loaded from only the columns
// and grids it needs (see GetBuyerSummaries), never the full detail.
type BuyerSummaryDTO struct {
	ID              uint   `json:"id"`
	Version         int    `json:"version"`
	BuyerCode       string `json:"buyerCode"`
	BuyerName       string `json:"buyerName"`
	ClientLegalName string `json:"clientLegalName"`
	ClientType      string `json:"clientType"`
	Label           string `json:"label"`
	BuyerGroup      string `json:"buyerGroup"`
	Country         string `json:"country"`
	Region          string `json:"region"`

	// Status / StatusLabel: Draft, Active or Inactive. Selectable: Active with
	// the minimum setup complete (models.BuyerSetup). Only selectable buyers
	// should be offered in Order Book and Costing.
	Status      string `json:"status"`
	StatusLabel string `json:"statusLabel"`
	Selectable  bool   `json:"selectable"`
	// InactiveReason: why an Inactive buyer was deactivated.
	InactiveReason string `json:"inactiveReason"`

	// ContactPersonName/Email/PhoneNumber come from the primary PO contact,
	// the closest thing to the old single contact person.
	ContactPersonName string `json:"contactPersonName"`
	Email             string `json:"email"`
	PhoneNumber       string `json:"phoneNumber"`

	// Brand is the first brand's name, for callers that want one value.
	// Brands is every brand, for the New Order form's Brand dropdown.
	Brand  string   `json:"brand"`
	Brands []string `json:"brands"`
	// BrandOptions is every brand with its row id, so the order forms can
	// send the picked brand's brandId (models.OrderBook.BrandID).
	BrandOptions []BuyerBrandOptionDTO `json:"brandOptions"`
	// ShippingDestinations: each destination's country, for the Add PO
	// card's Destination dropdown.
	ShippingDestinations []string `json:"shippingDestinations"`
	// Departments: the distinct Size List departments, for the New Order
	// form's Department dropdown.
	Departments []string `json:"departments"`
	// SizeList: the distinct Size List rows, trimmed to what the New Order
	// form needs (department -> product category -> size type).
	SizeList []BuyerSizeListOptionDTO `json:"sizeList"`
}

// BuyerBrandOptionDTO is one of the buyer's brands: its row id (stable
// across buyer saves) and name.
type BuyerBrandOptionDTO struct {
	ID   uint   `json:"id"`
	Name string `json:"name"`
}

// BuyerSizeListOptionDTO is one Size List row as the order form sees it.
type BuyerSizeListOptionDTO struct {
	Department      string `json:"department"`
	ProductCategory string `json:"productCategory"`
	SizeType        string `json:"sizeType"`
}

// ToBuyerSummaryDTO shapes a single buyer row. selectable comes from the
// caller, because it needs the payer's status (models.BuyerSetup).
func ToBuyerSummaryDTO(b models.Buyer, selectable bool) BuyerSummaryDTO {
	brandNames := make([]string, 0, len(b.Brands))
	brandOptions := make([]BuyerBrandOptionDTO, 0, len(b.Brands))
	for _, brand := range b.Brands {
		brandNames = append(brandNames, brand.BrandName)
		brandOptions = append(brandOptions, BuyerBrandOptionDTO{ID: brand.ID, Name: brand.BrandName})
	}
	firstBrand := ""
	if len(brandNames) > 0 {
		firstBrand = brandNames[0]
	}
	destinations := make([]string, 0, len(b.ShippingDestinations))
	for _, dest := range b.ShippingDestinations {
		destinations = append(destinations, dest.DestinationCountry)
	}

	// Distinct, in first-seen order: a buyer normally has several Size
	// List rows per department (one per product category/type).
	departments := make([]string, 0, len(b.SizeList))
	seenDepartments := make(map[string]struct{}, len(b.SizeList))
	sizeListOptions := make([]BuyerSizeListOptionDTO, 0, len(b.SizeList))
	seenRows := make(map[BuyerSizeListOptionDTO]struct{}, len(b.SizeList))
	for _, row := range b.SizeList {
		if row.Department == "" {
			continue
		}
		if _, ok := seenDepartments[row.Department]; !ok {
			seenDepartments[row.Department] = struct{}{}
			departments = append(departments, row.Department)
		}
		option := BuyerSizeListOptionDTO{
			Department:      row.Department,
			ProductCategory: row.ProductCategory,
			SizeType:        row.SizeType,
		}
		if _, ok := seenRows[option]; ok {
			continue
		}
		seenRows[option] = struct{}{}
		sizeListOptions = append(sizeListOptions, option)
	}

	out := BuyerSummaryDTO{
		ID:                   b.ID,
		Version:              b.Version,
		BuyerCode:            b.BuyerCode,
		BuyerName:            b.BuyerName,
		ClientLegalName:      b.ClientLegalName,
		ClientType:           b.ClientType,
		Label:                b.Label,
		BuyerGroup:           b.BuyerGroup,
		Country:              b.Country,
		Region:               b.Region,
		Status:               models.NormalizeBuyerStatus(b.Status),
		StatusLabel:          models.BuyerStatusLabel(b.Status),
		Selectable:           selectable,
		InactiveReason:       b.InactiveReason,
		Brand:                firstBrand,
		Brands:               brandNames,
		BrandOptions:         brandOptions,
		ShippingDestinations: destinations,
		Departments:          departments,
		SizeList:             sizeListOptions,
	}
	if c := PrimaryBuyerContact(b.Contacts, models.BuyerContactRolePO, ""); c != nil {
		out.ContactPersonName, out.Email, out.PhoneNumber = c.ContactName, c.Email, c.Telephone
	}
	return out
}

// PrimaryBuyerContact picks the primary contact for role. A brand-specific
// primary wins over an all-brands one when brand is given. It returns nil
// when there is none.
func PrimaryBuyerContact(contacts []models.BuyerContact, role, brand string) *models.BuyerContact {
	var fallback *models.BuyerContact
	for i := range contacts {
		c := &contacts[i]
		if !c.IsPrimary || !c.HasRole(role) {
			continue
		}
		if brand != "" && c.Brand == brand {
			return c
		}
		// With no brand asked for, any primary will do. With a brand, only an
		// all-brands primary is a fallback.
		if fallback == nil && (brand == "" || c.Brand == "") {
			fallback = c
		}
	}
	return fallback
}

// BuyerDetailDTO is GET /buyers/:id: the full buyer with every grid, plus
// its status label and setup/readiness (section completion, owners and
// what is still missing).
type BuyerDetailDTO struct {
	models.Buyer
	StatusLabel string                  `json:"statusLabel"`
	Setup       models.BuyerSetupResult `json:"setup"`
}

// BuyerEntityRefDTO names one buyer entity: the legal buyer, its bill-to
// or its payer.
type BuyerEntityRefDTO struct {
	ID              uint   `json:"id"`
	BuyerCode       string `json:"buyerCode"`
	BuyerName       string `json:"buyerName"`
	ClientLegalName string `json:"clientLegalName"`
	Status          string `json:"status"`
}

// ToBuyerEntityRef shapes b as a BuyerEntityRefDTO.
func ToBuyerEntityRef(b *models.Buyer) BuyerEntityRefDTO {
	return BuyerEntityRefDTO{
		ID: b.ID, BuyerCode: b.BuyerCode, BuyerName: b.BuyerName,
		ClientLegalName: b.ClientLegalName, Status: models.NormalizeBuyerStatus(b.Status),
	}
}

// BuyerOrderContextDTO is GET /buyers/:id/order-context. It holds what an
// order or a cost sheet needs to know about the buyer it is created for:
// which entity is invoiced and which pays, whose payment terms apply and
// who carries the credit exposure, the right contact per role, the buyer's
// currencies, its sampling plan and the documents shared with suppliers.
type BuyerOrderContextDTO struct {
	Buyer      BuyerEntityRefDTO `json:"buyer"`
	BuyerGroup string            `json:"buyerGroup"`
	Selectable bool              `json:"selectable"`
	BillTo     BuyerEntityRefDTO `json:"billTo"`
	Payer      BuyerEntityRefDTO `json:"payer"`

	// PaymentTermsFrom / CreditExposureFrom: the entity supplying the
	// payment terms and carrying the credit exposure. Both are the payer.
	PaymentTermsFrom   BuyerEntityRefDTO               `json:"paymentTermsFrom"`
	CreditExposureFrom BuyerEntityRefDTO               `json:"creditExposureFrom"`
	PaymentTerms       []models.BuyerPaymentTerm       `json:"paymentTerms"`
	Exposures          []models.BuyerExposure          `json:"exposures"`
	Facilities         []models.BuyerFacility          `json:"facilities"`
	CreditRatings      []models.BuyerCreditRating      `json:"creditRatings"`
	InsurancePolicies  []models.BuyerInsurancePolicy   `json:"insurancePolicies"`
	Currencies         []models.BuyerCurrency          `json:"currencies"`
	PrimaryContacts    map[string]*models.BuyerContact `json:"primaryContacts"`
	// SamplingPlan is the sampling chain in position order, which is what a
	// TNA plan is seeded from.
	SamplingPlan []models.BuyerSamplingRequirement `json:"samplingPlan"`
	// SupplierDocuments: documents marked ShareWithSuppliers, the attachment
	// references for Sourcing price bidding and Booking.
	SupplierDocuments []models.BuyerDocument `json:"supplierDocuments"`
	// ShippingDestinations: where the buyer ships, with consignee and
	// ports. A PO's destination is picked from these (#1850).
	ShippingDestinations []models.BuyerShippingDestination `json:"shippingDestinations"`
}

// BuyerDuplicateDTO is one possible duplicate of a buyer being entered.
type BuyerDuplicateDTO struct {
	ID              uint   `json:"id"`
	BuyerCode       string `json:"buyerCode"`
	BuyerName       string `json:"buyerName"`
	ClientLegalName string `json:"clientLegalName"`
	Country         string `json:"country"`
	Status          string `json:"status"`
	StatusLabel     string `json:"statusLabel"`
	// MatchedOn lists what matched: "legalName+country", "registrationNo",
	// "taxId".
	MatchedOn []string `json:"matchedOn"`
}
