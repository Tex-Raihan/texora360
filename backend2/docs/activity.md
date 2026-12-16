# Activity log (audit trail)

Every mutation of an audited record writes one row to `activities`
recording **who** changed **what**, **when**, and — in full — **which field
changed from what to what**. It is the backend2 equivalent of backend's
`activities` table (`backend/model/activity.go`,
`backend/controllers/activity_controller.go`), rebuilt on backend2's own
machinery; backend's separate `assign_activities` table and its
client-written `POST /assign-activities` route are deliberately **not**
ported.

## Why a new table, given `record_revisions` exists

Two things already track writes, and neither answers the question this one
does:

| | What it stores | Why it's not enough |
|---|---|---|
| `record_revisions` (`internal/platform/dbmodel/concurrency.go`) | per version: the **names** of the fields a write changed, plus the actor | no values — it can't say what a field changed *to*. It exists to decide whether a stale write conflicts, and that only needs names. |
| SSE `<resource>.changed` (`controllers/sse_publish.go`) | the resource's current summary DTO | not persisted at all; a client not connected at the moment of the publish never sees it. |
| **`activities`** | the full field-level change list, with old and new values, plus a human-readable sentence | — |

backend's `CompareEntities` is not ported either: it walked top-level struct
fields with `reflect.DeepEqual` and then discarded everything except
`Status` (`// Skip all other fields (this prevents numeric field changes
from being logged)`), so it never actually recorded detail.

## The diff

`internal/platform/activity` is a domain-free package: it diffs two JSON
snapshots of a record and formats the result.

- **It runs on the record's JSON, not its Go struct.** Field names then
  match what the API and the frontend already use, and a jsonb column
  (`datatypes.JSON` / `JSONType[T]` — `Order`, `Financials`, the PO matrix)
  is walked into rather than stored as one opaque blob.
- **Leaf level.** An unchanged field costs nothing. One moved cell in a
  300-field cost sheet records one change.
- **Paths.** `status`, `order.status`, `financials.fob`,
  `items[id=812].price`, `childId[0]`.
- **Arrays are matched by `id` when every row on both sides has one**, so
  reordering a grid is not reported as every row having been rewritten, and
  a path stays stable across saves. Arrays without ids (string/number
  lists, unsaved rows carrying id 0) fall back to position.
- **Actions.** `added` / `removed` / `updated`. A leaf going `"" -> "A4"`
  reads as added rather than "updated from ''". Numeric `0` and `false` are
  real values: `0 -> 5` is an update.
- **Skipped fields.** The housekeeping columns every write touches by
  definition (`updatedAt`, `version`, `updatedByName/Role`, `ouId/ouGid`,
  `createdAt`, …), at any depth. Who/when/which-version are their own
  columns on the activity row, so nothing is lost.
- **Redacted fields.** `password*`, `*token`, `secret`, `otp` — the change
  is recorded, the values never are.
- **Bounded.** One side of one change is capped at 4 KB (`Truncated: true`
  when cut); one mutation stores at most 200 changes, with the rest counted
  in `overflow`. Without this, a single cost-sheet PUT (header + items +
  order break + feasibility + financials) could write a multi-MB row.
- **A write that changed nothing recordable is not logged at all** — no
  no-op feed rows. A create, a delete and a failed write are always logged,
  since "this happened" is itself the information.

## The `before` snapshot (the subtle part)

`GenericService.Update`/`Patch` do `before := *existing` — a **shallow**
struct copy — and then `json.Unmarshal` the request body onto `existing`.
`encoding/json` writes into the existing backing array of a slice field and
into the existing map of a map field, so that copy **shares memory with the
row being overwritten**: a diff built from it would report the *new* value
as the old one, for exactly the nested jsonb fields where detail matters
most.

