package models

import (
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"strings"
	"sync"

	"github.com/go-playground/validator/v10"
	"gorm.io/datatypes"
)

// -----------------------------------------------------------------------
// Shared validator instance
// -----------------------------------------------------------------------
//
// go-playground/validator caches struct metadata the first time it sees a
// type, so one shared instance for the whole models package is both the
// documented usage pattern and meaningfully faster than validator.New()
// per call. Custom tags (swiftcode, isodate, permcode) are registered once here.
var (
	validatorInstance *validator.Validate
	validatorOnce     sync.Once
)

func getValidator() *validator.Validate {
	validatorOnce.Do(func() {
		validatorInstance = validator.New()
		_ = validatorInstance.RegisterValidation("swiftcode", validateSwiftCode)
		_ = validatorInstance.RegisterValidation("isodate", validateISODate)
		_ = validatorInstance.RegisterValidation("permcode", validatePermCode)
		_ = validatorInstance.RegisterValidation("bankaccount", validateBankAccount)
	})
	return validatorInstance
}

// -----------------------------------------------------------------------
// Custom validators — for formats the built-in tags don't cover
// -----------------------------------------------------------------------

// swiftcode: 8 or 11 uppercase alphanumeric characters (AAAABBCCDDD).
var swiftCodeRegex = regexp.MustCompile(`^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$`)

func validateSwiftCode(fl validator.FieldLevel) bool {
	return swiftCodeRegex.MatchString(fl.Field().String())
}

// bankaccount: digits only, 8 to 20 of them.
var bankAccountRegex = regexp.MustCompile(`^\d{8,20}$`)

func validateBankAccount(fl validator.FieldLevel) bool {
	return bankAccountRegex.MatchString(fl.Field().String())
}

// isodate: plain YYYY-MM-DD, matching how dates are already stored as
// strings elsewhere in this codebase (see Order.Podate, Order.Pcddate).
var isoDateRegex = regexp.MustCompile(`^\d{4}-\d{2}-\d{2}$`)

func validateISODate(fl validator.FieldLevel) bool {
	return isoDateRegex.MatchString(fl.Field().String())
}

// permcode: the standard format for a permission template's code (its
// "enum"): lower snake_case, at least two segments, starting with a letter —
// <section prefix>_<verb>_<subject>, e.g. sys_create_group, cs_view_all.
var permCodeRegex = regexp.MustCompile(`^[a-z][a-z0-9]*(_[a-z0-9]+)+$`)

func validatePermCode(fl validator.FieldLevel) bool {
	return permCodeRegex.MatchString(fl.Field().String())
}

// -----------------------------------------------------------------------
// Structured, frontend-friendly errors
// -----------------------------------------------------------------------

// FieldValidationError describes one failed field so the frontend can map
// it straight onto a form field instead of parsing a Go error string.
type FieldValidationError struct {
	Field   string `json:"field"`
	Tag     string `json:"tag"`
	Message string `json:"message"`
}

// ValidationErrors is returned by every model's Validate() method. It
// implements error, so it drops straight into normal Go error handling,
// but callers can also type-assert it to get the structured field list.
type ValidationErrors struct {
	Errors []FieldValidationError `json:"errors"`
}

func (v *ValidationErrors) Error() string {
	parts := make([]string, len(v.Errors))
	for i, e := range v.Errors {
		parts[i] = e.Message
	}
	return "validation failed: " + strings.Join(parts, "; ")
}

// AsValidationErrors lets a caller (e.g. an HTTP handler) pull the
// structured field list back out of a generic error return.
func AsValidationErrors(err error) (*ValidationErrors, bool) {
	var ve *ValidationErrors
	if errors.As(err, &ve) {
		return ve, true
	}
	return nil, false
}

// Validate runs the same shared validator/error-shape every model in this
// package uses (see validateStruct) against an arbitrary struct — exported
// so other packages (e.g. internal/rbac's net-new domain) can plug into the
// same validation convention and ValidationErrors shape instead of standing
// up a second validator.Validate instance.
func Validate(m interface{}) error {
	return validateStruct(m)
}

