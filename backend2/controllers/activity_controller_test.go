package controllers_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// The audit log end to end: a real write through a real route produces a
// real activity row, with the full field-level detail, and the read API
// scopes it.
func setupActivityRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t,
		// FileApproval: CreateCostSheet's AfterCreateCostSheet seeds the
		// T&A page's approval rows, so the table has to exist here.
		&models.Activity{}, &models.CostSheet{}, &models.Item{}, &models.Factory{}, &models.FileApproval{},
		// DeleteCostSheet cascades to every child table.
		&models.ItemSets{}, &models.OrderBreak{}, &models.FeasibilityModel{},
		&models.FeasibilitySubModel{}, &models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{},
		// User: a resource grant checks its grantee exists.
		&models.User{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{},
		&rbac.AccessAudit{}, &rbac.Assignment{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)

	router := gin.New()
	protected := router.Group("")
	protected.Use(authz.AuthMiddleware(issuer))

	// Writers under test.
	controllers.NewGenericControllers(gdb).RegisterRoutes(protected)
	protected.POST("/cost-sheets", controllers.CreateCostSheet)
	protected.PATCH("/cost-sheets/:id", controllers.PatchCostSheet)
	protected.DELETE("/cost-sheets/:id", controllers.DeleteCostSheet)

	// The read API, wired as routes/routes.go wires it.
	protected.GET("/activities", controllers.GetActivities)
	protected.GET("/activities/stats", controllers.GetActivityStats)
	protected.GET("/activities/:entityType/:entityId", controllers.GetRecordActivities)
	protected.GET("/cost-sheets/:id/activities", controllers.GetCostSheetActivities)
	protected.GET("/users/:id/activities", controllers.GetUserActivities)
	protected.POST("/activities/:entityType/:entityId/comments", controllers.PostActivityComment)
	protected.GET("/items/:id/activities", controllers.GetItemActivities)

	return router, issuer
}

func activityRequest(issuer *authn.TokenIssuer, userID uint, name, role, method, path string, body any) *http.Request {
	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Name: name, Role: role})
	var reader *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		reader = bytes.NewReader(b)
	} else {
		reader = bytes.NewReader(nil)
	}
	req := httptest.NewRequest(method, path, reader)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	return req
}

func doActivityRequest(t *testing.T, router *gin.Engine, req *http.Request, wantStatus int) *httptest.ResponseRecorder {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, wantStatus, w.Code, w.Body.String())
	return w
}

func readActivityPage(t *testing.T, w *httptest.ResponseRecorder) controllers.ActivityPage {
	t.Helper()
	var page controllers.ActivityPage
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	return page
}

func changeAtPath(t *testing.T, row dto.ActivitySummaryDTO, path string) activity.Change {
	t.Helper()
	for _, c := range row.Changes {
		if c.Path == path {
			return c
		}
	}
	t.Fatalf("no change at %q in %+v", path, row.Changes)
	return activity.Change{}
}

func TestActivity_PatchRecordsFieldLevelDetail(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	w := doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat Jahan", "ADMIN",
		http.MethodPost, "/cost-sheets", map[string]any{
			"buyerId": acmeBuyerID(t), "style": "Style-1", "season": "SS25", "qty": 100,
		}), http.StatusCreated)
	var created map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat Jahan", "ADMIN",
		http.MethodPatch, "/cost-sheets/1", map[string]any{
			"season": "AW25", "qty": 150,
		}), http.StatusOK)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat Jahan", "ADMIN", http.MethodGet, "/activities/costsheet/1", nil),
		http.StatusOK))

	require.Equal(t, int64(2), page.TotalCount, "the create and the patch are both recorded")

	// Newest first: the patch.
	patch := page.Items[0]
	require.Equal(t, activity.ActionPatch, patch.Action)
	require.Equal(t, "costsheet", patch.EntityType)
	require.Equal(t, uint(1), patch.EntityID)
	require.Equal(t, uint(7), patch.ActorUserID)
	require.Equal(t, "Esrat Jahan", patch.ActorName)
	require.Equal(t, "ADMIN", patch.ActorRole)
	require.Equal(t, "success", patch.Status)
	var patchRow models.Activity
	require.NoError(t, config.DB.First(&patchRow, patch.ID).Error)
	require.Equal(t, "Esrat Jahan", patchRow.CreatedByName, "audit rows are stamped too")
	require.Equal(t, "ADMIN", patchRow.UpdatedByRole)
	require.Equal(t, 2, patch.RecordVersion, "the version this write produced")

	season := changeAtPath(t, patch, "season")
	require.Equal(t, activity.ActionUpdated, season.Action)
	require.Equal(t, "SS25", season.OldValue)
	require.Equal(t, "AW25", season.NewValue)

	qty := changeAtPath(t, patch, "qty")
	require.EqualValues(t, 100, qty.OldValue, "the real old value, not the overlaid one")
	require.EqualValues(t, 150, qty.NewValue)

	require.ElementsMatch(t, []string{"season", "qty"}, patch.ChangedFields)
	require.Equal(t, 2, patch.ChangeCount)
	require.Zero(t, patch.Overflow)
	require.Contains(t, patch.Message, "Esrat Jahan")
	require.Contains(t, patch.Message, "Season")

	// And the create, which records the sheet's opening values.
	create := page.Items[1]
	require.Equal(t, activity.ActionCreate, create.Action)
	require.Equal(t, "SS25", changeAtPath(t, create, "season").NewValue)
	require.Equal(t, activity.ActionAdded, changeAtPath(t, create, "season").Action)
	require.Contains(t, create.Message, "created")
	// The label is read off the record itself — a cost sheet's order no.,
	// which AfterCreateCostSheet derives as G<yy>-<id>.
	require.Regexp(t, `^G\d\d-1$`, create.EntityLabel)
}

