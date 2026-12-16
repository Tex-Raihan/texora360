package controllers

// activity_comment_controller.go is the conversation half of the activity
// log: users commenting on a cost sheet or one of its item lines, and
// replying to any row in that record's timeline (an audit row or another
// comment), chat-style.
//
// A comment is an ordinary activities row with action=comment, so every
// feed (the record's timeline, the dashboard's recent activity) shows edits
// and conversation interleaved, newest first, under the same read scope —
// no second table to merge for cost sheets/items. Bidding-invite comments are
// additionally mirrored into bidding_invite_messages so the supplier portal
// has a dedicated chat store like cost-sheet chat. A reply is its own row pointing at the
// thread's root through parent_id: posting one is a single insert however
// long the thread is, and no row already in the log is ever rewritten.
//
// What a client cannot do here is anything that would let a comment pass
// for an audit row: the action, the actor and the ownership stamp are all
// set by the server.

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/fileuploader"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// maxCommentLength bounds one comment, in characters.
const maxCommentLength = 2000

// maxCommentTitleLength bounds a comment's subject, in characters. It
// matches the column (models.Activity.CommentTitle, varchar(200)) so an
// over-long title is a 400 rather than a database error.
const maxCommentTitleLength = 200

type activityCommentRequest struct {
	Message string `json:"message"`
	// Title is the subject the comment is written under, for the screens
	// that ask for one — the USN Pool Status popup sends the item field
	// its query is about. Optional: a plain comment box omits it.
	Title string `json:"title"`
	// ParentID makes the comment a reply. It must be a row on the same
	// record. Threads are two levels deep: a reply to a top-level row or to
	// a first-level reply nests under it, and a reply to a second-level
	// reply joins that reply's parent (see replyParentID).
	ParentID *uint `json:"parentId"`
	// AttachmentURL is a file uploaded first through POST /upload/firebase,
	// and AttachmentName the name to show for it. With a file, Message may be
	// left empty: the name stands in for it.
	AttachmentURL  string `json:"attachmentUrl"`
	AttachmentName string `json:"attachmentName"`
}

// maxAttachmentNameLength bounds an attachment's name, in characters.
const maxAttachmentNameLength = 255

// commentTarget is what a comment is attached to, resolved and
// access-checked: the record itself, and the screen it lives on (a cost
// sheet, or a bidding event for a supplier's bid thread).
type commentTarget struct {
	EntityType     string
	EntityID       uint
	Label          string
	OwnerID        uint
	OwnerGroupID   uint
	CostSheetID    uint
	OrderBookID    uint
	ItemUsn        string
	BiddingEventID uint
}

