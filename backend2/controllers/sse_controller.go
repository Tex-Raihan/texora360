package controllers

// sse_controller.go is the Gin-facing half of backend2's SSE support: the
// generic broadcaster lives in internal/platform/sse (transport-only, no
// domain knowledge), and this file owns everything domain-specific —
// parsing/authorizing topic strings and streaming events to the client.
//
// Two endpoints (wired in routes/routes.go, both inside the existing
// protected group so authz.AuthMiddleware already ran):
//   - GET /events/notifications — a caller's personal feed, topic
//     sse.TopicUser(claims.UserID). Always authorized: nobody can subscribe
//     to anyone else's personal feed since the topic is derived from the
//     caller's own claims, never from a request parameter.
//   - GET /events?topics=orderbook:12,costsheet:7 — generic record-scoped
//     subscription. Each requested topic is authorized individually against
//     the same view.all/view.less access policy GenericService.Get already
//     uses for reads; an unauthorized topic in the list is skipped rather
//     than failing the whole request, so one bad id can't block the others
//     the caller is allowed to see.

import (
	"context"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-contrib/sse"
	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	ssehub "backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/models"
)

// heartbeatInterval bounds how long an idle SSE connection goes without any
// bytes written — an SSE comment line the client's parser ignores, sent
// purely so intermediaries/clients can tell the connection is still alive
// rather than silently stalled.
const heartbeatInterval = 20 * time.Second

// eventHub is the process-wide SSE broadcaster, set once at boot via InitSSE
// — same "construct once in main, expose via a package-level accessor"
// convention as tokenIssuer/InitAuth/Issuer in auth.go.
var eventHub *ssehub.Hub

// InitSSE wires the SSE hub constructed in main.go into this package, so
// every handler/publisher below (and registry.go's OrderBook OnChange hook)
// can reach it without hub being threaded through every function signature.
func InitSSE(hub *ssehub.Hub) { eventHub = hub }

// Hub returns the process-wide SSE hub for publishers outside this package
// (e.g. registry.go) that need to call Publish after a mutation.
func Hub() *ssehub.Hub { return eventHub }

// NotificationsSSE backs GET /events/notifications: the caller's personal
// feed and their role's (a workflow step waiting on that role — "Cost sheet
// G26-13 submitted for IE review" — see workflow_notify.go). Both topics come
// from the caller's own claims; "role:" topics can't be asked for through
// /events.
func NotificationsSSE(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	topics := []string{ssehub.TopicUser(claims.UserID)}
	if role := ssehub.TopicRole(claims.Role); role != "" {
		topics = append(topics, role)
	}
	serveSSE(c, topics)
}

// TopicsSSE backs GET /events?topics=orderbook:12,costsheet:7.
func TopicsSSE(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	raw := c.Query("topics")
	if raw == "" {
		httpx.Fail(c, http.StatusBadRequest, "missing_topics", "topics query parameter is required")
		return
	}

	var authorized []string
	for _, topic := range strings.Split(raw, ",") {
		topic = strings.TrimSpace(topic)
		if topic == "" {
			continue
		}
		if authorizeTopic(c.Request.Context(), claims, topic) {
			authorized = append(authorized, topic)
		}
	}
	if len(authorized) == 0 {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "not authorized for any requested topic")
		return
	}

	serveSSE(c, authorized)
}

// serveSSE subscribes to topics and streams events until the client
// disconnects. Shared by both handlers above.
func serveSSE(c *gin.Context, topics []string) {
	ch, unsubscribe := eventHub.Subscribe(topics)
	defer unsubscribe()

	c.Header("Content-Type", "text/event-stream")
	c.Header("Cache-Control", "no-cache, no-transform")
	c.Header("X-Accel-Buffering", "no")
	c.Header("Connection", "keep-alive")
	// Open the stream now, rather than waiting for a mutation or heartbeat.
	_, _ = c.Writer.WriteString(": connected\n\n")
	c.Writer.Flush()

	heartbeat := time.NewTicker(heartbeatInterval)
	defer heartbeat.Stop()

	c.Stream(func(w io.Writer) bool {
		select {
		case evt := <-ch:
			_ = sse.Encode(w, sse.Event{Event: evt.Name, Data: evt.Data})
			return true
		case <-heartbeat.C:
			_, _ = w.Write([]byte(": heartbeat\n\n"))
			return true
		case <-c.Request.Context().Done():
			return false
		}
	})
}

