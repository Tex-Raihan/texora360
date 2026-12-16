# Active Bidding details page — backend API and frontend wiring

For the developer connecting the Flutter Active Bidding details pages to
backend2. The backend side is complete; the pages still render mock data.

- Single group / single USN page: `texora360/lib/pages/dev/bidding/live_biding/active_bid_page.dart`
  (opened through `active_bid/single_group_bid_page.dart`)
- Multi bid page: `texora360/lib/pages/dev/bidding/active_bid/multi_bid_page.dart`
- List (already wired): `texora360/lib/pages/dev/bidding/active_bid/active_bids_list_page.dart`

Backend code: `controllers/bidding_details_controller.go` (details, invites),
`controllers/bidding_event_controller.go` (pause/resume),
`internal/sourcing/details.go` (every figure), `internal/sourcing/invites.go`,
`controllers/activity_comment_controller.go` (comments, read marks).

All paths below are under `/api/v0.1`. Reads need any staff token; writes marked
**bid.write** need `sourcing:bid.write` (same as the existing bid writes; a
`403 forbidden` otherwise). In Flutter that permission is
`PermissionCodes.srcManageBid` (`src_manage_bid`) — check it with `canDo(...)`
to hide the actions instead of letting the request fail.

---

## 1. What to change in the frontend (checklist)

1. **Bid model.** Add `pausedAt` (`DateTime?`), `inviteCount` (`int`) and
   `createdByName` (`String`) to `BiddingEvent` in
   `model/sourcing/sourcing_models.dart` (parse like `startAt` / `offerCount`).
2. **Active Bids List** (`active_bid/active_bids_list_page.dart`,
   `models/active_bid_list_model.dart`):
   - It already loads `GET /bidding-events?status=live`. A paused bid is still
     `live`, so it stays in the list: show a "Paused" tag when `pausedAt != null`.
   - `ActiveBidListItem.fromEvent`: fill `invitedSuppliers` from
     `event.inviteCount` and `launchedBy` from `event.createdByName` (today both
     are left null); keep `totalResponded = event.offerCount`. `completedDateTime`
     already uses `endAt`, which moves when a paused bid is resumed.
   - Add the numeric `id` (`event.id`) to `ActiveBidListItem`; `bidId` is the
     event **code** (`BE-0007`) and stays for display.
   - Optional: refetch the list on SSE `bidding_event.changed` /
     `bidding_offer.changed` / `bidding_invite.changed` (section 7).
3. **Route by event id, not by `extra`.** Today a row opens
   `/dev/active-bids-list/single-group/:bidId` with the row object in GoRouter
   `extra` (`_singleGroupBidForRoute` / `_multiBidForRoute`, `routes/routes.dart`
   ~L117–137 and L467–482), so a refresh or a shared link bounces back to the
   list. Use the numeric id in the path (`/dev/active-bids-list/single-group/:eventId`,
   `/multi/:eventId`) and have each page load `GET /bidding-events/:id/details`
   itself; drop the `extra` redirects.
4. **Add the client calls** to `services/fetchapi.dart` (section 2) and the Dart
   models for the details response (section 3a).
5. **Replace the mocks — on the Active Bidding paths only.** Use the field map in
   section 4. Careful: `ActiveBidPage` (`live_biding/active_bid_page.dart`) is
   shared with the **Live Bid list** details route (`/dev/live-bid-list/details?no=`
   → `ActiveBidPage(quotationNumber:)`), whose body reads
   `mockActiveBidSummary`, `mockActiveBidSuppliers` and `mockLiveBids`; and
   `mock_live_bids.dart` also feeds the Live Bid list (`live_biding/live_bid_page.dart`).
   Either give the Active Bidding pages their own widget (e.g. make
   `SingleGroupBidPage` load details and render its own body) or branch inside
   `ActiveBidPage` on the new data — and **don't delete** `mock_live_bids.dart`,
   `mock_active_bid_summary.dart` or `mock_active_bid_suppliers.dart` until the
   Live Bid pages are wired too. `mock_multi_bid_matrix.dart` and
   `mock_single_group_bid_suppliers.dart` are only used by the Active Bidding
   pages and can go once both are wired.
