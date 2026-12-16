package controllers

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/sse"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

type messageTestEnv struct {
	router *gin.Engine
	issuer *authn.TokenIssuer
	sheet  models.CostSheet
	owner  models.User
	other  models.User
}

func setupMessageTest(t *testing.T) *messageTestEnv {
	t.Helper()
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, append(rbac.AccessModels(),
		&models.User{}, &models.CostSheet{}, &models.CostSheetMessage{}, &models.Activity{})...)
	config.DB = db
	require.NoError(t, rbac.Seed(context.Background(), db))
	require.NoError(t, rbac.InitCache(context.Background(), db))

	e := &messageTestEnv{issuer: authn.NewTokenIssuer("message-test-secret", time.Hour)}
	e.owner = models.User{Name: "Pankaj Roy", Email: "pankaj@example.test", Role: "Merchandiser"}
	e.other = models.User{Name: "Other User", Email: "other@example.test", Role: "Merchandiser"}
	require.NoError(t, db.Create(&e.owner).Error)
	require.NoError(t, db.Create(&e.other).Error)
	e.sheet = models.CostSheet{Order: models.Order{OrderNo: "CS-1042", Buyer: "Acme", Style: "S-1"}}
	e.sheet.OUId = e.owner.ID
	require.NoError(t, db.Create(&e.sheet).Error)

	InitSSE(sse.NewHub())
	e.router = gin.New()
	protected := e.router.Group("")
	protected.Use(authz.AuthMiddleware(e.issuer))
	protected.GET("/cost-sheets/:id/messages", GetCostSheetMessages)
	protected.POST("/cost-sheets/:id/messages", PostCostSheetMessage)
	return e
}

func (e *messageTestEnv) request(user models.User, method, path string, body any) *httptest.ResponseRecorder {
	var data []byte
	if body != nil {
		data, _ = json.Marshal(body)
	}
	req := httptest.NewRequest(method, path, bytes.NewReader(data))
	req.Header.Set("Content-Type", "application/json")
	token, _ := e.issuer.IssueAccessToken(authn.IssueClaims{UserID: user.ID, Name: user.Name, Role: user.Role})
	req.Header.Set("Authorization", "Bearer "+token)
	w := httptest.NewRecorder()
	e.router.ServeHTTP(w, req)
	return w
}

func TestCostSheetMessages_AccessPaginationActivityAndSSE(t *testing.T) {
	e := setupMessageTest(t)
	topic := sse.TopicCostSheet(e.sheet.ID)
	ch, unsubscribe := Hub().Subscribe([]string{topic})
	defer unsubscribe()

	for i := 1; i <= 3; i++ {
		w := e.request(e.owner, http.MethodPost, fmt.Sprintf("/cost-sheets/%d/messages", e.sheet.ID), map[string]any{"message": fmt.Sprintf(" message %d ", i)})
		require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
		var out costSheetMessageDTO
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		require.Equal(t, fmt.Sprintf("message %d", i), out.Message)

		select {
		case event := <-ch:
			require.Equal(t, "cost_sheet.message_created", event.Name)
			require.Equal(t, topic, event.Topic)
		case <-time.After(time.Second):
			t.Fatal("message SSE event was not published after commit")
		}
	}

	w := e.request(e.owner, http.MethodGet, fmt.Sprintf("/cost-sheets/%d/messages?limit=2", e.sheet.ID), nil)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var first costSheetMessagePage
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &first))
	require.Len(t, first.Items, 2)
	require.Equal(t, "message 3", first.Items[0].Message)
	require.NotEmpty(t, first.NextCursor)

	w = e.request(e.owner, http.MethodGet, fmt.Sprintf("/cost-sheets/%d/messages?limit=2&cursor=%s", e.sheet.ID, first.NextCursor), nil)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var second costSheetMessagePage
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &second))
	require.Len(t, second.Items, 1)
	require.Equal(t, "message 1", second.Items[0].Message)

	// A cursor from this sheet cannot leak a message belonging to another.
	otherSheet := models.CostSheet{Order: models.Order{OrderNo: "CS-OTHER", Buyer: "Acme", Style: "S-2"}}
	otherSheet.OUId = e.owner.ID
	require.NoError(t, config.DB.Create(&otherSheet).Error)
	require.NoError(t, config.DB.Create(&models.CostSheetMessage{CostSheetID: otherSheet.ID, SenderID: e.owner.ID, Body: "secret"}).Error)
	w = e.request(e.owner, http.MethodGet, fmt.Sprintf("/cost-sheets/%d/messages?cursor=%s", e.sheet.ID, encodeMessageCursor(999999)), nil)
	require.Equal(t, http.StatusOK, w.Code)
	require.NotContains(t, w.Body.String(), "secret")

	for _, method := range []string{http.MethodGet, http.MethodPost} {
		w = e.request(e.other, method, fmt.Sprintf("/cost-sheets/%d/messages", e.sheet.ID), map[string]any{"message": "no"})
		require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())
	}

	var activityRow models.Activity
	require.NoError(t, config.DB.Order("id DESC").First(&activityRow).Error)
	require.Equal(t, "Pankaj Roy sent a message on cost sheet CS-1042.", activityRow.Message)
	require.Equal(t, "message", activityRow.Action)
	require.NotContains(t, string(activityRow.Metadata), "message 3")
	require.NotContains(t, activityRow.Message, "message 3")
	var count int64
	require.NoError(t, config.DB.Model(&models.Activity{}).Where("entity_type = ? AND entity_id = ?", costSheetResource, e.sheet.ID).Count(&count).Error)
	require.Equal(t, int64(3), count)

	claims := &authn.Claims{UserID: e.owner.ID, Name: e.owner.Name, Role: e.owner.Role}
	require.True(t, authorizeTopic(context.Background(), claims, topic))
	claims.UserID = e.other.ID
	require.False(t, authorizeTopic(context.Background(), claims, topic))
}

func TestCostSheetMessages_ValidationAndActivityFailureRollback(t *testing.T) {
	e := setupMessageTest(t)
	path := fmt.Sprintf("/cost-sheets/%d/messages", e.sheet.ID)
	for _, body := range []string{"   ", strings.Repeat("界", 4001)} {
		w := e.request(e.owner, http.MethodPost, path, map[string]any{"message": body})
		require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
	}

	require.NoError(t, config.DB.Callback().Create().Before("gorm:create").Register("fail_message_activity", func(tx *gorm.DB) {
		if _, ok := tx.Statement.Dest.(*models.Activity); ok {
			tx.AddError(errors.New("forced activity failure"))
		}
	}))
	t.Cleanup(func() { _ = config.DB.Callback().Create().Remove("fail_message_activity") })

	ch, unsubscribe := Hub().Subscribe([]string{sse.TopicCostSheet(e.sheet.ID)})
	defer unsubscribe()
	w := e.request(e.owner, http.MethodPost, path, map[string]any{"message": "must roll back"})
	require.Equal(t, http.StatusInternalServerError, w.Code, w.Body.String())
	var count int64
	require.NoError(t, config.DB.Model(&models.CostSheetMessage{}).Count(&count).Error)
	require.Zero(t, count)
	select {
	case event := <-ch:
		t.Fatalf("rollback unexpectedly published SSE event: %#v", event)
	case <-time.After(50 * time.Millisecond):
	}
}