func TestActivity_UnchangedPatchIsNotLogged(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S", "season": "SS25"}),
		http.StatusCreated)
	// Same value as stored: nothing a reader would care about changed.
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPatch, "/cost-sheets/1", map[string]any{"season": "SS25"}), http.StatusOK)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/activities/costsheet/1", nil),
		http.StatusOK))

	require.Equal(t, int64(1), page.TotalCount, "a no-op write must not add a feed row")
	require.Equal(t, activity.ActionCreate, page.Items[0].Action)
}

func TestActivity_DeleteRecordsWhatWasDeleted(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "Style-9"}),
		http.StatusCreated)
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodDelete, "/cost-sheets/1", nil), http.StatusNoContent)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/activities?action=delete", nil),
		http.StatusOK))

	require.Equal(t, int64(1), page.TotalCount)
	deleted := page.Items[0]
	require.Equal(t, activity.ActionRemoved, changeAtPath(t, deleted, "style").Action)
	require.Equal(t, "Style-9", changeAtPath(t, deleted, "style").OldValue,
		"the row's contents are captured while it still exists")
}

// The generic service's hook: a model wired only through registry.go is
// audited with no controller code of its own.
func TestActivity_GenericModelIsAudited(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	require.NoError(t, config.DB.Create(&models.CostSheet{Order: models.Order{Buyer: "Acme", Style: "S"}}).Error)

	w := doActivityRequest(t, router, activityRequest(issuer, 7, "Riyad", "ADMIN",
		http.MethodPost, "/items", map[string]any{
			"costSheetId": 1, "category": "fabric", "itemName": "Cotton Twill", "price": 10,
		}), http.StatusCreated)
	var createdItem models.Item
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &createdItem))
	doActivityRequest(t, router, activityRequest(issuer, 7, "Riyad", "ADMIN",
		http.MethodPatch, "/items/1", map[string]any{"price": 12.5}), http.StatusOK)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Riyad", "ADMIN", http.MethodGet, "/activities/item/1", nil),
		http.StatusOK))

	require.Equal(t, int64(2), page.TotalCount)
	price := changeAtPath(t, page.Items[0], "price")
	require.EqualValues(t, 10, price.OldValue)
	require.EqualValues(t, 12.5, price.NewValue)
	// An item identifies itself by its USN (the id the app shows for a
	// line), which Item.BeforeCreate derives — see activity.labelKeys.
	require.NotEmpty(t, page.Items[0].EntityLabel)
	require.Equal(t, createdItem.Usn, page.Items[0].EntityLabel)
}

func TestActivity_ReadIsScopedToTheCaller(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	// User 7 (no activity:read) creates a sheet they own.
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "Merchandiser",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S"}),
		http.StatusCreated)

	// A different unprivileged user sees nothing: not their write, not their
	// record, not their group's.
	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 42, "Other", "Merchandiser", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(0), page.TotalCount)

	// The actor sees their own.
	page = readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "Merchandiser", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)

	// activity:read (seeded for the full-access roles) sees everything.
	page = readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 99, "Auditor", "Audit", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)
}

func TestActivity_UserTrailNeedsPermissionForOthers(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "Merchandiser",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S"}),
		http.StatusCreated)

	// Your own trail is always readable.
	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "Merchandiser", http.MethodGet, "/users/7/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)

	// Someone else's is not, without activity:read.
	doActivityRequest(t, router, activityRequest(issuer, 42, "Other", "Merchandiser",
		http.MethodGet, "/users/7/activities", nil), http.StatusForbidden)

	// With it, it is.
	page = readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 99, "Auditor", "Audit", http.MethodGet, "/users/7/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)
}

