package sourcing

import (
	"errors"
	"slices"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/activity"
	"backend2/models"
)

// ErrNotNominated: only a nominated line is sent to the merchandiser to
// verify — a non-nominated one goes out to bid instead.
var ErrNotNominated = errors.New("this USN is not nominated, so it has nothing for the merchandiser to verify")

// ErrVerifiedNomination: the buyer profile nominates the line's supplier
// for its item too (nomination.go), so the nomination is verified already.
var ErrVerifiedNomination = errors.New("this USN's nomination is verified by the buyer profile, so it has nothing to verify")

// ErrAlreadyRequested: the line's verification request was already sent.
var ErrAlreadyRequested = errors.New("this USN's verification request has already been sent")

// VerifyTask is one USN waiting on the merchandiser: the line as the pool
// showed it, plus who asked and when.
type VerifyTask struct {
	Line
	VerifyStatus string     `json:"verifyStatus"`
	RequestedAt  *time.Time `json:"requestedAt"`
	RequestedBy  string     `json:"requestedBy"`
	Style        string     `json:"style"`
	// VerificationType is what the merchandiser is asked for: the fields of
	// the line's unanswered queries ("Cuttable Width (Inch)"), else
	// verificationTypeQuery or verificationTypeNomination.
	VerificationType string `json:"verificationType"`
	// QueryCount is how many queries have been raised on the line, answered
	// or not.
	QueryCount int `json:"queryCount"`
}

const (
	verificationTypeNomination = "Nomination Verify"
	verificationTypeQuery      = "UNS Query"
)

// verifyColumns are lineColumns (which already carries verify_status) plus
// who asked and when.
const verifyColumns = lineColumns + `,
	i.verify_requested_at AS verify_requested_at, i.verify_requested_by AS verify_requested_by,
	COALESCE(cs.style, '') AS style, COALESCE(i.status, '') AS item_status`

type verifyRow struct {
	// Named, not embedded: an anonymous unexported field is skipped by the
	// reflection the scan uses, and comes back zeroed. "embedded" keeps its
	// columns flat, scanned by name exactly as lineRow is on its own.
	Row               lineRow `gorm:"embedded"`
	VerifyRequestedAt *time.Time
	VerifyRequestedBy string
	Style             string
	ItemStatus        string
}

// RequestVerify sends item itemID to the merchandiser to verify, on behalf
// of by: the item's verify_status becomes models.ItemVerifyVerified. The
// line stays in the USN Pool and keeps its flow — it is only tagged
// "Non-Verified" until the merchandiser answers — and also becomes the
// merchandiser's open task. It answers the line as the pool shows it.
//
// It is idempotent in effect but not silent: a line already sent answers
// ErrAlreadyRequested, so a double click is reported rather than restamped.
func RequestVerify(db *gorm.DB, itemID uint, by string) (*Line, error) {
	line, err := PoolLine(db, itemID)
	if err != nil {
		return nil, err
	}
	if line == nil {
		// It is not in the pool at all: in a group, out to bid, or not a
		// CEO-approved USN.
		return nil, nil
	}
	if !line.Nominated {
		return nil, ErrNotNominated
	}
	// The buyer profile already backs it: nothing to verify.
	if line.NominationKind == NominationVerified {
		return nil, ErrVerifiedNomination
	}
	// The line stays in the pool once sent, so its own status says whether
	// the request has gone out already.
	if line.VerifyRequested {
		return nil, ErrAlreadyRequested
	}
	// The line's own status moves to "for verification"; what it was is
	// kept so cancelling can put it back.
	var current models.Item
	if err := db.Select("id", "status").First(&current, itemID).Error; err != nil {
		return nil, err
	}
	now := now()
	err = db.Model(&models.Item{}).Where("id = ?", itemID).
		UpdateColumns(map[string]any{
			"status":              models.ItemStatusForVerification,
			"verify_status":       models.ItemVerifyVerified,
			"verify_prev_status":  current.Status,
			"verify_requested_at": now,
			"verify_requested_by": truncate(strings.TrimSpace(by), 255),
		}).Error
	if err != nil {
		return nil, err
	}
	return line, nil
}