// resolveCommentTarget loads the record a comment is about and checks the
// caller may see it — commenting on a cost sheet (or one of its lines)
// takes the same costsheet view permission as opening it. It writes the
// error response itself when it returns false.
func resolveCommentTarget(c *gin.Context, entityType string, entityID uint) (commentTarget, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return commentTarget{}, false
	}

	var sheet models.CostSheet
	target := commentTarget{EntityType: entityType, EntityID: entityID}
	switch entityType {
	case costSheetResource:
		if err := config.DB.Select("id", "ou_id", "ou_gid", "order_no", "order_book_id").
			First(&sheet, entityID).Error; err != nil {
			writeServiceError(c, err)
			return commentTarget{}, false
		}
		target.Label = sheet.OrderNo
	case itemResource:
		var item models.Item
		if err := config.DB.Select("id", "ou_id", "ou_gid", "cost_sheet_id", "usn").
			First(&item, entityID).Error; err != nil {
			writeServiceError(c, err)
			return commentTarget{}, false
		}
		if err := config.DB.Select("id", "ou_id", "ou_gid", "order_no", "order_book_id").
			First(&sheet, item.CostSheetID).Error; err != nil {
			writeServiceError(c, err)
			return commentTarget{}, false
		}
		target.Label = item.Usn
		target.ItemUsn = item.Usn
	case biddingInviteResource:
		// A supplier's bid thread on a bidding event. Bidding reads need
		// only a staff token, so any signed-in user may comment; the row
		// takes the event's ownership stamp so the thread is read under
		// the same scope as the event's history.
		var invite models.BiddingInvite
		if err := config.DB.Select("id", "bidding_event_id", "supplier_name").
			First(&invite, entityID).Error; err != nil {
			writeServiceError(c, err)
			return commentTarget{}, false
		}
		var event models.BiddingEvent
		if err := config.DB.Select("id", "ou_id", "ou_gid", "code").
			First(&event, invite.BiddingEventID).Error; err != nil {
			writeServiceError(c, err)
			return commentTarget{}, false
		}
		target.Label = event.Code + " · " + invite.SupplierName
		target.OwnerID, target.OwnerGroupID = event.OUId, event.OUGid
		target.BiddingEventID = event.ID
		return target, true
	default:
		httpx.Fail(c, http.StatusBadRequest, "invalid_entity", "comments can be added to a costsheet, an item or a biddinginvite")
		return commentTarget{}, false
	}

	policy := costSheetAccessPolicy()
	ctx := c.Request.Context()
	if !dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, dbmodel.ActionViewLess, costSheetRef(&sheet), claims.UserID, claims.Role) {
		forbidCostSheetAction(c)
		return commentTarget{}, false
	}

	// The row is stamped with the cost sheet's owner and group whichever
	// it's about, so the same people who can read the sheet's history can
	// read the conversation on it (see scopeActivities).
	target.OwnerID, target.OwnerGroupID = sheet.OUId, sheet.OUGid
	target.CostSheetID = sheet.ID
	if sheet.OrderBookID != nil {
		target.OrderBookID = *sheet.OrderBookID
	}
	return target, true
}

// PostActivityComment handles
// POST /api/v0.1/activities/:entityType/:entityId/comments — add a comment
// to a cost sheet's or an item line's timeline, or (with parentId) reply to
// a row already in it. Responds 201 with the stored row.
func PostActivityComment(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	entityType := strings.ToLower(strings.TrimSpace(c.Param("entityType")))
	entityID, err := strconv.ParseUint(c.Param("entityId"), 10, 64)
	if err != nil || entityID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "entity id must be a positive integer")
		return
	}

	var req activityCommentRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	message := strings.TrimSpace(req.Message)
	attachmentURL := strings.TrimSpace(req.AttachmentURL)
	attachmentName := strings.TrimSpace(req.AttachmentName)
	if attachmentURL != "" {
		if !fileuploader.IsOwnFileURL(attachmentURL) {
			httpx.Fail(c, http.StatusBadRequest, "invalid_attachment", "attachmentUrl must be a file hosted by this app")
			return
		}
		if attachmentName == "" {
			attachmentName = "Attachment"
		}
		if utf8.RuneCountInString(attachmentName) > maxAttachmentNameLength {
			httpx.Fail(c, http.StatusBadRequest, "invalid_attachment", "attachmentName must be at most "+strconv.Itoa(maxAttachmentNameLength)+" characters")
			return
		}
		if message == "" {
			message = attachmentName
		}
	}
	if message == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "message is required")
		return
	}
	if utf8.RuneCountInString(message) > maxCommentLength {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "message must be at most "+strconv.Itoa(maxCommentLength)+" characters")
		return
	}
	title := strings.TrimSpace(req.Title)
	if utf8.RuneCountInString(title) > maxCommentTitleLength {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "title must be at most "+strconv.Itoa(maxCommentTitleLength)+" characters")
		return
	}

	target, ok := resolveCommentTarget(c, entityType, uint(entityID))
	if !ok {
		return
	}

	var parentID *uint
	if req.ParentID != nil && *req.ParentID != 0 {
		var parent models.Activity
		if err := config.DB.Select("id", "entity_type", "entity_id", "parent_id").
			First(&parent, *req.ParentID).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		if parent.EntityType != target.EntityType || parent.EntityID != target.EntityID {
			httpx.Fail(c, http.StatusBadRequest, "invalid_parent", "parentId must be an activity on the same record")
			return
		}
		id, err := replyParentID(config.DB, parent)
		if err != nil {
			writeServiceError(c, err)
			return
		}
		parentID = &id
	}

	row := buildActivityComment(c, config.DB, claims, target, message, title, parentID)
	if attachmentURL != "" {
		if err := addAttachment(&row, attachmentURL, attachmentName); err != nil {
			writeServiceError(c, err)
			return
		}
	}
	var bidMessage *models.BiddingInviteMessage
	err = config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&row).Error; err != nil {
			return err
		}
		if target.EntityType == biddingInviteResource {
			bidMessage = &models.BiddingInviteMessage{
				BiddingInviteID: target.EntityID,
				SenderID:        claims.UserID,
				SenderName:      claims.Name,
				SenderRole:      claims.Role,
				ActivityID:      row.ID,
				Body:            message,
			}
			if err := tx.Create(bidMessage).Error; err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}

	out := dto.ToActivitySummaryDTO(&row)
	publishResourceChange("activity", row.ID, row.OUId, activity.ActionCreate, out)
	publishBiddingInviteMessage(bidMessage)
	httpx.Created(c, out)
}

