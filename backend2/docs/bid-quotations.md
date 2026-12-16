# Complete Bid List and Approved Quotation List: backend API and frontend wiring

For the developer connecting these Flutter pages to backend2. The backend is complete; the pages still render mock data and their buttons do nothing.

| Page | File | Route today |
|---|---|---|
| Complete Bid List | `lib/pages/dev/bidding/complate_bid/complate_bidding_list_page.dart` | `/dev/complete-bid-list` |
| Complete Bid detail | `lib/pages/dev/bidding/complate_bid/complate_bidding_list_detail_page.dart` | `/dev/complete-bid-list/details?no=` |
| Approved Quotation List | `lib/pages/dev/price_quotation/price_approval_quotation_page.dart` | `/dev/approved-quotation-list` |
| Approved Quotation detail | `lib/pages/dev/price_quotation/price_approval_quotation_details_page.dart` | `/dev/approved-quotation-list/details?no=` |

Backend code:
- `controllers/bid_quotation_controller.go`
- `internal/sourcing/quotation.go` (award rules, re-launch, lists)
- `models/bid_quotation.go`
- migration `0057_bid_quotations`

Every path below is under `/api/v0.1`.

---

## 1. How it works

1. A live bidding event closes at its deadline. It then appears in the **Complete Bid List** with the status "Bid Completed".
2. **Sourcing** opens it and splits each USN line between one or more of the suppliers that bid on it. Each supplier gets a **quantity** and an **approved price**, and a line's quantities must add up to its required qty.
   - **Save Draft** keeps the split. A draft may still be incomplete.
   - **Send for CEO Approval** checks that the split is complete, then sends the quotation to **Audit**.
   - **Re-Launch Bidding** moves the bid's USNs into a new draft event instead. Launch it from Launch Bidding as usual. The old bid leaves this list.
3. **Audit** approves, which passes it to the CEO, or sends it back to Sourcing with a reason.
4. The **CEO** approves it, or sends it back to Sourcing with a reason and/or a **target price** (shown as "CEO set Target").
5. A sent-back quotation is edited and resubmitted by Sourcing. It goes through Audit and the CEO again.
6. Once approved, it leaves the Complete Bid List and appears in the **Approved Quotation List**.

One closed event has at most one quotation. Its number is `PQ-0001` style. Before the first save, the lists show the event code (`BE-0007`) in the Quotation No column.

### Statuses

| `status` | `statusLabel` (show this) | Where it shows |
|---|---|---|
| `00_bq_bid_completed` | Bid Completed (no quotation saved yet) | Complete Bid List |
| `10_bq_draft` | Draft | Complete Bid List |
| `20_bq_audit_review` | Wait for CAV Review | Complete Bid List |
| `30_bq_ceo_review` | Wait for CEO approve | Complete Bid List |
| `15_bq_sent_back` | Sent back by Audit / Sent back by CEO / **CEO set Target** | Complete Bid List |
| `40_bq_approved` | Approved | Approved Quotation List |

Use `statusLabel` as the text. Pick colours from `status`.

---

## 2. Endpoints

| Method & path | Who | Purpose |
|---|---|---|
| `GET /bid-quotations/complete` | staff | Complete Bid List (section 3) |
| `GET /bid-quotations/approved` | staff | Approved Quotation List (section 3) |
| `GET /bidding-events/:eventId/quotation` | staff | The detail page for both lists (section 4) |
| `PUT /bidding-events/:eventId/quotation` | `src_manage_bid` | **Save Draft** (section 5) |
| `POST /bidding-events/:eventId/quotation/submit` | `src_manage_bid` | **Send for CEO Approval** (section 5) |
| `POST /bidding-events/:eventId/relaunch` | `src_manage_bid` | **Re-Launch Bidding**; answers the new draft event (201), also while the quotation is with Audit or the CEO (not once approved) |
| `POST /bid-quotations/:quotationId/audit/approve` | `pq_audit_approve` | Audit approves |
| `POST /bid-quotations/:quotationId/audit/send-back` | `pq_audit_send_back` | Audit sends it back (`comment` required) |
| `POST /bid-quotations/:quotationId/ceo/approve` | `pq_ceo_approve` | CEO approves |
| `POST /bid-quotations/:quotationId/ceo/send-back` | `pq_ceo_send_back` | CEO sends it back (`comment` and/or `targetPrice`) |

