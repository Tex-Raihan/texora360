package models

import (
	"testing"

	"gorm.io/datatypes"
)

func TestBuyerStatusTransitions(t *testing.T) {
	cases := []struct {
		from, to string
		ok       bool
	}{
		{BuyerStatusDraft, BuyerStatusActive, true}, // no approval step
		{BuyerStatusDraft, BuyerStatusInactive, false},
		{BuyerStatusActive, BuyerStatusInactive, true},
		{BuyerStatusActive, BuyerStatusDraft, false},
		{BuyerStatusInactive, BuyerStatusActive, true},
		{BuyerStatusInactive, BuyerStatusDraft, false},
		{"", BuyerStatusActive, true}, // empty reads as Draft
	}
	for _, tc := range cases {
		if got := CanBuyerTransition(tc.from, tc.to); got != tc.ok {
			t.Errorf("%q -> %q: got %v, want %v", tc.from, tc.to, got, tc.ok)
		}
	}
	if BuyerStatusActive != "11_buyer_add" || BuyerStatusLabel(BuyerStatusActive) != "Active" ||
		BuyerStatusLabel(BuyerStatusInactive) != "Inactive" || BuyerStatusLabel("") != "Draft" {
		t.Errorf("unexpected codes or labels")
	}
	if BuyerDeletable(BuyerStatusActive) || !BuyerDeletable(BuyerStatusDraft) || !BuyerDeletable(BuyerStatusInactive) {
		t.Errorf("only Draft and Inactive buyers may be deleted")
	}
}

// readyBuyer is a buyer that meets the minimum setup.
func readyBuyer() *Buyer {
	return &Buyer{
		ClientType: "Brand owner", ClientLegalName: "Acme Apparel Ltd", BuyerName: "Acme", Label: "Key Account",
		BuyerGroup: "Acme Group", Country: "Germany", Region: "Europe", RegisteredAddress: "1 Main St",
		BillingSameAsRegistered: true,
		Brands:                  []BuyerBrand{{BrandName: "Acme Kids"}},
		Contacts: []BuyerContact{
			{ContactName: "Pia", Roles: datatypes.JSONSlice[string]{BuyerContactRolePO}, IsPrimary: true},
			{ContactName: "Ola", Roles: datatypes.JSONSlice[string]{BuyerContactRoleAccountsPayable}, IsPrimary: true},
		},
		ShippingDestinations: []BuyerShippingDestination{{DestinationCountry: "Germany"}},
		SizeList:             []BuyerSizeList{{Department: "Kids", ProductCategory: "Tops", ProductType: "Tee", SizeType: "Alpha"}},
		Currencies:           []BuyerCurrency{{Currency: "EUR"}},
		PaymentTerms:         []BuyerPaymentTerm{{PaymentTerms: "60 days", Incoterm: "FOB"}},
	}
}

func TestBuyerSetup(t *testing.T) {
	empty := BuyerSetup(&Buyer{BuyerName: "Acme"}, true)
	if empty.CanActivate || empty.Selectable {
		t.Fatalf("an empty buyer can't be activated")
	}
	fields := map[string]bool{}
	for _, m := range empty.Missing {
		fields[m.Field] = true
	}
	for _, f := range []string{"clientType", "clientLegalName", "billingAddress", "brands", "contacts",
		"shippingDestinations", "sizeList", "currencies", "paymentTerms"} {
		if !fields[f] {
			t.Errorf("missing list lacks %s: %+v", f, empty.Missing)
		}
	}
	if fields["certificateRequirements"] {
		t.Errorf("Compliance & Quality must not block activation")
	}
	if len(empty.Sections) != 3 || empty.Sections[0].OwnerRole != "Merchandiser" || empty.Sections[1].OwnerRole != "ACC_SAP" {
		t.Errorf("unexpected sections: %+v", empty.Sections)
	}

	b := readyBuyer()
	ready := BuyerSetup(b, true)
	if !ready.CanActivate || len(ready.Missing) != 0 {
		t.Fatalf("a set-up buyer can be activated, missing: %+v", ready.Missing)
	}
	if ready.Selectable {
		t.Errorf("a Draft is never selectable")
	}
	b.Status = BuyerStatusActive
	if !BuyerSetup(b, true).Selectable {
		t.Errorf("an Active, set-up buyer is selectable")
	}
	if BuyerSetup(b, false).Selectable {
		t.Errorf("a buyer whose payer isn't Active is not selectable")
	}

	// A section owner overrides the default owner role.
	b.SectionOwners = datatypes.NewJSONType(map[string]BuyerSectionOwner{
		BuyerSectionFinance: {UserID: 9, Name: "Farah", Role: "ACC_SAP"},
	})
	if s := BuyerSetup(b, true).Sections[1]; s.Owner == nil || s.Owner.Name != "Farah" {
		t.Errorf("section owner not shown: %+v", s)
	}
}

