package controllers_test

import (
	"time"
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/dto"
	"backend2/firebase"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/sourcing"
	"backend2/models"
)

func verifyPage(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) dbmodel.Page[sourcing.VerifyTask] {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/uns-verifications"+query, nil), http.StatusOK)
	var page dbmodel.Page[sourcing.VerifyTask]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	return page
}

// A nominated USN leaves the pool when its verification request is sent,
// becomes a merchandiser task, and comes back if the request is cancelled.
func TestSourcing_VerifyRequestMovesUsnToMerchandiser(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	silk := seedLine(t, 1, "fabric", "F1-DDDD", "Silk", 12, 1.25, true)
	cotton := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	require.NoError(t, config.DB.Exec(
		`UPDATE items SET source = 'Nominated', develop_supplier = 'Mill X', status = 'pending' WHERE id = ?`,
		silk).Error)

	path := func(id uint) string { return fmt.Sprintf("/uns-pool/%d/verify-request", id) }
	post := func(id uint, want int) {
		t.Helper()
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path(id), nil), want)
	}
	require.Equal(t, int64(2), poolPage(t, router, issuer, "").TotalCount)
	require.Equal(t, int64(0), verifyPage(t, router, issuer, "").TotalCount)

	// A non-nominated line has nothing for the merchandiser to verify.
	post(cotton, http.StatusBadRequest)
	post(silk, http.StatusOK)

	// The items row's own status is now "for verification", and what it
	// was is kept so cancelling can put it back.
	var stored models.Item
	require.NoError(t, config.DB.First(&stored, silk).Error)
	require.Equal(t, models.ItemStatusForVerification, stored.Status)
	require.Equal(t, models.ItemStatusPending, stored.VerifyPrevStatus)
	require.Equal(t, models.ItemVerifyVerified, stored.VerifyStatus)
	require.NotNil(t, stored.VerifyRequestedAt)

	// It stays in the pool, with its flow, and is the merchandiser's task
	// as well.
	pool := poolPage(t, router, issuer, "")
	require.Equal(t, int64(2), pool.TotalCount, "still in the pool")
	waiting := map[string]sourcing.Line{}
	for _, l := range pool.Items {
		waiting[l.Usn] = l
	}
	require.Equal(t, models.ItemVerifyVerified, waiting["F1-DDDD"].VerifyStatus)
	require.True(t, waiting["F1-DDDD"].VerifyRequested, "asked already")
	require.False(t, waiting["F1-DDDD"].Verified, "not answered yet")
	require.False(t, waiting["F1-AAAA"].VerifyRequested)

	tasks := verifyPage(t, router, issuer, "")
	require.Equal(t, int64(1), tasks.TotalCount)
	require.Equal(t, "F1-DDDD", tasks.Items[0].Usn)
	require.Equal(t, "G26-1", tasks.Items[0].CsNumber)
	require.Equal(t, "Mill X", tasks.Items[0].Supplier)
	require.Equal(t, models.ItemVerifyVerified, tasks.Items[0].VerifyStatus)
	require.NotNil(t, tasks.Items[0].RequestedAt)
	require.Equal(t, int64(1), verifyPage(t, router, issuer, "?search=silk").TotalCount)
	require.Equal(t, int64(0), verifyPage(t, router, issuer, "?search=cotton").TotalCount)

	// Sending it twice is reported, not restamped.
	post(silk, http.StatusConflict)

	// The merchandiser answers: the USN is verified. Its status goes back
	// to "pending" and the pool row drops its "Non-Verified" tag.
	sapDo(t, router, authedRequest(issuer, 5, "Merchandiser", http.MethodPost,
		fmt.Sprintf("/uns-verifications/%d/verify", silk), nil), http.StatusOK)
	require.NoError(t, config.DB.First(&stored, silk).Error)
	require.Equal(t, models.ItemStatusPending, stored.Status)
	require.Equal(t, models.ItemVerifyMerchantVerified, stored.VerifyStatus)
	require.NotNil(t, stored.VerifyVerifiedAt)

	require.Equal(t, int64(0), verifyPage(t, router, issuer, "").TotalCount,
		"answered, so off the merchandiser's list")
	back := poolPage(t, router, issuer, "")
	require.Equal(t, int64(2), back.TotalCount, "still in the pool")
	byUsn := map[string]sourcing.Line{}
	for _, l := range back.Items {
		byUsn[l.Usn] = l
	}
	require.True(t, byUsn["F1-DDDD"].Verified, "no longer tagged Non-Verified")
	require.False(t, byUsn["F1-AAAA"].Verified)

	// Answering twice, or answering a line nobody asked about, is refused.
	sapDo(t, router, authedRequest(issuer, 5, "Merchandiser", http.MethodPost,
		fmt.Sprintf("/uns-verifications/%d/verify", silk), nil), http.StatusConflict)
	sapDo(t, router, authedRequest(issuer, 5, "Merchandiser", http.MethodPost,
		fmt.Sprintf("/uns-verifications/%d/verify", cotton), nil), http.StatusConflict)
	// A role without src_verify_usn cannot answer at all. Merchandiser is
	// the only staff role that isn't full-access, so the roles that hold
	// this are Merchandiser plus the full-access ones (ADMIN, Source, CEO
	// …), which hold every non-approval permission anyway.
	sapDo(t, router, authedRequest(issuer, 8, "Nobody", http.MethodPost,
		fmt.Sprintf("/uns-verifications/%d/verify", silk), nil), http.StatusForbidden)
}

