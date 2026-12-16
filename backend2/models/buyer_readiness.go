package models

import "strings"

// buyer_readiness.go: the minimum setup a buyer needs before it can be
// activated, and before an Active buyer may be selected in
// Order Book or Costing. It also drives the per-section completion
// indicators. All of these rules live in BuyerSetup, so the client can
// change them in this one function.

// Form sections. Each has a default owner role. A merchant saves the draft
// (Identity & Contacts), then Finance and Compliance complete their own
// sections. A specific user can be assigned per section
// (Buyer.SectionOwners).
const (
	BuyerSectionIdentity   = "identity_contacts"
	BuyerSectionFinance    = "commercial_finance"
	BuyerSectionCompliance = "compliance_quality"
)

// BuyerSection describes one form section.
type BuyerSection struct {
	Key              string
	Label            string
	DefaultOwnerRole string
	// Blocking: whether the section's missing items stop activation.
	// Compliance & Quality is shown with its completion state but does not
	// block activation.
	Blocking bool
	// Fields are the scalar JSON keys of Buyer that the section owns.
	// Grids are found through BuyerGrids' Section.
	Fields []string
}

// BuyerSections lists the sections in form order.
var BuyerSections = []BuyerSection{
	{
		Key: BuyerSectionIdentity, Label: "Identity & Contacts", DefaultOwnerRole: "Merchandiser", Blocking: true,
		Fields: []string{
			"clientType", "clientLegalName", "buyerName", "label", "buyerGroup", "country", "region",
			"registrationNo", "taxId", "vendorCodeAtBuyer", "managementTeam", "website",
			"registeredAddress", "billingAddress", "billingSameAsRegistered", "buyerPictureUrl",
		},
	},
	{
		Key: BuyerSectionFinance, Label: "Commercial & Finance", DefaultOwnerRole: "ACC_SAP", Blocking: true,
		Fields: []string{"billToBuyerId", "payerBuyerId"},
	},
	{
		Key: BuyerSectionCompliance, Label: "Compliance & Quality", DefaultOwnerRole: "Audit", Blocking: false,
	},
}

// FindBuyerSection looks a section up by key.
func FindBuyerSection(key string) (BuyerSection, bool) {
	for _, s := range BuyerSections {
		if s.Key == key {
			return s, true
		}
	}
	return BuyerSection{}, false
}

// BuyerSectionKeys is every JSON key a section save changes: its scalar
// fields plus its grids. It is the changed-field list for the versioned
// save, which lets saves of different sections merge.
func BuyerSectionKeys(section string) []string {
	s, _ := FindBuyerSection(section)
	keys := append([]string{}, s.Fields...)
	for _, g := range BuyerGrids {
		if g.Section == section {
			keys = append(keys, g.Key)
		}
	}
	return keys
}

// buyerScalarCopy copies one section scalar field, by JSON key, from src
// onto dst. Every key in a BuyerSection's Fields has an entry.
var buyerScalarCopy = map[string]func(dst, src *Buyer){
	"clientType":              func(d, s *Buyer) { d.ClientType = s.ClientType },
	"clientLegalName":         func(d, s *Buyer) { d.ClientLegalName = s.ClientLegalName },
	"buyerName":               func(d, s *Buyer) { d.BuyerName = s.BuyerName },
	"label":                   func(d, s *Buyer) { d.Label = s.Label },
	"buyerGroup":              func(d, s *Buyer) { d.BuyerGroup = s.BuyerGroup },
	"country":                 func(d, s *Buyer) { d.Country = s.Country },
	"region":                  func(d, s *Buyer) { d.Region = s.Region },
	"registrationNo":          func(d, s *Buyer) { d.RegistrationNo = s.RegistrationNo },
	"taxId":                   func(d, s *Buyer) { d.TaxID = s.TaxID },
	"vendorCodeAtBuyer":       func(d, s *Buyer) { d.VendorCodeAtBuyer = s.VendorCodeAtBuyer },
	"managementTeam":          func(d, s *Buyer) { d.ManagementTeam = s.ManagementTeam },
	"website":                 func(d, s *Buyer) { d.Website = s.Website },
	"registeredAddress":       func(d, s *Buyer) { d.RegisteredAddress = s.RegisteredAddress },
	"billingAddress":          func(d, s *Buyer) { d.BillingAddress = s.BillingAddress },
	"billingSameAsRegistered": func(d, s *Buyer) { d.BillingSameAsRegistered = s.BillingSameAsRegistered },
	"buyerPictureUrl":         func(d, s *Buyer) { d.BuyerPictureURL = s.BuyerPictureURL },
	"billToBuyerId":           func(d, s *Buyer) { d.BillToBuyerID = s.BillToBuyerID },
	"payerBuyerId":            func(d, s *Buyer) { d.PayerBuyerID = s.PayerBuyerID },
}

// CopyBuyerSectionFields copies the fields named by keys (JSON keys of
// section scalars or grids, see BuyerSectionKeys) from src onto dst. A
// section save passes only the keys its body sent, so a field the client
// left out keeps its stored value.
func CopyBuyerSectionFields(dst, src *Buyer, keys []string) {
	for _, key := range keys {
		if copyField, ok := buyerScalarCopy[key]; ok {
			copyField(dst, src)
			continue
		}
		for _, g := range BuyerGrids {
			if g.Key == key {
				g.Copy(dst, src)
			}
		}
	}
}

// BuyerSectionStatus is one section's completion state.
type BuyerSectionStatus struct {
	Key       string                 `json:"key"`
	Label     string                 `json:"label"`
	OwnerRole string                 `json:"ownerRole"`
	Owner     *BuyerSectionOwner     `json:"owner"`
	Blocking  bool                   `json:"blocking"`
	Complete  bool                   `json:"complete"`
	Missing   []FieldValidationError `json:"missing"`
}