So the before side is always captured as JSON *before* any overlay —
`activity.Snapshot(row)`, via `GenericService.auditSnapshot`. Every
hand-written controller does the same thing at the same point (see
`cost_sheet_controller.go`'s `UpdateCostSheet`/`PatchCostSheet`). There is a
regression test for it: `TestSnapshotIsTakenByValue`.

## Writers

`controllers/activity_log.go` is the one place that turns a mutation into a
row — the same role `sse_publish.go` plays for events.

- **Generic models** (Item, PI, PriceQuotation, ReviewInformation,
  FeasibilityModel, FeasibilitySubModel, OrderBreak, ItemSets, OrderBook,
  PoOrderBook, OrderProjection) are wired with one line each in
  `controllers/registry.go`, through
  `dbmodel.GenericService.OnActivity` — a second hook alongside `OnChange`,
  because an audit row needs the request context (for the actor) and the
  pre-overlay snapshot, neither of which `OnChange` carries.
- **Hand-written controllers** call `logRequestActivity` directly: CostSheet
  (including the order-cost-sheet save and its row add/update/delete
  endpoints), Buyer, Factory, Efficiency, EfficiencyOther, Monthly
  Capacity/Performance, Factory Configuration.
- RBAC's own Role/Permission/Group/Assignment are **not** audited here, same
  as they get no SSE events: grant and membership changes are recorded by
  the access controller's own audit.
- **Timing.** The row is written after the mutation's transaction commits
  (that is when the hook fires). A process dying in the gap loses the log
  line but keeps the data — the right way round. Writing inside the
  transaction would let a failing audit insert roll back a legitimate save.
  A failed insert is logged via `slog` and never fails the request, which
  has already succeeded.

### Records that aren't a single row

Monthly Capacity / Monthly Performance save a whole `(factory, year)` grid
in one PUT, and a factory configuration spans two tables. Those are keyed on
the **factory** id with the year in `metadata`, and the diff is over the
whole month set — so a single cell shows up as
`[id=41].workingDays`. See `logMonthGridActivity`.

## Schema

`models.Activity` (`models/activity.go`), table `activities`. There is **no
migration file**: the table is created by the `AutoMigrate` list in
`config/database.go`, which is where backend2 puts schema that needs no
backfill or down path. Indexes are struct tags —
`(entity_type, entity_id)` composite, plus `action`, `actor_user_id`,
`ou_gid`.

| column | meaning |
|---|---|
| `entity_type`, `entity_id` | the audited record. `entity_type` reuses the existing resource vocabulary (`costsheet`, `item`, `orderbook`, … — `dbmodel.ResourceName[T]()`, the SSE topics and `record_revisions` all use the same names) |
| `entity_label` | how the record identified itself at the time (order no., USN, factory name), so the feed stays readable after a rename or delete |
| `action`, `status` | `create`/`update`/`patch`/`delete`; `success`/`failed` |
| `message` | the one-line sentence, for display only |
| `comment_title` | the subject a comment was written under, when the screen that posted it asks for one (see "Comments and replies"). Empty on an audit row |
| `changes` | **the full change list** (jsonb): path, field, action, oldValue, newValue |
| `changed_fields`, `change_count`, `overflow` | the distinct top-level fields touched, for filtering; the counts |
| `actor_user_id`, `actor_name`, `actor_role` | denormalized on purpose — a row must still read correctly after the user is renamed or removed. `actor_role` is `users.role`, i.e. the token's claim: what the request was **authorized** under |
| `actor_group_id`, `actor_group_name`, `actor_group_role` | the role the actor had been **assigned** through a group (`rbac.GroupMember`), looked up when the row is written — see "Two roles" below |
| `record_version` | the version of the audited record this write produced, tying the row to its `record_revisions` counterpart |
| `ou_id`, `ou_gid` | the **audited record's** owner and group, not the actor's — this is what read access is scoped by |
| `metadata` | route, requested fields, and anything endpoint-specific (e.g. `year`, `orderBookId`) |

## Two roles, because backend2 has two

A row records both, and they can legitimately disagree:

| | Where it lives | When it changes |
|---|---|---|
| `actor_role` | `users.role`, carried in the JWT's `role` claim | only when the user's next login or token refresh re-issues their claims |
| `actor_group_role` | `rbac.GroupMember.Role` (the role an admin assigns on the role-permission screen) | immediately, on the admin's edit |

The request was authorized under `actor_role` — that is the one
`rbac.Cache.Has(claims.Role, ...)` checks. `actor_group_role` is what an
administrator believes the person's role to be. Recording only the claim
would mean the log kept reporting a role an admin had already changed;
recording only the group role would misreport what the write was actually
allowed by. The group role is read on the write path with one indexed
single-row query (`rbac.PrimaryMembership`).

A user in several groups has one picked (earliest-joined). Claims don't
carry a group yet, so there is no "the group this request was made in" to
consult — the same simplification `AccessPolicy.OwnerGroup` already makes
when stamping a new row's group.

## Changing a user's role

`PATCH /api/v0.1/users/:id/role {"role": "IE"}`, plus `GET /users` and
`GET /users/:id` — all three need `user:manage`. See
`controllers/user_controller.go`.

This did not exist before: nothing in backend2 could change `users.role`. It
was set once at registration to `"Merchandiser"` (auth.go's
`defaultRegisterRole`) or by the RBAC seed/backfill, so a user kept their
registration role forever while admins edited an entirely different field
(the group role).

**When it takes effect.** The role lives in the user's already-issued access
token, and `authz.AuthMiddleware` deliberately never reads the database on
the request path. `AccessTokenTTL` is **3 days**, so an outstanding token
keeps asserting the old role until it expires. The handler therefore revokes
the user's refresh tokens — the session cannot be *extended* under the old
role — and says so in its response. Closing the window completely needs a
token-invalidation check in the middleware (e.g. rejecting tokens issued
before a per-user "credentials changed at" timestamp), which is a deliberate
change to that no-DB-reads design and is **not** done. For an urgent
demotion, treat this as "revoke, then have them log in again".

The role must be one of the seeded `rbac.Role` rows (422 otherwise), so a
typo cannot leave an account holding a role nothing is ever granted to.

## Access changes in the feed

Membership, role-permission and sharing changes are mirrored into
`activities` as well as `rbac.AccessAudit`, so one feed answers "who changed
what" including who changed someone's access:

| what changed | recorded against |
|---|---|
| role permission granted / revoked | `role/<id>`, labelled with the role's name |
| group permission granted / revoked | `group/<id>` |
| group created / renamed / moved / deactivated | `group/<id>` |
| cost sheet shared / share revoked | `costsheet/<id>` — so a sheet's history shows it being shared, next to the edits that followed |
| a user's `users.role` changed | `user/<id>` |

**Group membership changes are deliberately not here.** Adding or removing
a member, and changing the role a member holds in a group
(`AddGroupMember` / `ChangeGroupMemberRole` / `RemoveGroupMember`), are
recorded only in `rbac.AccessAudit`, where they already were — they are not
mirrored into the feed. That is a scope decision, not an oversight; see
`logAccessActivity`'s comment.

`rbac.AccessAudit` is unchanged and still written inside the membership
service's transaction; an activity row, where one is written, goes after it.
The two are independent on purpose — AccessAudit is the RBAC domain's own
record.

A user snapshot is always taken of `dto.UserProfileDTO`, never the raw
`models.User`, which marshals its password hash, verification code and reset
token. (Those field names are in the diff's redact list too, as a backstop.)

## Read API

No client can create, edit or delete an audit row: a client that could
forge or erase one would make the log worthless. The one write a client
has is a comment (see [Comments and replies](#comments-and-replies)), which
is always `action=comment` under the caller's own name. Every list
endpoint takes the same filters (`entityType`, `entityId`, `action`,
`status`, `actorUserId`, `field`, `from`, `to`, `parentId`, `topLevel`,
`withReplies`, `page`, `pageSize`) and returns the same
`{items,page,pageSize,totalCount}` shape as any generic list, newest first.

| route | backend's equivalent |
|---|---|
| `GET /activities` | `GET /activities` |
| `GET /activities/stats` | `GET /activities/stats` (counts only — see below) |
| `GET /activities/:entityType/:entityId` | `GET /activities/:id/:type` |
| `GET /cost-sheets/:id/activities` | `GET /products/:id/activities` |
| `GET /users/:id/activities` | `GET /users/:id/activities` |
| `GET /items/:id/activities` | — (an item line's timeline, below) |
| `POST /activities/:entityType/:entityId/comments` | — (comments, below) |

`/activities/stats` returns counts by action, entity type and status only.
backend's version also bundled the 10 most recent rows, unscoped and
unfiltered, into the same payload — one response mixing two different
access scopes; the feed endpoint already serves recent rows.

### Access

Any authenticated caller may read; what comes back is scoped. backend
returned every row to anyone with a token, which backend2 can't do now that
it has RBAC — someone who cannot see a cost sheet must not see its history.

- `rbac.PermActivityRead` (`activity:read`, seeded for the full-access roles
  — ADMIN/CEO/Audit/IE/CAD/Source/ACC_SAP/Head of Merchant) → every row.
- Otherwise → rows you wrote, rows about a record you own, rows about a
  record your group owns, **and rows about a cost sheet (or one of its
  item lines) you could open** (`costSheetFeedScope`). That last clause is
  what puts a sourcing query on the merchandiser's dashboard Recent
  Activity: the row carries the *sheet's* owner, which is only the
  merchandiser when they created it, but the question is for whoever works
  the sheet. It mirrors all three tiers of `dbmodel.Allow`/`AllowRow`:
  - the group-aware list scope (`dbmodel.ScopeFor`, the same one the cost
    sheet list page is built from): own rows, the groups you hold view in,
    and anything shared with you by resource grant. Only for a user
    enrolled in a group — `ScopeFor` reports not-handled otherwise;
  - a plain `costsheet:view.all` (the group-unaware tier) → every sheet;
  - **resource assignments** — a sheet assigned to you under a role that
    can view it. `ScopeFor` does not model this tier, and it is the one
    that attaches a merchandiser to a cost sheet somebody else created,
    so a deployment that doesn't use RBAC groups depends on it entirely.

  Each is additive: a caller matched by none of them still sees everything
  the ownership clauses give.
- `GET /users/:id/activities` for someone **else** needs `activity:read`;
  your own trail never does.

A **record's own timeline** (`GET /cost-sheets/:id/activities`,
`GET /items/:id/activities`) is wider than that row rule, because the rows
on it are a conversation and the row rule would show each person only their
half of it. Those two routes check the record once instead
(`activityRecordQuery` → the same check `resolveCommentTarget` makes before
accepting a comment): **whoever may open the cost sheet reads its whole
history and conversation, and may reply to it.** Without that, a query a
sourcing user asks on a merchandiser's line is stamped with the *sheet's*
owner, so the sourcing user sees it (they wrote it) and a merchandiser on a
sheet that isn't their own row does not — though they can open the sheet
and the answer is theirs to write. A caller who fails the record check
falls back to the row rule, so nobody sees less than before.

**Remaining limitation** of the row rule: cost sheets and their item lines
are the only records whose grants and sharing the cross-record feed
resolves (the `visibleCostSheets` clause above). For the other audited
models a record shared with you through a resource-scoped grant rather
than ownership or group membership is still not covered, so its history
stays out of `GET /activities` unless you hold `activity:read` — each one
needs its own grant chain, and only cost sheets have a feed that depends
on it. The per-record timelines never had this limitation: one record, one
check.

## Comments and replies

`controllers/activity_comment_controller.go`. A comment is an ordinary
`activities` row with `action=comment` and the text in `message`, so a
record's timeline shows its edits and its conversation together, under
the same read scope. Comments can be added to a `costsheet` or an `item`
(a cost sheet line); posting needs the same costsheet view permission as
opening the sheet. The row is stamped with the cost sheet's owner and
group either way, and its metadata carries `costSheetId`, `orderBookId`
and `itemUsn`. The feed DTO exposes those so a feed can link straight to
the cost sheet page (addressed by order book) and the line (by USN). Rows
written without them (audit rows) get them looked up per page.

A comment may carry a subject: `title` on the POST body, stored in
`comment_title` and returned as `commentTitle`. It is optional — a plain
comment box omits it — and it is what connects the USN Pool's Status
popup to the item's comment thread. A "query" there is a question about
one named field of the item, so the popup posts an `item` comment titled
with that field ("GSM", "Dye Type") and lists back the item's titled
top-level comments as its queries, each with its replies as the
Merchandiser Answer Area. The same rows are the item line's comments on
the Cost Details page, where the title heads the message and a reply
written there is the answer the popup shows. Both sides of that exchange
are readable and answerable by everyone who can open the cost sheet — not
only the row's owner or an `activity:read` holder — see "Access" above.

A reply is a comment with `parentId` set to any row on the same record
(an audit row or another comment). A reply to a reply joins the root's
thread, so threads are one level deep, chat-style. Each reply is its own
row, never an array on the root: posting is a single insert however long
the thread gets, nothing already in the log is rewritten, and the feeds
stay indexed and paginated. Every feed row carries `replyCount`;
`?withReplies=true` embeds each thread (oldest first) and
`?topLevel=true` leaves the replies out of the main list.

`GET /items/:id/activities` is one item line's timeline: the item's own
rows (generic-hook audit rows and comments) plus every cost sheet save
whose change list touched `items[id=<id>]`, with those rows' `changes`
narrowed to that line.

Indexes: `idx_activity_entity_created (entity_type, entity_id,
created_at DESC)` for a record's timeline, `idx_activity_created` for the
cross-record feed, and `parent_id` for threads. The first two are created
in `config/database.go` (`ensureActivityIndexes`), because `created_at`
lives on the embedded `BaseModel`.

## Frontend

- Cost Details page (`lib/pages/dev/cost_sheet/cost_details_page.dart`):
  - The item popup's comments pane reads `GET /items/:id/activities`.
  - Each section's comment icon opens the cost sheet's own timeline
    (`GET /cost-sheets/:id/activities`) in `CommentsPaneDialog`.
  - `?usn=` on the route opens that line's popup with its comments
    showing.
- USN Pool Status popup
  (`lib/pages/dev/uns_pool/uns_status_popup.dart`): its query area is the
  item's comment thread. It reads `GET /items/:id/activities` and keeps
  the top-level comments that have a `commentTitle`; "Add query" posts
  one with the picked field as `title`, and each query's replies fill its
  Merchandiser Answer Area.
- Dashboard "Recent Activity" (`lib/pages/dev/dashboard/dashboard_page.dart`):
  - Reads `GET /activities?topLevel=true`.
  - A row opens its cost sheet (and line), Reply opens the row's thread,
    and View All opens the whole feed with every thread.