**IDs:** the detail, save, submit and re-launch calls take the **event id** (`eventId` on a list row). The Audit and CEO calls take the **quotation id** (`quotation.id` in the detail).

**Responses:** every write except re-launch answers with the refreshed detail (section 4), so you can replace the page's state with it.

**Permission codes** are role template codes. Check them with `canDo(...)` to hide buttons. Better still, use the detail's `actions` flags (section 4), which also take the current status into account.
- `src_manage_bid` = `PermissionCodes.srcManageBid`.
- The four `pq_*` codes are new. Add them to `lib/model/permission/permission_codes.dart`.
- Audit and CEO get the `pq_*` codes by default. ADMIN doesn't get them automatically.

---

## 3. The two lists

`GET /bid-quotations/complete?category=&buyer=&style=&search=&page=1&pageSize=25`
`GET /bid-quotations/approved?…same…`

Paging and filters run on the server. Replace the pages' in-memory filtering and paging with these query parameters.

| Param | Meaning |
|---|---|
| `category` | A line category: a code (`fabric`, `trim`, `packing`, `mis`, `other`) or its label (`Fabric`, `Stitching Trims`, …). Use `filters.categories[].value`. |
| `buyer`, `style` | Exact match, ignoring case. Use the values from `filters`. |
| `search` | Matches the quotation no., the event code or an item name. Use it for the "Order No" dropdown's search too. |
| `page`, `pageSize` | Default 25, max 100. |

```json
{
  "items": [{
    "eventId": 12, "eventCode": "BE-0012", "quotationId": 3, "quotationNo": "PQ-0003",
    "item": "Woven Interlining", "category": "Fabric", "buyer": "RedTape", "style": "ST-77",
    "source": "Nominated", "lineCount": 4,
    "bidCompleteDate": "2026-11-08T10:00:00Z", "eventAttend": 5,
    "status": "20_bq_audit_review", "statusLabel": "Wait for CAV Review", "currency": "USD",
    "approvedDate": null, "csPrice": 0, "approvedPrice": 0, "approvedValue": 0, "approvedSuppliers": []
  }],
  "page": 1, "pageSize": 25, "totalCount": 31,
  "filters": {
    "categories": [{"value": "fabric", "label": "Fabric"}, {"value": "trim", "label": "Stitching Trims"}],
    "buyers": ["RedTape", "CottonCo"],
    "styles": ["ST-77", "ST-80"]
  }
}
```

### Mock to API mapping

| Mock (`_CompleteBidRow` / `_ApprovedRow`) | API field |
|---|---|
| SL | `(page-1)*pageSize + index + 1` |
| quotationNo | `quotationNo` |
| item | `item` ("N items" when the lines differ) |
| category | `category` ("Mixed" when the lines differ) |
| buyer, style | `buyer`, `style` (comma-separated when there are several) |
| source | `source` (Nominated / Non-Nominated / Mixed) |
| bidCompleteDate | `bidCompleteDate`; format it as `20 Apr, 2026` |
| eventAttend | `eventAttend` (suppliers that bid) |
| status | `statusLabel` |
| approvedDate | `approvedDate` (approved list only) |
| csPrice | `csPrice` (budget value ÷ qty) |
| approvedPrice | `approvedPrice`: the awards' quantity-weighted average |
| supplier ("Approve Supplier") | `approvedSuppliers.join(', ')` |

**Filter dropdowns:** build Category, Buyer and Style from `filters`. They list every value in that list, ignoring the current filters.

**Row tap:** navigate by event id, e.g. `/dev/complete-bid-list/details/:eventId` and `/dev/approved-quotation-list/details/:eventId`. The routes currently take `?no=`; change them to take the id.

---

## 4. Detail: `GET /bidding-events/:eventId/quotation`

The response has **everything `GET /bidding-events/:id/details` returns** (see `docs/bidding-details.md`): `event`, `summary`, `suppliers`, `invites`, `matrix` and `trend`. Reuse the Dart models from that work. It also has these fields:

