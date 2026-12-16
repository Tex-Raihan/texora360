package dbmodel

import (
	"encoding/json"
	"fmt"
	"reflect"
	"strings"
)

// AllowedJSONFields reflects DTO's `json` tags into the set of top-level
// keys it exposes. This is what a "less"-tier caller's PATCH body is
// restricted to (see GenericService.Patch) — deliberately reusing whatever
// DTO the domain already built for its "less" view instead of a second,
// hand-maintained per-model patchable-field list.
func AllowedJSONFields[DTO any]() map[string]struct{} {
	var zero DTO
	t := reflect.TypeOf(zero)
	for t != nil && t.Kind() == reflect.Pointer {
		t = t.Elem()
	}
	out := map[string]struct{}{}
	if t == nil || t.Kind() != reflect.Struct {
		return out
	}
	for i := 0; i < t.NumField(); i++ {
		tag := t.Field(i).Tag.Get("json")
		name := strings.Split(tag, ",")[0]
		if name == "" || name == "-" {
			continue
		}
		out[name] = struct{}{}
	}
	return out
}

// ErrFieldNotAllowed is returned by GenericService.Patch when a "less"-tier
// caller's body includes a key outside their allowed field set.
type ErrFieldNotAllowed struct{ Fields []string }

func (e *ErrFieldNotAllowed) Error() string {
	return fmt.Sprintf("dbmodel: fields not patchable at this permission tier: %s", strings.Join(e.Fields, ", "))
}

// CheckAllowedFields parses raw's top-level keys and reports (via
// ErrFieldNotAllowed) any that aren't in allowed. raw must already be valid
// JSON — call sites (GenericService.Patch, and bespoke controllers like
// CostSheet's that can't go through GenericService) unmarshal it again
// afterward, so a second Unmarshal here is cheap relative to the DB round
// trips around it. Exported so a bespoke controller applying the same
// patch.less/patch.all split by hand can reuse it instead of reimplementing
// field filtering.
func CheckAllowedFields(raw []byte, allowed map[string]struct{}) error {
	var m map[string]json.RawMessage
	if err := json.Unmarshal(raw, &m); err != nil {
		return err
	}
	var rejected []string
	for k := range m {
		if _, ok := allowed[k]; !ok {
			rejected = append(rejected, k)
		}
	}
	if len(rejected) > 0 {
		return &ErrFieldNotAllowed{Fields: rejected}
	}
	return nil
}