func TestActivity_FiltersAndStats(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S", "season": "SS25"}),
		http.StatusCreated)
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPatch, "/cost-sheets/1", map[string]any{"season": "AW25"}), http.StatusOK)

	// ?field= narrows to writes that touched one field.
	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/activities?field=season", nil),
		http.StatusOK))
	require.Equal(t, int64(2), page.TotalCount)

	page = readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/activities?field=nosuchfield", nil),
		http.StatusOK))
	require.Equal(t, int64(0), page.TotalCount)

	// A malformed filter is a 400, not a silently ignored param.
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/activities?entityId=abc", nil), http.StatusBadRequest)
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/activities?from=yesterday", nil), http.StatusBadRequest)

	// The cost sheet's own screen endpoint.
	page = readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/cost-sheets/1/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(2), page.TotalCount)

	w := doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/activities/stats", nil), http.StatusOK)
	var stats controllers.ActivityStats
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &stats))
	require.Equal(t, int64(2), stats.TotalActivities)
	require.Equal(t, int64(1), stats.ByAction[activity.ActionCreate])
	require.Equal(t, int64(1), stats.ByAction[activity.ActionPatch])
	require.Equal(t, int64(2), stats.ByEntityType["costsheet"])
	require.Equal(t, int64(2), stats.ByStatus["success"])
}

func TestActivity_Pagination(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S", "season": "A"}),
		http.StatusCreated)
	for _, label := range []string{"B", "C"} {
		doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
			http.MethodPatch, "/cost-sheets/1", map[string]any{"season": label}), http.StatusOK)
	}

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/activities?page=1&pageSize=2", nil),
		http.StatusOK))
	require.Equal(t, int64(3), page.TotalCount)
	require.Len(t, page.Items, 2)
	require.Equal(t, 2, page.PageSize)

	page = readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodGet, "/activities?page=2&pageSize=2", nil),
		http.StatusOK))
	require.Len(t, page.Items, 1)
}

// There is no write route for the log itself — a client that could forge or
// erase a row would make the whole thing worthless.
func TestActivity_HasNoWriteRoutes(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	for _, method := range []string{http.MethodPost, http.MethodPut, http.MethodPatch, http.MethodDelete} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, activityRequest(issuer, 7, "Esrat", "ADMIN", method, "/activities", map[string]any{
			"entityType": "costsheet", "entityId": 1, "action": "create",
		}))
		require.Equal(t, http.StatusNotFound, w.Code, method+" /activities must not exist")
	}
}

func TestActivity_RequiresAuthentication(t *testing.T) {
	router, _ := setupActivityRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/activities", nil))
	require.Equal(t, http.StatusUnauthorized, w.Code)
}

func decodeActivity(t *testing.T, w *httptest.ResponseRecorder) dto.ActivitySummaryDTO {
	t.Helper()
	var row dto.ActivitySummaryDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &row))
	return row
}

