package models

import (
	"time"

	"github.com/google/uuid"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// User already had `validate` tags on its core fields — Role and Status
// are left untagged since I don't know your fixed vocabulary for them; add
// `validate:"oneof=..."` once you confirm the allowed values.
type User struct {
	// UserId is this user's own public identifier, handed out in JWTs and
	// used as the RefreshToken foreign key (see controllers/auth.go). It
	// used to live on the shared BaseModel — moved here because it's a
	// different concept from BaseModel.OUId (who *created* a row): for a
	// User row, "who created it" and "which external id this account hands
	// out" aren't the same field. Column name/type are unchanged (still
	// `user_id`, uuid), so no migration is needed for this move.
	UserId uuid.UUID `json:"user_id" gorm:"type:uuid"`

	// GroupID doesn't back a Group domain yet (see Phase 4 in the plan —
	// role/permission/group/assignment tables) but is added now, matching
	// backend3's precedent, so it doesn't need a migration + backfill once
	// that lands; 0 means "no group".
	GroupID uint `json:"groupId" gorm:"column:group_id;index;not null;default:0"`

	Name string `json:"name" validate:"required,max=100"`
	// Address/CompanyName were `validate:"required"` but nothing (Register
	// included — see controllers/auth.go) ever collects or sets them,
	// which made every registration fail its own model validation with a
	// generic 500 ("Failed to register user"). Relaxed to omitempty since
	// nothing else in the codebase reads either field; add real `required`
	// back once something actually populates them.
	Address     string         `json:"address" validate:"omitempty"`
	CompanyName string         `json:"companyName" validate:"omitempty"`
	Email       string         `json:"email" gorm:"uniqueIndex" validate:"required,email"`
	ImageURL    string         `json:"image_url" validate:"omitempty,url"`
	PhoneNumber string         `json:"phone_number" validate:"omitempty,e164"`
	Password    string         `json:"password" validate:"omitempty,min=6"` // password is optional, min=6 if present
	Role        string         `json:"role"`
	Status      string         `json:"status"`
	ChildIDs    datatypes.JSON `json:"child_ids,omitempty" validate:"-"`

	// Many-to-many relationship
	AssignedCostSheets []CostSheet `gorm:"many2many:user_cost_sheets;" json:"assignedCostSheets,omitempty" validate:"-"`

	IsVerified          bool
	VerificationCode    string
	VerificationExpires time.Time
	// VerificationAttempts counts wrong supplier sign-up OTP guesses since
	// the last code was sent (controllers/supplier_portal_controller.go).
	VerificationAttempts int     `json:"-" gorm:"not null;default:0"`
	IsGoogleSignIn       bool    `json:"is_google_sign_in" gorm:"default:false"`
	GOOGLE_CLIENT_ID     *string `json:"google_client_id" gorm:"unique"`
	PasswordResetToken   string
	PasswordResetExpires time.Time

	MustResetPassword bool       `json:"must_reset_password" gorm:"default:true"`
	EmailVerifiedAt   *time.Time `json:"email_verified_at"`
	BaseModel
}

// Validate runs User's own tags. AssignedCostSheets is deliberately not
// dived into — each CostSheet already validates itself on its own
// create/update, and a User save shouldn't fail because of an unrelated
// cost sheet's data.
func (u *User) Validate() error {
	return validateStruct(u)
}

// BeforeCreate/BeforeUpdate: if user.go already calls its own validation
// helper elsewhere (e.g. in the auth controller, given these `validate`
// tags predate this file), this is a harmless second check, not a
// conflict — validateStruct is idempotent.
func (u *User) BeforeCreate(_ *gorm.DB) error { return u.Validate() }
func (u *User) BeforeUpdate(_ *gorm.DB) error { return u.Validate() }

type AcceptInviteRequest struct {
	Token          string `json:"token" validate:"required"`
	Password       string `json:"password" validate:"required"`
	RetypePassword string `json:"retypePassword" validate:"required"`
}
