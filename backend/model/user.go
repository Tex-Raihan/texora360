package models

import (
	"time"

	"gorm.io/datatypes"
)

type User struct {
	Name        string         `json:"name" validate:"required"`
	Address     string         `json:"address" validate:"required"`
	CompanyName string         `json:"companyName" validate:"required"`
	Email       string         `json:"email" gorm:"uniqueIndex" validate:"required,email"`
	ImageURL    string         `json:"image_url"`
	PhoneNumber string         `json:"phone_number"`
	Password    string         `json:"password" validate:"omitempty,min=6"` // password is optional, min=6 if present
	Role        string         `json:"role"`
	Status      string         `json:"status"`
	ChildIDs    datatypes.JSON `json:"child_ids,omitempty"`

	// Many-to-many relationship
	AssignedProducts []Product `gorm:"many2many:user_products;" json:"assignedProducts,omitempty"`

	IsVerified           bool
	VerificationCode     string
	VerificationExpires  time.Time
	IsGoogleSignIn       bool    `json:"is_google_sign_in" gorm:"default:false"`
	GOOGLE_CLIENT_ID     *string `json:"google_client_id" gorm:"unique"`
	PasswordResetToken   string
	PasswordResetExpires time.Time

	MustResetPassword bool       `json:"must_reset_password" gorm:"default:true"`
	EmailVerifiedAt   *time.Time `json:"email_verified_at"`
	BaseModel
}

type AcceptInviteRequest struct {
	Token          string `json:"token" validate:"required"`
	Password       string `json:"password" validate:"required"`
	RetypePassword string `json:"retypePassword" validate:"required"`
}