```json
{
  "event": {…}, "summary": {…}, "suppliers": […], "invites": […], "matrix": {…}, "trend": {…},
  "offers": [{ "id": 40, "supplierId": 2, "supplierName": "Delta", "itemId": 7, "usn": "F1-AAAA",
               "offerPrice": 1.8, "negotiatedPrice": 0, "unitPrice": 1.8, "qty": 10,
               "totalValue": 18, "budgetValue": 20, "pnl": -2, "rank": 2,
               "method": "manual", "addedBy": "Sourcing User", … }],
  "costSheets": [{ "itemId": 7, "usn": "F1-AAAA", "costSheetId": 1, "csNumber": "G26-1",
                   "styleNumber": "ST-77", "buyer": "Acme", "itemName": "Woven Interlining",
                   "consumption": 0.5, "requiredQty": 10, "unit": "MTR",
                   "budgetPrice": 2, "budgetValue": 20 }],
  "concernMerchants": [{ "userId": 1, "name": "Joy Sarkar", "role": "Merchandiser",
                         "email": "joy@example.com", "phoneNumber": "+8801700000000",
                         "csNumbers": ["G26-1"] }],
  "status": "15_bq_sent_back", "statusLabel": "CEO set Target",
  "quotation": {
    "id": 3, "code": "PQ-0003", "version": 6, "status": "15_bq_sent_back",
    "statusLabel": "CEO set Target", "targetPrice": 1.4,
    "sentBackByStage": "ceo", "sentBackReason": "Negotiate further",
    "submittedAt": "…", "submittedByName": "…", "auditAt": "…", "auditByName": "…",
    "ceoAt": "…", "ceoByName": "…", "approvedAt": null,
    "awards": [{ "id": 9, "itemId": 7, "supplierId": 1, "supplierName": "Etasia",
                 "offerId": 40, "qty": 6, "approvedPrice": 1.5, "value": 9 }],
    "steps": [{ "action": "submit", "fromStatus": "10_bq_draft", "toStatus": "20_bq_audit_review",
                "comment": "", "targetPrice": 0, "byName": "…", "byRole": "Source", "at": "…" }],
    "awardedQty": 110, "awardedValue": 25.2, "approvedPrice": 0.229
  },
  "actions": { "canSaveDraft": true, "canSubmit": true, "canRelaunch": true,
               "canAuditApprove": false, "canAuditSendBack": false,
               "canCeoApprove": false, "canCeoSendBack": false }
}
```

`quotation` is `null` until the first save.

### Mock to API mapping

| Detail page part | API |
|---|---|
| Total Budgeted Value / Avg. Budgeted price / Total Required Qty | `summary.totalBudgetedValue` / `avgBudgetedPrice` / `totalRequiredQty`; take the unit from `summary.unit` |
| Total Selected USN | `summary.lineCount` |
| Concern Merchant (link + dialog) | `concernMerchants[0]`: name, role, email, phoneNumber. Department and Team Leader aren't stored, so show `-`. If there are several merchants, list them. |
| Quotation Overview: Item Name / Category / Source | `summary.itemName` / `category` / `source` |
| Bidding Deadline / Invited Supplier / Bids Received | `summary.deadline` / `invitedSupplierCount` / `bidsReceived` |
| Bidding Status pill | `statusLabel` |
| Bidding Link | none yet; keep `-` |
| Price trend chart | `trend` (as on the Active Bidding page) |
| "Cost Sheets" table | `costSheets[]`: csNumber, styleNumber, buyer, consumption, requiredQty (+ unit), budgetPrice, budgetValue |
| Supplier table: Rank, Supplier, offer / negotiated price, Offered Value, CS vs Offer | `offers[]`: rank, supplierName, offerPrice, negotiatedPrice, totalValue, pnl. Use `suppliers[]` for the whole-bid ranking. |
| Method pill | Offers are entered by staff, so show "Added by {addedBy}" (`method` is `manual`). |
| Rating | none yet; show `-` |
| Comments | `suppliers[i].inviteId` thread, as on the Active Bidding page |
| Approval timeline (approved detail) | `quotation.steps` |
| Approved supplier per line | `quotation.awards` |

### Buttons

