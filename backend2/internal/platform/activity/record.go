package activity

// record.go reads the few things an activity row needs *about* a record
// (how it identifies itself to a human, who owns it) straight out of the
// record's JSON, so no caller has to write a per-model accessor and this
// package still knows no domain type. Adding an audited model therefore
// stays a one-line wiring change.

import (
	"encoding/json"
	"strconv"
	"strings"
)

// labelKeys are the JSON fields a record is identified by in the UI, best
// first. The first one present and non-blank wins — orderNo for a cost
// sheet or an order book, poNumber for a PO row, usn for an item line,
// fullName for a factory, and so on.
var labelKeys = []string{
	"orderNo", "poNumber", "salesContract", "styleNum", "style",
	"usn", "itemName", "fullName", "name", "shortName", "title",
	"label", "buyer", "email", "materialCode",
}

// LabelFrom is how a record identifies itself to a human, read from its
// JSON. Empty when the record has none of labelKeys — the caller then falls
// back to the entity type and id, which always exist.
func LabelFrom(raw []byte) string {
	fields, err := topLevel(raw)
	if err != nil {
		return ""
	}
	for _, key := range labelKeys {
		if value, ok := scalarString(fields[key]); ok {
			return value
		}
	}
	return ""
}

// OriginFrom reads the audited record's owner and owning group out of its
// JSON (BaseModel's ouId/ouGid — see models/base.go). Used on a delete,
// where the typed row is already gone from the caller's hands but its
// snapshot is not, so the activity row can still be stamped with the
// ownership that read access is scoped by.
func OriginFrom(raw []byte) (ownerID, ownerGroupID uint) {
	fields, err := topLevel(raw)
	if err != nil {
		return 0, 0
	}
	return uintField(fields["ouId"], fields["ou_id"]), uintField(fields["ouGid"], fields["ou_gid"])
}

// VersionFrom reads the audited record's version out of its JSON, for the
// same reason as OriginFrom.
func VersionFrom(raw []byte) int {
	fields, err := topLevel(raw)
	if err != nil {
		return 0
	}
	return int(uintField(fields["version"]))
}

// topLevel decodes only the top level of a record, leaving every value as
// raw JSON — a label or an owner id is always a top-level scalar, so
// nothing deeper needs parsing.
func topLevel(raw []byte) (map[string]json.RawMessage, error) {
	if len(raw) == 0 {
		return nil, nil
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		return nil, err
	}
	return fields, nil
}

func scalarString(raw json.RawMessage) (string, bool) {
	if len(raw) == 0 {
		return "", false
	}
	var value string
	if err := json.Unmarshal(raw, &value); err != nil {
		return "", false
	}
	value = strings.TrimSpace(value)
	return value, value != ""
}

// uintField returns the first of candidates that parses as a non-negative
// number (so both the json-tag and the snake_case spelling of a column can
// be tried in one call).
func uintField(candidates ...json.RawMessage) uint {
	for _, raw := range candidates {
		if len(raw) == 0 {
			continue
		}
		n, err := strconv.ParseUint(strings.Trim(string(raw), `"`), 10, 64)
		if err != nil {
			continue
		}
		return uint(n)
	}
	return 0
}