// addAttachment records a comment's file in its Metadata.
func addAttachment(row *models.Activity, url, name string) error {
	metadata := map[string]any{}
	if len(row.Metadata) > 0 {
		if err := json.Unmarshal(row.Metadata, &metadata); err != nil {
			return err
		}
	}
	metadata["attachmentUrl"], metadata["attachmentName"] = url, name
	raw, err := json.Marshal(metadata)
	if err != nil {
		return err
	}
	row.Metadata = datatypes.JSON(raw)
	return nil
}

// buildActivityComment creates the append-only row shared by the staff
// comment endpoint and the supplier bidding-chat endpoint. The caller owns
// the transaction that persists it and any domain chat row beside it.
func buildActivityComment(
	c *gin.Context,
	db *gorm.DB,
	claims *authn.Claims,
	target commentTarget,
	message string,
	title string,
	parentID *uint,
) models.Activity {
	row := models.Activity{
		EntityType: target.EntityType, EntityID: target.EntityID, EntityLabel: target.Label,
		Action: activity.ActionComment, Status: activityStatusSuccess,
		Message: message, CommentTitle: title,
		ActorUserID: claims.UserID, ActorName: claims.Name, ActorRole: claims.Role,
		ParentID: parentID,
	}
	if membership, ok := rbac.PrimaryMembership(db, claims.UserID); ok {
		row.ActorGroupID, row.ActorGroupName, row.ActorGroupRole =
			membership.GroupID, membership.GroupName, membership.RoleName
	}
	row.OUId, row.OUGid, row.OUName = target.OwnerID, target.OwnerGroupID, target.EntityType
	metadata := map[string]any{"route": c.Request.Method + " " + c.FullPath()}
	if target.CostSheetID != 0 {
		metadata["costSheetId"] = target.CostSheetID
	}
	if target.BiddingEventID != 0 {
		metadata["biddingEventId"] = target.BiddingEventID
	}
	if target.OrderBookID != 0 {
		metadata["orderBookId"] = target.OrderBookID
	}
	if target.ItemUsn != "" {
		metadata["itemUsn"] = target.ItemUsn
	}
	if raw, err := json.Marshal(metadata); err == nil {
		row.Metadata = datatypes.JSON(raw)
	}
	row.StampAuthor()
	return row
}

// MarkActivityRead handles POST /api/v0.1/activities/:entityType/:entityId/read
// — the caller has read the record's comments up to now, so they stop
// counting as unread (see commentCounts). Same entity types and access
// check as posting a comment.
func MarkActivityRead(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	entityType := strings.ToLower(strings.TrimSpace(c.Param("entityType")))
	entityID, err := strconv.ParseUint(c.Param("entityId"), 10, 64)
	if err != nil || entityID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "entity id must be a positive integer")
		return
	}
	target, ok := resolveCommentTarget(c, entityType, uint(entityID))
	if !ok {
		return
	}
	now := time.Now()
	row := models.CommentRead{
		UserID: claims.UserID, EntityType: target.EntityType, EntityID: target.EntityID, LastReadAt: now,
	}
	if err := config.DB.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "user_id"}, {Name: "entity_type"}, {Name: "entity_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"last_read_at", "updated_at"}),
	}).Create(&row).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, gin.H{"entityType": target.EntityType, "entityId": target.EntityID, "lastReadAt": now})
}

