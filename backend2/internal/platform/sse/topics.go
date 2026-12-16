package sse

import (
	"fmt"
	"strings"
)

// Topic* helpers keep topic strings formatted consistently in exactly one
// place, instead of every publisher/subscriber hand-formatting its own
// fmt.Sprintf. controllers/sse_controller.go's authorizeTopic is the inverse
// of these.
func TopicUser(userID uint) string { return fmt.Sprintf("user:%d", userID) }

// TopicRole is a role's shared notification feed — "role:ie", "role:audit"
// — for workflow steps waiting on whoever holds that role. Empty for no
// role. Only GET /events/notifications subscribes to it, with the caller's
// own role.
func TopicRole(role string) string {
	key := strings.ToLower(strings.TrimSpace(role))
	if key == "" {
		return ""
	}
	return "role:" + key
}
func TopicOrderBook(id uint) string { return fmt.Sprintf("orderbook:%d", id) }
func TopicCostSheet(id uint) string { return fmt.Sprintf("costsheet:%d", id) }
func TopicBiddingInvite(id uint) string {
	return fmt.Sprintf("biddinginvite:%d", id)
}

// TopicResourceAll/TopicResourceOwner back the generalized per-resource
// list-sync topics (controllers/sse_publish.go): every mutation of a
// resource publishes to TopicResourceAll always, and to TopicResourceOwner
// too when the row has a real owner (ownerID != 0) — see publishResourceChange.
func TopicResourceAll(resource string) string { return resource + ":all" }
func TopicResourceOwner(resource string, ownerID uint) string {
	return fmt.Sprintf("%s:owner:%d", resource, ownerID)
}