| Button | Show when | Call |
|---|---|---|
| Save Draft | `actions.canSaveDraft` | `PUT /bidding-events/:eventId/quotation` |
| Send for CEO Approval | `actions.canSubmit` | `POST /bidding-events/:eventId/quotation/submit` |
| Re-Launch Bidding | `actions.canRelaunch` | `POST /bidding-events/:eventId/relaunch`, then open Launch Bidding on the returned event id |
| Approve / Send Back (Audit) | `actions.canAuditApprove` / `canAuditSendBack` | `/bid-quotations/:quotationId/audit/approve` / `send-back` |
| Approve / Send Back with target (CEO) | `actions.canCeoApprove` / `canCeoSendBack` | `/bid-quotations/:quotationId/ceo/approve` / `send-back` |
| Export (approved detail) | always | client-side, as today |

---

## 5. Save Draft and Send for CEO Approval

Sourcing needs an editor for the split. For example, show one row per USN, and under it add rows of **supplier**, **qty** and **approved price**. Pick the supplier from the suppliers with an offer for that USN, or with an offer for the whole event. Pre-fill the approved price from that offer's `unitPrice`. Show a running "awarded / required" qty per USN.

```json
PUT /bidding-events/12/quotation
{
  "version": 0,                // quotation.version as loaded; 0 before the first save
  "awards": [
    {"itemId": 7, "supplierId": 1, "offerId": 40, "qty": 6,   "approvedPrice": 1.5},
    {"itemId": 7, "supplierId": 2,                "qty": 4,   "approvedPrice": 1.8},
    {"itemId": 8, "supplierId": 3, "offerId": 41, "qty": 100, "approvedPrice": 0.09}
  ],
  "comment": ""                // optional; kept on the timeline
}
```

**What `awards` does:**
- `awards` replaces every saved award.
- On **submit**, `awards` is optional. If you leave it out, the saved split is submitted.
- On **submit**, `"skipAudit": true` sends the quotation straight to the CEO ("Wait for CEO approve"), past the Audit stage. Without it, a submit goes to Audit first.

**Rules** (each failure answers `400 invalid_awards`, and its message names the USN):
- The supplier has an offer for that USN, or a whole-event offer. If `offerId` is sent, it must be one of those offers.
- `qty` and `approvedPrice` are above 0. There is at most one row per supplier per USN.
- A USN's quantities never exceed its required qty.
- **On submit only:** every USN's quantities add up to its required qty, within 0.001.

**When saving is allowed:** only while the quotation is Draft or Sent back. After submit, a save answers `409 illegal_transition`.

## 6. Audit and CEO

```json
POST /bid-quotations/3/audit/approve      {"version": 4, "comment": "optional"}
POST /bid-quotations/3/audit/send-back    {"version": 4, "comment": "required"}
POST /bid-quotations/3/ceo/approve        {"version": 5, "comment": "optional"}
POST /bid-quotations/3/ceo/send-back      {"version": 5, "comment": "…", "targetPrice": 1.4}
```

- **`version`** is optional. Send it to get `409 version_conflict` if someone acted first.
- **Send-back reason:** a send-back with no reason answers `400 reason_required`. Audit must give a comment. The CEO must give a comment or a target price.
- **Approving at the wrong stage** (e.g. a CEO approve while the quotation is still with Audit) answers `409 illegal_transition`.

Where to show these buttons is up to the product. Today Audit and the CEO would use the Complete Bid detail, which already lists every pending status. The older "Price Approvals" pages (`/dev/price-quotation-approval`) can also be pointed at `GET /bid-quotations/complete` with a status filter on the client.

## 7. Errors

| Answer | When |
|---|---|
| `400 invalid_awards` | The split breaks a rule (section 5); the message says which USN |
| `400 reason_required` | A send-back without a reason |
| `403 forbidden` | The role lacks the code (section 2) |
| `404 not_found` | Unknown event or quotation |
| `409 version_conflict` | Stale `version` |
| `409 illegal_transition` | Wrong status for this action; re-launching after submit; a quotation on an event that isn't closed |

## 8. Live refresh (SSE)

- Every quotation step publishes `bid_quotation.changed` on topic `bid_quotation:all`. Any staff user can subscribe. Refetch the open list or detail when it arrives.
- Re-launch also publishes `bidding_event.changed`.

## 9. Database

Migration `0057_bid_quotations` adds:
- `bid_quotations`
- `bid_quotation_awards`
- `bid_quotation_steps`
- `bidding_events.relaunched_event_id`

It runs automatically when backend2 starts. The old `price_quotations` table is untouched and not used here.