// Sending, then cancelling, leaves the USN exactly as it was: in the pool
// and asking for verification again.
func TestSourcing_VerifyRequestCancelled(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	silk := seedLine(t, 1, "fabric", "F1-DDDD", "Silk", 12, 1.25, true)
	require.NoError(t, config.DB.Exec(
		`UPDATE items SET source = 'Nominated', develop_supplier = 'Mill X', status = 'pending' WHERE id = ?`,
		silk).Error)
	path := fmt.Sprintf("/uns-pool/%d/verify-request", silk)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, nil), http.StatusOK)

	var stored models.Item
	del := func(want int) {
		t.Helper()
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path, nil), want)
	}

	// It never left the pool; cancelling restores its old status and its
	// "Verify Request" button.
	require.Equal(t, int64(1), poolPage(t, router, issuer, "").TotalCount)
	del(http.StatusOK)
	require.NoError(t, config.DB.First(&stored, silk).Error)
	require.Equal(t, models.ItemStatusPending, stored.Status)
	require.Equal(t, models.ItemVerifyNone, stored.VerifyStatus)
	pool := poolPage(t, router, issuer, "")
	require.Equal(t, int64(1), pool.TotalCount)
	require.False(t, pool.Items[0].VerifyRequested, "asked again from scratch")
	require.False(t, pool.Items[0].Verified, "cancelled, not verified")
	require.Equal(t, int64(0), verifyPage(t, router, issuer, "").TotalCount)
	del(http.StatusNotFound)
}

// The list names the queried fields still unanswered and counts every query.
func TestSourcing_VerifyTasksNameOpenQueries(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	cotton := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	require.NoError(t, config.DB.Exec(
		`UPDATE items SET verify_status = ?, status = ? WHERE id = ?`,
		models.ItemVerifyVerified, models.ItemStatusUnsQuery, cotton).Error)

	task := verifyPage(t, router, issuer, "").Items[0]
	require.Equal(t, "S", task.Style)
	require.Equal(t, "UNS Query", task.VerificationType)
	require.Zero(t, task.QueryCount)

	comment := func(title string, parentID *uint) uint {
		t.Helper()
		row := models.Activity{
			EntityType: "item", EntityID: cotton, Action: activity.ActionComment,
			Message: "?", CommentTitle: title, ParentID: parentID,
		}
		require.NoError(t, config.DB.Create(&row).Error)
		return row.ID
	}
	gsm := comment("GSM", nil)
	comment("Cuttable Width (Inch)", nil)
	comment("", nil) // a plain comment is not a query
	comment("", &gsm)

	task = verifyPage(t, router, issuer, "").Items[0]
	require.Equal(t, "Cuttable Width (Inch)", task.VerificationType)
	require.Equal(t, 2, task.QueryCount)
}

