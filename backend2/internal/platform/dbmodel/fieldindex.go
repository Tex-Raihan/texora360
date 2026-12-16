package dbmodel

import (
	"encoding/json"
	"fmt"
	"reflect"
	"strings"
	"sync"
)

// protectedFields can never be set by a client, on any write path. They
// are owned by the server: identity, owner stamp, audit timestamps,
// soft-delete marker, version. Taken from models.BaseModel's JSON tags
// (models can't be imported here — models imports dbmodel — so the names
// are duplicated; models/dbmodel_contract_test.go's compile-time check
// keeps the two from silently drifting apart).
//
// Both "created_at"/"updated_at" (models.BaseModel's spelling) and
// "createdAt"/"updatedAt" (dbmodel.Base's spelling — used by the RBAC
// domain and this package's own tests) are listed: the two mixins tag the
// same concept differently, and a client must not be able to set either
// spelling on either mixin.
var protectedFields = map[string]bool{
	"id": true, "ouId": true, "ouName": true, "ouGid": true,
	"created_at": true, "updated_at": true, "deleted_at": true,
	"createdAt": true, "updatedAt": true,
	"version":       true,
	"createdByName": true, "createdByRole": true,
	"updatedByName": true, "updatedByRole": true,
}

// fieldIndex is the reflection-derived shape of one entity type T: every
// patchable JSON field, plus which of its Go fields are protected,
// read-only or immutable. Built once per type and cached (see indexFor).
type fieldIndex struct {
	// all maps every non-protected JSON field name to its Go field name.
	all map[string]string

	roJSON   map[string]bool
	roFields []string // Go field names
	imJSON   map[string]bool
	imFields []string // Go field names

	// patchOK is `all` minus read-only and immutable fields — what a
	// PATCH body may legally name.
	patchOK map[string]string

	// protectedGoFields are the Go field names of T's protected fields
	// that are actually present on T.
	protectedGoFields []string
}

var indexCache sync.Map // reflect.Type -> *fieldIndex

// indexFor returns T's fieldIndex, building and caching it on first use.
// Panics at boot if a model's ReadOnlyFields/ImmutableFields names a JSON
// field the type doesn't actually have — a programmer error, not a
// runtime one, so it fails loudly and immediately rather than silently
// ignoring the typo.
func indexFor[T any]() *fieldIndex {
	t := reflect.TypeOf((*T)(nil)).Elem()
	if v, ok := indexCache.Load(t); ok {
		return v.(*fieldIndex)
	}

	all := map[string]string{}
	protected := map[string]string{}
	collectFields(t, all, protected)

	protectedGoFields := make([]string, 0, len(protected))
	for _, goName := range protected {
		protectedGoFields = append(protectedGoFields, goName)
	}

	var zero T
	idx := &fieldIndex{
		all:               all,
		roJSON:            map[string]bool{},
		imJSON:            map[string]bool{},
		protectedGoFields: protectedGoFields,
	}

	listed := func(kind string, names []string) (map[string]bool, []string) {
		set, goNames := map[string]bool{}, []string{}
		for _, name := range names {
			goName, known := all[name]
			if !known {
				panic(fmt.Sprintf("dbmodel: %T.%s lists %q, which is not a JSON field of the entity", zero, kind, name))
			}
			set[name] = true
			goNames = append(goNames, goName)
		}
		return set, goNames
	}
	if r, ok := any(&zero).(ReadOnly); ok {
		idx.roJSON, idx.roFields = listed("ReadOnlyFields", r.ReadOnlyFields())
	}
	if im, ok := any(&zero).(Immutable); ok {
		idx.imJSON, idx.imFields = listed("ImmutableFields", im.ImmutableFields())
	}

	idx.patchOK = map[string]string{}
	for name, goName := range all {
		if !idx.roJSON[name] && !idx.imJSON[name] {
			idx.patchOK[name] = goName
		}
	}

	actual, _ := indexCache.LoadOrStore(t, idx)
	return actual.(*fieldIndex)
}

// collectFields walks t's fields (flattening anonymous embedded structs —
// BaseModel, Order, OrderExtra, ...) into all (JSON name -> Go field name)
// or protected (JSON name -> Go field name), depending on protectedFields.
func collectFields(t reflect.Type, all, protected map[string]string) {
	for i := 0; i < t.NumField(); i++ {
		f := t.Field(i)
		if f.Anonymous && f.Type.Kind() == reflect.Struct {
			collectFields(f.Type, all, protected)
			continue
		}
		if f.PkgPath != "" {
			continue // unexported
		}
		name := strings.Split(f.Tag.Get("json"), ",")[0]
		if name == "-" {
			continue
		}
		if name == "" {
			name = f.Name
		}
		if protectedFields[name] {
			protected[name] = f.Name
			continue
		}
		all[name] = f.Name
	}
}

