# Supplier portal bidding pages: backend API

For the developer connecting the supplier portal's bidding pages
(`texora360/lib/external_supplier/portal/`) to backend2. The backend is done;
the pages still render the mock data in `portal/data/`.

Backend code: `controllers/supplier_portal_bids_controller.go` (the three lists)
and `controllers/supplier_portal_bid_details_controller.go` (one bid and the
supplier's own bid on it), routes in
`routes/routes.go` (the `/supplier-portal` group), tests in
`controllers/supplier_portal_bids_controller_test.go`. The opt-out columns
(`models.BiddingInvite.OptedOutAt` / `OptOutReason`) are added by AutoMigrate
at boot (`config/database.go`), not by a numbered migration.

The Dashboard is at the end (section "Dashboard"), in
`controllers/supplier_portal_dashboard_controller.go`.

## Who can call it

- A signed-in user with the **Supplier** role (staff tokens get `403`).
- Their supplier must be **approved** (`32_supplier_active`); otherwise every
  call answers `403 not_approved`.
- A supplier only sees a bidding event that is `scheduled`, `live` or `closed`
  **and** that it is invited to (or has an offer on). Any other id answers `404`.
- Responses never contain staff-only figures (CS budget prices or values, CS
  numbers, the nominated supplier).

All paths are under `/api/v0.1`. `:id` is the bidding event's numeric id; show
`bidId` (the event code, e.g. `BE-0007`) to the user.

## Endpoints

| Method & path | Page | What it does |
|---|---|---|
| `GET /supplier-portal/bids/waiting` | Waiting for Bidding | Scheduled or live bids I'm invited to, haven't bid on and haven't opted out of |
| `GET /supplier-portal/bids/opted-out` | Opted-out list | Invitations I declined |
| `GET /supplier-portal/bids/active` | Active Bidding | Live bids I've bid on, with my rank |
| `GET /supplier-portal/bids/:id` | Bid Details and Active Bidding details | One bid, with lines, ranking and allowed actions |
| `PUT /supplier-portal/bids/:id/offer` | Join / Revise bid | `{"price": 1.25, "currency": "USD"}`. `201` when joining, `200` when revising. Answers the detail. |
| `DELETE /supplier-portal/bids/:id/offer` | Withdraw bid | Answers the detail |
| `POST /supplier-portal/bids/:id/opt-out` | Opt out | `{"reason": "…"}` (optional, max 500 chars). Answers the detail. |

Lists are sorted by deadline, soonest first. Each list answers `{"items": [row, …]}`.

### Rules for the writes

- Bidding is open only while the event is **live and not paused**. Otherwise:
  - `409 bidding_not_started` while it is scheduled;
  - `409 bidding_paused` while staff have paused it;
  - `409 illegal_transition` once it is closed.
- `price` must be > 0 (`400 invalid_price`). `currency` may be left out; if
  sent, it must be the event's currency (`422 invalid_currency`). Bids are
  per unit, for all of the bid's lines.
- Joining needs an invitation (`403 not_invited`). Joining also takes back an
  earlier opt-out.
- Revising replaces any price staff negotiated: the new price is the one ranked.
- Withdraw with no bid: `404 no_bid`.
- Opt out is refused while I have any offer (`409 has_bid`; withdraw first) or
  once the bid has closed (`409 bidding_ended`).

The supplier's bid is an ordinary bidding offer for the whole event, so staff
see it on Launch Bidding, Active Bidding details (ranking, price trend) and the
Complete Bid List like any other offer. Each join/revise/withdraw publishes the
usual `bidding_offer` SSE change; an opt-out publishes `bidding_invite`.

## Row (all three lists, and the top of the detail)

```json
{
  "id": 12, "bidId": "BE-0012", "status": "live", "paused": false,
  "buyer": "Acme", "category": "Fabric", "itemName": "100% Cotton",
  "quantity": 10, "unit": "MTR", "lineCount": 1,
  "targetPrice": 1.9, "currency": "USD",
  "startAt": "2026-08-01T10:00:00+06:00", "endAt": "2026-08-04T10:00:00+06:00",
  "deadline": "2026-08-04T10:00:00+06:00", "remainingSeconds": 259200,
  "invitedSuppliers": 2, "responseSuppliers": 1, "lowestPrice": 1.2,
  "myRank": 1, "myLastBidPrice": 1.2,
  "optedOutAt": null, "optOutReason": ""
}
```

- `category` is `"Mixed"` and `itemName` is `"N items"` when the bid has several
  different lines. `buyer` lists several buyers comma-separated.
- `myRank` is `0` when I haven't bid.
- `remainingSeconds`: start the countdown from it and tick locally; it is frozen
  while `paused`.

## Detail (`GET /supplier-portal/bids/:id`)

Everything in the row, plus:

```json
{
  "source": "Non-Nominated",
  "postedOn": "2026-08-01T10:00:00+06:00",
  "company": { "name": "GoodEarth Apparel Limited", "address": "" },
  "lines": [{
    "itemId": 41, "usn": "F1-AAAA", "itemName": "100% Cotton", "description": "Main Fabric",
    "category": "Fabric", "buyer": "Acme", "quantity": 10, "unit": "MTR",
    "spec": [{ "key": "compositions", "label": "Compositions", "value": "100% Cotton" },
             { "key": "gsm", "label": "GSM", "value": "180" }]
  }],
  "testRequirements": [], "certificates": [],
  "paymentTerms": "Wire Transfer (TT)", "deliveryDate": "2027-01-13", "deliveryAddress": "", "note": "",
  "attachments": [{ "name": "F1-AAAA image", "url": "https://…" }],
  "invited": true,
  "myOffer": { "offerId": 7, "price": 1.2, "negotiatedPrice": 0, "unitPrice": 1.2,
               "currency": "USD", "submittedAt": "…", "updatedAt": "…" },
  "suppliers": [
    { "rank": 1, "supplierName": "Etasia", "country": "Bangladesh",
      "bidPrice": 1.2, "totalValue": 12, "isLowest": true, "isMine": true },
    { "rank": 2, "supplierName": "Tropical", "country": "India",
      "bidPrice": 1.4, "totalValue": 14, "isLowest": false, "isMine": false }
  ],
  "actions": { "canBid": false, "canRevise": true, "canWithdraw": true, "canOptOut": false }
}
```

- Show the buttons from `actions`; they already take the status, pause and
  opt-out into account.
- `myOffer` is `null` until I bid.
- `spec` holds the same fields as the USN Pool's Status popup for that line's
  category, with `value` `""` when nothing is recorded.
- `deliveryDate` (`YYYY-MM-DD`) is the earliest PCD date in the Order Breakdown
  of every cost sheet on the bid, less 7 days. It follows the Order Breakdown
  until the bid goes live, then stays. It is `""` with no PCD date; never show
  `deadline` in its place.
- `paymentTerms` is the cost sheet's Payment Term (the buyer's term when the
  sheet has none stored), comma-separated when the lines differ.
