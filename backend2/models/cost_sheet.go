package models

import (
	"encoding/json"
	"fmt"
	"slices"
	"strings"
	"time"

	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// CostSheet status codes, following the cost sheet flow in
// texora360/lib/model/status/statusmap.dart. The 125–127 _dn_ codes are what
// sheets saved before this flow was wired up still carry; they are kept so
// those rows stay readable, reviewable and editable. (They once all shared
// 125; migration 0060 gave submitted and approved their own 126 / 127.)
const (
	// CostSheetStatusCreated is what a merchant's brand-new cost sheet gets
	// ("CS Create" / code 100). It is what the Cost Details page saves every
	// draft as; CostSheetStatusDraft is the older code sheets may still
	// hold. Both count as a draft — see IsCostSheetDraftStatus.
	CostSheetStatusCreated = "100_cs_draft"
	CostSheetStatusDraft   = "125_dn_draft"

	// --- IE stage ---
	// 101 is what "Submit" sets: the sheet leaves the merchant's hands for
	// IE's list. 120 is IE's send-back, and 150 is what "Submit" sets on a
	// sent-back sheet, so IE can tell a corrected sheet from a first
	// submission. CostSheetStatusSubmitted is the older submitted code.
	CostSheetStatusIeReview   = "101_cs_ie"
	CostSheetStatusIeSentBack = "120_cs_snd_back_IEToMar"
	CostSheetStatusIeResend   = "150_cs_snd_merToie"
	CostSheetStatusSubmitted  = "126_dn_submitted"

	// --- Audit stage ---
	// 201 is IE's approval and Audit's review queue in one: the SMV check.
	// 220/250 are Audit's send-back and the merchant's resend to Audit — a
	// sheet Audit sent back comes straight back to Audit, never through IE
	// again.
	CostSheetStatusAuditReview   = "201_cs_smv_ie_check"
	CostSheetStatusAuditSentBack = "220_cs_snd_back_audit"
	CostSheetStatusAuditResend   = "250_cs_snd_merToAud"

	// --- CEO stage ---
	// 301 is Audit's approval and CEO's review queue. 320/350 are CEO's
	// send-back and the merchant's resend to CEO, which likewise returns
	// straight to CEO.
	CostSheetStatusCeoReview   = "301_cs_audit_rv"
	CostSheetStatusCeoSentBack = "320_cs_ceo_snd_back"
	CostSheetStatusCeoResend   = "350_cs_snd_merToCeo"

	// CostSheetStatusCeoApproved (400) is the end of the flow.
	// CostSheetStatusApproved is the older approved code.
	CostSheetStatusCeoApproved = "400_cs_ceo_approved"
	CostSheetStatusApproved    = "127_dn_approved"
)

// CostSheetApprovalStage is one review stage of the flow. An approver
// reviews a sheet, then either passes it on or sends it back to the
// merchant, who corrects it and resubmits under this stage's Resend code.
// Adding a stage is an entry in CostSheetApprovalStages, not new branches
// through the controllers.
//
// Each Resend code is reviewed by the same stage that sent the sheet back.
type CostSheetApprovalStage struct {
	// Role is the users.role value, lowercased, whose approver acts here.
	Role string
	// Review are the statuses this stage reviews: the sheet arriving for
	// the first time, and arriving again after a send-back. These are the
	// codes that put a sheet on this role's cost sheet list.
	Review []string
	// LegacyReview are pre-flow statuses this stage can also act on —
	// sheets saved before the approval flow existed. Kept out of Review so
	// they do not show up on the role's list; they are only honoured when
	// such a sheet is opened directly.
	LegacyReview []string
	// Approve is where this stage's Approve moves the sheet — the next
	// stage's review status, or the final approval.
	Approve string
	// SentBack is where its Send Back moves the sheet: back to the
	// merchant, editable again.
	SentBack string
	// Resend is where the merchant's Submit moves a sheet this stage sent
	// back. This stage's Review list contains its Resend status.
	Resend string
}

// AllReview is every status this stage will act on, flow and legacy alike.
func (s CostSheetApprovalStage) AllReview() []string {
	return append(append([]string{}, s.Review...), s.LegacyReview...)
}

// CostSheetApprovalStages is the whole approval chain, in order.
var CostSheetApprovalStages = []CostSheetApprovalStage{
	{
		Role:   "ie",
		Review: []string{CostSheetStatusIeReview, CostSheetStatusIeResend},
		// Sheets saved before this flow existed can still be moved along,
		// but they do not appear on IE's list.
		LegacyReview: []string{CostSheetStatusSubmitted},
		Approve:      CostSheetStatusAuditReview,
		SentBack:     CostSheetStatusIeSentBack,
		Resend:       CostSheetStatusIeResend,
	},
	{
		Role:     "audit",
		Review:   []string{CostSheetStatusAuditReview, CostSheetStatusAuditResend},
		Approve:  CostSheetStatusCeoReview,
		SentBack: CostSheetStatusAuditSentBack,
		Resend:   CostSheetStatusAuditResend,
	},
	{
		Role:     "ceo",
		Review:   []string{CostSheetStatusCeoReview, CostSheetStatusCeoResend},
		Approve:  CostSheetStatusCeoApproved,
		SentBack: CostSheetStatusCeoSentBack,
		Resend:   CostSheetStatusCeoResend,
	},
}

// CostSheetStageAwaitingReview returns the stage a sheet in status is
// sitting with, or nil when it is with the merchant or fully approved.
func CostSheetStageAwaitingReview(status string) *CostSheetApprovalStage {
	for i := range CostSheetApprovalStages {
		if slices.Contains(CostSheetApprovalStages[i].AllReview(), status) {
			return &CostSheetApprovalStages[i]
		}
	}
	return nil
}

// CostSheetStageSentBackFrom returns the stage that sent a sheet back, or
// nil when status is not a send-back. Its Resend is where the merchant's
// Submit must take the sheet, which is what keeps a corrected sheet in the
// stage that rejected it instead of restarting the chain.
func CostSheetStageSentBackFrom(status string) *CostSheetApprovalStage {
	for i := range CostSheetApprovalStages {
		if CostSheetApprovalStages[i].SentBack == status {
			return &CostSheetApprovalStages[i]
		}
	}
	return nil
}

// IsCostSheetDraftStatus reports whether status is one of the draft states
// a merchant may save a new sheet under.
func IsCostSheetDraftStatus(status string) bool {
	return status == CostSheetStatusCreated || status == CostSheetStatusDraft
}

// IsCostSheetEditableStatus reports whether the sheet's rows may still be
// added to, edited or deleted: while it is a draft, and again whenever a
// stage sends it back — that is the whole point of a send-back. False while
// a sheet is with an approver and once it is approved, which is what locks
// the merchant out. Every "only a draft cost sheet can be edited" gate goes
// through here.
func IsCostSheetEditableStatus(status string) bool {
	return IsCostSheetDraftStatus(status) || CostSheetStageSentBackFrom(status) != nil
}

// IsCostSheetApprovedStatus reports whether the sheet has been signed off
// (the current code and the older one it replaced). An approved sheet is
// not editable, with one exception: its Revision Log, which exists to
// record the changes made after sign-off — see
// controllers.costSheetRowsEditable.
func IsCostSheetApprovedStatus(status string) bool {
	return status == CostSheetStatusCeoApproved || status == CostSheetStatusApproved
}

// IsCostSheetMerchantSubmitStatus reports whether status is one a
// merchant's Submit may set: the first submission to IE, a resend to
// whichever stage sent the sheet back, or the older submitted code.
// Submitting stamps Submitdate for any of them.
func IsCostSheetMerchantSubmitStatus(status string) bool {
	if status == CostSheetStatusIeReview || status == CostSheetStatusSubmitted {
		return true
	}
	for i := range CostSheetApprovalStages {
		if CostSheetApprovalStages[i].Resend == status {
			return true
		}
	}
	return false
}

// StampCeoApproval records the day cs was CEO-approved in ApprovedDate
// ("2006-01-02") when it has just reached CostSheetStatusCeoApproved and has
// no date yet. Its lines enter the USN Pool then, and the pool's Due Day
// (sourcing.DueSince) counts the days since. Reports whether it stamped.
func StampCeoApproval(cs *CostSheet, now time.Time) bool {
	if cs.Status != CostSheetStatusCeoApproved || strings.TrimSpace(cs.ApprovedDate) != "" {
		return false
	}
	cs.ApprovedDate = now.Format("2006-01-02")
	return true
}

// StampCeoApprovalBy is StampCeoApproval that also records the exact time
// and the approver's name (CeoApprovedAt / CeoApprovedBy). It stamps only
// when StampCeoApproval does — the first time the sheet reaches CEO
// approval — so a later save of an approved sheet by someone else never
// rewrites who approved it.
func StampCeoApprovalBy(cs *CostSheet, by string, now time.Time) bool {
	if !StampCeoApproval(cs, now) {
		return false
	}
	cs.CeoApprovedAt = now.Format(time.RFC3339)
	cs.CeoApprovedBy = strings.TrimSpace(by)
	return true
}

// StampCeoSubmit keeps CeoSubmittedAt in step with the sheet's status: set
// when the sheet arrives at the CEO, including a merchant resubmission after
// a CEO send-back; cleared when it leaves, and kept once approved.
// Reports whether it changed the field.
func StampCeoSubmit(cs *CostSheet, now time.Time) bool {
	before := cs.CeoSubmittedAt
	switch cs.Status {
	case CostSheetStatusCeoReview, CostSheetStatusCeoResend:
		if strings.TrimSpace(cs.CeoSubmittedAt) == "" {
			cs.CeoSubmittedAt = now.Format(time.RFC3339)
		}
	case CostSheetStatusCeoApproved, CostSheetStatusApproved:
		// keep the date as a record
	default:
		cs.CeoSubmittedAt = ""
	}
	return cs.CeoSubmittedAt != before
}

// costSheetTransitions is generated from CostSheetApprovalStages so the
// chain is described in one place only:
//
//	draft (100) -> IE (101) -> Audit (201) -> CEO (301) -> approved (400)
//
// and, identically at every stage:
//
//	review     -> approve (the next stage) | send back (120/220/320)
//	sent back  -> resend (150/250/350)
//
// A resend goes back to the stage that sent the sheet back.
//
// A sent-back sheet keeps its send-back status while the merchant edits it,
// so the stage it has to return to is never lost, and moves only on Submit.
// The two draft codes move freely into each other, so a sheet still on the
// old draft code catches up on its next save. 127_dn_approved stays
// reachable from a review state for existing callers. See dbmodel.Statusful.
var costSheetTransitions = buildCostSheetTransitions()

func buildCostSheetTransitions() dbmodel.Transitions {
	t := dbmodel.Transitions{}
	first := CostSheetApprovalStages[0]

	// A draft submits to the first stage, and the two draft codes interchange.
	for _, draft := range []string{CostSheetStatusCreated, CostSheetStatusDraft} {
		other := CostSheetStatusDraft
		if draft == CostSheetStatusDraft {
			other = CostSheetStatusCreated
		}
		t[dbmodel.Status(draft)] = []dbmodel.Status{
			dbmodel.Status(other),
			dbmodel.Status(first.Review[0]),
			dbmodel.Status(CostSheetStatusSubmitted),
			dbmodel.Status(CostSheetStatusApproved),
		}
	}

	for _, stage := range CostSheetApprovalStages {
		// However the sheet arrived — including on a legacy pre-flow code —
		// the stage can pass it on or send it back.
		for _, review := range stage.AllReview() {
			t[dbmodel.Status(review)] = []dbmodel.Status{
				dbmodel.Status(stage.Approve),
				dbmodel.Status(stage.SentBack),
				dbmodel.Status(CostSheetStatusApproved),
			}
		}
		// A sent-back sheet only ever goes back to the stage that sent it.
		t[dbmodel.Status(stage.SentBack)] = []dbmodel.Status{dbmodel.Status(stage.Resend)}
	}

	// Both approved codes are terminal.
	t[dbmodel.Status(CostSheetStatusCeoApproved)] = []dbmodel.Status{}
	t[dbmodel.Status(CostSheetStatusApproved)] = []dbmodel.Status{}
	return t
}

func (p *CostSheet) GetStatus() dbmodel.Status        { return dbmodel.Status(p.Status) }
func (p *CostSheet) Transitions() dbmodel.Transitions { return costSheetTransitions }
func (p *CostSheet) InitialStatus() dbmodel.Status    { return dbmodel.Status(CostSheetStatusCreated) }

// ReadOnlyFields: orderNo is now server-generated (see AfterCreateCostSheet
// in cost_sheet_controller.go), publicId is assigned once in BeforeCreate,
// and childId is an append-only ledger only PublishCostSheet may extend
// (see BeforeSave below). Financials is deliberately not listed here even
// though most of its figures are calculation output — CreateCostSheet/
// UpdateCostSheet's DTO (dto.CostSheetUpsertRequest) legitimately lets a
// caller set a handful of its sub-fields (commercial, additionalEff, ...),
// so "read-only" isn't true of the field as a whole.
func (p *CostSheet) ReadOnlyFields() []string {
	return []string{"orderNo", "publicId", "childId"}
}

// CostSheet was named Product until this rename — every doc comment below
// still describes the same model, just under its new name.
type CostSheet struct {
	BaseModel
	Order
	OrderExtra

	// PublicID is the stable, non-sequential identifier embedded in hang-tag URLs.
	PublicID    uuid.UUID      `json:"publicId" gorm:"type:uuid;uniqueIndex"`
	OrderBookID *uint          `json:"orderBookId" gorm:"column:order_book_id" validate:"-"`
	Activities  datatypes.JSON `json:"activities" gorm:"type:jsonb" validate:"-"`

	// BuyerID is the buyer master row the sheet is costed for; Buyer (in
	// Order) is its name, kept in step by applyBuyer. A sheet made from an
	// order takes the order's buyer (applyOrderToCostSheet); a standalone
	// development sheet must name a selectable buyer. NULL only on sheets
	// from before buyer ids whose free-text buyer matched no buyer.
	BuyerID *uint `json:"buyerId" gorm:"index" validate:"-"`
	// buyerMoved: set by applyBuyer when a saved sheet's buyer changes, so
	// AfterSave moves its feasibility too. Unexported, so never stored.
	buyerMoved bool

	ChildID datatypes.JSON `json:"childId" gorm:"type:jsonb;default:'[]'" validate:"-"`

	LatestPublicID *uuid.UUID `json:"latestPublicId,omitempty" gorm:"-" validate:"-"`

	Items          []Item                `json:"items" gorm:"foreignKey:CostSheetID"`
	ItemSets       []ItemSets            `json:"itemSets" gorm:"foreignKey:CostSheetID"`
	OrderBreak     []OrderBreak          `json:"orderbreak" gorm:"foreignKey:CostSheetID"`
	Feasibility    []FeasibilityModel    `json:"feasibility" gorm:"foreignKey:CostSheetID"`
	FeasibilitySub []FeasibilitySubModel `json:"feasibilitySub" gorm:"foreignKey:CostSheetID"`
	FileApprovals  []FileApproval        `json:"fileApprovals" gorm:"foreignKey:CostSheetID"`

	// --- Many-to-Many ---
	AssignedUsers []User `json:"assignedUsers,omitempty" gorm:"many2many:user_cost_sheets;" validate:"-"`
}

// -----------------------------------------------------------------------
// Order / OrderExtra
// -----------------------------------------------------------------------
//
// CostSheet is the main model (see cost_sheet.go) — it embeds Order and
// OrderExtra anonymously, so everything below is really "fields of
// CostSheet," just split into these two structs for legacy/historical
// reasons. Nothing here is meant to be used standalone.
//
// Design notes:
//
//  1. Identity / dates / quantities stay as real columns — they're queried,
//     filtered, and sorted on directly (WHERE order_no = ?, ORDER BY podate),
//     so they belong in relational columns, not JSON.
//
//  2. Everything that is derived/calculated (CM%, FOB, margins, cost
//     roll-ups) is one kind of data — it's written once by a calculation
//     step and read back as a whole, never filtered column-by-column. That
//     whole group now lives in a single financials jsonb column
//     (Financials). Adding a new calculated metric is a struct field, not
//     a migration.
//
//  3. IeComment/IeSubmitDate/IeSendBack... , AuditComment/AuditSubmitDate...,
//     CeoComment/CeoSubmitDate... were the same approval-cycle shape
//     repeated 3 times. Replaced with an append-only []ApprovalStage
//     history — also makes "who sent it back and when, across all stages"
//     a single field to read instead of nine.
//
// Uses gorm.io/datatypes generics (datatypes.JSONType[T] / JSONSlice[T]),
// which give you Scan/Value for free — no custom marshaling code needed.
// Requires gorm.io/datatypes >= v1.2.0.
//
// VALIDATION: fields below are tagged directly — since Order/OrderExtra
// are embedded anonymously in CostSheet, go-playground/validator promotes
// and validates these exactly as if they were declared on CostSheet itself,
// no extra wiring needed. Financials is the one exception (wrapped in
// JSONType[T], see CostSheet.Validate below).
type Order struct {
	// --- Identity / relational lookups: stay as columns ---
	// OrderNo is server-generated (G<yy>-<id>, set right after insert — see
	// AfterCreateCostSheet in cost_sheet_controller.go), never client-
	// supplied, so it carries no validate tag.
	OrderNo       string `json:"orderNo" gorm:"index"`
	SalesContract string `json:"salesContract"`
	Buyer         string `json:"buyer" validate:"required"`
	Style         string `json:"style" validate:"required"`
	Season        string `json:"season"`
	// Label is the buyer brand label the style ships under, picked on the
	// Cost Details page from the buyer's brands (migration 0029).
	Label     string `json:"label" validate:"omitempty,max=150"`
	Item      string `json:"item"`
	Assign    string `json:"assign"`
	Status    string `json:"status" gorm:"index"`
	QrCodeUrl string `json:"qrCodeUrl" validate:"omitempty,url"`
	Comment   string `json:"comment"`

	// --- IE / Audit / CEO approve + send-back comments ---
	// Flat columns alongside the Approvals history below: Approvals is the
	// append-only audit trail of every review pass, while these six hold
	// the current comment per stage, which is what the approval screens
	// read and overwrite directly.
	IeApproveCmnt     string `json:"ieApproveCmnt" gorm:"column:ie_approve_cmnt"`
	AuditApproveCmnt  string `json:"auditApproveCmnt" gorm:"column:audit_approve_cmnt"`
	CeoApproveCmnt    string `json:"ceoApproveCmnt" gorm:"column:ceo_approve_cmnt"`
	IeSendbackCmnt    string `json:"ieSendbackCmnt" gorm:"column:ie_sendback_cmnt"`
	AuditSendbackCmnt string `json:"auditSendbackCmnt" gorm:"column:audit_sendback_cmnt"`
	CeoSendbackCmnt   string `json:"ceoSendbackCmnt" gorm:"column:ceo_sendback_cmnt"`

	// --- Dates / lead times: still simple scalars, still filtered/sorted on ---
	// Left format-unvalidated: confirm the exact string format the
	// frontend sends (not necessarily YYYY-MM-DD) before adding isodate.
	OrderLead    int    `json:"orderLead" validate:"gte=0"`
	ApprovedDate string `json:"approvedDate"`
	Shipment     string `json:"shipment"`
	Pcddate      string `json:"pcddate"`
	Podate       string `json:"podate"`
	Submitdate   string `json:"submitdate"`
	// CeoSubmittedAt is when the sheet arrived at the CEO (RFC3339).
	// The CEO list's Due Since counts the days from it.
	CeoSubmittedAt string `json:"ceoSubmittedAt"`
	// CeoApprovedAt (RFC3339) and CeoApprovedBy (the approver's name) are
	// when and by whom the CEO approved the sheet, stamped with
	// ApprovedDate by StampCeoApprovalBy. Blank on sheets approved before
	// they existed; ApprovedDate still holds those sheets' day. The Fabric
	// Review's Task history starts here ("Task created").
	CeoApprovedAt string `json:"ceoApprovedAt"`
	CeoApprovedBy string `json:"ceoApprovedBy"`

	// --- Quantities ---
	Qty         int    `json:"qty" validate:"gte=0"`
	PackQty     int    `json:"packQty" validate:"gte=0"`
	Pack        int    `json:"pack" validate:"gte=0"`
	PlanLineQty string `json:"planLineQty"`
	Plannedline int    `json:"plannedline" validate:"gte=0"`

	// --- Images: same kind of data (asset paths), grouped for clarity ---
	Images Images `json:"images" gorm:"embedded;embeddedPrefix:image_"`

	// Financials: every calculated/derived cost, margin, and CM figure.
	// Wrapped in JSONType[T] — validated manually in CostSheet.Validate.
	Financials datatypes.JSONType[Financials] `json:"financials" gorm:"type:jsonb" validate:"-"`

	// Approvals: append-only IE -> Audit -> CEO review history.
	// Validated manually in CostSheet.Validate via validateApprovals below —
	// not relying on `dive`, since JSONSlice[T]'s shape isn't confirmed the
	// same way JSONType[T] turned out to need .Data().
	Approvals datatypes.JSONSlice[ApprovalStage] `json:"approvals" gorm:"type:jsonb" validate:"-"`
}

// Images groups the asset-path fields that used to be scattered flat
// columns (ImagePath1, ImageTach, ThumbnailPath, ThumbnailName, plus
// ImagePath2 from OrderExtra).
type Images struct {
	// Paths is a raw jsonb array of image path strings — validated
	// manually in CostSheet.Validate since struct tags can't reach into it.
	Paths         datatypes.JSON `json:"paths" gorm:"type:jsonb" validate:"-"`   // e.g. multiple garment images
	SecondaryPath string         `json:"secondaryPath" validate:"omitempty,url"` // was ImagePath2
	TachPath      string         `json:"tachPath" validate:"omitempty,url"`      // was ImageTach
	ThumbnailPath string         `json:"thumbnailPath" validate:"omitempty,url"`
	ThumbnailName string         `json:"thumbnailName"`
}

// Financials is every calculated/derived numeric figure for the order,
// merged from the old Order and OrderExtra cost fields. Stored as one
// jsonb blob because it's produced and consumed as a unit by the costing
// engine, not queried field-by-field.
//
// VALIDATION: only fields that are structurally always non-negative
// (raw costs, quantities, day counts) are tagged gte=0. Margin/CM/
// profit-loss figures (Cm, CmPercent, Pl, BookedCM, TotalCmValue, etc.)
// are deliberately left unconstrained — a loss-making style is valid
// business data and would legitimately produce a negative number there.
type Financials struct {
	// PhaseOneComparison is saved with costing and retained after CEO approval,
	// independently of the live figures updated by subsequent revisions.
	PhaseOneComparison *CostSheetPhaseOneComparison `json:"phaseOneComparison,omitempty"`
	PhaseTwo           *CostSheetPhaseTwoSummary    `json:"phaseTwo,omitempty"`

	BreakevenCM      float64 `json:"breakevenCM"`
	ProductionDays   float64 `json:"productionDays" validate:"gte=0"`
	TotalTargetCM    float64 `json:"totalTargetCM"`
	BookedCM         float64 `json:"bookedCM"`
	Pl               float64 `json:"pl"`
	Fob              float64 `json:"fob" validate:"gte=0"`
	Cm               float64 `json:"cm"`
	CmPercent        float64 `json:"cmPercent"`
	CmPercentPtwo    float64 `json:"cmPercentPtwo"`
	MasterLc         float64 `json:"masterLc" validate:"gte=0"`
	TotalRawMat      float64 `json:"totalRawMat" validate:"gte=0"`
	TotalCommercial  float64 `json:"totalCommercial" validate:"gte=0"`
	BuyingComission  float64 `json:"buyingComission" validate:"gte=0"`
	TotalCmValue     float64 `json:"totalCmValue"`
	TotalCmValuePtwo float64 `json:"totalCmValuePtwo"`
	PerPcsCm         float64 `json:"perPcsCm"`
	PerDznCm         float64 `json:"perDznCm"`
	PerPcsCmPtwo     float64 `json:"perPcsCmPtwo"`
	PerDznCmPtwo     float64 `json:"perDznCmPtwo"`
	AdditionalEff    float64 `json:"additionalEff"`
	TotalCost        float64 `json:"totalCost" validate:"gte=0"`
	TotalCmEarn      float64 `json:"totalCmEarn"`
	TotalPiValueAll  float64 `json:"totalPiValueAll" validate:"gte=0"`
	McEarningPerDay  float64 `json:"mcEarningPerDay"`

	// merged in from OrderExtra
	McCost        float64 `json:"mcCost" validate:"gte=0"`
	McCostPtwo    float64 `json:"mcCostPtwo" validate:"gte=0"`
	AvgProduction float64 `json:"avgProduction" validate:"gte=0"`
	TotalMC       float64 `json:"totalMC" validate:"gte=0"`
	DirectCost    float64 `json:"directCost" validate:"gte=0"`
	Commercial    float64 `json:"commercial" validate:"gte=0"`
	Moq           float64 `json:"moq" validate:"gte=0"`
	Finance       float64 `json:"finance" validate:"gte=0"`
	Buying        float64 `json:"buying" validate:"gte=0"`
	Commision     float64 `json:"commision" validate:"gte=0"`

	// Cost Details > Financial Details "Commercial + Finance" and "Buying
	// Commission": the percentages of FOB the merchant types into the sheet
	// itself (they used to be read off the buyer's Commercial Configuration
	// and were never stored on the sheet). The per-piece amount the page
	// shows beside each - percent x Fob / 100 - is derived from this and
	// written into Commercial/Buying above, so anything already reading
	// those figures keeps working.
	//
	// Nullable, like DnSupportingManpower: the page shows "-" until a
	// percentage is entered, 0% is a real answer, and every sheet saved
	// before this carries a plain commercial: 0 that must keep reading as
	// "not set" rather than as a typed zero.
	CommercialPercent       *float64 `json:"commercialPercent,omitempty" validate:"omitempty,gte=0"`
	BuyingCommissionPercent *float64 `json:"buyingCommissionPercent,omitempty" validate:"omitempty,gte=0"`

	MachineCost          float64 `json:"machineCost" validate:"gte=0"`
	ProductCO2Kg         float64 `json:"productCo2Kg" validate:"gte=0"`
	IndustryAverageCO2Kg float64 `json:"industryAverageCo2Kg" validate:"gte=0"`

	// DN (debit note) user input — nullable, so keep it a pointer.
	DnSupportingManpower *float64 `json:"dnSupportingManpower,omitempty" validate:"omitempty,gte=0"`
}

// Validate runs Financials' own tags. Called manually from
// CostSheet.Validate since this struct lives inside a datatypes.JSONType[T]
// wrapper.
func (f Financials) Validate() error { return validateStruct(f) }

type CostSheetPhaseOneComparison struct {
	OrderValue     float64 `json:"orderValue"`
	Cogs           float64 `json:"cogs"`
	Commercial     float64 `json:"commercial"`
	Commission     float64 `json:"commission"`
	Cm             float64 `json:"cm"`
	PerPcsCm       float64 `json:"perPcsCm"`
	McEarningDay   float64 `json:"mcEarningDay"`
	McEarningMonth float64 `json:"mcEarningMonth"`
	Lines          int     `json:"lines"`
	Machines       float64 `json:"machines"`
}

// Revised values are stored separately from the approved Financials fields.
type CostSheetPhaseTwoSummary struct {
	Fob             float64                      `json:"fob"`
	Cm              float64                      `json:"cm"`
	CmPercent       float64                      `json:"cmPercent"`
	PerPcsCm        float64                      `json:"perPcsCm"`
	PerDznCm        float64                      `json:"perDznCm"`
	TotalRawMat     float64                      `json:"totalRawMat"`
	TotalCost       float64                      `json:"totalCost"`
	TotalCmValue    float64                      `json:"totalCmValue"`
	ProductionDays  float64                      `json:"productionDays"`
	AvgProduction   float64                      `json:"avgProduction"`
	TotalMC         float64                      `json:"totalMC"`
	McEarningPerDay float64                      `json:"mcEarningPerDay"`
	Commercial      float64                      `json:"commercial"`
	Buying          float64                      `json:"buying"`
	Comparison      *CostSheetPhaseTwoComparison `json:"comparison,omitempty"`
}

type CostSheetPhaseTwoComparison struct {
	OrderValue     float64  `json:"orderValue"`
	Cogs           *float64 `json:"cogs"`
	Commercial     *float64 `json:"commercial"`
	Commission     float64  `json:"commission"`
	Cm             float64  `json:"cm"`
	PerPcsCm       float64  `json:"perPcsCm"`
	McEarningDay   float64  `json:"mcEarningDay"`
	McEarningMonth float64  `json:"mcEarningMonth"`
	Lines          int      `json:"lines"`
	Machines       float64  `json:"machines"`
}

// ApprovalStage replaces the Ie.../Audit.../Ceo... column triples.
// Stage is "ie" | "audit" | "ceo" (or whatever your workflow names are).
type ApprovalStage struct {
	Stage            string `json:"stage" validate:"required,oneof=ie audit ceo"`
	UserCommentName  string `json:"userCommentName,omitempty"`
	Comment          string `json:"comment,omitempty"`
	SubmitDate       string `json:"submitDate,omitempty"`
	SendBackUserName string `json:"sendBackUserName,omitempty"`
	SendBackDate     string `json:"sendBackDate,omitempty"`
}

// -----------------------------------------------------------------------
// OrderExtra
// -----------------------------------------------------------------------
//
// The calculated fields that used to live here (McCost, TotalMC,
// DirectCost, Commercial, Moq, Finance, Buying, Commision, MachineCost,
// AvgProduction, ProductCO2Kg, IndustryAverageCO2Kg, DnSupportingManpower)
// moved into Order.Financials above — they're the same "kind of data" as
// the rest of the calculated block, just previously split across two
// structs for no structural reason.
//
// PublicFinish/PublicOrigin/PublicMOQ/PublicUnitPrice are the same kind
// of data too (everything shown on the public hang-tag view), so they're
// grouped into PublicView.
type OrderExtra struct {
	TotalColor    string  `json:"totalColor"`
	NoOfColor     string  `json:"noOfColor"`
	SampleQty     float64 `json:"sampleQty" validate:"gte=0"`
	DevType       string  `json:"devType"`
	OrderLeadTime string  `json:"orderLeadTime"`
	WashType      string  `json:"washType"`
	SMV           float64 `json:"smv" validate:"gte=0"`
	EPM           float64 `json:"epm" validate:"gte=0"`
	PayTeam       string  `json:"payTeam"`
	Type          string  `json:"type"`

	Public PublicView `json:"public" gorm:"embedded;embeddedPrefix:public_"`
}

// PublicView is everything exposed on the public hang-tag / QR landing
// page, kept separate from internal Financials on purpose — it's a
// different audience and a different trust boundary, even though a couple
// of the values (e.g. PublicUnitPrice) are derived from Financials.
type PublicView struct {
	Finish    string  `json:"finish"`
	Origin    string  `json:"origin"`
	MOQ       int     `json:"moq" validate:"gte=0"`
	UnitPrice float64 `json:"unitPrice" validate:"gte=0"`
}

// Validate runs CostSheet's own tags (which, via embedding, cover every
// Order/OrderExtra/Images/PublicView field above), then separately
// validates the jsonb-wrapped fields tags can't reach: Financials and
// Images.Paths. NOTE: same b.Settings.Data assumption as buyer.go — verify
// JSONType[T].Data is an exported field in your gorm.io/datatypes version.
func (p *CostSheet) Validate() error {
	structErr := validateStruct(p)
	financialsErr := p.Financials.Data().Validate()
	pathsErr := validateJSONStringArray(p.Images.Paths, "images.paths")
	approvalsErr := validateApprovals(p.Approvals)
	return mergeValidationErrors(structErr, financialsErr, pathsErr, approvalsErr)
}

// validateApprovals validates each ApprovalStage entry individually and
// prefixes errors with their index (approvals[0].stage, approvals[1].stage,
// ...) so the frontend can point at the right row in the history.
func validateApprovals(stages []ApprovalStage) error {
	var fieldErrs []FieldValidationError
	for i, s := range stages {
		if err := validateStruct(s); err != nil {
			if ve, ok := AsValidationErrors(err); ok {
				for _, fe := range ve.Errors {
					fieldErrs = append(fieldErrs, FieldValidationError{
						Field:   fmt.Sprintf("approvals[%d].%s", i, fe.Field),
						Tag:     fe.Tag,
						Message: fe.Message,
					})
				}
			}
		}
	}
	if len(fieldErrs) > 0 {
		return &ValidationErrors{Errors: fieldErrs}
	}
	return nil
}

func (p *CostSheet) BeforeCreate(_ *gorm.DB) error {
	if p.PublicID == uuid.Nil {
		p.PublicID = uuid.New()
	}
	return nil
}

// BeforeSave guards ChildID as an append-only ledger owned exclusively by
// PublishCostSheet (see cost_sheet_publish_controller.go), and now also runs
// Validate() first, before that guard logic — since GORM calls BeforeSave
// on both Create and Update, this is the one hook that needs to carry
// validation to cover both paths (BeforeCreate above only fires on
// Create). Callers such as the generic Update handler load-then-Save the
// full row, and clients only ever round-trip whatever childId they last
// saw — so without the ChildID guard, an ordinary edit-save can silently
// truncate or wipe earlier published child rows. Re-reading the current DB
// value here means every Save (create or update) keeps the true history
// regardless of what the incoming payload contains.
func (p *CostSheet) BeforeSave(tx *gorm.DB) error {
	if err := p.applyBuyer(tx); err != nil {
		return err
	}
	if err := p.Validate(); err != nil {
		return err
	}

	if p.ID == 0 {
		return nil
	}
	var row struct {
		ChildID datatypes.JSON
	}
	if err := tx.Model(&CostSheet{}).
		Select("child_id").
		Where("id = ?", p.ID).
		Scan(&row).Error; err != nil {
		return err
	}
	if len(row.ChildID) > 0 {
		p.ChildID = row.ChildID
	}
	return nil
}

// Fabrics, Trims, Packings, Miss, and Others filter p.Items by category,
// standing in for the separate Fabrics/Trims/Packing/Mis/Other fields the
// CostSheet struct used to have before those five tables were merged into
// Item. They operate on whatever is already loaded on p.Items — call with
// Preload("Items") (or db.Preload("Items", "category = ?", ItemCategoryFabric)
// to filter at the DB level instead) before using these.
func (p *CostSheet) Fabrics() []Item  { return p.itemsByCategory(ItemCategoryFabric) }
func (p *CostSheet) Trims() []Item    { return p.itemsByCategory(ItemCategoryTrim) }
func (p *CostSheet) Packings() []Item { return p.itemsByCategory(ItemCategoryPacking) }
func (p *CostSheet) Miss() []Item     { return p.itemsByCategory(ItemCategoryMis) }
func (p *CostSheet) Others() []Item   { return p.itemsByCategory(ItemCategoryOther) }

func (p *CostSheet) itemsByCategory(cat ItemCategory) []Item {
	var out []Item
	for _, it := range p.Items {
		if it.Category == cat {
			out = append(out, it)
		}
	}
	return out
}

// PhasesWithData lists which of the cost sheet details page's four fixed
// Phase-wise Costing Comparison phases have data for this sheet — what the
// Cost sheet list's Phase -1..-4 filter matches on (a sheet shows under
// every phase listed here):
//
//  1. Costing — the sheet was created from an order book.
//  2. Total Order Value, 3. Total Shipment Value, 4. Total Bank Realized
//     Value — nothing stores these figures yet (the details page shows
//     dashes), so no sheet has them; add each phase's condition here once
//     its data exists.
//
// Never nil, so the list JSON carries [] rather than null.
func (p *CostSheet) PhasesWithData() []int {
	phases := []int{}
	if p.OrderBookID != nil {
		phases = append(phases, 1)
	}
	return phases
}

// PopulateLatestPublicIDs resolves and fills in LatestPublicID for each
// cost sheet, in one query, from the last entry of each cost sheet's
// ChildID array. Cost sheets with an empty ChildID are left with a nil
// LatestPublicID.
func PopulateLatestPublicIDs(db *gorm.DB, costSheets []*CostSheet) error {
	childIDToParent := make(map[uint]*CostSheet)
	for _, p := range costSheets {
		var ids []uint
		if len(p.ChildID) == 0 {
			continue
		}
		if err := json.Unmarshal(p.ChildID, &ids); err != nil || len(ids) == 0 {
			continue
		}
		childIDToParent[ids[len(ids)-1]] = p
	}
	if len(childIDToParent) == 0 {
		return nil
	}

	childIDs := make([]uint, 0, len(childIDToParent))
	for id := range childIDToParent {
		childIDs = append(childIDs, id)
	}

	var rows []struct {
		ID       uint
		PublicID uuid.UUID
	}
	if err := db.Model(&CostSheet{}).
		Select("id, public_id").
		Where("id IN ?", childIDs).
		Find(&rows).Error; err != nil {
		return err
	}

	for _, row := range rows {
		if parent, ok := childIDToParent[row.ID]; ok {
			publicID := row.PublicID
			parent.LatestPublicID = &publicID
		}
	}
	return nil
}
