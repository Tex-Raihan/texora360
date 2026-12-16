# Merchant Dashboard: backend API

This is for the developer wiring the Flutter Merchandising Dashboard (`lib/pages/dev/dashboard/dashboard_page.dart`) to backend2. The backend is done. The page still shows placeholder stat cards, Open Tasks tabs and Order Track rows.

The whole dashboard is **one read**: `GET /api/v0.1/merchant/dashboard`. The Conversation panel's chat has its own routes (section 5, and `docs/direct-messages.md`), as does the cost sheet chat's mark-read POST (section 6).

Backend code:
- `controllers/merchant_dashboard_controller.go`: `GetMerchantDashboard`.
- `internal/merchantdashboard/`: the queries (`Build`), and the mapping from status codes to stages.
- `internal/directchat/`, `controllers/direct_message_controller.go`: the one-to-one chat behind the Conversation panel.
- `controllers/cost_sheet_message_controller.go`: `MarkCostSheetMessagesRead`.

Sample requests are in `endpoint_test/merchant_dashboard_test.http`.

---

## 1. What it covers

| Response key | Dashboard section | Source of truth |
|---|---|---|
| `stats` | the six stat cards | booked orders, POs, cost sheets |
| `costSheets` | Cost Sheet Data | `cost_sheets.status` (IE → Audit → CEO chain) |
| `orders` | Order Breakdown | `orderbook`, `po_orderbook` |
| `priceApprovals` | Price Approval | `items.sourcing_status` (bid quotation stage) |
| `conversations` | Conversation | `direct_messages` (one-to-one staff chat) |
| `costSheetChats` | (the cost sheets' chats, formerly `conversations`) | `cost_sheet_messages` |
| `orderTrack` | Order Track List | cost sheet stage + USN price status |

Each section carries two things:
- **Counts** over everything in scope. Use these for tab badges and "N total".
- **Its first rows**, at most `limit`.

The dashboard does not page. A section's **View All** (or "more rows") should go to that section's existing list page, which has its own search, filters and paging:

| Section | View All target |
|---|---|
| Cost Sheet Data | the cost sheet list |
| Order Breakdown | the Order Book |
| Price Approval | the Price Quotation Approval page |
| Conversation | `GET /conversations` (every person, paged); a row opens `GET /conversations/:userId/messages` |
| Order Track List | the Order Book |

The endpoint only reads. Every action stays on its existing endpoint:
- cost sheet submit and approval
- the PO flow
- bid quotation approvals by Audit and the CEO
- the chat (`GET`/`POST /cost-sheets/:id/messages`)

**Price Approval is a status view.** The merchant sees how far each USN's price has got. Audit and the CEO remain the approvers.

## 2. Request

`GET /api/v0.1/merchant/dashboard?scope=&buyer=&factory=&limit=`

| Param | Meaning |
|---|---|
| `scope` | none: the caller's own cost sheets and orders (`costsheet:view.less`). `all`: everything the caller's groups hold `costsheet:view.all` on, e.g. a Head of Merchant over their merchants |
| `buyer` | exact buyer name, ignoring case and surrounding spaces |
| `factory` | exact factory, ignoring case. It does not narrow either chat section |
| `limit` | rows per section. Default `10`, maximum `50` (a higher value is capped). `400` if not a positive integer |

A caller without the cost sheet view permission gets `403`. Supplier tokens get `403`.

"Booked orders" means live Order Book rows whose status is not a draft: 20, 24, 25 and 26 are left out.

## 3. Response

```json
{
  "stats": {
    "styles": 2, "orderQty": 100, "fobValue": 500, "cmValue": 100,
    "avgSmv": 15, "mcEarningPerDay": 20
  },
  "costSheets": {
    "counts": { "draft": 0, "ie": 1, "audit": 0, "ceo": 0, "sent_back": 1, "approved": 1 },
    "total": 3,
    "items": [{
      "id": 2, "orderBookId": 2, "orderNo": "G26-2", "buyer": "Beta", "style": "ST-2",
      "factory": "HBO", "qty": 100, "fob": 5, "cm": 1, "fobCurrency": "USD", "smv": 10,
      "status": "220_cs_snd_back_audit", "stage": "sent_back", "stageLabel": "Sent Back",
      "sentBackBy": "audit", "sentBackComment": "fix trims",
      "submitdate": "", "ceoSubmittedAt": "", "approvedDate": "",
      "createdAt": "...", "updatedAt": "...", "daysSinceUpdate": 2
    }]
  },
  "orders": {
    "booked": 2, "pendingSizes": 1,
    "items": [{
      "orderBookId": 1, "orderNo": "G26-1", "orderBookNo": "OB-ST-1",
      "styleNum": "ST-1", "buyerName": "Acme", "brand": "", "factory": "APEX", "status": "",
      "colours": ["Red"], "fob": 5, "fobCurrency": "USD",
      "poCount": 2, "poNumbers": ["PO-A", "PO-B"], "orderQty": 150, "fobValue": 750,
      "earliestPcd": "2026-12-20", "shipment": "2027-01-10",
      "poStatus": { "draft": 0, "pendingAudit": 1, "pendingCeo": 0, "approved": 1, "editRequested": 0 },
      "sizeBreakdownPending": false,
      "costSheetId": 1, "costSheetStage": "approved", "createdAt": "..."
    }]
  },
  "priceApprovals": {
    "counts": { "waiting_bidding": 1, "waiting_audit": 0, "waiting_ceo": 1, "approved": 1 },
    "total": 3,
    "items": [{
      "itemId": 31, "costSheetId": 1, "orderBookId": 1, "csNumber": "G26-1",
      "buyer": "Acme", "style": "ST-1", "usn": "F1-AAAA", "category": "fabric",
      "itemName": "Cotton", "description": "Main Fabric", "source": "",
      "costPrice": 1.5, "approvedPrice": 1.2, "currency": "USD",
      "status": "approved", "statusLabel": "Approved", "sourcingStatus": "6340_bq_approved",
      "eventId": 9, "eventCode": "BID-0009", "quotationNo": "PQ-0009"
    }]
  },
  "conversations": {
    "threads": 2, "unreadThreads": 1, "unread": 2,
    "items": [{
      "user": { "id": 265, "code": "GEAL-265", "name": "Mr. Hossain", "role": "Audit", "imageUrl": "https://..." },
      "messageCount": 12, "unreadCount": 2,
      "lastMessage": { "id": 88, "senderId": 265, "mine": false, "preview": "Reference site about...", "hasAttachments": false, "createdAt": "..." }
    }]
  },
  "costSheetChats": {
    "threads": 2, "unreadThreads": 1, "unread": 2,
    "items": [{
      "costSheetId": 1, "orderBookId": 1, "orderNo": "G26-1", "buyer": "Acme", "style": "ST-1",
      "messageCount": 3, "unreadCount": 2,
      "lastMessage": { "id": 3, "senderId": 3, "senderName": "Audit Person", "preview": "thanks", "createdAt": "..." }
    }]
  },
  "orderTrack": {
    "total": 2,
    "items": [{
      "orderBookId": 1, "orderNo": "G26-1", "styleNum": "ST-1", "buyerName": "Acme", "costSheetId": 1,
      "costing": {
        "state": "complete", "stage": "approved", "stageLabel": "Approved",
        "status": "400_cs_ceo_approved", "submittedAt": "...", "approvedAt": "2026-11-20"
      },
      "priceApproval": {
        "state": "in_progress", "totalUsn": 3, "approved": 1,
        "waitingCeo": 1, "waitingAudit": 0, "waitingBidding": 1
      }
    }]
  }
}
```

Lists are always arrays, never `null`. Each section's notes follow.

### `stats`

| Stat | Computed from | Card |
|---|---|---|
| `styles` | count of scoped, live cost sheets (one per sheet, including repeated style names) | No. of Style |
| `orderQty` | the order qty of the POs that count (`models.PoCountsSQL`, as the Capacity Board's confirmed bookings), each colour's `orderQty` once per PO | Order Qty |
| `fobValue` | Σ qty × the PO's FOB, or the order's FOB when the PO has none | FOB value |
| `cmValue` | Σ qty × the order's CM | CM value |
| `avgSmv` | the mean of the orders' SMV, over orders that have one | Avg. SMV |
| `mcEarningPerDay` | the mean of the cost sheets' `financials.mcEarningPerDay`, over sheets that have one | Machine Earning |

### `costSheets`
- Rows are sorted most recently changed first.
- `fob` and `cm` are per piece, as saved on the sheet.
- `sentBackBy` and `sentBackComment` are set only when the stage is `sent_back`.

### `orders`
- Rows are booked orders, newest first.
- `orderNo` is the OAN (the cost sheet number). `orderBookNo` is the Order Book's own number.
- POs are rolled up the way the Order Book lists them: superseded, cancelled and rejected POs are left out. That makes `orderQty` here the listed qty, which can be higher than `stats.orderQty`.
- `shipment` is the earliest PO ship date.
- A PO saved before POs had statuses counts as `approved`.
- `pendingSizes` is the same set of orders as `GET /orderbook/pending-breakdown`, the existing Open Tasks "Order Breakdown" tab.

### `priceApprovals`
- Rows are the USN lines of the caller's CEO-approved cost sheets: the lines Sourcing works on. Revision-log copies are left out.
- Order is newest sheet first, then line order within a sheet.
- `approvedPrice` is `null` until the CEO approves a price for the line.
- `eventId` and `eventCode` are the bid the line is on. `quotationNo` is that bid's quotation. They are `0` or `""` while the line is not on a bid or has no quotation.
- With these, a row can open `/dev/price-quotation-approval/details?...&eventId=` or `/dev/awarded-list/details?no=&id=` directly, without searching for the item.

### `conversations`
- The Conversation panel: one row per person the caller has chatted with one-to-one, the one with the newest message first. Clicking a row opens that conversation (section 5).
- It is the caller's own inbox, so `scope`, `buyer` and `factory` do not apply. `limit` caps the rows; the counts cover every conversation.
- `user.code` is `GEAL-` and the user's id, for the chat header. `user.imageUrl` is `""` when the user has no photo: draw initials.
- **Unread** means messages sent to the caller that they have not read yet.
- `lastMessage.mine` is whether the caller sent it. `preview` is `""` for an attachment-only message, with `hasAttachments` true.

### `costSheetChats`
- This section was `conversations` before the Conversation panel became a one-to-one chat. The shape is unchanged.
- Rows are cost sheets in scope that have chat messages. Threads with unread messages come first, then the rest, each latest first.
- **Unread** means messages from someone else that are newer than the caller's read mark. The caller's own messages never count.
- `preview` is the first 140 characters, followed by `…` when cut.

### `orderTrack`
- Rows are the same orders as `orders.items`, in the same order. `total` equals `orders.booked`.
- Only the first two columns of the widget are tracked: Costing Submitted and Price Approval. PI, Supplier PO and the later columns have no backend yet, so keep drawing them as pending.

## 4. Stage vocabularies

### Cost sheet `stage`

| stage | statuses | label |
|---|---|---|
| `draft` | 100, 125, empty | Draft |
| `ie` | 101, 150, 126 (legacy) | With IE |
| `audit` | 201, 250 | With Audit |
| `ceo` | 301, 350 | With CEO |
| `sent_back` | 120, 220, 320. `sentBackBy` = `ie` / `audit` / `ceo` | Sent Back |
| `approved` | 400, 127 (legacy) | Approved |

### USN price `status`

These match the Flutter `PriceQuotationStatus` enum.

| status | `items.sourcing_status` | label |
|---|---|---|
| `waiting_bidding` | anything else: in the pool, in a group, on a bid, a draft or sent-back quotation | Waiting for bidding |
| `waiting_audit` | `6320_bq_audit_review` | Waiting for the Audit |
| `waiting_ceo` | `6330_bq_ceo_review` | Waiting for the CEO |
| `approved` | `6340_bq_approved` | Approved |

### Order Track step `state`

These map onto the widget's icons. `complete` is a tick, `in_progress` and `sent_back` are warnings, and `pending` is pending.

| Step | `pending` | `in_progress` | `sent_back` | `complete` |
|---|---|---|---|---|
| `costing` | no sheet, or a draft | with IE, Audit or the CEO | sent back | approved |
| `priceApproval` | sheet not approved, or no USNs | some USNs not approved | – | every USN approved |

## 5. The Conversation panel's chat

Full reference: `docs/direct-messages.md`.

| Call | Endpoint |
|---|---|
| list (search, more rows) | `GET /conversations?search=&limit=&cursor=` |
| open a person's chat | `GET /conversations/:userId/messages?q=&limit=&cursor=` |
| send | `POST /conversations/:userId/messages` with `{ "message": "...", "attachments": [{ "url": "...", "name": "...", "contentType": "image/png", "size": 1234 }] }` |
| mark read (on opening) | `POST /conversations/:userId/read` |
| live updates | `GET /events/notifications`, events `direct_message.created` and `direct_message.read` |

## 6. Marking a cost sheet chat read

`POST /api/v0.1/cost-sheets/:id/messages/read`

- **Request:** no body.
- **Response:** `{ "costSheetId": 1, "lastReadAt": "..." }`.
- **Who may call it:** anyone who may read the sheet's chat.
- **Effect:** clears that thread from the dashboard's `costSheetChats` unread counts, until someone else posts again.
- **Storage:** the mark is kept in `comment_reads` with `entity_type = 'costsheet_chat'`, separate from the sheet's activity-comment read mark.

Call it when the merchant opens a thread. The thread itself uses the existing endpoints:

| Call | Endpoint |
|---|---|
| read | `GET /cost-sheets/:id/messages?limit=&cursor=` |
| reply | `POST /cost-sheets/:id/messages` with `{ "message": "..." }` |
| live updates | SSE topic `costsheet:<id>`, event `cost_sheet.message_created` |

## 7. Not included

- No paging or per-section filtering on the dashboard. The list pages own those.
- No merchant approve or reject step on prices; this is a status view only.
- No numbered migration. The cost sheet chat read mark reuses `comment_reads`; `direct_messages` is created by AutoMigrate.
- The KPI donuts (PCD and Shipment on-time), the risk breakdown and Process Bottlenecks are not covered.