// commentCount is one record's comment thread size and how much of it the
// caller hasn't read.
type commentCount struct {
	Total  int
	Unread int
}

// commentCounts is, for each of ids (records of entityType), how many
// comments the caller can see on it and how many of those are unread: by
// someone else, and newer than the caller's read mark (MarkActivityRead).
func commentCounts(ctx context.Context, claims *authn.Claims, entityType string, ids []uint) (map[uint]commentCount, error) {
	out := map[uint]commentCount{}
	if len(ids) == 0 {
		return out, nil
	}
	var rows []struct {
		EntityID uint
		Total    int
		Unread   int
	}
	err := scopeActivities(ctx, claims, config.DB.Table("activities AS a"), "a").
		Select("a.entity_id AS entity_id, COUNT(*) AS total, "+
			"SUM(CASE WHEN a.actor_user_id <> ? AND (r.last_read_at IS NULL OR a.created_at > r.last_read_at) THEN 1 ELSE 0 END) AS unread",
			claims.UserID).
		Joins("LEFT JOIN comment_reads AS r ON r.user_id = ? AND r.entity_type = a.entity_type AND r.entity_id = a.entity_id", claims.UserID).
		Where("a.entity_type = ? AND a.entity_id IN ? AND a.action = ? AND a.deleted_at IS NULL", entityType, ids, activity.ActionComment).
		Group("a.entity_id").
		Scan(&rows).Error
	if err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.EntityID] = commentCount{Total: r.Total, Unread: r.Unread}
	}
	return out, nil
}

// replyParentID is the row a reply to parent is stored under, keeping
// threads two levels deep: parent itself when it is a top-level row or a
// first-level reply, and parent's own parent when parent is already a
// second-level reply.
func replyParentID(db *gorm.DB, parent models.Activity) (uint, error) {
	if parent.ParentID == nil {
		return parent.ID, nil
	}
	var grandparent models.Activity
	if err := db.Select("id", "parent_id").First(&grandparent, *parent.ParentID).Error; err != nil {
		return 0, err
	}
	if grandparent.ParentID == nil {
		return parent.ID, nil
	}
	return *parent.ParentID, nil
}