// A comment and its replies are rows in the record's own timeline: one
// thread, two levels deep — a reply to a reply nests under it, and a reply
// to that joins the same second level. The reply count on the root covers
// both levels, and the replies are embedded on request.
func TestActivity_CommentsAndReplies(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	orderBookID := uint(55)
	require.NoError(t, config.DB.Create(&models.CostSheet{
		Order: models.Order{Buyer: "Acme", Style: "S"}, OrderBookID: &orderBookID,
	}).Error)

	comment := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/activities/costsheet/1/comments", map[string]any{"message": "  Please check the FOB  "}),
		http.StatusCreated))
	require.Equal(t, activity.ActionComment, comment.Action)
	require.Equal(t, "Please check the FOB", comment.Message)
	require.Equal(t, "Esrat", comment.ActorName)
	require.Nil(t, comment.ParentID)
	require.Equal(t, uint(1), comment.CostSheetID)
	require.Equal(t, orderBookID, comment.OrderBookID)

	reply := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 8, "Riyad", "ADMIN",
		http.MethodPost, "/activities/costsheet/1/comments", map[string]any{"message": "Done", "parentId": comment.ID}),
		http.StatusCreated))
	require.Equal(t, comment.ID, *reply.ParentID)

	// Stored with the same created-by/updated-by stamp as any other table.
	var stored models.Activity
	require.NoError(t, config.DB.First(&stored, reply.ID).Error)
	require.Equal(t, "Riyad", stored.CreatedByName)
	require.Equal(t, "ADMIN", stored.CreatedByRole)
	require.Equal(t, "Riyad", stored.UpdatedByName)
	require.Equal(t, "ADMIN", stored.UpdatedByRole)

	nested := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/activities/costsheet/1/comments", map[string]any{"message": "Thanks", "parentId": reply.ID}),
		http.StatusCreated))
	require.Equal(t, reply.ID, *nested.ParentID, "a reply to a reply nests under it")

	// A reply to a second-level reply stays on the second level.
	deeper := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 8, "Riyad", "ADMIN",
		http.MethodPost, "/activities/costsheet/1/comments", map[string]any{"message": "Welcome", "parentId": nested.ID}),
		http.StatusCreated))
	require.Equal(t, reply.ID, *deeper.ParentID, "threads stop at two levels")

	second := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 8, "Riyad", "ADMIN",
		http.MethodPost, "/activities/costsheet/1/comments", map[string]any{"message": "Also fixed CM", "parentId": comment.ID}),
		http.StatusCreated))

	page := readActivityPage(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/cost-sheets/1/activities?topLevel=true&withReplies=true", nil), http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)
	root := page.Items[0]
	require.Equal(t, comment.ID, root.ID)
	require.Nil(t, root.ThreadID)
	require.Equal(t, 4, root.ReplyCount, "both levels")
	require.Len(t, root.Replies, 2)
	require.Equal(t, "Done", root.Replies[0].Message, "replies come oldest first")
	require.Equal(t, "Also fixed CM", root.Replies[1].Message)
	require.Equal(t, comment.ID, *root.Replies[0].ThreadID)
	require.Equal(t, 2, root.Replies[0].ReplyCount)
	require.Len(t, root.Replies[0].Replies, 2)
	require.Equal(t, "Thanks", root.Replies[0].Replies[0].Message)
	require.Equal(t, "Welcome", root.Replies[0].Replies[1].Message)
	require.Equal(t, comment.ID, *root.Replies[0].Replies[1].ThreadID)
	require.Empty(t, root.Replies[1].Replies)

	// One thread by its root's id — what the dashboard's Reply loads.
	page = readActivityPage(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/activities?withReplies=true&id="+strconv.FormatUint(uint64(comment.ID), 10), nil), http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)
	require.Len(t, page.Items[0].Replies, 2)
	require.Len(t, page.Items[0].Replies[0].Replies, 2)

	// Without withReplies the count is there, the thread isn't.
	page = readActivityPage(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/activities?topLevel=true", nil), http.StatusOK))
	require.Equal(t, 4, page.Items[0].ReplyCount)
	require.Empty(t, page.Items[0].Replies)

	// A feed of single rows (the dashboard's) says which thread each reply
	// belongs to, so its Reply can open that thread.
	byID := map[uint]dto.ActivitySummaryDTO{}
	page = readActivityPage(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/activities", nil), http.StatusOK))
	for _, it := range page.Items {
		byID[it.ID] = it
	}
	require.Equal(t, comment.ID, *byID[reply.ID].ThreadID)
	require.Equal(t, 2, byID[reply.ID].ReplyCount)
	require.Equal(t, comment.ID, *byID[nested.ID].ThreadID)
	require.Equal(t, comment.ID, *byID[second.ID].ThreadID)
}

func TestActivity_CommentValidation(t *testing.T) {
	router, issuer := setupActivityRouter(t)
	require.NoError(t, config.DB.Create(&models.CostSheet{Order: models.Order{Buyer: "Acme", Style: "S"}}).Error)
	require.NoError(t, config.DB.Create(&models.CostSheet{Order: models.Order{Buyer: "Acme", Style: "T"}}).Error)

	post := func(path string, body map[string]any, want int) *httptest.ResponseRecorder {
		return doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN", http.MethodPost, path, body), want)
	}
	post("/activities/costsheet/1/comments", map[string]any{"message": "   "}, http.StatusBadRequest)
	post("/activities/orderbook/1/comments", map[string]any{"message": "hi"}, http.StatusBadRequest)
	post("/activities/costsheet/999/comments", map[string]any{"message": "hi"}, http.StatusNotFound)

	other := decodeActivity(t, post("/activities/costsheet/2/comments", map[string]any{"message": "hi"}, http.StatusCreated))
	post("/activities/costsheet/1/comments", map[string]any{"message": "hi", "parentId": other.ID}, http.StatusBadRequest)
}

// An item line's timeline: its own rows and comments, plus the cost sheet
// saves that touched it — narrowed to its own changes — but not saves that
// only touched another line.
func TestActivity_ItemTimeline(t *testing.T) {
	router, issuer := setupActivityRouter(t)
	require.NoError(t, config.DB.Create(&models.CostSheet{Order: models.Order{Buyer: "Acme", Style: "S"}}).Error)
	require.NoError(t, config.DB.Create(&models.Item{CostSheetID: 1, Category: "fabric", ItemName: "Twill"}).Error)
	var item models.Item
	require.NoError(t, config.DB.First(&item, 1).Error)

	saveRow := func(changes []activity.Change) {
		require.NoError(t, config.DB.Create(&models.Activity{
			EntityType: "costsheet", EntityID: 1, Action: activity.ActionUpdate, Status: "success",
			Changes: activity.EncodeChanges(changes), ActorUserID: 7,
		}).Error)
	}
	saveRow([]activity.Change{
		{Path: "costSheet.items[id=1].price", Field: "price", Action: activity.ActionUpdated, OldValue: 1, NewValue: 2},
		{Path: "costSheet.items[id=12].price", Field: "price", Action: activity.ActionUpdated, OldValue: 1, NewValue: 2},
	})
	saveRow([]activity.Change{
		{Path: "costSheet.items[id=12].price", Field: "price", Action: activity.ActionUpdated, OldValue: 1, NewValue: 2},
	})

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/activities/item/1/comments", map[string]any{"message": "Wrong GSM"}), http.StatusCreated)

	page := readActivityPage(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/items/1/activities", nil), http.StatusOK))
	require.Equal(t, int64(2), page.TotalCount, "the comment and the one save that touched item 1")

	require.Equal(t, activity.ActionComment, page.Items[0].Action)
	require.Equal(t, item.Usn, page.Items[0].ItemUsn)
	require.Equal(t, item.Usn, page.Items[0].EntityLabel)

	save := page.Items[1]
	require.Equal(t, "costsheet", save.EntityType)
	require.Len(t, save.Changes, 1, "only this line's changes")
	require.Equal(t, "costSheet.items[id=1].price", save.Changes[0].Path)
}

// A comment carries the subject the screen that posted it asked for —
// the USN Pool's Status popup sends the item field its query is about —
// and it comes back on every read of the row.
func TestActivity_CommentTitle(t *testing.T) {
	router, issuer := setupActivityRouter(t)
	require.NoError(t, config.DB.Create(&models.CostSheet{Order: models.Order{Buyer: "Acme", Style: "S"}}).Error)
	require.NoError(t, config.DB.Create(&models.Item{CostSheetID: 1, Category: "fabric", ItemName: "Twill"}).Error)

	posted := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/activities/item/1/comments",
		map[string]any{"message": "Which dye house?", "title": "  Dye Type  "}), http.StatusCreated))
	require.Equal(t, "Dye Type", posted.CommentTitle, "trimmed")

	// A comment posted without one has none, and the field is omitted.
	plain := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/activities/item/1/comments", map[string]any{"message": "Chasing PI"}),
		http.StatusCreated))
	require.Empty(t, plain.CommentTitle)

	// Over-long titles are rejected rather than truncated by the column.
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodPost, "/activities/item/1/comments",
		map[string]any{"message": "x", "title": strings.Repeat("t", 201)}), http.StatusBadRequest)

	page := readActivityPage(t, doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "ADMIN",
		http.MethodGet, "/items/1/activities?topLevel=true", nil), http.StatusOK))
	require.Equal(t, int64(2), page.TotalCount)
	titles := []string{page.Items[0].CommentTitle, page.Items[1].CommentTitle}
	require.ElementsMatch(t, []string{"", "Dye Type"}, titles)
}

