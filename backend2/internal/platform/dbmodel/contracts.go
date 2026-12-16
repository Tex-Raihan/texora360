package dbmodel

import (
	"errors"
	"fmt"
)

// Validator is optional. An entity that implements it has Validate() called
// on its final state before every write (create, update, patch). Ported
// from basemodel-playground's internal/basemodel/basemodel.go — backend2's
// models already implement this (see models.CostSheet.Validate etc), this
// just gives the platform layer a name for the contract so GenericService
// can call it without importing models.
type Validator interface {
	Validate() error
}

// Defaulter is optional. SetDefaults() runs on CREATE only, before
// Validate(), to fill fields the client left at their zero value.
type Defaulter interface {
	SetDefaults()
}

// ReadOnly is optional. ReadOnlyFields lists the JSON names of fields that
// only the server may write: results of a calculation, generated numbers,
// audit stamps. Clients still receive them, but cannot set them: create
// resets them, update keeps the stored value, patch is rejected with
// ErrFieldReadOnly.
type ReadOnly interface {
	ReadOnlyFields() []string
}

// Immutable is optional. ImmutableFields lists the JSON names of fields a
// client chooses when creating a record and can never change afterwards:
// the link from a child row to its parent, or a category that decides
// which other fields apply. Create accepts them, update keeps the stored
// value, patch is rejected with ErrFieldImmutable.
type Immutable interface {
	ImmutableFields() []string
}

// Status is a typed status value. Transitions/Statusful below let a model
// opt into transition-validated status changes instead of a bare string
// any caller can overwrite.
type Status string

// Transitions maps each status to the set of statuses it may legally move to.
type Transitions map[Status][]Status

// CanTransition reports whether moving from `from` to `to` is legal.
// Staying at the same status is always allowed (a no-op write).
func (t Transitions) CanTransition(from, to Status) bool {
	if from == to {
		return true
	}
	for _, allowed := range t[from] {
		if allowed == to {
			return true
		}
	}
	return false
}

// Statusful is implemented by any entity whose Status field has validated
// transitions. GenericService (and, for CostSheet, the hand-written
// controller) checks this on create/update/patch and rejects an illegal
// transition with ErrIllegalTransition instead of silently writing it.
type Statusful interface {
	GetStatus() Status
	Transitions() Transitions
	// InitialStatus is the only status a new record may start in. It must
	// match the `default:` in the entity's gorm tag, which fills it in
	// when the client sends none.
	InitialStatus() Status
}

// Sentinel errors for the write-safety checks below. Each maps to a fixed
// HTTP status in controllers.writeServiceError — wrap with fmt.Errorf's
// %w so callers can still errors.Is against the sentinel while the message
// carries the offending field/transition.
var (
	// ErrBadBody: the request body is missing, empty, or not valid JSON
	// for the target shape. 400.
	ErrBadBody = errors.New("dbmodel: malformed or empty request body")
	// ErrUnknownField: a patch body names a field the entity doesn't have. 400.
	ErrUnknownField = errors.New("dbmodel: unknown field")
	// ErrFieldReadOnly: a patch body names a field only the server may set. 400.
	ErrFieldReadOnly = errors.New("dbmodel: field is managed by the server and cannot be changed")
	// ErrFieldImmutable: a patch body names a field fixed at creation. 400.
	ErrFieldImmutable = errors.New("dbmodel: field is fixed when the record is created and cannot be changed")
	// ErrIllegalTransition: a status change isn't allowed by Transitions(). 409.
	ErrIllegalTransition = errors.New("dbmodel: illegal status transition")
)

// invalidError is what Invalid returns — a business-rule violation that
// should reach the client as 422 with the given message, as opposed to a
// bug (which should be a generic 500).
type invalidError struct{ msg string }

func (e *invalidError) Error() string { return e.msg }

// Invalid builds an error that writeServiceError answers with 422 and this
// message — e.g. "cost sheet 5 does not exist" from a CheckCreate hook, or
// "new records must start as ..." from CheckNew.
func Invalid(format string, args ...any) error {
	return &invalidError{fmt.Sprintf(format, args...)}
}

// IsInvalid reports whether err (or something it wraps) was built by Invalid.
func IsInvalid(err error) bool {
	var e *invalidError
	return errors.As(err, &e)
}