// RequestQuery sends any pool line (nominated or not) to the merchandiser.
// Unlike grouping, it never removes the line from the pool.
//
// A line already waiting on the merchandiser is left as it is, so a further
// query can be added; one already answered is sent again.
func RequestQuery(db *gorm.DB, itemID uint, by string) (*Line, error) {
	line, err := PoolLine(db, itemID)
	if err != nil || line == nil {
		return line, err
	}
	if line.VerifyStatus == models.ItemVerifyVerified {
		return line, nil
	}
	var current models.Item
	if err := db.Select("id", "status").First(&current, itemID).Error; err != nil {
		return nil, err
	}
	n := now()
	if err := db.Model(&models.Item{}).Where("id = ?", itemID).UpdateColumns(map[string]any{
		"status": models.ItemStatusUnsQuery, "verify_status": models.ItemVerifyVerified,
		"verify_prev_status": current.Status, "verify_requested_at": n,
		"verify_requested_by": truncate(strings.TrimSpace(by), 255),
	}).Error; err != nil {
		return nil, err
	}
	return line, nil
}

// ErrNotWaiting: the USN is not waiting on the merchandiser, so there is
// nothing to answer.
var ErrNotWaiting = errors.New("this USN is not waiting to be verified")

// ConfirmVerify is the merchandiser's answer: the USN is verified. Its
// Status goes back to what it was before the request (so it is "pending"
// again) and its verify_status becomes
// models.ItemVerifyMerchantVerified, which puts the line back in the USN
// Pool — groupable and biddable like any other, but no longer tagged
// "Non-Verified".
func ConfirmVerify(db *gorm.DB, itemID uint, by string) error {
	var current models.Item
	err := db.Select("id", "verify_status", "verify_prev_status").
		Where("id = ? AND COALESCE(verify_status, '') = ?", itemID, models.ItemVerifyVerified).
		First(&current).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return ErrNotWaiting
	}
	if err != nil {
		return err
	}
	previous := current.VerifyPrevStatus
	if previous == "" {
		previous = models.ItemStatusPending
	}
	now := now()
	return db.Model(&models.Item{}).Where("id = ?", itemID).
		UpdateColumns(map[string]any{
			"status":             previous,
			"verify_status":      models.ItemVerifyMerchantVerified,
			"verify_prev_status": "",
			"verify_verified_at": now,
			"verify_verified_by": truncate(strings.TrimSpace(by), 255),
		}).Error
}

// CancelVerify puts the USN back in the pool: its verify_status is cleared.
// Answers false when the item was not waiting on the merchandiser.
func CancelVerify(db *gorm.DB, itemID uint) (bool, error) {
	var current models.Item
	err := db.Select("id", "verify_status", "verify_prev_status").
		Where("id = ? AND COALESCE(verify_status, '') <> ?", itemID, models.ItemVerifyNone).
		First(&current).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	// Back to the status the line had before the request was sent; a row
	// from before this column existed falls back to "pending".
	previous := current.VerifyPrevStatus
	if previous == "" {
		previous = models.ItemStatusPending
	}
	res := db.Model(&models.Item{}).Where("id = ?", itemID).
		UpdateColumns(map[string]any{
			"status":              previous,
			"verify_status":       models.ItemVerifyNone,
			"verify_prev_status":  "",
			"verify_requested_at": nil,
			"verify_requested_by": "",
		})
	return res.RowsAffected > 0, res.Error
}

// openQuerySQL matches a line with a query (a titled comment on the item)
// that nobody has replied to. Its placeholders are the entity type and the
// comment action, for the query and then for the reply.
const openQuerySQL = `EXISTS (SELECT 1 FROM activities q
	WHERE q.entity_type = ? AND q.entity_id = i.id AND q.action = ? AND q.deleted_at IS NULL
	AND q.parent_id IS NULL AND COALESCE(q.comment_title, '') <> ''
	AND NOT EXISTS (SELECT 1 FROM activities r
		WHERE r.parent_id = q.id AND r.action = ? AND r.deleted_at IS NULL))`

// openCadQuerySQL matches a line with a query Consumption Control (CAD)
// raised from its Fabric Review / Trims And Others page that the
// merchandiser has not answered yet (models.ItemQuery).
const openCadQuerySQL = `EXISTS (SELECT 1 FROM item_queries iq
	WHERE iq.item_id = i.id AND iq.answered_at IS NULL)`

// verifyQuery is every line waiting on the merchandiser, narrowed by f
// (Search, Factory and Category; the pool's other filters do not apply).
// A line the merchandiser has already verified is back in the pool, so it
// is not listed here any more. With f.OpenQueryOnly it is instead every
// line with an unanswered query — one Sourcing asked, or one CAD asked —
// so one stays listed until all its queries are answered.
func verifyQuery(db *gorm.DB, f Filter) *gorm.DB {
	q := lines(db)
	if f.OpenQueryOnly {
		q = q.Where("("+openQuerySQL+" OR "+openCadQuerySQL+")",
			"item", activity.ActionComment, activity.ActionComment)
	} else {
		q = q.Where("COALESCE(i.verify_status, '') = ?", models.ItemVerifyVerified)
	}
	if f.Factory != "" {
		q = q.Where("ob.factory = ?", f.Factory)
	}
	if f.Category != "" {
		q = q.Where("i.category = ?", f.Category)
	}
	if f.ItemID != 0 {
		q = q.Where("i.id = ?", f.ItemID)
	}
	if f.ItemIDs != nil {
		q = q.Where("i.id IN ?", f.ItemIDs)
	}
	return searchLines(q, f.Search)
}