// The merchandiser's dashboard: a query raised by sourcing on a cost
// sheet they own reaches their Recent Activity feed (GET /activities),
// carrying the field it asks about, without them holding activity:read.
// The feed is stamped with the *sheet's* owner, which is what makes it
// their notification.
func TestActivity_QueryOnOwnSheetReachesTheOwnersFeed(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	// The merchandiser creates the cost sheet, so they own it.
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "Merchandiser",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S"}),
		http.StatusCreated)
	require.NoError(t, config.DB.Create(&models.Item{CostSheetID: 1, Category: "fabric", ItemName: "Twill"}).Error)

	// Sourcing asks a query about one of its lines, from the USN Pool.
	doActivityRequest(t, router, activityRequest(issuer, 20, "Sadia", "Source",
		http.MethodPost, "/activities/item/1/comments",
		map[string]any{"message": "Which dye house?", "title": "Dye Type"}), http.StatusCreated)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 7, "Esrat", "Merchandiser", http.MethodGet, "/activities", nil),
		http.StatusOK))

	var query *dto.ActivitySummaryDTO
	for i := range page.Items {
		if page.Items[i].Action == activity.ActionComment {
			query = &page.Items[i]
			break
		}
	}
	require.NotNil(t, query, "the query is in the owner's feed")
	require.Equal(t, "Dye Type", query.CommentTitle, "the dashboard row names the field")
	require.Equal(t, "Sadia", query.ActorName)
	require.Equal(t, uint(1), query.CostSheetID, "so the row can open the sheet")

	// Someone with no claim on the sheet is not notified.
	other := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 42, "Other", "Merchandiser", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(0), other.TotalCount)
}

