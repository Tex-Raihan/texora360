package controllers

// activity_controller.go is the read side of the audit log — the write side
// is activity_log.go. There is deliberately no route that creates, edits or
// deletes an audit row: an activity row is written by the server from what
// actually happened, and a client that could forge or erase one would make
// the whole log worthless. (backend exposed POST /assign-activities for
// client-written rows; nothing here does.) The one thing a client may add
// is a comment — activity_comment_controller.go — which is always stored as
// action=comment under the caller's own name, so it can never pass for an
// audit row.
//
// Access: any authenticated caller may read, but what they get back is
// scoped — see scopeActivities. rbac.PermActivityRead widens that to every
// row.

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// maxActivityPageSize bounds one page. An activity row carries a full
// change list, so a page of them is much heavier than a page of summary
// DTOs — hence a lower cap than dbmodel's.
const maxActivityPageSize = 100

// ActivityPage is the response shape for every list endpoint here. It
// matches dbmodel.Page's field names (items/page/pageSize/totalCount) so a
// client pages through activities exactly as it pages through any generic
// list.
type ActivityPage struct {
	Items      []dto.ActivitySummaryDTO `json:"items"`
	Page       int                      `json:"page"`
	PageSize   int                      `json:"pageSize"`
	TotalCount int64                    `json:"totalCount"`
}

// scopeActivities narrows a query to the rows this caller may see.
//
// A caller holding rbac.PermActivityRead (the audit tier — ADMIN/CEO/Audit
// and the other full-access roles, see rbac/seed.go) sees everything.
// Everyone else sees: rows they wrote themselves, rows about a record they
// own, and rows about a record owned by their group. That rule is enforced
// on the activity row's own ou_id/ou_gid, which activity_log.go stamps with
// the *audited record's* owner and group — so someone who cannot see a cost
// sheet cannot read its history either.
//
// On top of that, it includes rows about a **cost sheet the caller can
// see** — the sheet itself and its item lines — using the very scope the
// cost sheet list is built from (dbmodel.ScopeFor), so ownership, group
// hierarchy and resource grants all count the same way in the feed as
// they do on the list page. That is what puts a sourcing query on the
// merchandiser's dashboard: the row is stamped with the *sheet's* owner,
// which is only the merchandiser when they created it, but the sheet is
// on their list however it reached them.
//
// table is the activities table's name or alias in query, since the
// clauses name its columns and a caller may have joined another table
// that has entity_type/entity_id of its own (see commentCounts).
func scopeActivities(ctx context.Context, claims *authn.Claims, query *gorm.DB, table string) *gorm.DB {
	if rbac.Cache != nil && rbac.Cache.Has(claims.Role, rbac.PermActivityRead) {
		return query
	}
	col := func(name string) string { return table + "." + name }

	clauses := []string{col("actor_user_id") + " = ?", col("ou_id") + " = ?"}
	args := []any{claims.UserID, claims.UserID}
	if claims.GroupID != 0 {
		clauses = append(clauses, col("ou_gid")+" = ?")
		args = append(args, claims.GroupID)
	}

	sources, everySheet := costSheetFeedScope(ctx, claims)
	switch {
	case everySheet:
		// They may view every cost sheet, so every row about one — and
		// about its lines — is theirs to see.
		clauses = append(clauses, col("entity_type")+" IN ?")
		args = append(args, []string{costSheetResource, itemResource})
	default:
		for _, sheets := range sources {
			items := config.DB.WithContext(ctx).Model(&models.Item{}).
				Select("items.id").Where("items.cost_sheet_id IN (?)", sheets)
			clauses = append(clauses,
				"("+col("entity_type")+" = ? AND "+col("entity_id")+" IN (?))",
				"("+col("entity_type")+" = ? AND "+col("entity_id")+" IN (?))")
			args = append(args, costSheetResource, sheets, itemResource, items)
		}
	}

	return query.Where(strings.Join(clauses, " OR "), args...)
}

