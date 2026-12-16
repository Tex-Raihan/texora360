package sourcing

import (
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
	"backend2/models"
)

// buyerReqFixture is two buyers' requirements and documents, and items on
// their cost sheets.
type buyerReqFixture struct {
	db                                *gorm.DB
	nordicKids, nordicMen, otherBuyer uint // item ids
	legacy                            uint // an item whose sheet has no buyer id
	nordic, other                     uint // buyer ids
}

func setupBuyerReqs(t *testing.T) buyerReqFixture {
	t.Helper()
	db := testutil.SetupDB(t, &models.BiddingEvent{}, &models.BiddingEventItem{}, &models.BiddingEventDocument{},
		&models.Item{}, &models.CostSheet{}, &models.OrderBook{},
		&models.BuyerDocument{}, &models.BuyerTestingRequirement{}, &models.BuyerCertificateRequirement{})
	raw := db.Session(&gorm.Session{SkipHooks: true})
	create := func(v any) {
		t.Helper()
		if err := raw.Create(v).Error; err != nil {
			t.Fatal(err)
		}
	}
	f := buyerReqFixture{db: db, nordic: 7, other: 8}

	// item makes a line of category (with extra) on a sheet for buyer
	// (nil: legacy) and brand: an order's sheet, or a standalone one whose
	// label is the brand.
	item := func(buyer *uint, brand string, onOrder bool, category, extra string) uint {
		t.Helper()
		sheet := models.CostSheet{BuyerID: buyer, PublicID: uuid.New()}
		if onOrder {
			o := models.OrderBook{Brand: brand}
			if buyer != nil {
				o.BuyerID = *buyer
			}
			create(&o)
			sheet.OrderBookID = &o.ID
		} else {
			sheet.Label = brand
		}
		create(&sheet)
		it := models.Item{CostSheetID: sheet.ID, Category: models.ItemCategory(category), Extra: datatypes.JSON(extra)}
		create(&it)
		return it.ID
	}
	f.nordicKids = item(&f.nordic, "Nordic Kids", true, "trim", `{"trimCategory":"Zipper"}`)
	f.nordicMen = item(&f.nordic, "Nordic Men", false, "fabric", `{"fabricCategory":"Woven"}`)
	f.otherBuyer = item(&f.other, "", true, "packing", `{"trimCategory":"Carton"}`)
	f.legacy = item(nil, "Nordic Kids", true, "trim", `{"trimCategory":"Zipper"}`)

	for _, r := range []models.BuyerTestingRequirement{
		{ItemCategory: "zipper", TestSpecimen: "Pull strength", AcceptanceCriteria: "≥ 70 N", StageFrequency: "Bulk", Lab: "SGS"},
		{ItemCategory: "Fabric", TestSpecimen: "Shrinkage", Brand: "Nordic Men", AcceptanceCriteria: "±3%"},
		{ItemCategory: "Fabric", TestSpecimen: "Pilling", Brand: "Nordic Kids"}, // no Nordic Kids fabric
		{ItemCategory: "Carton", TestSpecimen: "Burst"},                         // the other buyer's category
		// The first row again, its category capitalised: listed once.
		{ItemCategory: "Zipper", TestSpecimen: "Pull strength", AcceptanceCriteria: "≥ 70 N", StageFrequency: "Bulk", Lab: "SGS"},
	} {
		r.BuyerID = f.nordic
		create(&r)
	}
	other := models.BuyerTestingRequirement{ItemCategory: "Carton", TestSpecimen: "Drop test"}
	other.BuyerID = f.other
	create(&other)

	for _, c := range []models.BuyerCertificateRequirement{
		{Requirement: "OEKO-TEX", RequiredCondition: "Class 1"},
		{Requirement: "GOTS", Brand: "Nordic Men"},
		{Requirement: "BCI", Brand: "Elsewhere"},
	} {
		c.BuyerID = f.nordic
		create(&c)
	}

	for _, d := range []models.BuyerDocument{
		{DocType: "Buyer Manual", Title: "QA Manual", DocVersion: "v2", EffectiveDate: "2026-01-01", FileURL: "https://x/qa2.pdf", ShareWithSuppliers: true},
		{DocType: "Buyer Manual", Title: "QA Manual", DocVersion: "3", EffectiveDate: "2026-06-01", FileURL: "https://x/qa3.pdf", ShareWithSuppliers: true},
		{DocType: "Buyer Manual", Title: "QA Manual", DocVersion: "4", EffectiveDate: "2027-01-01", FileURL: "https://x/qa4.pdf", ShareWithSuppliers: true}, // not yet in force
		{DocType: "Test Manual", Title: "Kids", Brand: "Nordic Kids", FileURL: "https://x/kids.pdf", ShareWithSuppliers: true},
		{DocType: "Test Manual", Title: "Elsewhere", Brand: "Elsewhere", FileURL: "https://x/else.pdf", ShareWithSuppliers: true},
		{DocType: "Price list", Title: "Internal", FileURL: "https://x/internal.pdf"}, // not shared
		{DocType: "Buyer Manual", Title: "No file", ShareWithSuppliers: true},
	} {
		d.BuyerID = f.nordic
		create(&d)
	}
	return f
}