// ResetForCreate zeroes entity's protected and read-only fields — used on
// create, so a client-supplied id/version/audit stamp/computed value is
// discarded rather than trusted. Immutable fields are left alone: a client
// legitimately chooses them at creation (e.g. Item.category).
func ResetForCreate[T any](entity *T) {
	idx := indexFor[T]()
	v := reflect.ValueOf(entity).Elem()
	for _, goName := range idx.protectedGoFields {
		zeroField(v, goName)
	}
	for _, goName := range idx.roFields {
		zeroField(v, goName)
	}
}

func zeroField(v reflect.Value, goName string) {
	f := v.FieldByName(goName)
	if f.IsValid() && f.CanSet() {
		f.Set(reflect.Zero(f.Type()))
	}
}

// RestoreServerFields copies entity's protected, read-only and immutable
// fields from stored back onto dst — used on update, after the request
// body has been merged onto a copy of the stored row, so identity, audit
// stamps, computed values and immutable fields can't be rewritten by the
// payload no matter what it contains.
func RestoreServerFields[T any](dst, stored *T) {
	idx := indexFor[T]()
	dstV, srcV := reflect.ValueOf(dst).Elem(), reflect.ValueOf(stored).Elem()
	for _, names := range [][]string{idx.protectedGoFields, idx.roFields, idx.imFields} {
		for _, goName := range names {
			restoreField(dstV, srcV, goName)
		}
	}
}

func restoreField(dst, src reflect.Value, goName string) {
	df, sf := dst.FieldByName(goName), src.FieldByName(goName)
	if df.IsValid() && sf.IsValid() && df.CanSet() {
		df.Set(sf)
	}
}

// PatchColumns validates a PATCH body's top-level keys against T's field
// index — malformed JSON, an empty object, a protected/read-only/
// immutable field, or an unknown field all fail with a sentinel from
// contracts.go — and, if valid, decodes raw onto a fresh *T so the caller
// gets typed values (numbers, times, custom string types) instead of raw
// JSON scalars.
//
// cols are the Go field names of the patched keys (what GenericService.Patch
// passes to GORM's Select) and keys is the parsed top-level key set (so the
// caller can tell whether e.g. "status" was actually present).
func PatchColumns[T any](raw []byte) (cols []string, keys map[string]json.RawMessage, patch *T, err error) {
	if uErr := json.Unmarshal(raw, &keys); uErr != nil {
		return nil, nil, nil, fmt.Errorf("%w: %v", ErrBadBody, uErr)
	}
	if len(keys) == 0 {
		return nil, nil, nil, fmt.Errorf("%w: no fields to change", ErrBadBody)
	}

	idx := indexFor[T]()
	cols = make([]string, 0, len(keys))
	for key := range keys {
		switch {
		case protectedFields[key]:
			return nil, nil, nil, fmt.Errorf("%w: %q", ErrFieldReadOnly, key)
		case idx.roJSON[key]:
			return nil, nil, nil, fmt.Errorf("%w: %q", ErrFieldReadOnly, key)
		case idx.imJSON[key]:
			return nil, nil, nil, fmt.Errorf("%w: %q", ErrFieldImmutable, key)
		}
		goName, known := idx.patchOK[key]
		if !known {
			return nil, nil, nil, fmt.Errorf("%w: %q", ErrUnknownField, key)
		}
		cols = append(cols, goName)
	}

	var p T
	if err := json.Unmarshal(raw, &p); err != nil {
		return nil, nil, nil, fmt.Errorf("%w: %v", ErrBadBody, err)
	}
	return cols, keys, &p, nil
}

// CheckNew enforces the create-time status rule: a new record must start
// in InitialStatus (or omit status entirely), never any other value.
// Validate() itself is invoked by the model's own GORM BeforeCreate/
// BeforeSave hook, so it isn't repeated here.
func CheckNew[T any](entity *T) error {
	if s, ok := any(entity).(Statusful); ok {
		if st := s.GetStatus(); st != "" && st != s.InitialStatus() {
			return Invalid("new records must start as %q, not %q", s.InitialStatus(), st)
		}
	}
	return nil
}

// CheckTransition enforces Transitions() between from and to's statuses —
// entities that don't implement Statusful are always allowed through.
func CheckTransition[T any](from, to *T) error {
	sf, ok := any(from).(Statusful)
	if !ok {
		return nil
	}
	tf, ok := any(to).(Statusful)
	if !ok {
		return nil
	}
	f, t := sf.GetStatus(), tf.GetStatus()
	if !sf.Transitions().CanTransition(f, t) {
		return fmt.Errorf("%w: %s -> %s", ErrIllegalTransition, f, t)
	}
	return nil
}