// VerifyTasks answers one page of the USNs waiting on the merchandiser,
// the longest-waiting first, and how many there are in all.
func VerifyTasks(db *gorm.DB, f Filter, page, pageSize int) ([]VerifyTask, int64, error) {
	var total int64
	if err := verifyQuery(db, f).Count(&total).Error; err != nil {
		return nil, 0, err
	}
	var rows []verifyRow
	if err := verifyQuery(db, f).Select(verifyColumns).
		Order("i.verify_requested_at ASC NULLS LAST, i.id ASC").
		Offset((page - 1) * pageSize).Limit(pageSize).
		Scan(&rows).Error; err != nil {
		return nil, 0, err
	}
	out := make([]VerifyTask, len(rows))
	for i, r := range rows {
		out[i] = VerifyTask{
			Line:         r.Row.line(),
			VerifyStatus: r.Row.VerifyStatus,
			RequestedAt:  r.VerifyRequestedAt,
			RequestedBy:  r.VerifyRequestedBy,
			Style:        r.Style,

			VerificationType: verificationTypeNomination,
		}
		if r.ItemStatus == models.ItemStatusUnsQuery {
			out[i].VerificationType = verificationTypeQuery
		}
	}
	ptrs := make([]*Line, len(out))
	for i := range out {
		ptrs[i] = &out[i].Line
	}
	if err := attachBuyerRequirements(db, ptrs); err != nil {
		return nil, 0, err
	}
	if err := attachQueries(db, out); err != nil {
		return nil, 0, err
	}
	return out, total, nil
}

// attachQueries counts each task's queries — the titled comments on its item,
// one per queried field (the Status popup's "Add query") — and names the
// unanswered ones (no reply yet) as its VerificationType.
func attachQueries(db *gorm.DB, tasks []VerifyTask) error {
	if len(tasks) == 0 {
		return nil
	}
	ids := make([]uint, len(tasks))
	for i, t := range tasks {
		ids[i] = t.ItemID
	}
	var queries []models.Activity
	if err := db.Select("id", "entity_id", "comment_title").
		Where("entity_type = ? AND entity_id IN ? AND action = ?", "item", ids, activity.ActionComment).
		Where("parent_id IS NULL AND COALESCE(comment_title, '') <> ''").
		Order("id ASC").Find(&queries).Error; err != nil {
		return err
	}
	count := map[uint]int{}
	open := map[uint][]string{}
	if len(queries) > 0 {
		queryIDs := make([]uint, len(queries))
		for i, q := range queries {
			queryIDs[i] = q.ID
		}
		var answeredIDs []uint
		if err := db.Model(&models.Activity{}).
			Where("parent_id IN ? AND action = ?", queryIDs, activity.ActionComment).
			Pluck("parent_id", &answeredIDs).Error; err != nil {
			return err
		}
		answered := make(map[uint]bool, len(answeredIDs))
		for _, id := range answeredIDs {
			answered[id] = true
		}
		for _, q := range queries {
			count[q.EntityID]++
			if !answered[q.ID] && !slices.Contains(open[q.EntityID], q.CommentTitle) {
				open[q.EntityID] = append(open[q.EntityID], q.CommentTitle)
			}
		}
	}

	// The queries CAD raised on the line (Fabric Review / Trims And Others)
	// count and are named the same way.
	var cad []models.ItemQuery
	if err := db.Select("id", "item_id", "title", "answered_at").
		Where("item_id IN ?", ids).Order("id ASC").Find(&cad).Error; err != nil {
		return err
	}
	for _, q := range cad {
		count[q.ItemID]++
		if q.AnsweredAt == nil && !slices.Contains(open[q.ItemID], q.Title) {
			open[q.ItemID] = append(open[q.ItemID], q.Title)
		}
	}
	if len(count) == 0 {
		return nil
	}
	for i := range tasks {
		id := tasks[i].ItemID
		tasks[i].QueryCount = count[id]
		if len(open[id]) > 0 {
			tasks[i].VerificationType = strings.Join(open[id], ", ")
		}
	}
	return nil
}

// truncate caps s at n characters, so an oversized name can't fail the
// column's width.
func truncate(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}