func TestLoadBidRequirements(t *testing.T) {
	f := setupBuyerReqs(t)
	got, err := LoadBidRequirements(f.db, []uint{f.nordicKids, f.nordicMen, f.legacy})
	if err != nil {
		t.Fatal(err)
	}
	wantTests := []string{
		"Pull strength (zipper): ≥ 70 N · Bulk · SGS",
		"Shrinkage (Fabric): ±3%",
	}
	if strings.Join(got.Tests, "|") != strings.Join(wantTests, "|") {
		t.Errorf("tests = %q, want %q", got.Tests, wantTests)
	}
	wantCerts := []string{"OEKO-TEX: Class 1", "GOTS"}
	if strings.Join(got.Certificates, "|") != strings.Join(wantCerts, "|") {
		t.Errorf("certificates = %q, want %q", got.Certificates, wantCerts)
	}

	// The other buyer's item takes only that buyer's rows.
	got, err = LoadBidRequirements(f.db, []uint{f.otherBuyer})
	if err != nil {
		t.Fatal(err)
	}
	if strings.Join(got.Tests, "|") != "Drop test (Carton)" || len(got.Certificates) != 0 {
		t.Errorf("other buyer: %+v", got)
	}

	// A legacy sheet (no buyer id) carries nothing, and nothing is not nil.
	got, err = LoadBidRequirements(f.db, []uint{f.legacy})
	if err != nil {
		t.Fatal(err)
	}
	if got.Tests == nil || got.Certificates == nil || len(got.Tests)+len(got.Certificates) != 0 {
		t.Errorf("legacy: %+v", got)
	}
}

func docNames(docs []BidDocument) string {
	names := make([]string, len(docs))
	for i, d := range docs {
		names[i] = d.Name() + " " + d.FileURL
	}
	return strings.Join(names, "|")
}

func TestBidDocuments_SnapshotAtLaunch(t *testing.T) {
	f := setupBuyerReqs(t)
	e := models.BiddingEvent{Source: models.BiddingSourceUnsPool, Status: models.BiddingStatusDraft, Currency: "USD", BiddingDays: 1}
	if err := f.db.Create(&e).Error; err != nil {
		t.Fatal(err)
	}
	for _, id := range []uint{f.nordicKids, f.nordicMen} {
		if err := f.db.Create(&models.BiddingEventItem{BiddingEventID: e.ID, ItemID: id}).Error; err != nil {
			t.Fatal(err)
		}
	}
	items := []uint{f.nordicKids, f.nordicMen}
	july := time.Date(2026, 7, 1, 9, 0, 0, 0, time.UTC)
	want := "Buyer Manual: QA Manual (v3) https://x/qa3.pdf|Test Manual: Kids https://x/kids.pdf"

	// A draft shows what is in force now.
	docs, err := LoadBidDocuments(f.db, &e, items, july)
	if err != nil {
		t.Fatal(err)
	}
	if got := docNames(docs); got != want {
		t.Errorf("draft: %s\nwant %s", got, want)
	}

	// Launched in July, it keeps the July revisions after v4 comes into force.
	if err := SnapshotBidDocuments(f.db, &e, july); err != nil {
		t.Fatal(err)
	}
	if e.DocumentsSnapshotAt == nil {
		t.Fatal("the event isn't marked snapshotted")
	}
	later := july.AddDate(1, 0, 0)
	if err := SnapshotBidDocuments(f.db, &e, later); err != nil { // a second launch: kept
		t.Fatal(err)
	}
	var stored models.BiddingEvent
	if err := f.db.First(&stored, e.ID).Error; err != nil {
		t.Fatal(err)
	}
	if stored.DocumentsSnapshotAt == nil || !stored.DocumentsSnapshotAt.Equal(july) {
		t.Fatalf("documentsSnapshotAt = %v, want %v", stored.DocumentsSnapshotAt, july)
	}
	docs, err = LoadBidDocuments(f.db, &stored, items, later)
	if err != nil {
		t.Fatal(err)
	}
	if got := docNames(docs); got != want {
		t.Errorf("after launch: %s\nwant %s", got, want)
	}
	if live, _ := currentBidDocuments(f.db, items, later.Format("2006-01-02")); !strings.Contains(docNames(live), "(v4)") {
		t.Errorf("v4 should be in force by then: %s", docNames(live))
	}

	// Back to a draft (a relaunch): the snapshot goes, so the next launch
	// takes v4.
	if err := ClearBidDocuments(f.db, &stored); err != nil {
		t.Fatal(err)
	}
	var n int64
	f.db.Model(&models.BiddingEventDocument{}).Where("bidding_event_id = ?", e.ID).Count(&n)
	if n != 0 || stored.DocumentsSnapshotAt != nil {
		t.Fatalf("after clear: %d rows, snapshot %v", n, stored.DocumentsSnapshotAt)
	}
	if err := SnapshotBidDocuments(f.db, &stored, later); err != nil {
		t.Fatal(err)
	}
	docs, err = LoadBidDocuments(f.db, &stored, items, later)
	if err != nil {
		t.Fatal(err)
	}
	if got := docNames(docs); !strings.HasPrefix(got, "Buyer Manual: QA Manual (v4)") {
		t.Errorf("relaunched: %s", got)
	}
}