6. **Countdown:** start from `summary.remainingSeconds` and tick locally; stop
   ticking when `summary.paused` is true (section 5).
7. **Bid On / Bid Off:** call resume / pause, then use the returned event (or
   refetch details). Show it only when
   `canDo(context, PermissionCodes.srcManageBid)` — the same check as invite
   add/remove and the existing Add Supplier offer actions.
8. **Comments column:** open the thread for `suppliers[i].inviteId`, mark it read
   when opened, show the red dot when `unreadComments > 0` (section 6).
9. **Live refresh:** subscribe to the SSE topics in section 7 and refetch details
   for the open event.

Supplier Item Category options (section 8) are already done — nothing to wire.

### 1a. Files the frontend touches

| File | Change |
|---|---|
| `lib/model/sourcing/sourcing_models.dart` | `BiddingEvent` + `pausedAt`, `inviteCount`, `createdByName`; new details models (3a) |
| `lib/services/fetchapi.dart` | new calls (section 2) |
| `lib/models/active_bid_list_model.dart` | `id`, `invitedSuppliers`, `launchedBy` from the event |
| `lib/pages/dev/bidding/active_bid/active_bids_list_page.dart` | "Paused" tag; navigate by id |
| `lib/routes/routes.dart` | `:eventId` routes, no `extra` |
| `lib/pages/dev/bidding/active_bid/single_group_bid_page.dart` | load details by id |
| `lib/pages/dev/bidding/live_biding/active_bid_page.dart` | render details (keep the Live Bid `quotationNumber` path working) |
| `lib/pages/dev/bidding/active_bid/multi_bid_page.dart` | load details by id; render `matrix` |

---

## 2. Endpoints

| Method & path | Who | Purpose |
|---|---|---|
| `GET /bidding-events/:id/details` | staff | Everything the details page shows, in one response |
| `GET /bidding-events/:id/invites` | staff | Invited suppliers (also inside details) |
| `GET /bidding-events/:id/supplier-suggestions` | staff | Launch Bidding's "System Suggest Suppliers" popup (section 11) |
| `POST /bidding-events/:id/invites` | **bid.write** | Invite suppliers by hand: `{"supplierIds":[2,5]}` (1–50; already-invited ones are skipped) |
| `DELETE /bidding-events/:id/invites/:supplierId` | **bid.write** | Take an invite back (refused while the supplier has offers) |
| `POST /bidding-events/:id/pause` | **bid.write** | "Bid Off" — live event only |
| `POST /bidding-events/:id/resume` | **bid.write** | "Bid On" — paused event only; deadline moves out by the paused time |
| `GET /activities/biddinginvite/:inviteId?withReplies=true&topLevel=true` | staff | A supplier's comment thread (same feed shape as other activity threads) |
| `POST /activities/biddinginvite/:inviteId/comments` | staff | Add a comment / reply: `{"message":"…","parentId":null}` |
| `POST /activities/:entityType/:entityId/read` | staff | Mark a thread read up to now (works for `biddinginvite`, `costsheet`, `item`) |

Unchanged and still used: `GET /bidding-events/:id`, the offers endpoints
(`GET/POST/PUT/DELETE /bidding-events/:id/offers…`), `POST …/cancel`.