// The merchandiser's dashboard again, for a sheet they did not create: a
// cost sheet that reached them by being shared is on their list, so the
// queries raised on it are in their Recent Activity too (scopeActivities
// → visibleCostSheets). Without that, only the sheet's creator is ever
// notified, which is not who the question is for.
func TestActivity_QueryOnASharedSheetReachesTheFeed(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	const sourceUser, merchUser = uint(20), uint(7)
	require.NoError(t, config.DB.Create(&models.CostSheet{
		Order: models.Order{Buyer: "Acme", Style: "S"}, BaseModel: models.BaseModel{OUId: sourceUser},
	}).Error)
	require.NoError(t, config.DB.Create(&models.Item{CostSheetID: 1, Category: "fabric", ItemName: "Twill"}).Error)
	require.NoError(t, config.DB.Create(&models.User{
		BaseModel: models.BaseModel{ID: merchUser},
		Name:      "Esrat", Email: "esrat@example.com", Role: "Merchandiser",
	}).Error)
	// The scope that decides which cost sheets are on someone's list only
	// applies to a user enrolled in a group, as every real one is.
	ctx := context.Background()
	auth := rbac.NewAuthorizer(config.DB, rbac.Cache)
	group := &rbac.Group{Name: "M1", Kind: rbac.GroupKindMerchant}
	require.NoError(t, rbac.NewGroupService(config.DB, auth).Create(ctx, 1, group))
	_, err := rbac.NewMembershipService(config.DB, auth).
		Add(ctx, 1, merchUser, group.ID, "Merchandiser")
	require.NoError(t, err)

	doActivityRequest(t, router, activityRequest(issuer, sourceUser, "Sadia", "Source",
		http.MethodPost, "/activities/item/1/comments",
		map[string]any{"message": "Which dye house?", "title": "Dye Type"}), http.StatusCreated)

	feed := func() controllers.ActivityPage {
		return readActivityPage(t, doActivityRequest(t, router,
			activityRequest(issuer, merchUser, "Esrat", "Merchandiser", http.MethodGet, "/activities", nil),
			http.StatusOK))
	}

	// Nothing links them to the sheet yet.
	require.Equal(t, int64(0), feed().TotalCount)

	grants := rbac.NewGrantService(config.DB, rbac.Cache)
	_, err = grants.Share(ctx, sourceUser, rbac.ShareInput{
		ResourceType: rbac.ResourceCostSheet, ResourceID: 1,
		GranteeType: rbac.GranteeUser, GranteeID: merchUser, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)

	page := feed()
	require.Equal(t, int64(1), page.TotalCount, "the sheet is theirs to see, so its query is on their dashboard")
	require.Equal(t, "Dye Type", page.Items[0].CommentTitle)
	require.Equal(t, "Sadia", page.Items[0].ActorName)

	// A comment on the cost sheet itself reaches them the same way.
	doActivityRequest(t, router, activityRequest(issuer, sourceUser, "Sadia", "Source",
		http.MethodPost, "/activities/costsheet/1/comments",
		map[string]any{"message": "Budget looks thin"}), http.StatusCreated)
	require.Equal(t, int64(2), feed().TotalCount)

	// Someone the sheet was never shared with still sees nothing.
	none := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 42, "Other", "Merchandiser", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(0), none.TotalCount)
}

// The tier that actually attaches a merchandiser to someone else's cost
// sheet in a deployment that doesn't use RBAC groups: a resource
// assignment. No group membership, no share — just "this sheet is yours
// to work on" — and the queries raised on it are on their dashboard.
func TestActivity_QueryOnAnAssignedSheetReachesTheFeed(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	const adminUser, merchUser = uint(1), uint(7)
	require.NoError(t, config.DB.Create(&models.CostSheet{
		Order: models.Order{Buyer: "Acme", Style: "S"}, BaseModel: models.BaseModel{OUId: adminUser},
	}).Error)
	require.NoError(t, config.DB.Create(&models.Item{CostSheetID: 1, Category: "fabric", ItemName: "Twill"}).Error)

	doActivityRequest(t, router, activityRequest(issuer, adminUser, "Dev Admin", "ADMIN",
		http.MethodPost, "/activities/item/1/comments",
		map[string]any{"message": "Where is the quantity?", "title": "Quantity"}), http.StatusCreated)

	feed := func() controllers.ActivityPage {
		return readActivityPage(t, doActivityRequest(t, router,
			activityRequest(issuer, merchUser, "pankaj", "Merchandiser", http.MethodGet, "/activities", nil),
			http.StatusOK))
	}
	require.Equal(t, int64(0), feed().TotalCount, "nothing links them to the sheet yet")

	// Assigned to the sheet in a role that can view it.
	require.NoError(t, config.DB.Create(&rbac.Assignment{
		ResourceType:   rbac.ResourceCostSheet,
		ResourceID:     1,
		AssigneeUserID: merchUser,
		Role:           "Merchandiser",
	}).Error)

	page := feed()
	require.Equal(t, int64(1), page.TotalCount, "the query is on the assignee's dashboard")
	require.Equal(t, "Quantity", page.Items[0].CommentTitle)
	require.Equal(t, "Dev Admin", page.Items[0].ActorName)

	// An assignment in a role with no view permission confers nothing.
	require.NoError(t, config.DB.Create(&rbac.Assignment{
		ResourceType:   rbac.ResourceCostSheet,
		ResourceID:     1,
		AssigneeUserID: 42,
		Role:           "",
	}).Error)
	none := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 42, "Other", "Merchandiser", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(0), none.TotalCount)
}