func TestBuyerContactsPrimaryPerRoleAndBrand(t *testing.T) {
	po := datatypes.JSONSlice[string]{BuyerContactRolePO}
	ok := &Buyer{BuyerName: "Acme", Contacts: []BuyerContact{
		{ContactName: "A", Roles: po, IsPrimary: true},
		{ContactName: "B", Roles: po, IsPrimary: true, Brand: "Kids"}, // other brand: fine
		{ContactName: "C", Roles: po, IsPrimary: false},
	}}
	if err := ok.Validate(); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	clash := &Buyer{BuyerName: "Acme", Contacts: []BuyerContact{
		{ContactName: "A", Roles: po, IsPrimary: true, Brand: "Kids"},
		{ContactName: "B", Roles: po, IsPrimary: true, Brand: "kids "},
	}}
	ve, isVE := AsValidationErrors(clash.Validate())
	if !isVE || ve.Errors[0].Tag != "unique_primary" {
		t.Fatalf("two primary PO contacts for one brand must be refused, got %v", clash.Validate())
	}
	unknown := &Buyer{BuyerName: "Acme", Contacts: []BuyerContact{{Roles: datatypes.JSONSlice[string]{"Boss"}}}}
	if unknown.Validate() == nil {
		t.Errorf("an unknown role must be refused")
	}
}

func TestBuyerSamplingPrerequisiteOrder(t *testing.T) {
	ok := &Buyer{BuyerName: "Acme", SamplingRequirements: []BuyerSamplingRequirement{
		{SampleStage: "Proto"},
		{SampleStage: "Fit", Prerequisite1: "Proto"},
		{SampleStage: "PP", Prerequisite1: "fit", Prerequisite2: "Proto"},
	}}
	ok.Normalize()
	if err := ok.Validate(); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if ok.SamplingRequirements[2].Position != 3 {
		t.Errorf("positions follow row order when not given")
	}
	bad := &Buyer{BuyerName: "Acme", SamplingRequirements: []BuyerSamplingRequirement{
		{SampleStage: "Fit", Prerequisite1: "PP"},
		{SampleStage: "PP"},
	}}
	bad.Normalize()
	if bad.Validate() == nil {
		t.Errorf("a prerequisite listed later must be refused")
	}
}

func TestBuyerDerivedFields(t *testing.T) {
	b := &Buyer{
		BuyerName: "Acme", BuyerCode: "BY-0007",
		Brands:                  []BuyerBrand{{BrandName: "A", BrandCode: "BY-0007-B03"}, {BrandName: "B"}, {BrandName: "C"}},
		CommercialExpenses:      []BuyerCommercialExpense{{ActualTotal: 1000, EligibleOrderPcs: 3, ActualCostPerPc: 99}},
		Exposures:               []BuyerExposure{{ExposureCap: 500, CurrentExposure: 120.5}},
		BillingSameAsRegistered: true, RegisteredAddress: "1 Main St", BillingAddress: "elsewhere",
	}
	b.Normalize()
	b.AssignBrandCodes()
	if b.Brands[0].BrandCode != "BY-0007-B03" || b.Brands[1].BrandCode != "BY-0007-B04" || b.Brands[2].BrandCode != "BY-0007-B05" {
		t.Errorf("brand codes: kept ones stay, new ones follow: %+v", b.Brands)
	}
	if b.CommercialExpenses[0].ActualCostPerPc != 333.3333 {
		t.Errorf("cost per pc = %v", b.CommercialExpenses[0].ActualCostPerPc)
	}
	if b.Exposures[0].Headroom != 379.5 {
		t.Errorf("headroom = %v", b.Exposures[0].Headroom)
	}
	if b.BillingAddress != "1 Main St" || b.Status != BuyerStatusDraft {
		t.Errorf("billing address mirrors registered; status defaults to Draft")
	}
}

func TestBuyerDuplicateKeys(t *testing.T) {
	if BuyerNameKey("Acme Apparel Ltd.") != BuyerNameKey("ACME  APPAREL LIMITED") {
		t.Errorf("legal suffixes and punctuation must not matter")
	}
	if BuyerNameKey("H&M") != BuyerNameKey("H and M") {
		t.Errorf("& reads as and")
	}
	if BuyerNameKey("Limited") != "limited" {
		t.Errorf("a name that is only a suffix is kept")
	}
	if BuyerIDKey("12-345 678/a") != "12345678A" {
		t.Errorf("IDs compare on letters and digits only")
	}
	if !(BuyerDuplicateMatch{MatchedOn: []string{BuyerMatchTaxID}}).Hard() ||
		(BuyerDuplicateMatch{MatchedOn: []string{BuyerMatchLegalName}}).Hard() {
		t.Errorf("only ID matches are hard")
	}
}

func TestCountryKeyMatchesShortNames(t *testing.T) {
	for short, full := range map[string]string{
		"USA": "United States", " uk ": "United Kingdom", "UAE": "United Arab Emirates", "india": "India",
	} {
		if countryKey(short) != countryKey(full) {
			t.Errorf("%q and %q should be the same country", short, full)
		}
	}
}