// authorizeTopic parses a topic and reports whether claims is allowed to
// subscribe to it. Three shapes are understood:
//   - "user:<id>" — the pre-existing personal-feed topic.
//   - "<resource>:all" / "<resource>:owner:<id>" — the generalized
//     list-sync topics (see sse_publish.go's publishResourceChange).
//   - "<resource>:<id>" — the legacy per-record topic (orderbook/costsheet
//     only), kept alive for costsheet (publishCostSheetStatusChange still
//     publishes to it) and left dead-but-harmless for orderbook (nothing
//     publishes to it anymore since OrderBook moved onto the generalized
//     event, but nothing subscribes to it today either).
func authorizeTopic(ctx context.Context, claims *authn.Claims, topic string) bool {
	parts := strings.Split(topic, ":")
	switch len(parts) {
	case 2:
		kind, sel := parts[0], parts[1]
		if kind == "user" {
			id, err := strconv.ParseUint(sel, 10, 64)
			// Nobody subscribes to someone else's personal feed via the
			// generic topics endpoint either.
			return err == nil && uint(id) == claims.UserID
		}
		if sel == "all" {
			return authorizeResourceAll(ctx, claims, kind)
		}
		id, err := strconv.ParseUint(sel, 10, 64)
		if err != nil {
			return false
		}
		return authorizeLegacyRecordTopic(ctx, claims, kind, uint(id))
	case 3:
		if parts[1] != "owner" {
			return false
		}
		id, err := strconv.ParseUint(parts[2], 10, 64)
		if err != nil {
			return false
		}
		return authorizeResourceOwner(ctx, claims, parts[0], uint(id))
	default:
		return false
	}
}

// costSheetSchemeResources are the resources whose :all/:owner topics are
// gated by CostSheet's 9-action view.all/view.less scheme (the same one
// costSheetPolicy already grants Item/PI/OrderBook/etc. through — see
// registry.go's costSheetScoped doc). Buyer and RBAC's own resources are
// deliberately absent — see authorizeResourceAll/authorizeResourceOwner.
var costSheetSchemeResources = map[string]bool{
	"item": true, "pi": true, "pricequotation": true, "reviewinformation": true,
	"feasibilitymodel": true, "feasibilitysubmodel": true, "orderbreak": true,
	"itemsets": true, "orderbook": true, "poorderbook": true, "costsheet": true,
}

// staffReadableTopics are the resources whose reads need only a staff token
// (bidding events, their offers and invites, quotations, the USN Pool and
// its groups and verifications, suppliers, material requests and SAP data
// — see routes.go), so their "<resource>:all" topic is open to any staff
// caller: subscribing shows nothing the GET endpoints don't already. The
// workflow boards refetch on these (#1464, lib/providers/live_events_provider.dart).
var staffReadableTopics = map[string]bool{
	"bidding_event": true, "bidding_offer": true, "bidding_invite": true, "bid_quotation": true,
	"uns_pool": true, "item_group": true, "uns_verification": true,
	"supplier": true, "material_request": true, "sap": true,
}