// costSheetFeedScope says which cost sheets the caller may see, as the
// feed needs it: a list of id subqueries to match against, or everySheet
// when they may see them all. Empty and false means nothing beyond the
// ownership clauses, and nothing is lost either way — these only ever add
// rows.
//
// It covers the same three tiers dbmodel.Allow/AllowRow do, because the
// rule the feed wants is exactly "activity on a cost sheet I could open":
//
//  1. the group-aware list scope (dbmodel.ScopeFor) — own rows, the groups
//     the caller holds view in, and anything shared with them by grant.
//     Only for a user enrolled in a group; ScopeFor reports not-handled
//     otherwise.
//  2. a plain costsheet:view.all, which is the group-unaware tier and
//     means every sheet. (A caller who also holds activity:read never gets
//     this far.)
//  3. resource assignments — a sheet assigned to the caller under a role
//     that can view it. This is the tier ScopeFor does not model, and the
//     one that attaches a merchandiser to a cost sheet somebody else
//     created, so leaving it out is what kept queries off their dashboard.
func costSheetFeedScope(ctx context.Context, claims *authn.Claims) (sources []*gorm.DB, everySheet bool) {
	policy := costSheetAccessPolicy()

	// (1) The list scope, preferring the wider mode the caller is allowed.
	for _, mode := range []dbmodel.ListMode{dbmodel.ListModeAll, dbmodel.ListModeMine} {
		scope, allowed, handled := dbmodel.ScopeFor(ctx, policy, claims.UserID, mode)
		if !handled {
			break // not handled for one mode, not handled for the other
		}
		if !allowed || scope == nil {
			continue
		}
		ids := config.DB.WithContext(ctx).Model(&models.CostSheet{}).Select("cost_sheets.id")
		sources = append(sources, scope(ids, "cost_sheets", "cost_sheets.id"))
		break
	}

	// (2) The group-unaware tier: view.all is every sheet.
	if len(sources) == 0 &&
		dbmodel.CanAction(ctx, policy, claims.UserID, claims.Role, dbmodel.ActionViewAll) {
		return nil, true
	}

	// (3) Sheets assigned to the caller under a role that can view them.
	if assigned := assignedCostSheets(ctx, claims); assigned != nil {
		sources = append(sources, assigned)
	}
	return sources, false
}

// assignedCostSheets is a subquery of the cost sheets assigned to the
// caller under a role that can view one (dbmodel.Allow's assignment
// tier), or nil when they have no such assignment. The roles are resolved
// here rather than in SQL because which role may view is the permission
// cache's answer, not a column.
func assignedCostSheets(ctx context.Context, claims *authn.Claims) *gorm.DB {
	policy := costSheetAccessPolicy()
	if policy.Can == nil {
		return nil
	}
	var roles []string
	if err := config.DB.WithContext(ctx).Model(&rbac.Assignment{}).
		Distinct().Pluck("role", &roles).Error; err != nil {
		return nil
	}
	viewing := make([]string, 0, len(roles))
	for _, role := range roles {
		if role == "" {
			continue
		}
		if policy.Can(role, dbmodel.ActionViewAll) || policy.Can(role, dbmodel.ActionViewLess) {
			viewing = append(viewing, role)
		}
	}
	if len(viewing) == 0 {
		return nil
	}
	return config.DB.WithContext(ctx).Model(&rbac.Assignment{}).
		Select("assignments.resource_id").
		Where("assignments.resource_type = ? AND assignments.assignee_user_id = ? AND assignments.role IN ?",
			rbac.ResourceCostSheet, claims.UserID, viewing)
}

// activityQuery builds the scoped, filtered base query shared by the list
// endpoints. Filters (all optional): entityType, entityId, action, status,
// actorUserId, field (a top-level field name — only writes that touched it),
// from/to (RFC3339 or YYYY-MM-DD), id (one row — with ?withReplies, one
// whole thread), parentId (one thread's replies) and topLevel=true (no
// replies — threads come back through ?withReplies).
func activityQuery(c *gin.Context, claims *authn.Claims) (*gorm.DB, bool) {
	return activityFilters(c, scopeActivities(c.Request.Context(), claims, config.DB.Model(&models.Activity{}), "activities"))
}