- **Not stored anywhere yet**, so always empty: `testRequirements`,
  `certificates`, `deliveryAddress`, `note`, and the company `address`.

## Mock to API mapping

| Mock model (portal/models) | API |
|---|---|
| `WaitingBid` (waiting and opted-out lists) | row: `bidId`, `buyer`, `category`, `itemName`, `quantity`, `unit`, `startAt`, `endAt`, `deadline`, `invitedSuppliers` |
| `ActiveBid` | row: + `myRank`, `myLastBidPrice`, `lowestPrice`, `responseSuppliers` |
| `BidDetail` | detail: `targetPrice` + `currency`, `lines[].description`, `lines[].spec` (composition, counts, construction, GSM, width, dye, finish, shrinkage, yarn count, UM), `testRequirements`, `certificates`, `paymentTerms`, `deliveryDate`, `deliveryAddress`, `note`, `attachments` |
| `SupplierBidding` | `suppliers[]` |
| `ActiveBidCompany` | `company.name`, `company.address`, `postedOn` |
| Bid price card "Join" | `PUT …/offer` |
| Revise / Withdraw dialogs | `PUT …/offer` / `DELETE …/offer` |
| Opt-out | `POST …/opt-out` |

Navigate by the numeric `id` (`/supplier/waiting-for-bidding/details?id=12`),
not by the `bidId` code.

## Dashboard

