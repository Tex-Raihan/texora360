package activity

// codec.go is the one place a change list crosses into and out of the
// jsonb column that stores it (models.Activity.Changes), so the stored
// shape is defined once rather than by whichever caller marshals it.

import "encoding/json"

// EncodeChanges is the JSON stored in models.Activity.Changes: the bare
// change array, not a wrapper object — the overflow count and the change
// count live in their own columns, where they can be read without parsing
// the blob. A nil/empty list encodes as "[]" rather than SQL NULL, so a
// reader never has to handle both.
func EncodeChanges(changes []Change) []byte {
	if len(changes) == 0 {
		return []byte("[]")
	}
	raw, err := json.Marshal(changes)
	if err != nil {
		return []byte("[]")
	}
	return raw
}

// DecodeChanges reads EncodeChanges back. Malformed or empty JSON yields an
// empty list rather than an error: a feed row that cannot parse its own
// detail should still render its message, not fail the whole response.
func DecodeChanges(raw []byte) []Change {
	if len(raw) == 0 {
		return nil
	}
	var changes []Change
	if err := json.Unmarshal(raw, &changes); err != nil {
		return nil
	}
	return changes
}

// EncodeFields is the JSON stored in models.Activity.ChangedFields.
func EncodeFields(fields []string) []byte {
	if len(fields) == 0 {
		return []byte("[]")
	}
	raw, err := json.Marshal(fields)
	if err != nil {
		return []byte("[]")
	}
	return raw
}

// DecodeFields reads EncodeFields back.
func DecodeFields(raw []byte) []string {
	if len(raw) == 0 {
		return nil
	}
	var fields []string
	if err := json.Unmarshal(raw, &fields); err != nil {
		return nil
	}
	return fields
}