The bid JSON (`GET /bidding-events`, `GET /bidding-events/:id`, pause, resume, and
`event` inside details) now also carries `pausedAt` (null unless paused) and
`inviteCount`; it already carried `createdByName` (who created the bid — use it
for the list's "Launched by").

Suggested `FetchApi` methods (mirror the existing bidding ones around
`fetchBiddingEvent`, fetchapi.dart:1138):

```dart
Future<BiddingDetails> fetchBiddingDetails(int eventId);              // GET  /bidding-events/$id/details
Future<BiddingEvent>   pauseBiddingEvent(int eventId);                // POST /bidding-events/$id/pause
Future<BiddingEvent>   resumeBiddingEvent(int eventId);               // POST /bidding-events/$id/resume
Future<List<BiddingInvite>> fetchBiddingInvites(int eventId);         // GET  /bidding-events/$id/invites
Future<List<BiddingInvite>> addBiddingInvites(int eventId, List<int> supplierIds);
Future<List<BiddingInvite>> deleteBiddingInvite(int eventId, int supplierId);
Future<List<CommentEntry>>  fetchRecordThread(String entityType, int id); // GET /activities/$type/$id?withReplies=true&topLevel=true
Future<void> markActivityRead(String entityType, int id);             // POST /activities/$type/$id/read
```

`postActivityComment(entityType, entityId, …)` (fetchapi.dart ~2617) already
exists — call it with `'biddinginvite'`. Implement `fetchRecordThread` the way
`fetchCostSheetThread` is implemented, on the private `_fetchActivityFeed`:

```dart
Future<List<CommentEntry>> fetchRecordThread(String entityType, int id,
        {int page = 1, int pageSize = 50}) =>
    _fetchActivityFeed('/activities/$entityType/$id', {
      'topLevel': 'true',
      'withReplies': 'true',
      'page': '$page',
      'pageSize': '$pageSize',
    });
```

Pause / resume answer the same event JSON as `GET /bidding-events/:id` (with the new `pausedAt` field), so
the existing `BiddingEvent` model can parse them once `pausedAt` is added.

---

## 3. `GET /bidding-events/:id/details` response

Raw numbers (no formatting); dates are RFC 3339; money is in `summary.currency`.
Example: two USNs (a: 10 MTR @ 2.00, b: 5 MTR @ 4.00); supplier 1 bid 2.00 for
the whole event and 1.00 (negotiated) for USN a; supplier 2 bid 1.10 for USN a.

```json
{
  "event": { "id": 12, "code": "BE-0012", "status": "live", "pausedAt": null,
             "startAt": "…", "endAt": "…", "items": [ /* lines, as GET /bidding-events/:id */ ],
             "lineCount": 2, "groupCount": 0, "totalValue": 40, "totalQty": 15,
             "offerCount": 3, "inviteCount": 2, "createdByName": "Raihan" },
  "summary": {
    "totalBudgetedValue": 40, "avgBudgetedPrice": 2.6667, "totalRequiredQty": 15,
    "lineCount": 2, "groupCount": 0,
    "itemName": "", "category": "fabric", "unit": "MTR",
    "source": "Non-Nominated",
    "targetPrice": 1.5, "currency": "USD", "biddingDays": 3, "status": "live",
    "startAt": "2026-08-01T10:00:00+06:00", "deadline": "2026-08-04T10:00:00+06:00",
    "paused": false, "pausedAt": null, "remainingSeconds": 172800,
    "invitedSupplierCount": 2, "bidsReceived": 2, "offerCount": 3, "bestBidPrice": 1.1
  },
  "suppliers": [
    { "rank": 1, "supplierId": 2, "supplierName": "Tropical Fabrics Inc.",
      "bidPrice": 1.1, "totalBidValue": 11, "budgetValue": 20, "budgetDifference": -9,
      "coveredLineCount": 1, "coveredQty": 10, "offerIds": [3],
      "inviteId": 7, "commentCount": 0, "unreadComments": 0 },
    { "rank": 2, "supplierId": 1, "supplierName": "Etasia Interlinings Ltd.",
      "bidPrice": 1.3333, "totalBidValue": 20, "budgetValue": 40, "budgetDifference": -20,
      "coveredLineCount": 2, "coveredQty": 15, "offerIds": [1, 2],
      "inviteId": 6, "commentCount": 2, "unreadComments": 1 }
  ],
  "invites": [
    { "id": 6, "supplierId": 1, "supplierName": "Etasia Interlinings Ltd.", "source": "offer",
      "hasBid": true, "commentCount": 2, "unreadComments": 1, "created_at": "…" }
  ],
  "matrix": {
    "suppliers": [ { "supplierId": 2, "supplierName": "Tropical Fabrics Inc." },
                   { "supplierId": 1, "supplierName": "Etasia Interlinings Ltd." } ],
    "items": [ { "itemId": 41, "usn": "F1-AAAA", "itemName": "100% Cotton", "itemGroupId": null,
                 "groupCode": "", "qty": 10, "unit": "MTR", "budgetPrice": 2, "budgetValue": 20 },
               { "itemId": 42, "usn": "F1-BBBB", "itemName": "Denim", "itemGroupId": null,
                 "groupCode": "", "qty": 5, "unit": "MTR", "budgetPrice": 4, "budgetValue": 20 } ],
    "itemPrices": [ [1.1, 1.0], [null, 2.0] ],
    "groups": [],
    "groupPrices": []
  },
  "trend": {
    "labels": ["2026-08-01", "2026-08-02"],
    "series": [ { "supplierId": 2, "supplierName": "Tropical Fabrics Inc.", "values": [1.1, 1.1] },
                { "supplierId": 1, "supplierName": "Etasia Interlinings Ltd.", "values": [1.4667, 1.3333] } ]
  }
}
```

### How the figures are calculated (all server-side)

- **Price of an offer** = negotiated price if > 0, else offer price.
- **A supplier's price for a line** = their offer for that USN, else their offer
  for the whole event; a line with neither isn't covered by them.
- `totalBidValue` = Σ price × line qty over covered lines; `budgetValue` = Σ line CS
  value over the same lines; `budgetDifference` = `totalBidValue − budgetValue`
  (**negative = saving**); `bidPrice` = `totalBidValue ÷ coveredQty`.
- **Rank**: `bidPrice` ascending, then supplier name. Only suppliers with at least
  one offer on the event's current lines appear in `suppliers`.
- `summary.source`: `Nominated` / `Non-Nominated` when every line is one or the
  other, `Mixed` otherwise. `itemName` / `category` / `unit` are the lines'
  common value, `""` when they differ (e.g. a multi bid).
- `remainingSeconds`: to `deadline`, frozen while paused, `0` for draft / closed /
  cancelled.
- `matrix.itemPrices[i][s]` is supplier `matrix.suppliers[s]`'s price for
  `matrix.items[i]` (`null` = no bid). `groups` / `groupPrices` are the same per
  item group (qty-weighted average); lines launched without a group have no group
  row, so a pool (USN) multi bid uses `items` and a group bid uses `groups`.
- `trend`: one label per day from the start to today (or the deadline); each
  value is that supplier's `bidPrice` at the end of the day, replayed from the
  price history (`null` before their first bid). Supplier order matches `suppliers`.

---

## 3a. Dart models for the details response

Put them next to `BiddingEvent` / `BiddingOffer` in
`model/sourcing/sourcing_models.dart`, with `fromJson` factories in the same style.
Parsing rules:

- **Numbers:** any number can arrive as an int (`40`) or a double (`40.5`) — read
  with `(json['x'] as num?)?.toDouble() ?? 0`, never `as double`.
- **Nullable:** `startAt`, `deadline`, `pausedAt`, `itemGroupId` can be `null`;
  every `itemPrices` / `groupPrices` cell and every trend value can be `null`
  ("no bid") — keep them `double?`, don't turn them into `0`.
- **Lists** are always present (empty, never `null`).
- **Dates** are RFC 3339 with an offset — `DateTime.parse(s).toLocal()`.

| Class | Fields (JSON key → Dart type) |
|---|---|
| `BiddingDetails` | `event` → `BiddingEvent` (existing model), `summary` → `BidSummary`, `suppliers` → `List<SupplierBid>`, `invites` → `List<BiddingInvite>`, `matrix` → `BidMatrix`, `trend` → `BidTrend` |
| `BidSummary` | `totalBudgetedValue`, `avgBudgetedPrice`, `totalRequiredQty`, `targetPrice`, `bestBidPrice` → `double`; `lineCount`, `groupCount`, `biddingDays`, `invitedSupplierCount`, `bidsReceived`, `offerCount`, `remainingSeconds` → `int`; `itemName`, `category`, `unit`, `source`, `currency`, `status` → `String`; `startAt`, `deadline`, `pausedAt` → `DateTime?`; `paused` → `bool` |
| `SupplierBid` | `rank`, `supplierId`, `coveredLineCount`, `inviteId`, `commentCount`, `unreadComments` → `int`; `supplierName` → `String`; `bidPrice`, `totalBidValue`, `budgetValue`, `budgetDifference`, `coveredQty` → `double`; `offerIds` → `List<int>` |
| `BiddingInvite` | `id`, `biddingEventId`, `supplierId`, `commentCount`, `unreadComments` → `int`; `supplierName`, `source` (`system` / `manual` / `offer`) → `String`; `hasBid` → `bool`; `created_at` → `DateTime` |
| `BidMatrix` | `suppliers` → `List<({int supplierId, String supplierName})>`; `items` → `List<BidMatrixItem>`; `itemPrices` → `List<List<double?>>`; `groups` → `List<BidMatrixGroup>`; `groupPrices` → `List<List<double?>>` |
| `BidMatrixItem` | `itemId` → `int`, `usn`, `itemName`, `groupCode`, `unit` → `String`, `itemGroupId` → `int?`, `qty`, `budgetPrice`, `budgetValue` → `double` |
| `BidMatrixGroup` | `itemGroupId`, `lineCount` → `int`, `groupCode`, `itemName` → `String`, `qty`, `budgetValue` → `double` |
| `BidTrend` | `labels` → `List<String>` (`YYYY-MM-DD`); `series` → `List<({int supplierId, String supplierName, List<double?> values})>` |

`GET …/invites`, `POST …/invites` and `DELETE …/invites/:supplierId` answer
`{"items": [BiddingInvite, …]}`.

---

## 4. Mock → API field map

| UI element (current mock) | Use |
|---|---|
| Stat card "Total Budgeted Value" (`mockActiveBidSummary.totalBudgetedValue`) | `summary.totalBudgetedValue` |
| "Avg. Budgeted price" | `summary.avgBudgetedPrice` |
| "Total Required Qty" | `summary.totalRequiredQty` (+ `summary.unit`) |
| "Total Group/Name" / selected USN count | `summary.groupCount` (multi group) or `summary.lineCount` |
| "Item Name:" / "Category:" | `summary.itemName` / `summary.category` |
| "Source:" | `summary.source` |
| "Target Price:" | `summary.targetPrice` + `summary.currency` |
| "Bidding Timeline:" (`timelineDays`) | `summary.biddingDays` |
| "System Invited Supplier:" | `summary.invitedSupplierCount` (list: `invites`) |
| "Bids Received:" | `summary.bidsReceived` |
| "Bidding Deadline:" | `summary.deadline` |
| "Bidding Status:" | `summary.status` (+ "Paused" when `summary.paused`) |
| Countdown (`_remaining`, preview timer) | `summary.remainingSeconds`, frozen when `summary.paused` |
| Bid On / Bid Off toggle | `POST …/resume` / `POST …/pause`; state = `!summary.paused` |
| Supplier ranking table (`mockActiveBidSuppliers` / `mockSingleGroupBidSuppliers`): Rank, Supplier Name, Supplier Bid Price, Total Bid Value, budget difference | `suppliers[i].rank`, `.supplierName`, `.bidPrice`, `.totalBidValue`, `.budgetDifference` |
| Comments column + red dot (`hasUnreadComments`) | `suppliers[i].inviteId`, `.unreadComments > 0` |
| Price trend chart (`mockActiveBidTrends`, `mockActiveBidTrendLabels`) | `trend.series[*].values`, `trend.labels` (format the dates for display) |
| Multi bid table (`mockMultiBidMatrix`, columns from `mockSingleGroupBidSuppliers`) | rows `matrix.groups` (group bid) or `matrix.items` (USN bid); columns `matrix.suppliers`; cells `matrix.groupPrices` / `matrix.itemPrices` |
| "Bidding Link:" | Build in the app from its own route for this event (there is no supplier-facing bidding page) |

---

## 5. Pause / resume

- `POST /bidding-events/:id/pause` — only for `status: live` and not already
  paused, else `409 illegal_transition`. Sets `pausedAt`.
- While paused: adding / editing / deleting offers answers
  `409 bidding_paused`; the event doesn't close at its deadline; invites can
  still change.
- `POST /bidding-events/:id/resume` — only when paused (else `409`). Clears
  `pausedAt` and moves `endAt` out by how long it was paused.
- Both answer the event (same shape as `GET /bidding-events/:id`) and accept the
  usual `If-Match: <version>` header (stale → `409 version_conflict`).
- `summary.remainingSeconds` is computed when the response is built: for a live
  bid, time left to `deadline` (frozen at the pause moment while paused); for a
  **scheduled** bid it is also time to the deadline, not to the start — show
  "Starts at `startAt`" instead of the countdown when `status == 'scheduled'`.
  Draft / closed / cancelled → `0`.

---

## 6. Invites and comments

**Invites** (`invites[]`, `source` says why):
- `system` — added when the event launches (or goes live on schedule): every
  **active** supplier with a Business Configuration row whose **item category and
  item name both match** one of the event's lines (case and extra spaces ignored).
- `manual` — staff added it (`POST …/invites`).
- `offer` — the supplier's offer was recorded without an invite.
- `DELETE …/invites/:supplierId` → `409 has_offers` while they have offers.

**Comments** — one thread per supplier per event, keyed by the invite id:
- Load: `GET /activities/biddinginvite/{inviteId}?withReplies=true&topLevel=true`
  (parse with the existing `CommentEntry` model).
- Post: `postActivityComment('biddinginvite', inviteId, message, parentId: …)`.
- When the thread is opened (and after posting), call
  `POST /activities/biddinginvite/{inviteId}/read`; refetch details or zero the
  dot locally.
- `unreadComments` counts comments **by other people** newer than your last read
  mark; your own comments never count.
- **Who sees a thread:** comments follow the activity log's read rule — the
  bid's creator, people in the bid creator's group, the comment's author, and
  roles with `activity:read`. Anyone else gets an empty thread and
  `commentCount` / `unreadComments` of `0` (posting still works). If a user says
  "I can't see comments", check their group / role first.

---

## 7. Live refresh (SSE)

Subscribe with the existing `SseClient` (pattern: `providers/live_list_provider.dart`,
`GET /events?topics=…`). These topics are open to any staff user:

| Topic | Event name | Fired when | `id` in the envelope |
|---|---|---|---|
| `bidding_event:all` | `bidding_event.changed` | event saved / launched / paused / resumed / cancelled / goes live / closes | event id |
| `bidding_offer:all` | `bidding_offer.changed` | offer added / edited / deleted | event id |
| `bidding_invite:all` | `bidding_invite.changed` | invite added / removed by staff | event id |

On any of these where `id == the open event's id`, refetch
`GET /bidding-events/:id/details` (debounce ~300 ms). New comments are not pushed
on these topics — refetch after posting, and on screen focus.

The Active Bids List can listen to the same three topics and simply reload its
current page on any event (the `id` tells you which bid changed; a bid that
closes or is cancelled drops out of `status=live`).

---

## 8. Supplier Item Category values (done)

Auto-invites compare the supplier's Business Configuration **Item Category** with
the bid line's category (the cost sheet section code). Both supplier forms —
staff Add/Edit Supplier and the supplier portal's Commercial Info — now offer the
cost sheet's material sections, from `texora360/lib/data/supplier_business_options.dart`:

| Shown | Saved `itemCategory` | Item sub-category options |
|---|---|---|
| Fabric | `fabric` | Add Fabric's categories (Knit Fabric, Woven Fabric, Denim, Sweater, Natural, Synthetic) |
| Stitching Trims | `trim` | material master list categories, section `trim` |
| Finishing & Packing Trims | `packing` | material master list categories, section `packing` |

The supplier details page shows the label. The portal reads the master list from
`GET /supplier-portal/material-master-list?section=`. Matching also accepts the
labels ("Stitching Trims" → `trim`, …). The **Item Name** must still equal the
cost sheet line's item name (case and spacing ignored). Rows saved before this
change (Woven / Knit / Denim / Outerwear) were left as they are; they won't match
until someone picks a new category for them.

---

## 9. Errors you may see

| Status / code | Meaning |
|---|---|
| `404 not_found` | Unknown event / invite / thread |
| `403 forbidden` | Missing `sourcing:bid.write` for a write |
| `409 illegal_transition` | Pause when not live / already paused, resume when not paused, invite change on a closed/cancelled event |
| `409 bidding_paused` | Offer change while paused |
| `409 has_offers` | Taking back an invite whose supplier has offers |
| `400 invalid_supplier` | Inviting a supplier id that doesn't exist |
| `400 invalid_entity` | `…/read` or `…/comments` on an entity type other than `costsheet`, `item`, `biddinginvite` |

---

## 10. Database

Migration `0056_bidding_details` adds `bidding_events.paused_at` and the tables
`bidding_offer_prices` (offer price history), `bidding_invites` and
`comment_reads`, and backfills an invite (`source: offer`) and one price point for
every existing offer. It runs automatically when backend2 starts.

---

## 11. Launch Bidding — "System Suggest Suppliers" popup

Launch Bidding page → **Quotation Overview** card → the blue **System Invited
Supplier** number opens `pages/dev/items_groups/system_suggest_suppliers_popup.dart`.
Today the number is a const (`invited = 10`), the popup lists hard-coded
suppliers, and "Add Now" adds fake offers (`_dummyOffers` / `_addDummyOffers` in
`launch_bidding_page.dart`). The backend for all of it is done.

**What the popup shows**

- **REPEAT ITEMS ORDER, SUPPLIERS** (`repeat`): active suppliers who either
  offered on an *earlier* bidding event for one of this event's items, or have a
  price quotation for one. "Same item" means the same category and item name,
  ignoring case and extra spaces, and a section label such as "Stitching Trims"
  counts as `trim`. An offer for a whole event, with no USN, counts for every
  item of that event. Offers on this event itself don't count. The list is
  ordered latest first and holds at most 50.
- **ALL SUPPLIER** (`all`): one page of every active supplier. Suppliers whose
  Business Configuration matches one of the items come first, then the rest by
  name. These are the suppliers launching the event invites automatically.
- **Add Now:** invites the ticked suppliers through the existing
  `POST /bidding-events/:id/invites` (bid.write). Prices are still entered with
  **Add Supplier**, as offers.

### Request

`GET /bidding-events/:id/supplier-suggestions?search=&page=1&pageSize=50`

- `search` matches the supplier name, ignoring case, and filters **both** lists.
- `page` and `pageSize` page `all` only. The default page size is 50 and the
  maximum is 100.
- Any staff token can call it.
- An unknown event returns `404`. A page below 1 returns `400 invalid_page`.

### Response

```json
{
  "repeat": [
    {
      "supplierId": 2, "supplierName": "Button House", "country": "China",
      "rating": null,
      "categories": ["Stitching Trims"], "itemNames": ["Button", "Snap"],
      "matchesItems": true, "invited": false,
      "repeatFrom": ["bid", "quotation"],
      "lastOfferPrice": 0.3, "lastOfferAt": "2026-10-02T09:15:00Z"
    }
  ],
  "all": {
    "items": [
      { "supplierId": 6, "supplierName": "Cotton Match", "country": "Bangladesh",
        "rating": null, "categories": ["Fabric"], "itemNames": ["100% cotton"],
        "matchesItems": true, "invited": true }
    ],
    "page": 1, "pageSize": 50, "totalCount": 7
  }
}
```

| Field | Meaning |
|---|---|
| `rating` | Always `null`: suppliers aren't rated yet. **Hide the star** when it is null. |
| `categories` | The supplier's Business Configuration item categories, each listed once. Section codes come back as cost sheet labels (Fabric / Stitching Trims / Finishing & Packing Trims); older free-text values such as "Trims" or "Knit" come back as saved. These are the grey chips. |
| `itemNames` | The supplier's Business Configuration item names, each listed once. Use them for extra chips or a tooltip if wanted. |
| `matchesItems` | True when a Business Configuration row matches one of the event's items. |
| `invited` | True when the supplier is already invited to this event. Show it ticked and disabled. |
| `repeatFrom` | Repeat rows only: `bid`, `quotation`, or both. |
| `lastOfferPrice` / `lastOfferAt` | Repeat rows only: the latest past price and when it was given. A bid gives its negotiated price, or the offer price if nothing was negotiated. A quotation gives its approved price, or `null` if it has none. |

A supplier can appear in both lists. The popup already treats ticks by name as
one tick, so key them by `supplierId` instead.

### Dart

Add to `model/sourcing/sourcing_models.dart`:

```dart
class SuggestedSupplier {
  final int supplierId;
  final String supplierName, country;
  final double? rating;
  final List<String> categories, itemNames, repeatFrom;
  final bool matchesItems, invited;
  final double? lastOfferPrice;
  final DateTime? lastOfferAt;
  // fromJson: lists default to const [], lastOfferAt via DateTime.tryParse(...)?.toLocal()
}

class SupplierSuggestions {
  final List<SuggestedSupplier> repeat;
  final SapPage<SuggestedSupplier> all; // same {items,page,pageSize,totalCount} shape
}
```

Add to `services/fetchapi.dart`, next to the bidding calls:

```dart
Future<SupplierSuggestions> fetchSupplierSuggestions(int eventId,
    {String search = '', int page = 1, int pageSize = 50});
    // GET /bidding-events/$eventId/supplier-suggestions?search=&page=&pageSize=
Future<List<BiddingInvite>> addBiddingInvites(int eventId, List<int> supplierIds);
    // POST /bidding-events/$eventId/invites {"supplierIds": [...]} → {"items": [...]}
```

`BiddingEvent` also needs `inviteCount` (section 1, step 1), if it hasn't been
added yet.

### Wiring checklist

1. **Card number:** in `launch_bidding_page.dart`, replace the TEMP
   `const invited = 10` with `event?.inviteCount ?? 0`.
2. **Opening the popup:** in `_openSuggestedSuppliers`, call `ensureSaved()`
   first, as `_addSupplier` does. An unsaved page has no event id yet. Then
   open the popup with `api` and the event id:
   `showSystemSuggestSuppliersPopup(context, api: api, eventId: saved.id)`.
3. **Inside the popup:**
   - Load `fetchSupplierSuggestions` on open, and again with `search` as the
     user types (debounce about 300 ms).
   - Page `all` with "load more", or with pages, using `totalCount`.
   - Drop the `_Supplier` / `_repeatSuppliers` / `_allSuppliers` dummies.
   - Tick by `supplierId`. Rows with `invited: true` start ticked and can't be
     unticked. "Select all" adds only the repeat rows that aren't invited yet.
   - Hide the star when `rating == null`.
   - Show a loading spinner, and an error line with Retry if the request fails.
4. **Add Now:** call `addBiddingInvites(eventId, newlyTickedIds)` (at most 50
   per call) and close the popup returning `true`. Show the button only when
   `canDo(context, PermissionCodes.srcManageBid)` is true; without that
   permission the POST answers `403`.
5. **After Add Now:** reload the event (`api.fetchBiddingEvent(id)` →
   `applyEvent`) so the card's count updates. Then delete `_dummyOffers`,
   `_dummyOfferId`, `_addDummyOffers`, `_shownOffers` (use `_offers` instead)
   and the `offer.id < 0` dummy branches in `_editOffer` and `_deleteOffer`.
   Invited suppliers are not offers: the offers table fills only through
   **Add Supplier**.
6. **Live updates:** inviting publishes `bidding_invite.changed` (section 7).

Backend: `internal/sourcing/suggest.go` (`SuggestSuppliers`) and
`controllers/bidding_details_controller.go` (`GetBiddingSupplierSuggestions`).
Tests: `TestBiddingDetails_SupplierSuggestions`.
