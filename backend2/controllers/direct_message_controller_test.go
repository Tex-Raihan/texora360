package controllers_test

import (
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/directchat"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"
)

// directChatFixture seeds staff users 1 (Merchandiser), 3 (Audit, with a
// photo) and 4 (CEO), supplier 6 and deleted user 7, and wires the
// conversation routes the way routes.go does.
func directChatFixture(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	router, issuer := setupSourcingRouter(t)
	require.NoError(t, config.DB.AutoMigrate(&models.DirectMessage{}))
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/conversations", controllers.GetConversations)
	staff.GET("/conversations/:userId/messages", controllers.GetConversationMessages)
	staff.POST("/conversations/:userId/messages", controllers.PostConversationMessage)
	staff.POST("/conversations/:userId/read", controllers.MarkConversationRead)

	for _, u := range []struct {
		id              uint
		name, role, img string
		deleted         bool
	}{
		{1, "Merchant One", "Merchandiser", "", false},
		{3, "Mr. Hossain", "Audit", "https://img.example.com/3.png", false},
		{4, "Ms. Smith", "CEO", "", false},
		{6, "Supplier Co", rbac.RoleSupplier, "", false},
		{7, "Gone Person", "Audit", "", true},
	} {
		var deletedAt any
		if u.deleted {
			deletedAt = time.Now()
		}
		require.NoError(t, config.DB.Exec(`INSERT INTO users (id, name, email, role, image_url, phone_number, deleted_at)
			VALUES (?, ?, ?, ?, ?, '+8801700000000', ?)`,
			u.id, u.name, strings.ReplaceAll(u.name, " ", "")+"@example.com", u.role, u.img, deletedAt).Error)
	}
	return router, issuer
}

func roleOf(userID uint) string {
	switch userID {
	case 1:
		return "Merchandiser"
	case 3:
		return "Audit"
	case 4:
		return "CEO"
	}
	return "Audit"
}

func sendDM(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, from, to uint, body any, want int) directchat.Message {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, from, roleOf(from), http.MethodPost,
		"/conversations/"+itoa(to)+"/messages", body), want)
	var out directchat.Message
	if want == http.StatusCreated {
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	}
	return out
}

type inboxResponse struct {
	directchat.InboxSection
	NextCursor string `json:"nextCursor"`
}

func inbox(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, me uint, query string) inboxResponse {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, me, roleOf(me), http.MethodGet, "/conversations"+query, nil), http.StatusOK)
	var out inboxResponse
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	return out
}

type threadResponse struct {
	User       directchat.UserCard  `json:"user"`
	Items      []directchat.Message `json:"items"`
	NextCursor string               `json:"nextCursor"`
}

func thread(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, me, other uint, query string) threadResponse {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, me, roleOf(me), http.MethodGet,
		"/conversations/"+itoa(other)+"/messages"+query, nil), http.StatusOK)
	var out threadResponse
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	return out
}

