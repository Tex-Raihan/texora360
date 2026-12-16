# Server-Sent Events (SSE)

backend2 pushes live updates to texora360 over Server-Sent Events: a
personal per-user notification feed, plus a generalized list-sync feed
covering every mutation (create/update/patch/delete) on every resource. This
doc covers both sides.

## Architecture

- **In-memory hub, single instance.** `internal/platform/sse.Hub`
  (`internal/platform/sse/hub.go`) is a topic-based pub/sub broadcaster
  living entirely in process memory — one Go channel per connected client.
  backend2 runs as a single instance with no load balancer, so this is
  sufficient; it does **not** fan events out across multiple backend
  processes. If backend2 is ever scaled horizontally, this hub would need to
  be replaced with something like Redis pub/sub so publishes from one
  instance reach clients connected to another.
- **No persisted notifications.** There is no `Notification` table.
  Events only reach clients that are connected at the moment of publish —
  there is no backlog/unread-count for events that happened before a client
  connected or while it was disconnected. This was a deliberate scope
  decision, not an oversight.
- **Auth**: both endpoints sit behind the existing `protected` route group
  (`authz.AuthMiddleware`), so the same `Authorization: Bearer <jwt>` header
  used for every other API call authenticates the stream. This works
  because the Flutter client opens the stream via `http.Client().send()`
  (which can set headers), not a browser `EventSource` (which can't).

  **Caveat**: `authz.AuthMiddleware` currently has real JWT verification
  commented out (see `internal/platform/authz/middleware.go`) — every
  request, SSE included, is treated as `UserID: 1, Role: "ADMIN"`. This is a
  pre-existing, unrelated condition of the codebase; SSE is written against
  `authz.ClaimsFromContext(c)` exactly like every other handler, so once
  that middleware is fixed, SSE's per-user scoping becomes correct
  automatically with no SSE-side changes.

## Backend2

### Endpoints (both under `/api/<VERSION>`, e.g. `/api/v0.1`)

| Endpoint | Purpose | Topic(s) |
|---|---|---|
| `GET /events/notifications` | Caller's personal feed | `user:<callerUserID>` (fixed, derived from the token — never client-supplied) |
| `GET /events?topics=buyer:all,orderbook:owner:12` | Generic subscription | Each topic the caller requests and is authorized for |

Both are plain `GET`s that never return — the response stays open,
streaming `text/event-stream` frames until the client disconnects. A
`: heartbeat` comment line is sent every 20s so intermediaries/clients can
tell the connection is alive.

`/events` authorizes each requested topic independently; an unauthorized
topic in the list is silently dropped rather than failing the whole
request, and the endpoint responds `403` only if *none* of the requested
topics were authorized.

### Topic shapes

| Shape | Meaning | Authorization |
|---|---|---|
| `user:<id>` | Personal feed (only ever your own) | `id == callerUserID` |
| `<resource>:all` | Every mutation of `<resource>`, regardless of owner | Same grant `GenericService.ListAll` requires for that resource (`view.all`, or Buyer's `buyer:read`) |
| `<resource>:owner:<id>` | Every mutation of `<resource>` owned by user `<id>` | `id == callerUserID` and the caller holds at least `view.less` |
| `<resource>:<id>` (legacy) | One specific row (pre-generalization) | Ownership check via `dbmodel.Allow` — only `orderbook`/`costsheet` ever had this shape; kept alive for `costsheet` (see below), dead-but-harmless for `orderbook` |

`<resource>` is one of: `item`, `pi`, `pricequotation`, `reviewinformation`,
`feasibilitymodel`, `feasibilitysubmodel`, `orderbreak`, `itemsets`,
`orderbook`, `poorderbook`, `costsheet`, `buyer`. RBAC's own
Role/Permission/Group/Assignment are **not** on the pub/sub surface at all —
deliberate scope decision (admin tooling, not live-UI material).

Bidding's `bidding_event`, `bidding_offer` and `bidding_invite` have only an
`:all` topic, open to any staff caller (their GET endpoints need only a staff
token); the envelope's `id` is the bidding event's id. See
`docs/bidding-details.md`.

Every mutation publishes to `<resource>:all`; additionally to
`<resource>:owner:<ownerID>` when the row has a real owner (`ownerID != 0`).
Buyer is a global resource (no owner concept) and only ever publishes to
`buyer:all`.

### Event envelope

Every generalized list-sync event uses one uniform JSON shape as its `data:`
payload, on event name `"<resource>.changed"`:

```json
{"action": "create" | "update" | "patch" | "delete", "id": 123, "data": { ...summary DTO... }}
```

`data` is omitted (`null`) for `delete`, since there's no row left to shape.
`data` is otherwise exactly the same summary DTO the resource's own list
endpoint already returns (`dto.ToXxxSummaryDTO`) — no separate payload shape
was invented.

This is distinct from the pre-existing personal `notification` event
(`user:<ownerId>` topic, `{"kind","message","costSheetId"}` shape), which is
a separate, human-readable feed still fired only by CostSheet status
changes — both coexist.

### Wiring / how a new resource gets added

- `internal/platform/sse` is transport-only — `Hub`, `Event`,
  `TopicUser`/`TopicResourceAll`/`TopicResourceOwner`/legacy
  `TopicOrderBook`/`TopicCostSheet`. Never imports `models`/`rbac`/`dbmodel`.
- `controllers/sse_publish.go` is the one place that knows how a mutation
  becomes an event: `publishResourceChange(resource, id, ownerID, action,
  data)` is the low-level primitive; `publishChanges[T, PT](resource,
  toDTO)` adapts it into a `dbmodel.GenericService.OnChange` closure.
- **Models behind `dbmodel.GenericService`** (Item, PI, OrderBook, etc. —
  see `controllers/registry.go`): each service is built as a local variable,
  then gets one line — `xService.OnChange = publishChanges[models.X,
  *models.X]("x", func(x *models.X) any { return dto.ToXSummaryDTO(x) })` —
  before being wrapped in `NewBaseController`. Adding a new generic model to
  the pub/sub surface is exactly this one line.
- **CostSheet and Buyer** (bespoke controllers, not `GenericService`): call
  `publishResourceChange("costsheet"/"buyer", ...)` directly at each
  mutation's success point (see `cost_sheet_controller.go`/
  `buyer_controller.go`).
- `controllers/sse_controller.go`'s `authorizeTopic` parses and authorizes
  every topic shape above. Permission scheme is **not** uniform: 10 models
  (everything except Buyer and RBAC's own resources) piggyback on
  `costSheetAccessPolicy()`'s 9-action `view.all`/`view.less` scheme; Buyer
  uses its own flat `buyer:read` grant; RBAC's own resources aren't
  reachable at all.

## texora360 (Flutter)

- `lib/services/sse_client.dart` — `SseClient`, hand-rolled on
  `http.Client().send()` (no new pubspec dependency; Dart has no built-in
  `EventSource`). `connect(Uri)` yields `SseEvent{event, data, id}` forever,
  re-reading the access token from `AuthStorage` on every (re)connect and
  reconnecting with capped exponential backoff (1s → 2s → 4s → 8s → 30s
  cap) on any drop, non-200, or 401 (attempting one `AuthApi().refresh()`
  first on a 401, mirroring `FetchApi._authorizedRequest`'s existing
  refresh-and-retry).
- `lib/providers/notifications_provider.dart` — `NotificationsProvider`, the
  personal-feed consumer (app-wide singleton, wired in `main.dart`). Drives
  the notification bell (`lib/widgets/icon_widgets.dart`'s
  `NotificationIconButton`).
- `lib/providers/live_list_provider.dart` — `mixin LiveListSync<T> on
  ChangeNotifier`, the reusable list-sync consumer. A host class implements
  `eventName`/`topic`/`fromJson`/`idOf`, calls `startLiveSync()` (typically
  in its constructor) and `stopLiveSync()` (in `dispose()`), and gets
  `items` patched in place — insert on create, replace on update/patch,
  remove on delete, with `notifyListeners()` called on each — from the
  `"<resource>.changed"` event envelope described above.
- `lib/providers/buyer_list_provider.dart` — `BuyerListNotifier` is the
  first (and, as of this pass, only) consumer of `LiveListSync`, subscribed
  to `buyer:all`. This is a **deliberate, intentional exception** to this
  codebase's older "invalidate-on-navigation... no polling, no
  websocket/SSE" convention (see that file's doc comment) — not a silent
  contradiction of it.

**Not yet wired on the frontend** (backend readiness exists, no UI consumer
yet): Order Book, Cost Sheet, and PO Order Book. Order Book's list page and
Cost Sheet's list page are still mock-data-backed, and PO Order Book has no
list page at all — wiring any of them up is: build a `FetchApi` list method
+ a model with `fromJson`/`id` (Cost Sheet needs this from scratch) + a
`ChangeNotifier with LiveListSync<T>` provider (copy `BuyerListNotifier`'s
shape) + point the page at it instead of its mock data. No backend changes
would be needed — `<resource>:all`/`<resource>:owner:<id>` are already
publishing for all three.

## Manual verification

**Backend, via curl** (replace `$TOKEN` with a real bearer token from
`POST /login`):

```sh
BASE=http://localhost:8080/api/v0.1

# Buyer (global, :all only)
curl -N -H "Authorization: Bearer $TOKEN" "$BASE/events?topics=buyer:all"
# in another terminal:
curl -X POST "$BASE/buyers" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"buyerName":"SSE Test Co","email":"t@example.com"}'
# expect: event: buyer.changed / data: {"action":"create","id":<N>,"data":{...}}
curl -X PATCH "$BASE/buyers/<N>" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"buyerName":"Renamed"}'
curl -X DELETE "$BASE/buyers/<N>" -H "Authorization: Bearer $TOKEN"

# OrderBook (owned resource, :all + :owner:<id>)
curl -N -H "Authorization: Bearer $TOKEN" "$BASE/events?topics=orderbook:all,orderbook:owner:<myUserId>"
# mutate an owned order book via /orderbook routes — expect orderbook.changed on both topics.

# CostSheet (old + new events coexist)
curl -N -H "Authorization: Bearer $TOKEN" "$BASE/events?topics=costsheet:all,costsheet:<id>,user:<myUserId>"
# PATCH a cost sheet's status — expect THREE events: costsheet.changed (new), costsheet.status_changed (old), notification (old).
```

Ctrl-C any open curl and confirm (via a log line, or a debug counter added
temporarily to `Hub`) that the client is removed from the topic. Confirm a
role without the relevant permission gets `403` subscribing to `:all`, and
that subscribing to another user's `:owner:<id>` topic is silently excluded.

**Flutter, end-to-end for Buyer:**

1. Run the app, open the Buyer List page — the existing GET-based load still
   populates the table.
2. From a terminal, `POST /buyers` (as above) — the new row appears in the
   table with **no manual refresh or navigation** — the behavior this pass
   adds.
3. `PATCH`/`DELETE` that buyer from curl — confirm the row updates/disappears
   live.
4. Restart backend2 while the page is open — confirm the client reconnects
   with backoff and a subsequent mutation is picked up again.
5. Confirm the existing manual-refresh paths (Add/Edit Buyer form pop-back,
   in-page delete) still work — they now race harmlessly with the
   SSE-driven update instead of being the only update mechanism.
