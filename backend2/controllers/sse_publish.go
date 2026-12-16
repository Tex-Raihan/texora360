package controllers

// sse_publish.go is the one place that knows how a resource mutation
// becomes an SSE event — every publisher (registry.go's generic OnChange
// wiring, plus CostSheet/Buyer's bespoke controllers) calls
// publishResourceChange (directly or via publishChanges) rather than
// building sse.Event/topics by hand, so the envelope shape and topic naming
// scheme only ever need to change in one place.

import (
	"backend2/internal/platform/dbmodel"
	ssehub "backend2/internal/platform/sse"
)

// ChangeEvent is the JSON shape of Data for every "<resource>.changed"
// event — distinct from the personal "notification" event
// publishCostSheetStatusChange also sends (see cost_sheet_controller.go),
// which is a different concern (a human-readable feed) from this one (raw
// list-sync data a client patches its own state with).
type ChangeEvent struct {
	Action string `json:"action"` // "create" | "update" | "patch" | "delete"
	ID     uint   `json:"id"`
	Data   any    `json:"data,omitempty"` // the resource's existing summary DTO; omitted for delete
}

// publishResourceChange publishes evt to "<resource>:all" always, and
// additionally to "<resource>:owner:<ownerID>" when the row has a real
// owner (ownerID != 0 — a global resource like Buyer only ever publishes to
// the :all topic). Safe to call before InitSSE has run (Hub() is nil) —
// only relevant to tests that construct controllers without a hub.
func publishResourceChange(resource string, id, ownerID uint, action string, data any) {
	hub := Hub()
	if hub == nil {
		return
	}
	evt := ChangeEvent{Action: action, ID: id, Data: data}
	name := resource + ".changed"
	if ownerID != 0 {
		hub.Publish(ssehub.Event{Topic: ssehub.TopicResourceOwner(resource, ownerID), Name: name, Data: evt})
	}
	hub.Publish(ssehub.Event{Topic: ssehub.TopicResourceAll(resource), Name: name, Data: evt})
}

// publishChanges adapts publishResourceChange into a
// dbmodel.GenericService.OnChange closure — one line per model in
// registry.go instead of a hand-written closure per model. toDTO reuses
// exactly the same shaper already passed to NewGenericService (never invent
// a new payload shape), wrapped to return `any` since Go generics can't
// implicitly widen a concrete DTO type to `any` inside a generic
// instantiation's return type.
func publishChanges[T any, PT dbmodel.Model[T]](resource string, toDTO func(*T) any) func(action string, before, after *T) {
	return func(action string, before, after *T) {
		switch {
		case after != nil:
			publishResourceChange(resource, PT(after).GetID(), PT(after).GetOUId(), action, toDTO(after))
		case before != nil: // delete: only before is non-nil
			publishResourceChange(resource, PT(before).GetID(), PT(before).GetOUId(), action, nil)
		}
	}
}