// validateStruct runs the shared validator against m and, on failure,
// converts validator's internal error type into ValidationErrors. It never
// returns a raw validator.ValidationErrors to callers outside this file.
func validateStruct(m interface{}) error {
	if err := getValidator().Struct(m); err != nil {
		var invalid *validator.InvalidValidationError
		if errors.As(err, &invalid) {
			// Programmer error (e.g. validated a nil pointer) — not a
			// frontend data problem, so don't dress it up as one.
			return err
		}
		var verrs validator.ValidationErrors
		if errors.As(err, &verrs) {
			out := make([]FieldValidationError, 0, len(verrs))
			for _, fe := range verrs {
				out = append(out, FieldValidationError{
					Field:   fe.Namespace(),
					Tag:     fe.Tag(),
					Message: humanizeFieldError(fe),
				})
			}
			return &ValidationErrors{Errors: out}
		}
		return err
	}
	return nil
}

// mergeValidationErrors combines multiple Validate() results (e.g. a
// struct's own tags plus a manually-validated jsonb-wrapped sub-struct)
// into one ValidationErrors, or nil if every input was nil.
func mergeValidationErrors(errs ...error) error {
	var out []FieldValidationError
	for _, err := range errs {
		if err == nil {
			continue
		}
		if ve, ok := AsValidationErrors(err); ok {
			out = append(out, ve.Errors...)
			continue
		}
		// Non-validation error (e.g. a genuine bug) — surface it as-is
		// rather than swallowing it into the field list.
		return err
	}
	if len(out) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: out}
}

// validateJSONStringArray checks that a raw datatypes.JSON column, when
// present, decodes as a JSON array of non-empty strings. Struct tags can't
// reach into a jsonb byte slice's contents, so fields like
// Buyer.RequiredCertificates and BuyerMaterial.CertificateOverrides are
// tagged `validate:"-"` and checked here instead, called manually from
// their owning type's Validate() method. An empty/absent column is
// treated as valid — required-ness, if any, is enforced by the caller.
func validateJSONStringArray(raw datatypes.JSON, fieldName string) error {
	if len(raw) == 0 {
		return nil
	}
	var items []string
	if err := json.Unmarshal(raw, &items); err != nil {
		return &ValidationErrors{Errors: []FieldValidationError{{
			Field:   fieldName,
			Tag:     "json_array",
			Message: fieldName + " must be a JSON array of strings",
		}}}
	}
	for i, item := range items {
		if strings.TrimSpace(item) == "" {
			return &ValidationErrors{Errors: []FieldValidationError{{
				Field:   fmt.Sprintf("%s[%d]", fieldName, i),
				Tag:     "required",
				Message: fmt.Sprintf("%s[%d] must not be empty", fieldName, i),
			}}}
		}
	}
	return nil
}

func humanizeFieldError(fe validator.FieldError) string {
	field := fe.Field()
	switch fe.Tag() {
	case "required":
		return field + " is required"
	case "email":
		return field + " must be a valid email address"
	case "url":
		return field + " must be a valid URL"
	case "e164":
		return field + " must be a valid phone number in international format (e.g. +8801XXXXXXXXX)"
	case "swiftcode":
		return field + " must be a valid SWIFT/BIC code"
	case "bankaccount":
		return field + " must be 8 to 20 digits (numbers only)"
	case "isodate":
		return field + " must be a date in YYYY-MM-DD format"
	case "alpha":
		return field + " must contain letters only"
	case "len":
		return fmt.Sprintf("%s must be exactly %s characters", field, fe.Param())
	case "min":
		return fmt.Sprintf("%s must be at least %s", field, fe.Param())
	case "max":
		return fmt.Sprintf("%s must be at most %s", field, fe.Param())
	case "gte":
		return fmt.Sprintf("%s must be greater than or equal to %s", field, fe.Param())
	case "lte":
		return fmt.Sprintf("%s must be less than or equal to %s", field, fe.Param())
	case "gt":
		return fmt.Sprintf("%s must be greater than %s", field, fe.Param())
	case "oneof":
		return fmt.Sprintf("%s must be one of: %s", field, fe.Param())
	default:
		return fmt.Sprintf("%s is invalid (%s)", field, fe.Tag())
	}
}