// activityRecordQuery is the same filtered query for *one record's own*
// timeline, widened by a check on the record itself: a caller who may open
// the cost sheet (or the cost sheet an item line belongs to) reads its
// whole history and conversation — the same check posting a comment makes
// — and otherwise falls back to scopeActivities' row rule, so no one sees
// less than before.
//
// scopeActivities alone is wrong here. That rule — "rows I wrote, or rows
// about a record my user or group owns" — is right for the cross-record
// feed, where there is no one record to check, but on a record's own
// timeline it hides half of a conversation from the people having it. A
// query a sourcing user asks about a cost sheet is stamped with the
// *sheet's* owner: the sourcing user sees it because they wrote it, and a
// merchandiser reading a sheet that is not their own row — a colleague's,
// or one shared with them through a grant — would not, even though they
// can open the sheet and the answer is theirs to write. Checking the
// record once, up front, is also what makes a resource grant count, which
// scopeActivities' row filter cannot do (see its doc).
func activityRecordQuery(c *gin.Context, claims *authn.Claims, entityType string, entityID uint) (*gorm.DB, bool) {
	base := config.DB.Model(&models.Activity{})
	if !canReadRecordTimeline(c.Request.Context(), claims, entityType, entityID) {
		base = scopeActivities(c.Request.Context(), claims, base, "activities")
	}
	return activityFilters(c, base)
}

// canReadRecordTimeline reports whether the caller may open the record a
// timeline is about, and so read all of it. It is resolveCommentTarget's
// access check without the loading and the error responses: a record that
// is missing, or of a type with no screen behind it, is simply not open,
// and the caller falls back to the row rule.
func canReadRecordTimeline(ctx context.Context, claims *authn.Claims, entityType string, entityID uint) bool {
	var sheet models.CostSheet
	load := func(id uint) bool {
		return config.DB.WithContext(ctx).Select("id", "ou_id", "ou_gid").
			First(&sheet, id).Error == nil
	}
	switch entityType {
	case costSheetResource:
		if !load(entityID) {
			return false
		}
	case itemResource:
		var item models.Item
		if config.DB.WithContext(ctx).Select("id", "cost_sheet_id").
			First(&item, entityID).Error != nil {
			return false
		}
		if !load(item.CostSheetID) {
			return false
		}
	default:
		return false
	}
	return dbmodel.AllowRow(ctx, costSheetAccessPolicy(),
		dbmodel.ActionViewAll, dbmodel.ActionViewLess,
		costSheetRef(&sheet), claims.UserID, claims.Role)
}