// A record's own timeline is readable by whoever may open the record, not
// only by the people its rows are stamped for — so a merchandiser reads
// and answers a sourcing user's query on a cost sheet shared with them,
// which the row-ownership rule alone would hide (activityRecordQuery).
func TestActivity_RecordTimelineFollowsRecordAccess(t *testing.T) {
	router, issuer := setupActivityRouter(t)

	// A cost sheet owned by the sourcing user, with one line.
	const sourceUser, merchUser = uint(20), uint(7)
	require.NoError(t, config.DB.Create(&models.CostSheet{
		Order: models.Order{Buyer: "Acme", Style: "S"}, BaseModel: models.BaseModel{OUId: sourceUser},
	}).Error)
	require.NoError(t, config.DB.Create(&models.Item{CostSheetID: 1, Category: "fabric", ItemName: "Twill"}).Error)

	// Sourcing asks a query about the line, from the USN Pool popup.
	query := decodeActivity(t, doActivityRequest(t, router, activityRequest(issuer, sourceUser, "Sadia", "Source",
		http.MethodPost, "/activities/item/1/comments",
		map[string]any{"message": "Which dye house?", "title": "Dye Type"}), http.StatusCreated))

	read := func(user uint) controllers.ActivityPage {
		return readActivityPage(t, doActivityRequest(t, router,
			activityRequest(issuer, user, "Esrat", "Merchandiser",
				http.MethodGet, "/items/1/activities?topLevel=true&withReplies=true", nil),
			http.StatusOK))
	}

	// Not shared yet: the merchandiser neither owns the sheet nor wrote
	// the row, so the row rule still applies and hides it.
	require.Equal(t, int64(0), read(merchUser).TotalCount)

	// Shared with them as a Viewer, as the cost sheet screen shares it.
	require.NoError(t, config.DB.Create(&models.User{
		BaseModel: models.BaseModel{ID: merchUser},
		Name:      "Esrat", Email: "esrat@example.com", Role: "Merchandiser",
	}).Error)
	grants := rbac.NewGrantService(config.DB, rbac.Cache)
	_, err := grants.Share(context.Background(), sourceUser, rbac.ShareInput{
		ResourceType: rbac.ResourceCostSheet, ResourceID: 1,
		GranteeType: rbac.GranteeUser, GranteeID: merchUser, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)

	page := read(merchUser)
	require.Equal(t, int64(1), page.TotalCount, "the query is readable to whoever can open the sheet")
	require.Equal(t, "Dye Type", page.Items[0].CommentTitle)

	// And they can answer it — the reply is what the popup shows in its
	// Merchandiser Answer Area.
	answer := decodeActivity(t, doActivityRequest(t, router,
		activityRequest(issuer, merchUser, "Esrat", "Merchandiser",
			http.MethodPost, "/activities/item/1/comments",
			map[string]any{"message": "Reactive, at Mill X.", "parentId": query.ID}),
		http.StatusCreated))
	require.Equal(t, query.ID, *answer.ParentID)

	page = read(merchUser)
	require.Len(t, page.Items[0].Replies, 1)
	require.Equal(t, "Reactive, at Mill X.", page.Items[0].Replies[0].Message)

	// The sourcing user who asked sees the answer on the same thread.
	asked := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, sourceUser, "Sadia", "Source",
			http.MethodGet, "/items/1/activities?topLevel=true&withReplies=true", nil),
		http.StatusOK))
	require.Len(t, asked.Items[0].Replies, 1)
	require.Equal(t, "Esrat", asked.Items[0].Replies[0].ActorName)

	// An unrelated user with no access to the sheet still sees nothing.
	require.Equal(t, int64(0), read(99).TotalCount)
}