func TestBidDocument_Name(t *testing.T) {
	for _, c := range []struct {
		d    BidDocument
		want string
	}{
		{BidDocument{DocType: "Buyer Manual", Title: "QA", DocVersion: "v2.1"}, "Buyer Manual: QA (v2.1)"},
		{BidDocument{DocType: "Buyer Manual", DocVersion: "V3"}, "Buyer Manual (v3)"},
		{BidDocument{Title: "QA"}, "QA"},
		{BidDocument{}, "Buyer document"},
	} {
		if got := c.d.Name(); got != c.want {
			t.Errorf("%+v: %q, want %q", c.d, got, c.want)
		}
	}
}

func TestStatus_BuyerRequirementsCountAsFilled(t *testing.T) {
	// Value addition: Quantity, Source and UM, then the six shared fields.
	in := statusInputs{Category: "mis", TotalReq: 5, Source: "Local", Um: "PCS"}
	if got := StatusPercent(in); got != 3*100/9 {
		t.Fatalf("without requirements: %d", got)
	}
	in.BuyerTests = []string{"Pull strength (Zipper)"}
	in.BuyerCertificates = []string{"OEKO-TEX: Class 1", "GOTS"}
	if got := StatusPercent(in); got != 5*100/9 {
		t.Errorf("with the buyer's requirements: %d", got)
	}
	// The item's own requirement comes first.
	in.Extra = map[string]any{"testRequirement": "As per sample"}
	if got := statusValue(fieldTestRequirement, in); got != "As per sample; Pull strength (Zipper)" {
		t.Errorf("test requirement = %q", got)
	}
	if got := statusValue(fieldCertificateRequirement, in); got != "OEKO-TEX: Class 1; GOTS" {
		t.Errorf("certificate requirement = %q", got)
	}
}

func TestAttachBuyerRequirements(t *testing.T) {
	f := setupBuyerReqs(t)
	var rows []lineRow
	if err := lines(f.db).Where("i.id IN ?", []uint{f.nordicKids, f.nordicMen, f.otherBuyer, f.legacy}).
		Select(lineColumns).Order("i.id ASC").Scan(&rows).Error; err != nil {
		t.Fatal(err)
	}
	out := toLines(rows)
	before := map[uint]int{}
	for _, l := range out {
		before[l.ItemID] = l.StatusPercent
	}
	if err := attachBuyerRequirementsTo(f.db, out); err != nil {
		t.Fatal(err)
	}
	byID := map[uint]Line{}
	for _, l := range out {
		byID[l.ItemID] = l
	}
	check := func(id uint, tests, certs string, gained int) {
		t.Helper()
		l := byID[id]
		if got := strings.Join(l.status.BuyerTests, "|"); got != tests {
			t.Errorf("item %d tests = %q, want %q", id, got, tests)
		}
		if got := strings.Join(l.status.BuyerCertificates, "|"); got != certs {
			t.Errorf("item %d certificates = %q, want %q", id, got, certs)
		}
		if l.StatusPercent != StatusPercent(l.status) || l.StatusPercent < before[id] {
			t.Errorf("item %d percent %d (was %d)", id, l.StatusPercent, before[id])
		}
		if n := len(fieldsFor(l.status.Category, l.status.Extra)); gained > 0 && l.StatusPercent == before[id] && n > 0 {
			t.Errorf("item %d: the percent didn't move", id)
		}
	}
	// Each line takes only the rows for itself: its buyer, brand and category.
	check(f.nordicKids, "Pull strength (zipper): ≥ 70 N · Bulk · SGS", "OEKO-TEX: Class 1", 2)
	check(f.nordicMen, "Shrinkage (Fabric): ±3%", "OEKO-TEX: Class 1|GOTS", 2)
	check(f.otherBuyer, "Drop test (Carton)", "", 1)
	check(f.legacy, "", "", 0)
	if byID[f.legacy].StatusPercent != before[f.legacy] {
		t.Errorf("a legacy line keeps its percent")
	}
}