// BuyerSetupResult is the readiness of a buyer.
type BuyerSetupResult struct {
	Sections []BuyerSectionStatus `json:"sections"`
	// CanActivate: every blocking section is complete, so the buyer may be
	// activated.
	CanActivate bool `json:"canActivate"`
	// Selectable: Active and CanActivate. Only these buyers may be chosen in
	// Order Book or Costing.
	Selectable bool `json:"selectable"`
	// Missing is every blocking section's missing items, in one list.
	Missing []FieldValidationError `json:"missing"`
}

// MissingError is Missing as a ValidationErrors (422), or nil.
func (r BuyerSetupResult) MissingError() error {
	if len(r.Missing) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: r.Missing}
}

// BuyerSetup checks b, which must have its grids loaded, against the
// minimum setup. payerReady reports whether b's payer entity is usable: it
// is b itself, or another buyer that is Active. The caller checks that,
// because it needs the database.
//
// Minimum setup:
//   - Identity: the red-star identity fields, at least one brand, a primary
//     PO contact and a primary Accounts Payable contact, at least one
//     shipping destination, and at least one Size List row (the New Order
//     form's department, category and size pickers come from it).
//   - Commercial & Finance: at least one currency, at least one payment and
//     delivery term with payment terms and an incoterm, and a usable payer.
//   - Compliance & Quality (not blocking): at least one certificate
//     requirement, quality assessment and inspection arrangement.
func BuyerSetup(b *Buyer, payerReady bool) BuyerSetupResult {
	missing := map[string][]FieldValidationError{}
	need := func(section, field, msg string) {
		missing[section] = append(missing[section], FieldValidationError{Field: field, Tag: "required", Message: msg})
	}
	blank := func(s string) bool { return strings.TrimSpace(s) == "" }

	// Identity & Contacts
	for _, f := range []struct{ key, label, value string }{
		{"clientType", "Client Type", b.ClientType},
		{"clientLegalName", "Client Legal Name", b.ClientLegalName},
		{"buyerName", "Display Name", b.BuyerName},
		{"label", "Label", b.Label},
		{"buyerGroup", "Buyer group", b.BuyerGroup},
		{"country", "Country", b.Country},
		{"region", "Region", b.Region},
		{"registeredAddress", "Registered Address", b.RegisteredAddress},
	} {
		if blank(f.value) {
			need(BuyerSectionIdentity, f.key, f.label+" is required")
		}
	}
	if !b.BillingSameAsRegistered && blank(b.BillingAddress) {
		need(BuyerSectionIdentity, "billingAddress", "Billing Address is required (or tick same as registered)")
	}
	if len(b.Brands) == 0 {
		need(BuyerSectionIdentity, "brands", "at least one brand is required")
	}
	for _, role := range []struct{ key, label string }{
		{BuyerContactRolePO, "PO"}, {BuyerContactRoleAccountsPayable, "Accounts Payable"},
	} {
		if !hasPrimaryContact(b.Contacts, role.key) {
			need(BuyerSectionIdentity, "contacts", "a primary "+role.label+" contact is required")
		}
	}
	if len(b.ShippingDestinations) == 0 {
		need(BuyerSectionIdentity, "shippingDestinations", "at least one shipping destination is required")
	}
	if len(b.SizeList) == 0 {
		need(BuyerSectionIdentity, "sizeList", "at least one size list row is required")
	}

	// Commercial & Finance
	if len(b.Currencies) == 0 {
		need(BuyerSectionFinance, "currencies", "at least one currency is required")
	}
	termsOK := false
	for _, t := range b.PaymentTerms {
		if !blank(t.PaymentTerms) && !blank(t.Incoterm) {
			termsOK = true
			break
		}
	}
	if !termsOK {
		need(BuyerSectionFinance, "paymentTerms", "at least one payment term with payment terms and incoterm is required")
	}
	if !payerReady {
		need(BuyerSectionFinance, "payerBuyerId", "the payer entity must be an Active buyer")
	}

	// Compliance & Quality (shown, not blocking)
	if len(b.CertificateRequirements) == 0 {
		need(BuyerSectionCompliance, "certificateRequirements", "no certificate requirements yet")
	}
	if len(b.QualityAssessments) == 0 {
		need(BuyerSectionCompliance, "qualityAssessments", "no quality assessment yet")
	}
	if len(b.InspectionArrangements) == 0 {
		need(BuyerSectionCompliance, "inspectionArrangements", "no inspection arrangement yet")
	}

	owners := b.SectionOwners.Data()
	res := BuyerSetupResult{CanActivate: true, Missing: []FieldValidationError{}}
	for _, s := range BuyerSections {
		st := BuyerSectionStatus{
			Key: s.Key, Label: s.Label, OwnerRole: s.DefaultOwnerRole, Blocking: s.Blocking,
			Missing: missing[s.Key], Complete: len(missing[s.Key]) == 0,
		}
		if st.Missing == nil {
			st.Missing = []FieldValidationError{}
		}
		if o, ok := owners[s.Key]; ok {
			o := o
			st.Owner = &o
			if o.Role != "" {
				st.OwnerRole = o.Role
			}
		}
		if s.Blocking && !st.Complete {
			res.CanActivate = false
			res.Missing = append(res.Missing, st.Missing...)
		}
		res.Sections = append(res.Sections, st)
	}
	res.Selectable = res.CanActivate && NormalizeBuyerStatus(b.Status) == BuyerStatusActive
	return res
}

func hasPrimaryContact(contacts []BuyerContact, role string) bool {
	for i := range contacts {
		if contacts[i].IsPrimary && contacts[i].HasRole(role) {
			return true
		}
	}
	return false
}