| Method & path | Dashboard part |
|---|---|
| `GET /supplier-portal/dashboard` | Header name, the six KPI cards, "Current Price Bidding Items", "Approved prices List" |
| `GET /supplier-portal/notifications` | The Notifications panel (and the header bell's dot: `hasUnread`) |
| `POST /supplier-portal/notifications/read` | "Mark all read" — answers `{"lastReadAt": "…"}` |

Same access rules as the bids: an approved supplier only.

### `GET /supplier-portal/dashboard`

```json
{
  "supplierName": "Etasia Interlinings Ltd.",
  "kpis": [
    { "key": "biddingInvitations", "label": "Bidding invitations", "value": 3, "upcoming": false },
    { "key": "approvedPrices", "label": "Approved prices", "value": 4, "upcoming": false },
    { "key": "bookingsToAction", "label": "Bookings to action", "value": 0, "upcoming": true },
    { "key": "piAwaitingApproval", "label": "PI awaiting approval", "value": 0, "upcoming": true },
    { "key": "openLcs", "label": "Open LCs", "value": 0, "upcoming": true },
    { "key": "paymentDue", "label": "Payment due to you", "value": 0, "upcoming": true }
  ],
  "biddingItems": [ /* up to 5 rows, exactly as GET /bids/waiting (deadline first) */ ],
  "approvedPrices": [{
    "quotationId": "PQ-0003", "eventId": 12, "bidId": "BE-0012",
    "buyer": "Acme", "category": "Fabric", "itemName": "100% Cotton", "usn": "F1-AAAA",
    "factory": "GEAL", "unitPrice": 1.2, "currency": "USD", "totalQty": 6000, "unit": "MTR",
    "totalValue": 7200, "approvedAt": "2026-11-11T18:09:00+06:00",
    "status": "awaiting_booking", "statusLabel": "Awaiting booking"
  }]
}
```

- **`upcoming: true`** marks a figure whose module isn't built yet (bookings,
  PI, LC, payments): `value` is 0. Show "Upcoming" (or "–") on those cards.
- **Bidding invitations** is the number of rows in Waiting for Bidding;
  `biddingItems` are its first 5. The ✓ button is Join (`PUT /bids/:id/offer`),
  ✗ is Opt out (`POST /bids/:id/opt-out`); the countdown starts from
  `remainingSeconds`.
- **Approved prices** is one row per line awarded to me on a quotation the CEO
  approved, newest first (up to 10; the KPI counts all). `status` is always
  `awaiting_booking` until bookings are built.
- The header subtitle ("Welcome back!") is fixed text in the app.

### `GET /supplier-portal/notifications`

```json
{
  "items": [
    { "id": "invite-7", "type": "bid_invitation", "title": "Bid invitation.",
      "message": "BE-0012 100% Cotton: bidding closes 8 Aug 2026.",
      "createdAt": "…", "isRead": false, "eventId": 12 },
    { "id": "award-PQ-0003-0", "type": "price_approved", "title": "Price approved.",
      "message": "100% Cotton at USD 1.20 for 6,000 MTR was approved (PQ-0003).",
      "createdAt": "…", "isRead": true, "eventId": 12 },
    { "id": "account", "type": "account_approved", "title": "Account approved.",
      "message": "Your supplier account was approved. You will now receive bidding invitations.",
      "createdAt": "…", "isRead": true, "eventId": 0 }
  ],
  "hasUnread": true,
  "lastReadAt": "…"
}
```

- Built from what happened to the supplier: bid invitations, approved prices
  its account's approval and bookings (`material_booking`); newest first, at
  most 30. PI / LC notifications come with those modules.
- A notification is unread until "Mark all read" is pressed after it
  happened (kept per login in `comment_reads`, entity type
  `supplier_notifications`). Open the bid from `eventId` when it is not 0.

### Mock to API mapping

| Mock (portal/data) | API |
|---|---|
| `mockSupplierKpis` | `kpis[]` (`label`, `value`; `upcoming` for the not-built ones) |
| `mockPriceBiddingItems` (`PriceBiddingItem`) | `biddingItems[]`: `bidId`, `buyer`, `category`, `itemName`, `deadline` |
| `mockApprovedPrices` (`ApprovedPrice`) | `approvedPrices[]`: `quotationId`, `buyer`, `category`, `itemName`, `factory`, `unitPrice`, `totalQty`, `unit`, `approvedAt`, `status` |
| `mockNotifications` (`NotificationItem`) | `GET /notifications` `items[]`: `id`, `title`, `message`, `createdAt`, `isRead` |
| `SupplierNotificationsProvider.markAllRead` | `POST /notifications/read` |
| Header title ("Etasia Interlinings Ltd.") | `supplierName` |

## Material bookings

The bookings the merchandiser made with the supplier (Materials Booking in the
staff app). A supplier reaches only its own; another supplier's is a 404.

| Method | Path | |
|---|---|---|
| GET | `/supplier-portal/material-bookings/list` | listquery list, with `/values` and `/export` |
| GET | `/supplier-portal/material-bookings/:id` | one booking |
| POST | `/supplier-portal/material-bookings/:id/confirm` | accepts it |
| POST | `/supplier-portal/material-bookings/:id/reject` | `{"reason": "..."}`, required, at most 500 characters |

- `status` is `Waiting for Confirmation`, `Confirmed` or `Rejected`. Only a
  waiting booking can be answered, once: a second answer is a 409
  `already_answered`.
- A rejected booking's qty goes back to the line's balance, and the
  merchandiser sees the reason on Create Booking.
- `/supplier-portal/bookings/list` is older and different: it lists the
  supplier's approved prices, not these bookings. The dashboard's
  `bookingsToAction` and `awaiting_booking` do not read bookings yet.

