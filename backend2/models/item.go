package models

import (
	"crypto/rand"
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// ItemCategory distinguishes which legacy table a row would have belonged
// to. Item replaces Fabric, Trim, Packing, Mis, and Other — all five
// carried the same costing / PI / approval workflow and differed only in a
// handful of fields, so they no longer need five near-duplicate structs
// (and five duplicate sets of PI/CAD/IE relation tables) to express that.
//
// Category is set once at creation and should be treated as immutable —
// it identifies which "tab" a row was created from and how Extra is
// interpreted; it is not meant to be edited afterward.
type ItemCategory string

// Item.VerifyStatus values. A line in the USN Pool has none; pressing
// "Verify Request" on a nominated line moves it to ItemVerifyVerified,
// which takes it out of the pool and puts it in the merchandiser's open
// tasks.
// The three states, in order:
//
//   - ItemVerifyNone — never sent; the line sits in the USN Pool.
//   - ItemVerifyVerified — Sourcing pressed "Verify Request": the line is
//     out of the pool and on the merchandiser's dashboard.
//   - ItemVerifyMerchantVerified — the merchandiser confirmed it: the line
//     is back in the pool (Status back to what it was) and can be grouped
//     and sent out to bid like any other, but is now marked verified, so
//     it no longer shows the "Non-Verified" tag.
const (
	ItemVerifyNone             = ""
	ItemVerifyVerified         = "6410_uns_verify_requested"
	ItemVerifyMerchantVerified = "6420_uns_merchant_verified"
)

// Item.Status values this package sets. A line starts "pending" when its
// cost sheet row is created (controllers/cost_sheet_order_controller.go);
// sending its verification request moves it to ItemStatusForVerification,
// and cancelling puts back whatever it was (VerifyPrevStatus).
const (
	ItemStatusPending         = "pending"
	ItemStatusForVerification = "for verification"
	ItemStatusUnsQuery        = "700_uns_query"
)

const (
	ItemCategoryFabric   ItemCategory = "fabric"
	ItemCategoryTrim     ItemCategory = "trim"
	ItemCategoryPacking  ItemCategory = "packing"
	ItemCategoryMis      ItemCategory = "mis"
	ItemCategoryOther    ItemCategory = "other"
	ItemCategoryRevision ItemCategory = "revision"

	// ItemCategoryRevisionOld / ItemCategoryRevisionNew are the Cost
	// Details page's "Add Revision Log" popup's two tabs: "Change Existing
	// Item" stores the changed copy of an already-saved line as
	// revision_old (Extra.changesUsn holds the usn it changes), and "Add
	// New Item" stores the brand-new line as revision_new, with the
	// section the user picked for it in Extra.revisionCategory.
	//
	// A revision_new row is a new line, so it is issued its own usn —
	// tagged with the section in Extra.revisionCategory rather than with
	// revision_new, so a new fabric is F44-… and a new packing trim
	// P44-… from the moment it is raised (see UsnCategory). A
	// revision_old row is NOT: it records a change
	// to a line that already exists, so it reuses that line's usn (see
	// BeforeCreate and controllers.revisionOldUsn) and the two rows share
	// one — which is why idx_items_usn is unique for every other category
	// only (see config.repairItemUsnIndex).
	//
	// ItemCategoryRevision is the single category those two replace, kept
	// so rows stored before the split still load.
	ItemCategoryRevisionOld ItemCategory = "revision_old"
	ItemCategoryRevisionNew ItemCategory = "revision_new"
)

// The "Modification Type" a revision_old row carries: what its new value
// replaces in the line it changes. A price change moves the price alone; a
// consumption or wastage change moves that figure and the requirement it
// works out to; a content change moves neither — it restates what the item
// is, as that section's own form (kept in Extra.contentChange).
const (
	RevisionTypePrice       = "price"
	RevisionTypeConsumption = "consumption"
	RevisionTypeWastage     = "wastage"
	RevisionTypeContent     = "content"
)

// A Revision Log row's own status, separate from Item.Status: coded the
// way every other status in the system is, "<number>_<name>", carrying on
// from the cost sheet flow's 100–400 (see the frontend's statusMap).
//
// The merchant raises a revision at 500, where it is theirs to edit, drop
// or submit; submitting puts it at 501 with Audit, which accepts it (600)
// or sends it back (520, mirroring the flow's x20 send-backs) for the
// merchant to correct and submit again. Nothing a revision says counts
// towards the sheet's figures, or the order's FOB, until it reaches 600 —
// and an accepted revision can never be deleted, it is the record of a
// change that has already been costed in.
//
// A usn may carry only one unsettled revision (anything short of 600) at a
// time — see controllers.ensureSinglePendingRevision.
const (
	RevisionStatusRaised    = "500_cs_revision"
	RevisionStatusSubmitted = "501_cs_revision_audit"
	RevisionStatusRejected  = "520_cs_revision_rejected"
	// RevisionStatusCeo: Audit passed it on; with the CEO, who approves it
	// (600) or sends it back (520).
	RevisionStatusCeo      = "502_cs_revision_ceo"
	RevisionStatusApproved = "600_cs_revision_approved"
)

// RevisionTransitions is every move a revision's status may make, by the
// status it is in. The merchant owns 500 and 520 (submit / resubmit),
// Audit owns 501 (accept or send back), and 600 is final.
var RevisionTransitions = map[string][]string{
	RevisionStatusRaised:    {RevisionStatusSubmitted},
	RevisionStatusSubmitted: {RevisionStatusCeo, RevisionStatusRejected},
	RevisionStatusCeo:       {RevisionStatusApproved, RevisionStatusRejected},
	RevisionStatusRejected:  {RevisionStatusSubmitted},
	RevisionStatusApproved:  {},
}

// CanTransitionRevision reports whether a revision may move from one
// status to another. Staying put is always allowed.
func CanTransitionRevision(from, to string) bool {
	if from == to {
		return true
	}
	// A row stored before revisions had statuses behaves as a raised one.
	if from == "" {
		from = RevisionStatusRaised
	}
	for _, allowed := range RevisionTransitions[from] {
		if allowed == to {
			return true
		}
	}
	return false
}

// IsRevisionCategory reports whether rows of this category belong to the
// Revision Log, whichever of its two tabs raised them.
func IsRevisionCategory(c ItemCategory) bool {
	return c == ItemCategoryRevision ||
		c == ItemCategoryRevisionOld ||
		c == ItemCategoryRevisionNew
}

// Item is the unified replacement for Fabric, Trim, Packing, Mis, and
// Other.
//
// Fields that only one or two of the five legacy tables ever populated
// (Fabric's Construction/FabricTypeOption/SolidAop/ApprovedYy/Action/
// FinalizedSupplier/Financial/Approval/PoDownload/InHouse; Packing's
// UniqueMaterialId/EmptyColumn/Date1-3/Total2/PiNumber/PiReceivedData/
// PiQty/DelDate/PoIssue/MatInhouse/InhouseQty/InhouseDate/IssueToCutting/
// RcvFromCutting; Mis and Other's Field7-Field14) are intentionally not
// dedicated columns here — they live in Extra (jsonb), keyed by whatever
// name the frontend already sends. This keeps every row's shape honest
// (no columns that are NULL for 4 out of 5 categories) and means adding a
// new category-specific field is a frontend change, not a migration.
//
// VALIDATION: only the fields that are meaningful across every category
// and clearly wrong when negative/missing are tagged (Category, ItemName,
// the costing numbers). The many free-text audit/date/status strings are
// left untagged rather than guessing a format — Extra is untouched
// entirely since its shape is category-defined and not this struct's job
// to police.
type Item struct {
	CostSheetID uint         `json:"costSheetId" gorm:"index" validate:"required"`
	Category    ItemCategory `json:"category" gorm:"index;not null" validate:"required,oneof=fabric trim packing mis other revision revision_old revision_new"`
	// Usn is unique for every category but revision_old, whose rows share
	// the usn of the line they change — so the index is a partial unique
	// one (config.repairItemUsnIndex), not the plain `uniqueIndex` this
	// tag would build. AutoMigrate leaves an index it finds by name alone,
	// so the tag stays a plain index to say what this column really is.
	Usn string `json:"usn" gorm:"index"`

	// --- Identity / description ---
	// Was FabricName on Fabric, Item on Packing/Trim; Mis/Other used
	// ItemType alone and left this blank.
	ItemName    string `json:"itemName" validate:"required,max=255"`
	ItemType    string `json:"itemType"`
	Description string `json:"description"`
	Source      string `json:"source"`

	// --- Costing ---
	PerPcsValue          float64 `json:"perPcsValue" validate:"gte=0"`
	Gsm                  string  `json:"gsm"`
	Yy                   float64 `json:"yy" validate:"gte=0"`
	Um                   string  `json:"um"`
	Wastage              float64 `json:"wastage" validate:"gte=0"`
	Price                float64 `json:"price" validate:"gte=0"`
	Total                float64 `json:"total" validate:"gte=0"`
	TotalReq             float64 `json:"totalReq" validate:"gte=0"`
	TotalProjectedAmount float64 `json:"totalProjectedAmount" validate:"gte=0"`
	Cost                 float64 `json:"cost" validate:"gte=0"`
	SumTotalReq          float64 `json:"sumTotalReq" validate:"gte=0"` // fabric-only; zero elsewhere

	// --- Knit fabric construction ---
	// Written by the Cost Details page's Add Fabric popup when Category is
	// a knit one: its knit layout replaces the woven counts/EPI/PPI (which
	// stay in Extra) with these. They are columns rather than Extra keys
	// because they are measured numbers the costing and fabric reports
	// read; every non-knit row simply leaves them zero/blank.
	YarnCount       float64 `json:"yarnCount" validate:"gte=0"`
	LoopLength      float64 `json:"loopLength" validate:"gte=0"`
	Gauge           float64 `json:"gauge" validate:"gte=0"`
	ShrinkageLength float64 `json:"shrinkageLength"` // signed: negative is growth
	ShrinkageWidth  float64 `json:"shrinkageWidth"`  // signed: negative is growth
	FinishType      string  `json:"finishType"`
	DevelopSupplier string  `json:"developSupplier"`

	// --- Execution figures ---
	// Shown on the Cost Details item popup beside the costed figures: what
	// was approved, actually used, budgeted, received and so on. They are
	// written by the procurement flows (PI, LC, goods receipt, stock), never
	// by the cost sheet save — which assigns only the costing fields above —
	// so a save leaves them as they are. Zero means "not recorded yet".
	// Approved price and the PI price / qty / value reuse ApprovedPrice and
	// the TotalPi* columns below.
	ApprovedConsumption float64 `json:"approvedConsumption" validate:"gte=0"`
	ActualConsumption   float64 `json:"actualConsumption" validate:"gte=0"`
	BudgetPrice         float64 `json:"budgetPrice" validate:"gte=0"`
	BudgetValue         float64 `json:"budgetValue" validate:"gte=0"`
	SupplementaryQty    float64 `json:"supplementaryQty" validate:"gte=0"`
	ReceivedQty         float64 `json:"receivedQty" validate:"gte=0"`
	UtilisedQty         float64 `json:"utilisedQty" validate:"gte=0"`
	LcAcceptanceQty     float64 `json:"lcAcceptanceQty" validate:"gte=0"`
	StockQty            float64 `json:"stockQty" validate:"gte=0"`
	LcValue             float64 `json:"lcValue" validate:"gte=0"`
	AcceptanceValue     float64 `json:"acceptanceValue" validate:"gte=0"`

	// --- Images ---
	// ItemImage is the item's own picture, uploaded through
	// fileuploader.UploadItemImage (fileuploader/item_image.go): that
	// endpoint converts whatever the user picked to WebP before storing it,
	// so this always holds a hosted .webp URL. It is separate from
	// ImagePath, the image slot the cost sheet row already carried.
	ItemImage         string `json:"itemImage" validate:"omitempty,url"`
	ImagePath         string `json:"imagePath" validate:"omitempty,url"`
	ItemThumbnailPath string `json:"itemThumbnailPath" validate:"omitempty,url"`
	ItemThumbnailName string `json:"itemThumbnailName"`

	// --- Sourcing: USN verification (the UNS Pool's "Verify Request") ---
	// VerifyStatus is empty while the line is still waiting in the pool and
	// ItemVerifyVerified once Sourcing has sent its verification request to
	// the merchandiser: the line then leaves the pool (internal/sourcing/
	// pool.go) and becomes the merchandiser's open task. It is its own
	// column rather than part of Status, which is the cost sheet's approval
	// workflow and is rewritten whenever a sheet is saved.
	VerifyStatus      string     `json:"verifyStatus" gorm:"index"`
	VerifyRequestedAt *time.Time `json:"verifyRequestedAt"`
	// VerifyRequestedBy is who pressed Verify Request (the claims name).
	VerifyRequestedBy string `json:"verifyRequestedBy"`
	// VerifyPrevStatus is the Status the line had before the request, so
	// cancelling — or the merchandiser confirming — restores it rather
	// than guessing "pending".
	VerifyPrevStatus string `json:"verifyPrevStatus"`
	// VerifyVerifiedAt / VerifyVerifiedBy record the merchandiser's answer.
	VerifyVerifiedAt *time.Time `json:"verifyVerifiedAt"`
	VerifyVerifiedBy string     `json:"verifyVerifiedBy"`

	// --- Approval workflow ---
	// SourcingStatus tracks the line's current bid / quotation stage without
	// overwriting Status, which is owned by queries and other item workflows.
	SourcingStatus string   `json:"sourcingStatus" gorm:"index"`
	Status         string   `json:"status"`
	Comment        string   `json:"comment"`
	Target         string   `json:"target"`
	CeoComment     string   `json:"ceoComment"`
	CeoUserName    string   `json:"ceoUserName"`
	ApprovedPrice  *float64 `json:"approvedPrice" validate:"omitempty,gte=0"`
	Itemsubmitdate string   `json:"itemsubmitdate"`

	AuditSubmitDate   string `json:"auditsubmitDate"`
	CeoApproveDate    string `json:"ceoapproveDate"`
	AuditSendBackDate string `json:"auditsendBackDate"`
	CeoSendBackDate   string `json:"ceosendBackDate"`

	// --- PI (proforma invoice) totals ---
	TotalMaterialValue string         `json:"totalMaterialValue"`
	TotalPiPrice       float64        `json:"totalPiPrice" validate:"gte=0"`
	TotalPiQty         float64        `json:"totalPiQty" validate:"gte=0"`
	TotalPiValue       float64        `json:"totalPiValue" validate:"gte=0"`
	TotalPiPriceArr    datatypes.JSON `json:"totalPiPriceArr" gorm:"type:jsonb" validate:"-"` // []float64
	TotalPiQtyArr      datatypes.JSON `json:"totalPiQtyArr" gorm:"type:jsonb" validate:"-"`   // []float64
	TotalPiValueArr    datatypes.JSON `json:"totalPiValueArr" gorm:"type:jsonb" validate:"-"` // []float64
	PiItem             string         `json:"piItem"`
	PIUm               string         `json:"piUM"`
	TotalMultiPiValue  float64        `json:"totalMultiPiValue" validate:"gte=0"`

	EarlierPiQty          float64 `json:"earlierPiQty" validate:"gte=0"`
	EarlierPiValue        float64 `json:"earlierPiValue" validate:"gte=0"`
	EarlierSizeBreakdown  string  `json:"earlierSizeBreakdown" gorm:"type:text"` // JSON, same format as OrderBreak.SizeBreakdown
	TotalEarlierBookedQty float64 `json:"totalEarlierBookedQty" validate:"gte=0"`
	ExcessShort           float64 `json:"excessShort"`
	ExcessShortValue      float64 `json:"excessShortvalue"`
	TotalAllowedQty       float64 `json:"totalAllowedQty" validate:"gte=0"`

	// --- Order number tracking ---
	OrderNo           datatypes.JSON `json:"orderNo" gorm:"type:jsonb" validate:"-"`   // [][]string
	UnorderNo         datatypes.JSON `json:"unorderNo" gorm:"type:jsonb" validate:"-"` // [][]string
	SubmittedOrderNos datatypes.JSON `json:"submittedOrderNos" gorm:"type:jsonb" validate:"-"`

	// --- Category-specific fields (see comment above the struct) ---
	Extra datatypes.JSON `json:"extra" gorm:"type:jsonb" validate:"-"`

	// Revision marks a line added from the Cost Details page's Revision Log
	// ("Add New Item") rather than its own section; set on create only.
	Revision bool `json:"revision" gorm:"not null;default:false"`

	// --- Revision Log ("Change Existing Item") ---
	// What the row changes about the line it points at, and the figures it
	// is measured against. They were read off Extra before they were
	// columns, and the page still sends them there too, so a row stored
	// earlier keeps reading the same way.
	//
	// RevisionType is one of RevisionType* ("" on every non-revision row).
	// RevisionNewValue is the number typed into "New Value" — a price, a
	// consumption or a wastage percent, by RevisionType; a content change
	// has no number, its new content is Extra.contentChange.
	// RevisionPrevPrice / RevisionPrevQty are the price and requirement of
	// the line being changed as they stood when the revision was raised,
	// so its Δ value can be read back without re-costing that line.
	RevisionType      string  `json:"revisionType" gorm:"index"`
	RevisionNewValue  float64 `json:"revisionNewValue"`
	RevisionPrevPrice float64 `json:"revisionPrevPrice"`
	RevisionPrevQty   float64 `json:"revisionPrevQty"`

	// RevisionStatus is the revision's own standing — RevisionStatus*,
	// "500_cs_revision" from the moment it is raised, blank on every
	// non-revision row. A usn may have only one revision at 500 at a time.
	RevisionStatus string `json:"revisionStatus" gorm:"index"`
	// Who settled it and when, set with RevisionStatus when it leaves 500.
	RevisionDecidedBy string     `json:"revisionDecidedBy"`
	RevisionDecidedAt *time.Time `json:"revisionDecidedAt"`

	// MaterialsList marks a line seeded from the buyer's Materials List
	// (buyer_materials) rather than added by hand on the cost sheet; set on
	// create only.
	MaterialsList bool `json:"materialsList" gorm:"not null;default:false"`

	// OpenCadQuery is the title of the oldest query Consumption Control (CAD)
	// raised on this line that the merchandiser has not answered yet. Not
	// stored: the order cost sheet read fills it from item_queries.
	OpenCadQuery string `json:"openCadQuery,omitempty" gorm:"-"`

	// --- Audit trail (previously Fabric-only; now shared by all categories) ---
	SourceUserName        string `json:"ownerUserName"`
	SourceUserRole        string `json:"ownerUserRole"`
	SourceAt              string `json:"ownerAt"`
	AuditByName           string `json:"auditByName"`
	AuditByRole           string `json:"auditByRole"`
	AuditAt               string `json:"auditAt"`
	PriceApprovedByName   string `json:"priceApprovedByName"`
	PriceApprovedByRole   string `json:"priceApprovedByRole"`
	PriceApprovedAt       string `json:"priceApprovedAt"`
	PIUserName            string `json:"piUserName"`
	PIUserRole            string `json:"piUserRole"`
	PIAt                  string `json:"piAt"`
	PiAuditByName         string `json:"piAuditByName"`
	PiAuditByRole         string `json:"piAuditByRole"`
	PiAuditAt             string `json:"piAuditAt"`
	PiApprovedByName      string `json:"piApprovedByName"`
	PiApprovedByRole      string `json:"piApprovedByRole"`
	PiApprovedAt          string `json:"piApprovedAt"`
	SupplierAuditUserName string `json:"supplierUserName"`
	SupplierAuditUserRole string `json:"supplierUserRole"`
	SupplierAuditAt       string `json:"supplierAt"`

	// --- Relations ---
	// PriceQuotation.ItemId used to be an `int` (vs PI/ReviewInformation's
	// `uint ItemID`) — a casing AND type mismatch against Item.ID, which is
	// why this association was skipped during AutoMigrate (`-:migration`).
	// Now that PriceQuotation.ItemID matches (see models/price_quotation.go),
	// the skip is no longer needed.
	SupplierDataModel []PriceQuotation    `json:"supplierDataModel" gorm:"foreignKey:ItemID;references:ID" validate:"dive"`
	PIData            []PI                `json:"pi" gorm:"foreignKey:ItemID" validate:"dive"`
	Reviews           []ReviewInformation `json:"reviews" gorm:"foreignKey:ItemID" validate:"dive"`
	BaseModel
}

// Validate runs Item's own tags, then manually checks the jsonb fields
// tags can't reach (see the datatypes.JSON validate:"-" fields above).
// Extra is deliberately NOT validated here — its shape is defined by
// Category on the frontend side, and this model has no way to know which
// keys are expected for a given category without duplicating that logic.
func (i *Item) Validate() error {
	structErr := validateStruct(i)
	errs := []error{structErr}
	for _, field := range []struct {
		name string
		data datatypes.JSON
	}{
		{"totalPiPriceArr", i.TotalPiPriceArr},
		{"totalPiQtyArr", i.TotalPiQtyArr},
		{"totalPiValueArr", i.TotalPiValueArr},
		{"orderNo", i.OrderNo},
		{"unorderNo", i.UnorderNo},
		{"submittedOrderNos", i.SubmittedOrderNos},
	} {
		errs = append(errs, validateJSONStringArray(field.data, field.name))
	}
	return mergeValidationErrors(errs...)
}

// ReadOnlyFields: usn is server-generated (see BeforeCreate below), never
// client-supplied.
func (i *Item) ReadOnlyFields() []string { return []string{"usn"} }

// ImmutableFields: chosen once at creation and never changed afterward —
// costSheetId is which parent this line belongs to, category decides how
// Extra is interpreted (see the struct doc above). To "change" either,
// delete the row and create a new one.
func (i *Item) ImmutableFields() []string { return []string{"costSheetId", "category"} }

// usnPrefix is the leading letter(s) of a line's usn, so a tag says what
// it is. There is deliberately no revision_old entry: such a row reuses
// the usn of the line it changes and is never issued one.
//
// A Revision Log "Add New Item" row is not tagged by its own category
// either — it is a new line of the section it was created for, and is
// tagged as one (F44-…, P44-…; see UsnCategory). "RN" is only the
// fallback for a row that names no section at all.
var usnPrefix = map[ItemCategory]string{
	ItemCategoryFabric: "F", ItemCategoryTrim: "T", ItemCategoryPacking: "P",
	ItemCategoryMis: "S", ItemCategoryOther: "O", ItemCategoryRevision: "R",
	ItemCategoryRevisionNew: "RN",
}

// RevisionSectionCategory is the section a Revision Log "Add New Item"
// row was created for, which the client sends in Extra.revisionCategory
// (the row's own category is revision_new). Empty on every other row, on
// one that names no section, and on one naming something that is not a
// cost sheet section of its own — "operational", whose rows live in the
// Operational Breakdown table rather than here.
func (i *Item) RevisionSectionCategory() ItemCategory {
	if i.Category != ItemCategoryRevisionNew && !i.Revision {
		return ""
	}
	if len(i.Extra) == 0 {
		return ""
	}
	var fields struct {
		RevisionCategory string `json:"revisionCategory"`
	}
	if err := json.Unmarshal(i.Extra, &fields); err != nil {
		return ""
	}
	switch c := ItemCategory(strings.ToLower(strings.TrimSpace(fields.RevisionCategory))); c {
	case ItemCategoryFabric, ItemCategoryTrim, ItemCategoryPacking,
		ItemCategoryMis, ItemCategoryOther:
		return c
	default:
		return ""
	}
}

// UsnCategory is the category a row's usn is tagged with, which is its
// own for every line but a Revision Log "Add New Item" one: that row is
// a new line of the section it was created for, so its tag carries that
// section's letter from the moment it is raised — a new fabric is
// F44-…, a new packing trim P44-…, never RN44-…. Audit accepting it
// changes nothing about the tag; it was already the section's.
func (i *Item) UsnCategory() ItemCategory {
	if section := i.RevisionSectionCategory(); section != "" {
		return section
	}
	return i.Category
}

// newUsn is <category letter><cost sheet number>-<8 characters>, e.g.
// F44-7K3M9QXA for a fabric line on cost sheet G26-44 (see usnNumber). The
// alphabet leaves out 0/O and 1/I so a tag read aloud or copied by hand is
// not misread. Adapted from basemodel-playground's costsheetitem.newUsn
// (which has no parent id in its tag, since the playground's Line has no
// cost-sheet-wide human identifier to embed).
func newUsn(c ItemCategory, number string) string {
	return fmt.Sprintf("%s%s-%s", usnPrefix[c], number, usnSuffix())
}

// SectionUsn mints a usn for a line of category c on cost sheet
// costSheetID — the same tag BeforeCreate issues, exposed on its own so a
// row can be re-tagged after it was created.
//
// The one caller is controllers.UpdateCostSheetRevisionStatus: a Revision
// Log "Add New Item" row is raised as RN<number>-… while it is still only
// a proposal, and Audit accepting it makes it a real line of the section
// it was created for — so it is re-issued with that section's own prefix
// (P<number>-… for a packing trim) and reads like every other line there.
// A category with no prefix of its own is an error rather than a usn
// missing one.
func SectionUsn(tx *gorm.DB, costSheetID uint, c ItemCategory) (string, error) {
	if usnPrefix[c] == "" {
		return "", fmt.Errorf("no usn prefix for category %q", c)
	}
	number, err := usnNumber(tx, costSheetID)
	if err != nil {
		return "", err
	}
	return newUsn(c, number), nil
}

// usnNumber is the number every usn on a cost sheet carries: the one at
// the end of its order number, so G26-44's lines are F44-…, T44-…, P44-…
// and its breakdown and file-approval rows O44-… and FA44-…. That is the
// order-book id for a sheet booked from an order, and the sheet's own id
// for a development sheet (see controllers.CostSheetOrderNo). A sheet whose
// order number isn't written or readable falls back to its own id.
func usnNumber(tx *gorm.DB, costSheetID uint) (string, error) {
	fallback := strconv.FormatUint(uint64(costSheetID), 10)
	if tx == nil || costSheetID == 0 {
		return fallback, nil
	}
	var orderNos []string
	if err := tx.Session(&gorm.Session{NewDB: true}).Table("cost_sheets").
		Where("id = ?", costSheetID).Limit(1).Pluck("order_no", &orderNos).Error; err != nil {
		return "", err
	}
	if len(orderNos) == 0 {
		return fallback, nil
	}
	orderNo := orderNos[0]
	n := orderNo[strings.LastIndex(orderNo, "-")+1:]
	if _, err := strconv.ParseUint(n, 10, 64); err != nil {
		return fallback, nil
	}
	return n, nil
}

// usnSuffix is a usn's 8 random characters (shared with ItemSets' usn).
func usnSuffix() string {
	const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	b := make([]byte, 8)
	if _, err := rand.Read(b); err != nil {
		panic(err) // the system's random source failing is not recoverable
	}
	for i := range b {
		b[i] = alphabet[int(b[i])%len(alphabet)] // 256 is a multiple of 32: no modulo bias
	}
	return string(b)
}

// BeforeCreate issues the usn when the client (or a seeder) didn't already
// supply one — clients cannot in practice, since usn is read-only and any
// value they send is discarded before this hook runs (see
// dbmodel.GenericService.Create's ResetForCreate). CostSheetID is already
// set by this point (it's an immutable, required field the client chooses
// at creation), so the usn can embed its sheet's number.
func (i *Item) BeforeCreate(tx *gorm.DB) error {
	// New rows start visible; "deleting" a cost sheet line sets this false
	// (see controllers/cost_sheet_order_controller.go).
	i.Visibility = true
	// revision_old is the one category that is never issued a usn: it
	// reuses the usn of the line it changes, which the caller sets from
	// Extra.changesUsn (see controllers.revisionOldUsn). Minting one here
	// would hand it an identity of its own, which is exactly what such a
	// row must not have.
	// Every Revision Log row is raised at 500: a revision is a change
	// waiting to be settled, and the one-open-revision-per-usn rule is
	// read off this status.
	// A line saved with no Source takes its buyer's nominated supplier.
	if err := i.applyNomination(tx); err != nil {
		return err
	}
	if i.RevisionStatus == "" && (i.Revision || IsRevisionCategory(i.Category)) {
		i.RevisionStatus = RevisionStatusRaised
	}
	if i.Usn == "" && i.Category != ItemCategoryRevisionOld {
		number, err := usnNumber(tx, i.CostSheetID)
		if err != nil {
			return err
		}
		// Tagged by the section the line belongs to, which for a Revision
		// Log "Add New Item" row is the one it was created for rather
		// than revision_new — a new fabric is F44-… from the start, not
		// RN44-… renamed later (see UsnCategory).
		i.Usn = newUsn(i.UsnCategory(), number)
	}
	return i.Validate()
}
func (i *Item) BeforeUpdate(tx *gorm.DB) error {
	if err := i.applyNomination(tx); err != nil {
		return err
	}
	return i.Validate()
}