// activityFilters applies the feed's query-string filters to query.
func activityFilters(c *gin.Context, query *gorm.DB) (*gorm.DB, bool) {
	if entityType := strings.TrimSpace(c.Query("entityType")); entityType != "" {
		query = query.Where("entity_type = ?", strings.ToLower(entityType))
	}
	if raw := strings.TrimSpace(c.Query("entityId")); raw != "" {
		id, err := strconv.ParseUint(raw, 10, 64)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_filter", "entityId must be a positive integer")
			return nil, false
		}
		query = query.Where("entity_id = ?", uint(id))
	}
	if action := strings.TrimSpace(c.Query("action")); action != "" {
		query = query.Where("action = ?", strings.ToLower(action))
	}
	if status := strings.TrimSpace(c.Query("status")); status != "" {
		query = query.Where("status = ?", strings.ToLower(status))
	}
	if raw := strings.TrimSpace(c.Query("actorUserId")); raw != "" {
		id, err := strconv.ParseUint(raw, 10, 64)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_filter", "actorUserId must be a positive integer")
			return nil, false
		}
		query = query.Where("actor_user_id = ?", uint(id))
	}
	// changed_fields is a jsonb array of top-level field names. Matching it
	// as text (rather than with a jsonb containment operator) keeps the
	// filter working identically on SQLite, which the tests run on. The
	// explicit cast is what makes that work on Postgres, which has no LIKE
	// for jsonb.
	if field := strings.TrimSpace(c.Query("field")); field != "" {
		query = query.Where("CAST(changed_fields AS TEXT) LIKE ?", "%\""+field+"\"%")
	}
	if raw := strings.TrimSpace(c.Query("id")); raw != "" {
		id, err := strconv.ParseUint(raw, 10, 64)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_filter", "id must be a positive integer")
			return nil, false
		}
		query = query.Where("id = ?", uint(id))
	}
	if raw := strings.TrimSpace(c.Query("parentId")); raw != "" {
		id, err := strconv.ParseUint(raw, 10, 64)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_filter", "parentId must be a positive integer")
			return nil, false
		}
		query = query.Where("parent_id = ?", uint(id))
	}
	if c.Query("topLevel") == "true" {
		query = query.Where("parent_id IS NULL")
	}
	if from, ok := activityTimeQuery(c, "from"); ok && !from.IsZero() {
		query = query.Where("created_at >= ?", from)
	} else if !ok {
		return nil, false
	}
	if to, ok := activityTimeQuery(c, "to"); ok && !to.IsZero() {
		query = query.Where("created_at <= ?", to)
	} else if !ok {
		return nil, false
	}

	return query, true
}

// activityTimeQuery parses a date filter. An absent param is (zero, true) —
// no filter, no error.
func activityTimeQuery(c *gin.Context, name string) (time.Time, bool) {
	raw := strings.TrimSpace(c.Query(name))
	if raw == "" {
		return time.Time{}, true
	}
	for _, layout := range []string{time.RFC3339, "2006-01-02"} {
		if t, err := time.Parse(layout, raw); err == nil {
			return t, true
		}
	}
	httpx.Fail(c, http.StatusBadRequest, "invalid_filter", name+" must be a date (YYYY-MM-DD) or an RFC3339 timestamp")
	return time.Time{}, false
}

// respondActivityPage counts, pages (newest first) and shapes a query.
// Every row comes back with its reply count and cost sheet links filled
// (see shapeActivityRows); ?withReplies=true also embeds each thread.
// adjust, when given, runs on each shaped row before the page is written.
func respondActivityPage(c *gin.Context, query *gorm.DB, adjust ...func(*dto.ActivitySummaryDTO)) {
	page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
	if page < 1 {
		page = 1
	}
	pageSize, _ := strconv.Atoi(c.DefaultQuery("pageSize", strconv.Itoa(dbmodel.DefaultPageSize)))
	switch {
	case pageSize < 1:
		pageSize = dbmodel.DefaultPageSize
	case pageSize > maxActivityPageSize:
		pageSize = maxActivityPageSize
	}

	var total int64
	if err := query.Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	var rows []models.Activity
	if err := query.
		Order("created_at DESC, id DESC"). // id as a tiebreaker: several rows can share a timestamp
		Limit(pageSize).
		Offset((page - 1) * pageSize).
		Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	items, err := shapeActivityRows(c, rows, c.Query("withReplies") == "true")
	if err != nil {
		writeServiceError(c, err)
		return
	}
	for i := range items {
		for _, fn := range adjust {
			fn(&items[i])
		}
	}

	httpx.OK(c, ActivityPage{
		Items:      items,
		Page:       page,
		PageSize:   pageSize,
		TotalCount: total,
	})
}

// GetActivities handles GET /api/v0.1/activities — the cross-record feed
// (the dashboard's "Recent Activity"), newest first, with every filter
// activityQuery supports.
func GetActivities(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	query, ok := activityQuery(c, claims)
	if !ok {
		return
	}
	respondActivityPage(c, query)
}