// Pending Mat. Info lists only lines with an unanswered query, until every
// one of them is answered; a comment's file is kept with it.
func TestSourcing_QueriedOnlyAndCommentAttachment(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	bucket := firebase.StorageBucketName
	firebase.StorageBucketName = "test-bucket"
	t.Cleanup(func() { firebase.StorageBucketName = bucket })

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	cotton := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	silk := seedLine(t, 1, "fabric", "F1-DDDD", "Silk", 12, 1.25, true)
	// Silk waits on a verification with no query.
	require.NoError(t, config.DB.Exec(
		`UPDATE items SET verify_status = ? WHERE id = ?`, models.ItemVerifyVerified, silk).Error)

	comments := fmt.Sprintf("/activities/item/%d/comments", cotton)
	post := func(body map[string]any, want int) dto.ActivitySummaryDTO {
		t.Helper()
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, comments, body), want)
		var row dto.ActivitySummaryDTO
		if want == http.StatusCreated {
			require.NoError(t, json.Unmarshal(w.Body.Bytes(), &row))
		}
		return row
	}
	listed := func() int64 { return verifyPage(t, router, issuer, "?queriedOnly=true").TotalCount }

	require.Zero(t, listed(), "no query yet")
	require.Equal(t, int64(1), verifyPage(t, router, issuer, "").TotalCount, "the dashboard list is unchanged")

	gsm := post(map[string]any{"message": "?", "title": "GSM"}, http.StatusCreated)
	dye := post(map[string]any{"message": "?", "title": "Dye Type"}, http.StatusCreated)
	require.Equal(t, int64(1), listed())
	require.Equal(t, "F1-AAAA", verifyPage(t, router, issuer, "?queriedOnly=true").Items[0].Usn)

	post(map[string]any{"message": "180", "parentId": gsm.ID}, http.StatusCreated)
	require.Equal(t, int64(1), listed(), "one query is still open")

	post(map[string]any{"parentId": dye.ID, "attachmentUrl": "https://example.com/a.pdf"}, http.StatusBadRequest)
	url := "https://firebasestorage.googleapis.com/v0/b/test-bucket/o/a.pdf?alt=media"
	reply := post(map[string]any{"parentId": dye.ID, "attachmentUrl": url, "attachmentName": "a.pdf"}, http.StatusCreated)
	require.Equal(t, url, reply.AttachmentURL)
	require.Equal(t, "a.pdf", reply.AttachmentName)
	require.Equal(t, "a.pdf", reply.Message, "the name stands in for an empty message")
	require.Zero(t, listed(), "all answered")
}

// Pending Mat. Info also lists a line CAD queried from Fabric Review, named
// by the query's title, until the merchandiser answers it.
func TestSourcing_QueriedOnlyIncludesCadQueries(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	cotton := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedLine(t, 1, "fabric", "F1-DDDD", "Silk", 12, 1.25, true)
	listed := func() dbmodel.Page[sourcing.VerifyTask] {
		return verifyPage(t, router, issuer, "?queriedOnly=true")
	}
	require.Zero(t, listed().TotalCount)

	q := models.ItemQuery{
		ItemID: cotton, CostSheetID: 1, Title: "Count Weft", Description: "?",
		AskedByID: 5, AskedByName: "Nasrin", AskedAt: time.Now(),
	}
	require.NoError(t, config.DB.Create(&q).Error)

	page := listed()
	require.EqualValues(t, 1, page.TotalCount)
	require.Equal(t, "F1-AAAA", page.Items[0].Usn)
	require.Equal(t, "Count Weft", page.Items[0].VerificationType)
	require.Equal(t, 1, page.Items[0].QueryCount)

	now := time.Now()
	require.NoError(t, config.DB.Model(&q).Updates(map[string]any{"answer": "10", "answered_at": now}).Error)
	require.Zero(t, listed().TotalCount, "answered, so no longer pending")
}
