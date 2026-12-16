// Package devseed seeds one fixed, pre-verified login so backend2 is
// usable end-to-end before any real sign-up UI exists (there's no
// self-serve registration screen in texora360 yet — see
// endpoint_test/login_test.http for how to exercise POST /register +
// GET /verify manually once one does).
package devseed

import (
	"context"

	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"

	"backend2/models"
)

// DevEmail/DevPassword are the fixed credentials Seed below guarantees
// exist. Documented here and in endpoint_test/login_test.http — there's
// nowhere else to look them up since there's no sign-up flow yet.
const (
	DevEmail    = "dev@texora360.local"
	DevPassword = "DevPassword123!"
	devRole     = "ADMIN" // full access — see internal/rbac/seed.go's fullAccessRoles
)

// Seed idempotently ensures the DevEmail/DevPassword account exists,
// already verified (IsVerified: true skips the POST /register ->
// GET /verify round trip entirely). Matches internal/rbac.Seed's
// "safe to call on every boot" convention — a no-op once the row exists.
//
// SECURITY: this seeds a well-known password. Fine for a local/dev
// database (same posture as the RBAC baseline seed), but must be removed
// or gated behind an explicit dev-only flag before this ever runs against
// a database anyone else can reach.
func Seed(ctx context.Context, db *gorm.DB) error {
	var count int64
	if err := db.WithContext(ctx).Model(&models.User{}).
		Where("email = ?", DevEmail).Count(&count).Error; err != nil {
		return err
	}
	if count > 0 {
		return nil
	}

	hashed, err := bcrypt.GenerateFromPassword([]byte(DevPassword), 14)
	if err != nil {
		return err
	}

	user := models.User{
		UserId:      uuid.New(),
		Name:        "Dev Admin",
		Address:     "N/A",
		CompanyName: "Texora360 Dev",
		Email:       DevEmail,
		Password:    string(hashed),
		Role:        devRole,
		Status:      "active",
		IsVerified:  true,
	}
	return db.WithContext(ctx).Create(&user).Error
}