func TestActivity_MaterialMasterEditRecordsChanges(t *testing.T) {
	router, issuer := setupActivityRouter(t)
	require.NoError(t, config.DB.AutoMigrate(&models.MaterialMasterList{}))
	router.PUT("/sap/material-master-list/:id", authz.AuthMiddleware(issuer), controllers.UpdateSapMaterialMasterList)
	row := models.MaterialMasterList{MaterialCode: "MM-001", Section: "trim", Category: "Button", Type: "Metal"}
	row.OUId, row.OUGid = 17, 3
	require.NoError(t, config.DB.Create(&row).Error)
	path := "/sap/material-master-list/" + strconv.Itoa(int(row.ID))
	body := map[string]any{"materialCode": "MM-001", "section": "trim", "category": "Label", "type": ""}
	doActivityRequest(t, router, activityRequest(issuer, 7, "SAP Editor", "ADMIN", http.MethodPut, path, body), http.StatusOK)

	resource := dbmodel.ResourceName[models.MaterialMasterList]()
	var logs []models.Activity
	require.NoError(t, config.DB.Where("entity_type = ? AND entity_id = ?", resource, row.ID).Find(&logs).Error)
	require.Len(t, logs, 1)
	require.Equal(t, activity.ActionUpdate, logs[0].Action)
	require.Equal(t, uint(7), logs[0].ActorUserID)
	require.Equal(t, "SAP Editor", logs[0].ActorName)
	require.Equal(t, "MM-001", logs[0].EntityLabel)
	require.Equal(t, uint(17), logs[0].OUId)
	require.Equal(t, uint(3), logs[0].OUGid)

	w := doActivityRequest(t, router, activityRequest(issuer, 7, "SAP Editor", "ADMIN", http.MethodGet,
		"/activities/"+resource+"/"+strconv.Itoa(int(row.ID)), nil), http.StatusOK)
	page := readActivityPage(t, w)
	require.Len(t, page.Items, 1)
	category := changeAtPath(t, page.Items[0], "category")
	require.Equal(t, "Button", category.OldValue)
	require.Equal(t, "Label", category.NewValue)
	clearedType := changeAtPath(t, page.Items[0], "type")
	require.Equal(t, "Metal", clearedType.OldValue)
	require.Equal(t, "", clearedType.NewValue)

	// No-op and invalid submissions must not produce successful edit logs.
	doActivityRequest(t, router, activityRequest(issuer, 7, "SAP Editor", "ADMIN", http.MethodPut, path, body), http.StatusOK)
	doActivityRequest(t, router, activityRequest(issuer, 7, "SAP Editor", "ADMIN", http.MethodPut, path, map[string]any{}), http.StatusBadRequest)
	var count int64
	require.NoError(t, config.DB.Model(&models.Activity{}).Where("entity_type = ? AND entity_id = ?", resource, row.ID).Count(&count).Error)
	require.Equal(t, int64(1), count)
}

func TestActivity_MaterialMasterDeleteRecordsDeletedValues(t *testing.T) {
	router, issuer := setupActivityRouter(t)
	require.NoError(t, config.DB.AutoMigrate(&models.MaterialMasterList{}))
	router.DELETE("/sap/material-master-list/:id", authz.AuthMiddleware(issuer), controllers.DeleteSapMaterialMasterList)
	row := models.MaterialMasterList{MaterialCode: "MM-DELETE", Section: "trim", Category: "Button", Type: "Metal"}
	row.OUId, row.OUGid = 17, 3
	require.NoError(t, config.DB.Create(&row).Error)
	path := "/sap/material-master-list/" + strconv.Itoa(int(row.ID))
	doActivityRequest(t, router, activityRequest(issuer, 7, "SAP User", "ADMIN", http.MethodDelete, path, nil), http.StatusNoContent)
	var remaining int64
	require.NoError(t, config.DB.Model(&models.MaterialMasterList{}).Where("id = ?", row.ID).Count(&remaining).Error)
	require.Zero(t, remaining)

	resource := dbmodel.ResourceName[models.MaterialMasterList]()
	var logs []models.Activity
	require.NoError(t, config.DB.Where("entity_type = ? AND entity_id = ?", resource, row.ID).Find(&logs).Error)
	require.Len(t, logs, 1)
	require.Equal(t, activity.ActionDelete, logs[0].Action)
	require.Equal(t, uint(7), logs[0].ActorUserID)
	require.Equal(t, "SAP User", logs[0].ActorName)
	require.Equal(t, "MM-DELETE", logs[0].EntityLabel)
	require.Equal(t, uint(17), logs[0].OUId)
	require.Equal(t, uint(3), logs[0].OUGid)

	w := doActivityRequest(t, router, activityRequest(issuer, 7, "SAP User", "ADMIN", http.MethodGet,
		"/activities/"+resource+"/"+strconv.Itoa(int(row.ID)), nil), http.StatusOK)
	page := readActivityPage(t, w)
	require.Len(t, page.Items, 1)
	code := changeAtPath(t, page.Items[0], "materialCode")
	require.Equal(t, activity.ActionRemoved, code.Action)
	require.Equal(t, "MM-DELETE", code.OldValue)
	require.Equal(t, "Button", changeAtPath(t, page.Items[0], "category").OldValue)

	// A repeat delete fails and must not produce another deletion entry.
	doActivityRequest(t, router, activityRequest(issuer, 7, "SAP User", "ADMIN", http.MethodDelete, path, nil), http.StatusNotFound)
	var count int64
	require.NoError(t, config.DB.Model(&models.Activity{}).Where("entity_type = ? AND entity_id = ?", resource, row.ID).Count(&count).Error)
	require.Equal(t, int64(1), count)
}