## PI submissions

The PIs (proforma invoices) a supplier issues for the bookings it confirmed:
one PI for one booking, or a bulk PI for several. A supplier reaches only its
own.

| Method | Path | |
|---|---|---|
| GET | `/supplier-portal/pi-submissions/list` | its confirmed bookings, each with its PI; listquery list, with `/values` and `/export` |
| GET | `/supplier-portal/pi-submissions/bookings` | confirmed bookings no PI is for yet |
| POST | `/supplier-portal/pi-submissions` | saves a new PI: a draft, or sent with `"submit": true` |
| GET | `/supplier-portal/pi-submissions/:id` | one PI |
| PUT | `/supplier-portal/pi-submissions/:id` | saves, or sends, a draft or a returned PI |

- A booking's `piStatus` is `Pending PI`, `Draft`, `Submitted`,
  `Returned` (with `returnReason` on the PI) or `Approved`. A booking is
  on one PI at most, drafts included (409 `booking_has_pi`).
- A draft may be incomplete; only its supplier sees it. A sent PI can't be
  changed (409 `already_submitted`).
- The price is the booking's approved price, never the supplier's input. The PI
  qty can be less than the booked qty, not more. All bookings on a PI share one
  currency.
- The PI number is unique per supplier, whatever the case (409
  `pi_number_taken`).
- A document's `url` must be a file the same login uploaded through
  `/supplier-portal/upload`.
- Sending writes one `pi` record per item (replaced when a returned PI is sent again), which is what
  PI Management (`/pis/list`) reads. Charges are only on the PI itself, not in
  those records' value. The cost sheet's PI price, qty and value are not filled.
- See "PI approval" below for what happens next.

### PIs entered by staff

Some suppliers take the order in their own ERP or email the PI. Staff enter
those on Add PI (`controllers/staff_pi_controller.go`), with or without a
booking. All three calls need a staff login; the first two cover the cost
sheets the caller may see.

| Method | Path | |
|---|---|---|
| GET | `/supplier-pis/awaiting` | bookings without a PI, and (`bookingId` 0) what is left to book per approved supplier; `?pi=<id>` adds what that PI is for, to correct it |
| POST | `/supplier-pis` | enters a PI; it is submitted at once, there is no draft |
| PUT | `/supplier-pis/:id` | corrects one that was returned, and submits it again |
| GET | `/supplier-pis/:id` | a submitted PI, from either side (a supplier's draft is a 404) |

- An item needs a CEO-approved price, CAD approval, and that supplier among its
  approved ones, as for a booking.
- Required: supplier, PI number, PI date, receive date, `receivedVia` (`email`,
  `supplier_erp`, `other`), payment term, and the qty and value of each item.
- The PI's own price and qty are kept, even over the approved price or the
  balance; the approved price is stored next to them.
- The qty of a PI without a booking counts as booked, so the same goods are not
  booked again. The Materials Booking detail lists such PIs in `directPis`.
- A booking still waiting on the supplier is confirmed by entering its PI. A
  rejected booking, or one with a PI (409), is refused.
- The supplier sees the PI on its booking, without `remarks`. It does not see a
  PI without a booking.

## PI approval

Every submitted PI goes to Audit, then to the CEO
(`controllers/supplier_pi_approval_controller.go`, the PI Approvals page).

| Method | Path | Needs | |
| --- | --- | --- | --- |
| GET | `/supplier-pis/approvals` | | the PIs waiting for the caller, oldest first |
| POST | `/supplier-pis/:id/audit/approve` | `pi:audit.approve` | on to the CEO |
| POST | `/supplier-pis/:id/audit/return` | `pi:audit.return` | |
| POST | `/supplier-pis/:id/ceo/approve` | `pi:ceo.approve` | approved, final |
| POST | `/supplier-pis/:id/ceo/return` | `pi:ceo.return` | |

- The body is `{revision, comment}`. A return needs a comment. `revision` is the
  PI's as the approver saw it: if it was corrected since, the answer is a 409.
- Staff see `Pending Audit`, `Pending CEO`, `Approved` or `Returned`. A supplier
  sees `Submitted` until the decision, and only the reason of a return, never
  the approvers or their comments.
- Who made the PI corrects it: the supplier in its portal, or staff (PUT
  `/supplier-pis/:id`) for one they entered. It then starts over at Audit, also
  when the CEO returned it.
- A returned PI keeps its booking, or its share of the item's balance.
- Every submission and decision is kept in `supplier_pi_steps`.
- Audit and the CEO hold their own permissions by default; ADMIN does not, as
  for cost sheets, POs and quotations.
- The approval notifies nobody and fills nothing on the cost sheet.
