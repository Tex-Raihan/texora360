// Package sse is a generic, in-memory, topic-based publish/subscribe hub for
// Server-Sent Events. It knows nothing about HTTP, Gin, or any domain model
// (no import of models/rbac/dbmodel) — it just fans Event values out to
// whichever clients are currently subscribed to a topic. The Gin-facing
// streaming handlers and per-domain topic authorization live in
// backend2/controllers/sse_controller.go instead.
//
// Single-instance design: backend2 runs as one process with no load
// balancer (see architecture decision in docs/sse.md), so an in-memory map
// of channels is sufficient — there is no need to fan events out across
// multiple backend instances via Redis or another external broker.
package sse

import (
	"log"
	"sync"
)

// Event is one message published to a topic. Name becomes the SSE "event:"
// field (defaults to "message" client-side if empty); Data is marshaled to
// JSON for the "data:" field.
type Event struct {
	Topic string
	Name  string
	Data  any
}

// clientBufferSize is how many undelivered events a single slow subscriber
// can queue before Publish starts dropping events for it rather than
// blocking the publisher (see Publish's doc).
const clientBufferSize = 16

type client struct {
	id     uint64
	topics []string
	send   chan Event
}

// Hub is safe for concurrent use. Construct one with NewHub and share it
// across every SSE handler and every publisher (controllers/services) in the
// process.
type Hub struct {
	mu      sync.Mutex
	nextID  uint64
	byTopic map[string]map[uint64]*client
}

func NewHub() *Hub {
	return &Hub{byTopic: make(map[string]map[uint64]*client)}
}

// Subscribe registers a new client under every topic in topics and returns a
// receive-only channel of events plus an unsubscribe function the caller
// must defer immediately (typically right after Subscribe returns, in the
// HTTP handler serving the stream). unsubscribe is idempotent-safe to call
// once; calling it removes the client from every topic so Publish stops
// considering it.
//
// The returned channel is never closed by the Hub — callers detect the end
// of a subscription via their own means (e.g. the request context being
// canceled), not by observing the channel close. This sidesteps the
// classic "send on closed channel" race that a close-on-unsubscribe design
// would need to guard against separately from Publish.
func (h *Hub) Subscribe(topics []string) (<-chan Event, func()) {
	h.mu.Lock()
	h.nextID++
	id := h.nextID
	c := &client{id: id, topics: topics, send: make(chan Event, clientBufferSize)}
	for _, t := range topics {
		if h.byTopic[t] == nil {
			h.byTopic[t] = make(map[uint64]*client)
		}
		h.byTopic[t][id] = c
	}
	h.mu.Unlock()

	var once sync.Once
	unsubscribe := func() {
		once.Do(func() {
			h.mu.Lock()
			defer h.mu.Unlock()
			for _, t := range c.topics {
				clients, ok := h.byTopic[t]
				if !ok {
					continue
				}
				delete(clients, c.id)
				if len(clients) == 0 {
					delete(h.byTopic, t)
				}
			}
		})
	}
	return c.send, unsubscribe
}

// Publish fans evt out to every client currently subscribed to evt.Topic.
// Delivery to each client is non-blocking: a client whose buffer is full
// (a slow consumer, or one that's disconnected but hasn't unsubscribed yet)
// simply misses the event rather than stalling the caller — publishing must
// never block a controller's write path on a stuck SSE connection.
func (h *Hub) Publish(evt Event) {
	h.mu.Lock()
	clients := h.byTopic[evt.Topic]
	targets := make([]*client, 0, len(clients))
	for _, c := range clients {
		targets = append(targets, c)
	}
	h.mu.Unlock()

	for _, c := range targets {
		select {
		case c.send <- evt:
		default:
			log.Printf("sse: dropping event %q for topic %q, subscriber buffer full", evt.Name, evt.Topic)
		}
	}
}
