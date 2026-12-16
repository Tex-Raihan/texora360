# Optimistic concurrency (version control)

Two people can edit the same record at the same time without silently
overwriting each other.

Every row has a `version` (1 on create, +1 on each successful write). A client
sends the version it loaded; the server compares it with the stored one.

| Client sent | Stored | Result |
|---|---|---|
| nothing | any | Applied, last write wins (older clients). |
| = stored | | Applied, version +1. |
| < stored, touches **only fields nobody changed since** | | **Merged** onto the latest row, version +1. Response header `X-Merged-From: <sent version>`. |
| < stored, touches **a field changed since** | | **409 `version_conflict`**, nothing written. |
| > stored | | 422 (client bug). |

A PUT (full replace) or DELETE has no per-field "changed" set, so a stale one
is always a conflict. Rows whose history is unknown (before the revision log
existed) also conflict rather than guess.

## Sending the version

`If-Match: <version>` on PATCH / PUT / DELETE. On the cost-sheet save and row
endpoints each row may also carry its own `version` in the body (rows are
versioned independently, so two people editing different line items merge).

Every response carries the record's new `version` (also on the summary DTOs
used by list pages). A 204 delete of cost-sheet rows reports the sheet's new
version in `X-Record-Version`.

## Conflict response

```json
HTTP/1.1 409
{
  "error":   { "code": "version_conflict",
               "message": "Alice already updated this record (qty), so your change was not saved. The latest data has been loaded." },
  "details": { "currentVersion": 3, "yourVersion": 1,
               "fields": ["qty"], "updatedBy": "Alice", "updatedAt": "...",
               "row": { "resource": "item", "id": 12 },     // child-row conflicts only
               "record": { ... latest record, same shape as GET ... } }
}
```

The client shows `message`, then replaces what it holds in memory with
`details.record` (or re-GETs) and the user re-applies their change.

## How it works

- `internal/platform/dbmodel/concurrency.go`: `CheckVersion` (the rule above),
  `SaveVersioned` (check + atomic `UPDATE ... WHERE version = ?` + revision
  row, one transaction), `GuardDelete`, `WithRetry` (re-evaluates after losing
  the compare-and-swap to a concurrent writer).
- `record_revisions` table: one row per write, with the fields it changed and
  who made it (migration `0037`).
- `GenericService.Update/Patch/Delete` use it, so every generic model is
  covered. Cost sheet, cost-sheet rows and buyer controllers call it directly.
- `dbmodel.RequireVersion` (default `false`) flips the "nothing sent" case to
  `428 version_required` once all clients send the version.

## Known limits

- Fields are compared by top-level JSON key: two edits inside one JSON column
  (e.g. different keys of `extra`) count as the same field.
- A form that PATCHes a whole record sends every field it shows, so another
  user's change to *any* of those fields is a conflict, even one this user did
  not edit. That is safe (nothing is overwritten) but stricter than a
  field-by-field edit.
- Clients that still send no version (last write wins): PO order-book PATCHes
  from the New/Repeat/Convert order forms and the Add PO page (a partly failed
  submit re-sends POs it already saved, which would conflict with itself until
  those forms track the new version), and deleting an order from the main
  Order Book list (its row model has no version yet).
- A write that loses the compare-and-swap is re-evaluated up to 10 times with
  a few ms of jitter; only after that does it surface as a conflict without a
  field list.