// authorizeResourceAll gates "<resource>:all" — the same view.all grant
// GenericService.ListAll itself requires, so subscribing conveys no more
// read access than the existing list endpoint already would. Buyer uses its
// own flat scheme (no view.all/view.less split), so it's checked separately
// rather than through costSheetAccessPolicy. Anything else (RBAC's own
// Role/Permission/Group/Assignment included) is a deliberate scope
// exclusion, not an oversight — admin tooling, not live-UI material.
//
// "<resource>:all" broadcasts every row's events, so once groups are in
// force it is only offered to callers whose view access reaches every group;
// a narrower caller (a merchant head, say) is refused rather than shown
// other groups' rows. Per-group live topics are a later addition.
func authorizeResourceAll(ctx context.Context, claims *authn.Claims, resource string) bool {
	if staffReadableTopics[resource] {
		return claims.Role != rbac.RoleSupplier
	}
	if resource == "buyer" {
		if rbac.Auth != nil {
			if covers, handled := rbac.Auth.CoversAllGroups(ctx, rbac.PermBuyerRead, claims.UserID); handled {
				return covers
			}
		}
		return rbac.Cache.Has(claims.Role, rbac.PermBuyerRead)
	}
	if !costSheetSchemeResources[resource] {
		return false
	}
	return dbmodel.CanAll(ctx, costSheetAccessPolicy(), claims.UserID, claims.Role, dbmodel.ActionViewAll)
}

// authorizeResourceOwner gates "<resource>:owner:<id>" — callers may only
// ever subscribe to their OWN owner-topic (a privileged view.all caller who
// wants everyone's events subscribes to "<resource>:all" instead), and only
// if they hold at least view.less — mirrors GenericService.ListMine's own
// gate. Buyer has no owner topic (it's a global resource — see
// buyer_controller.go's publishResourceChange calls, all ownerID 0), so it's
// simply absent from costSheetSchemeResources and never matches here.
func authorizeResourceOwner(ctx context.Context, claims *authn.Claims, resource string, ownerID uint) bool {
	if ownerID != claims.UserID || !costSheetSchemeResources[resource] {
		return false
	}
	policy := costSheetAccessPolicy()
	return dbmodel.CanAction(ctx, policy, claims.UserID, claims.Role, dbmodel.ActionViewLess) ||
		dbmodel.CanAction(ctx, policy, claims.UserID, claims.Role, dbmodel.ActionViewAll)
}

// authorizeLegacyRecordTopic is the original per-record check, unchanged —
// only orderbook/costsheet ever had this shape.
func authorizeLegacyRecordTopic(ctx context.Context, claims *authn.Claims, kind string, id uint) bool {
	switch kind {
	case "orderbook":
		owner, gid, found := ownerOf("orderbook", id)
		if !found {
			return false
		}
		ref := ownRowRef(id, owner, gid)
		ref.BuyerID, ref.HasBuyer = orderBookBuyerID(ctx, id), true
		return canView(ctx, ref, claims)
	case "costsheet":
		owner, gid, found := ownerOf("cost_sheets", id)
		return found && canView(ctx, dbmodel.RowRef{ID: id, GrantID: id, OwnerID: owner, OwnerGroupID: gid}, claims)
	case "biddinginvite":
		if claims.Role == rbac.RoleSupplier {
			return false
		}
		var count int64
		return config.DB.WithContext(ctx).Model(&models.BiddingInvite{}).
			Where("id = ?", id).Count(&count).Error == nil && count == 1
	default:
		return false
	}
}

func canView(ctx context.Context, row dbmodel.RowRef, claims *authn.Claims) bool {
	policy := costSheetAccessPolicy()
	return dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, dbmodel.ActionViewLess, row, claims.UserID, claims.Role)
}

// ownerOf looks up a row's ou_id (owner) and ou_gid (owning group) by
// table+id, without loading the full model — the SSE authorization check only
// ever needs ownership, not the row's data.
func ownerOf(table string, id uint) (owner, group uint, found bool) {
	var row struct {
		OUId  uint `gorm:"column:ou_id"`
		OUGid uint `gorm:"column:ou_gid"`
	}
	if err := config.DB.Table(table).Select("ou_id, ou_gid").Where("id = ?", id).Take(&row).Error; err != nil {
		return 0, 0, false
	}
	return row.OUId, row.OUGid, true
}