func TestDirectMessages_InboxIsOneRowPerPerson(t *testing.T) {
	router, issuer := directChatFixture(t)

	sendDM(t, router, issuer, 3, 1, gin.H{"message": "Reference site about the audit"}, http.StatusCreated)
	sendDM(t, router, issuer, 1, 3, gin.H{"message": "I found a fascinating article"}, http.StatusCreated)
	sendDM(t, router, issuer, 4, 1, gin.H{"message": "Budget for Q1"}, http.StatusCreated)
	photo := sendDM(t, router, issuer, 3, 1, gin.H{"attachments": []gin.H{
		{"url": "https://cdn.example.com/jacket.png", "name": "jacket.png", "contentType": "image/png", "size": 2048},
	}}, http.StatusCreated)
	require.Equal(t, "", photo.Message)
	require.Len(t, photo.Attachments, 1)
	require.Equal(t, "image/png", photo.Attachments[0].ContentType)
	require.True(t, photo.Mine)

	// Merchant 1: Mr. Hossain (newest message) first, then Ms. Smith.
	box := inbox(t, router, issuer, 1, "")
	require.Equal(t, int64(2), box.Threads)
	require.Equal(t, int64(2), box.UnreadThreads)
	require.Equal(t, int64(3), box.Unread) // Hossain's two and Smith's one; not the merchant's own
	require.Len(t, box.Items, 2)
	hossain := box.Items[0]
	require.Equal(t, directchat.UserCard{ID: 3, Code: "GEAL-3", Name: "Mr. Hossain", Role: "Audit",
		ImageURL: "https://img.example.com/3.png"}, hossain.User)
	require.Equal(t, int64(3), hossain.MessageCount)
	require.Equal(t, int64(2), hossain.UnreadCount)
	require.Equal(t, photo.ID, hossain.LastMessage.ID)
	require.True(t, hossain.LastMessage.HasAttachments)
	require.False(t, hossain.LastMessage.Mine)
	require.Equal(t, uint(4), box.Items[1].User.ID)
	require.Equal(t, "Budget for Q1", box.Items[1].LastMessage.Preview)

	// Mr. Hossain sees the same conversation from his side.
	his := inbox(t, router, issuer, 3, "")
	require.Len(t, his.Items, 1)
	require.Equal(t, uint(1), his.Items[0].User.ID)
	require.Equal(t, int64(1), his.Items[0].UnreadCount)
	require.True(t, his.Items[0].LastMessage.Mine)

	// Search by name, and paging.
	smith := inbox(t, router, issuer, 1, "?search=SMITH")
	require.Equal(t, int64(1), smith.Threads)
	require.Equal(t, uint(4), smith.Items[0].User.ID)
	require.Empty(t, inbox(t, router, issuer, 1, "?search=%25").Items) // a literal %, not a wildcard
	first := inbox(t, router, issuer, 1, "?limit=1")
	require.Len(t, first.Items, 1)
	require.NotEmpty(t, first.NextCursor)
	second := inbox(t, router, issuer, 1, "?limit=1&cursor="+first.NextCursor)
	require.Len(t, second.Items, 1)
	require.Equal(t, uint(4), second.Items[0].User.ID)
	require.Empty(t, second.NextCursor)
	require.Equal(t, int64(2), second.Threads) // totals stay whole
}

func TestDirectMessages_ThreadPagingSearchAndRead(t *testing.T) {
	router, issuer := directChatFixture(t)
	for _, m := range []struct {
		from, to uint
		text     string
	}{
		{3, 1, "one"}, {1, 3, "two"}, {3, 1, "design trends"}, {3, 1, "four"}, {4, 1, "elsewhere"},
	} {
		sendDM(t, router, issuer, m.from, m.to, gin.H{"message": m.text}, http.StatusCreated)
	}

	// Newest first, only this pair's messages, with the header card.
	page := thread(t, router, issuer, 1, 3, "?limit=2")
	require.Equal(t, "GEAL-3", page.User.Code)
	require.Equal(t, "Mr. Hossain", page.User.Name)
	require.Equal(t, []string{"four", "design trends"}, []string{page.Items[0].Message, page.Items[1].Message})
	require.NotEmpty(t, page.NextCursor)
	rest := thread(t, router, issuer, 1, 3, "?limit=2&cursor="+page.NextCursor)
	require.Equal(t, []string{"two", "one"}, []string{rest.Items[0].Message, rest.Items[1].Message})
	require.True(t, rest.Items[0].Mine)
	require.Empty(t, rest.NextCursor)
	found := thread(t, router, issuer, 1, 3, "?q=TREND")
	require.Len(t, found.Items, 1)
	require.Equal(t, "design trends", found.Items[0].Message)

	// Reading tells the sender, and clears only that conversation.
	subscribeFresh(t)
	ch, unsubscribe := controllers.Hub().Subscribe([]string{sse.TopicUser(3)})
	defer unsubscribe()
	w := sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodPost, "/conversations/3/read", nil), http.StatusOK)
	var read struct{ Updated int64 }
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &read))
	require.Equal(t, int64(3), read.Updated)
	select {
	case e := <-ch:
		require.Equal(t, "direct_message.read", e.Name)
	default:
		t.Fatal("the sender heard nothing")
	}
	box := inbox(t, router, issuer, 1, "")
	require.Equal(t, int64(1), box.Unread) // Ms. Smith's
	require.Equal(t, int64(0), box.Items[1].UnreadCount)
	require.NotNil(t, thread(t, router, issuer, 3, 1, "").Items[0].ReadAt) // seen, on Hossain's side
	// Nothing left to read: no event.
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodPost, "/conversations/3/read", nil), http.StatusOK)
	select {
	case e := <-ch:
		t.Fatalf("unexpected %s", e.Name)
	default:
	}
}