// GetRecordActivities handles GET /api/v0.1/activities/:entityType/:entityId
// — one record's full history, newest first. This is backend's
// GET /activities/:id/:type, with the two path segments in the order the
// rest of backend2's routes use (type then id) and the same filters as the
// feed above.
func GetRecordActivities(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	entityType := strings.ToLower(strings.TrimSpace(c.Param("entityType")))
	if entityType == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "entity type is required")
		return
	}
	id, err := strconv.ParseUint(c.Param("entityId"), 10, 64)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "entity id must be a positive integer")
		return
	}

	query, ok := activityQuery(c, claims)
	if !ok {
		return
	}
	respondActivityPage(c, query.Where("entity_type = ? AND entity_id = ?", entityType, uint(id)))
}

// GetCostSheetActivities handles GET /api/v0.1/cost-sheets/:id/activities —
// the costing screen's history panel. The equivalent of backend's
// GET /products/:id/activities, kept as its own route (rather than only the
// generic one above) because it's the one a UI screen calls directly.
// Anyone who may open the sheet reads its whole history and conversation
// (activityRecordQuery), not only the rows their own user or group owns.
func GetCostSheetActivities(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	query, ok := activityRecordQuery(c, claims, costSheetResource, id)
	if !ok {
		return
	}
	respondActivityPage(c, query.Where("entity_type = ? AND entity_id = ?", costSheetResource, id))
}

// GetUserActivities handles GET /api/v0.1/users/:id/activities — everything
// one person did, newest first (backend's GET /users/:id/activities).
// Reading someone else's trail needs activity:read; your own never does.
func GetUserActivities(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if uint(id) != claims.UserID && (rbac.Cache == nil || !rbac.Cache.Has(claims.Role, rbac.PermActivityRead)) {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to read another user's activity")
		return
	}

	query, ok := activityQuery(c, claims)
	if !ok {
		return
	}
	respondActivityPage(c, query.Where("actor_user_id = ?", uint(id)))
}

// ActivityStats is the response of GetActivityStats.
type ActivityStats struct {
	TotalActivities int64            `json:"totalActivities"`
	ByAction        map[string]int64 `json:"byAction"`
	ByEntityType    map[string]int64 `json:"byEntityType"`
	ByStatus        map[string]int64 `json:"byStatus"`
}

// GetActivityStats handles GET /api/v0.1/activities/stats — counts by
// action, entity type and status, over the same scope and filters as the
// feed.
//
// Unlike backend's version (which also returned the 10 most recent rows,
// unscoped and unfiltered, inside its stats payload), this returns only
// counts: the feed endpoint above already serves recent rows, and bundling
// them here meant one response mixing two different access scopes.
func GetActivityStats(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	query, ok := activityQuery(c, claims)
	if !ok {
		return
	}

	stats := ActivityStats{
		ByAction:     map[string]int64{},
		ByEntityType: map[string]int64{},
		ByStatus:     map[string]int64{},
	}
	if err := query.Count(&stats.TotalActivities).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	for column, into := range map[string]map[string]int64{
		"action":      stats.ByAction,
		"entity_type": stats.ByEntityType,
		"status":      stats.ByStatus,
	} {
		counts, err := activityCountsBy(c, claims, column)
		if err != nil {
			writeServiceError(c, err)
			return
		}
		for key, count := range counts {
			into[key] = count
		}
	}

	httpx.OK(c, stats)
}

// activityCountsBy is one GROUP BY over the scoped, filtered set. The query
// is rebuilt per column rather than reused, since GORM's Group/Select
// mutate the statement they're called on.
func activityCountsBy(c *gin.Context, claims *authn.Claims, column string) (map[string]int64, error) {
	query, ok := activityQuery(c, claims)
	if !ok {
		return nil, nil
	}
	var rows []struct {
		Key   string
		Count int64
	}
	if err := query.Select(column + " as key, count(*) as count").Group(column).Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := make(map[string]int64, len(rows))
	for _, r := range rows {
		out[r.Key] = r.Count
	}
	return out, nil
}