// GetItemActivities handles GET /api/v0.1/items/:id/activities — one item
// line's timeline, newest first: the item's own rows (its generic-hook
// audit rows and the comments on it) plus every save of its cost sheet
// that changed this line, with those rows' change lists narrowed to this
// line's changes. Same filters and paging as every activity feed.
func GetItemActivities(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var item models.Item
	if err := config.DB.Select("id", "cost_sheet_id").First(&item, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	// Access-checked against the line's cost sheet, so everyone who can
	// open it reads the whole thread and can answer it — see
	// activityRecordQuery.
	query, ok := activityRecordQuery(c, claims, itemResource, item.ID)
	if !ok {
		return
	}
	// A cost sheet save records an item's changes under a path naming the
	// line by id — "items[id=12].price", or "costSheet.items[id=12].price"
	// from the order cost sheet screen. The closing bracket keeps id 12
	// from matching 123, and "itemSets[id=…" never contains "items[".
	// Matched as text (cast: Postgres has no LIKE for jsonb) so it works the
	// same on SQLite (see the field filter).
	marker := itemChangeMarker(item.ID)
	query = query.Where(
		"(entity_type = ? AND entity_id = ?) OR (entity_type = ? AND entity_id = ? AND CAST(changes AS TEXT) LIKE ?)",
		itemResource, item.ID, costSheetResource, item.CostSheetID, "%"+marker+"%",
	)
	respondActivityPage(c, query, func(row *dto.ActivitySummaryDTO) {
		if row.EntityType != costSheetResource || row.Action == activity.ActionComment {
			return
		}
		mine := make([]activity.Change, 0, len(row.Changes))
		for _, change := range row.Changes {
			if strings.Contains(change.Path, marker) {
				mine = append(mine, change)
			}
		}
		row.Changes = mine
		row.ChangeCount = len(mine)
	})
}

func itemChangeMarker(itemID uint) string {
	return "items[id=" + strconv.FormatUint(uint64(itemID), 10) + "]"
}

// shapeActivityRows turns a page of rows into DTOs with their thread and
// link fields filled: each reply's thread id, each row's reply count (and,
// withReplies, the replies themselves, oldest first, two levels deep), and
// — for rows written before comments carried their own links — the cost
// sheet / order book / USN the row belongs to. A constant number of
// queries per page, never one per row.
func shapeActivityRows(c *gin.Context, rows []models.Activity, withReplies bool) ([]dto.ActivitySummaryDTO, error) {
	items := dto.ToActivitySummaryDTOs(rows)
	if len(items) == 0 {
		return items, nil
	}
	db := config.DB.WithContext(c.Request.Context())

	if err := fillActivityThreads(db, items, withReplies); err != nil {
		return nil, err
	}

	if err := fillActivityLinks(db, items); err != nil {
		return nil, err
	}
	for i := range items {
		if len(items[i].Replies) == 0 {
			continue
		}
		if err := fillActivityLinks(db, items[i].Replies); err != nil {
			return nil, err
		}
		for j := range items[i].Replies {
			if len(items[i].Replies[j].Replies) > 0 {
				if err := fillActivityLinks(db, items[i].Replies[j].Replies); err != nil {
					return nil, err
				}
			}
		}
	}
	return items, nil
}

// fillActivityThreads fills the thread fields of a page of rows. Threads
// are two levels deep: a top-level row, its first-level replies, and their
// second-level replies.
//
//   - ThreadID on every reply in the page: its parent's parent when that
//     exists, else its parent.
//   - ReplyCount: a top-level row counts both levels; a first-level reply
//     its own replies.
//   - withReplies: Replies on top-level and first-level rows, oldest first,
//     each first-level reply carrying its own.
func fillActivityThreads(db *gorm.DB, items []dto.ActivitySummaryDTO, withReplies bool) error {
	var rootIDs, parentIDs []uint
	for _, it := range items {
		if it.ParentID == nil {
			rootIDs = append(rootIDs, it.ID)
		} else {
			parentIDs = append(parentIDs, *it.ParentID)
		}
	}

	// The page's own replies: which thread each belongs to, and which are
	// first-level (their parent is a top-level row).
	pageLevel1 := map[uint]bool{}
	if len(parentIDs) > 0 {
		var parents []models.Activity
		if err := db.Select("id", "parent_id").Where("id IN ?", parentIDs).Find(&parents).Error; err != nil {
			return err
		}
		parentOf := make(map[uint]*uint, len(parents))
		for _, p := range parents {
			parentOf[p.ID] = p.ParentID
		}
		for i := range items {
			it := &items[i]
			if it.ParentID == nil {
				continue
			}
			thread := *it.ParentID
			if grand := parentOf[*it.ParentID]; grand != nil {
				thread = *grand
			} else {
				pageLevel1[it.ID] = true
			}
			it.ThreadID = &thread
		}
	}

	// First-level replies of the page's top-level rows.
	columns := []string{"id", "parent_id"}
	load := func(dst *[]models.Activity, parentIn []uint) error {
		q := db.Where("parent_id IN ?", parentIn).Order("created_at ASC, id ASC")
		if !withReplies {
			q = q.Select(columns)
		}
		return q.Find(dst).Error
	}
	var level1 []models.Activity
	if len(rootIDs) > 0 {
		if err := load(&level1, rootIDs); err != nil {
			return err
		}
	}

	// Second-level replies: under those first-level replies, and under the
	// page's own first-level rows.
	level1IDs := make([]uint, 0, len(level1)+len(pageLevel1))
	for _, r := range level1 {
		level1IDs = append(level1IDs, r.ID)
	}
	for id := range pageLevel1 {
		level1IDs = append(level1IDs, id)
	}
	var level2 []models.Activity
	if len(level1IDs) > 0 {
		if err := load(&level2, level1IDs); err != nil {
			return err
		}
	}

	level2Count := map[uint]int{}
	for _, r := range level2 {
		level2Count[*r.ParentID]++
	}
	rootCount := map[uint]int{}
	for _, r := range level1 {
		rootCount[*r.ParentID] += 1 + level2Count[r.ID]
	}
	for i := range items {
		it := &items[i]
		switch {
		case it.ParentID == nil:
			it.ReplyCount = rootCount[it.ID]
		case pageLevel1[it.ID]:
			it.ReplyCount = level2Count[it.ID]
		}
	}

	if !withReplies {
		return nil
	}
	byParent := func(rows []models.Activity) map[uint][]dto.ActivitySummaryDTO {
		out := map[uint][]dto.ActivitySummaryDTO{}
		for _, reply := range dto.ToActivitySummaryDTOs(rows) {
			out[*reply.ParentID] = append(out[*reply.ParentID], reply)
		}
		return out
	}
	second := byParent(level2)
	first := byParent(level1)
	for root, replies := range first {
		rootID := root
		for j := range replies {
			r := &replies[j]
			r.ThreadID = &rootID
			r.Replies = second[r.ID]
			r.ReplyCount = len(r.Replies)
			for k := range r.Replies {
				r.Replies[k].ThreadID = &rootID
			}
		}
	}
	for i := range items {
		it := &items[i]
		switch {
		case it.ParentID == nil:
			it.Replies = first[it.ID]
		case pageLevel1[it.ID]:
			it.Replies = second[it.ID]
			for k := range it.Replies {
				it.Replies[k].ThreadID = it.ThreadID
			}
		}
	}
	return nil
}

// fillActivityLinks looks up the cost sheet screen for rows about a cost
// sheet or an item that don't already carry it in their metadata (audit
// rows from the generic hook, older rows): items → their cost sheet, cost
// sheets → their order book.
func fillActivityLinks(db *gorm.DB, items []dto.ActivitySummaryDTO) error {
	itemIDs := map[uint]bool{}
	sheetIDs := map[uint]bool{}
	for _, it := range items {
		switch it.EntityType {
		case itemResource:
			if it.CostSheetID == 0 || it.ItemUsn == "" {
				itemIDs[it.EntityID] = true
			}
		case costSheetResource:
			if it.CostSheetID == 0 {
				sheetIDs[it.EntityID] = true
			} else if it.OrderBookID == 0 {
				sheetIDs[it.CostSheetID] = true
			}
		}
	}

	itemRows := map[uint]models.Item{}
	if len(itemIDs) > 0 {
		var found []models.Item
		if err := db.Unscoped().Select("id", "cost_sheet_id", "usn").
			Where("id IN ?", mapKeys(itemIDs)).Find(&found).Error; err != nil {
			return err
		}
		for _, it := range found {
			itemRows[it.ID] = it
			sheetIDs[it.CostSheetID] = true
		}
	}

	orderBooks := map[uint]uint{}
	if len(sheetIDs) > 0 {
		var found []models.CostSheet
		if err := db.Unscoped().Select("id", "order_book_id").
			Where("id IN ?", mapKeys(sheetIDs)).Find(&found).Error; err != nil {
			return err
		}
		for _, sheet := range found {
			if sheet.OrderBookID != nil {
				orderBooks[sheet.ID] = *sheet.OrderBookID
			}
		}
	}

	for i := range items {
		it := &items[i]
		switch it.EntityType {
		case itemResource:
			if row, ok := itemRows[it.EntityID]; ok {
				if it.CostSheetID == 0 {
					it.CostSheetID = row.CostSheetID
				}
				if it.ItemUsn == "" {
					it.ItemUsn = row.Usn
				}
			}
		case costSheetResource:
			if it.CostSheetID == 0 {
				it.CostSheetID = it.EntityID
			}
		default:
			continue
		}
		if it.OrderBookID == 0 {
			it.OrderBookID = orderBooks[it.CostSheetID]
		}
	}
	return nil
}

func mapKeys(set map[uint]bool) []uint {
	out := make([]uint, 0, len(set))
	for id := range set {
		out = append(out, id)
	}
	return out
}