func TestDirectMessages_SendPushesToBothPeople(t *testing.T) {
	router, issuer := directChatFixture(t)
	subscribeFresh(t)
	ch, unsubscribe := controllers.Hub().Subscribe([]string{sse.TopicUser(1), sse.TopicUser(3)})
	defer unsubscribe()

	msg := sendDM(t, router, issuer, 1, 3, gin.H{"message": "  hello  "}, http.StatusCreated)
	require.Equal(t, "hello", msg.Message) // trimmed
	got := map[string]gin.H{}
	for range 2 {
		select {
		case e := <-ch:
			require.Equal(t, "direct_message.created", e.Name)
			got[e.Topic] = e.Data.(gin.H)
		default:
			t.Fatal("missing event")
		}
	}
	require.Equal(t, uint(1), got[sse.TopicUser(3)]["userId"]) // the recipient hears from the sender
	require.False(t, got[sse.TopicUser(3)]["message"].(directchat.Message).Mine)
	require.Equal(t, uint(3), got[sse.TopicUser(1)]["userId"])
	require.True(t, got[sse.TopicUser(1)]["message"].(directchat.Message).Mine)
}

func TestDirectMessages_Validation(t *testing.T) {
	router, issuer := directChatFixture(t)

	sendDM(t, router, issuer, 1, 3, gin.H{"message": "   "}, http.StatusBadRequest)
	sendDM(t, router, issuer, 1, 3, gin.H{}, http.StatusBadRequest)
	sendDM(t, router, issuer, 1, 3, gin.H{"message": strings.Repeat("a", directchat.MaxMessageRunes+1)}, http.StatusBadRequest)
	sendDM(t, router, issuer, 1, 3, gin.H{"attachments": []gin.H{{"url": "javascript:alert(1)"}}}, http.StatusBadRequest)
	sendDM(t, router, issuer, 1, 3, gin.H{"attachments": []gin.H{{"url": "/relative.png"}}}, http.StatusBadRequest)
	many := make([]gin.H, directchat.MaxAttachments+1)
	for i := range many {
		many[i] = gin.H{"url": "https://cdn.example.com/a.png"}
	}
	sendDM(t, router, issuer, 1, 3, gin.H{"attachments": many}, http.StatusBadRequest)

	// Who can be chatted with: other, existing staff.
	sendDM(t, router, issuer, 1, 1, gin.H{"message": "me"}, http.StatusBadRequest)
	sendDM(t, router, issuer, 1, 6, gin.H{"message": "supplier"}, http.StatusNotFound)
	sendDM(t, router, issuer, 1, 7, gin.H{"message": "deleted"}, http.StatusNotFound)
	sendDM(t, router, issuer, 1, 99, gin.H{"message": "nobody"}, http.StatusNotFound)
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/conversations/abc/messages", nil), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodPost, "/conversations/6/read", nil), http.StatusNotFound)

	// Bad paging.
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/conversations?limit=0", nil), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/conversations?cursor=%21%21", nil), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/conversations/3/messages?limit=x", nil), http.StatusBadRequest)

	// Suppliers are not staff.
	sapDo(t, router, authedRequest(issuer, 6, rbac.RoleSupplier, http.MethodGet, "/conversations", nil), http.StatusForbidden)

	// Nothing was stored.
	var n int64
	require.NoError(t, config.DB.Model(&models.DirectMessage{}).Count(&n).Error)
	require.Zero(t, n)
	require.Equal(t, int64(0), inbox(t, router, issuer, 1, "").Threads)
}

// subscribeFresh swaps in a fresh SSE hub for the test, restoring the
// previous one after.
func subscribeFresh(t *testing.T) {
	t.Helper()
	previous := controllers.Hub()
	controllers.InitSSE(sse.NewHub())
	t.Cleanup(func() { controllers.InitSSE(previous) })
}
