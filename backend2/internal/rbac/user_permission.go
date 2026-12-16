package rbac

// user_permission.go: per-user permissions on top of the user's role.
//
// A user normally gets exactly what their role switches on. The User
// Permission page (GET/PUT /users/:id/permissions) lets an admin tick or
// untick any template code for one user; only the codes that differ from
// the role are stored, as UserPermissionOverride rows. Everything else keeps
// following the role, so a later change to the role still reaches the user.
//
// The overrides apply to both sides:
//   - the template codes the frontend checks with can('code')
//     (EffectivePermissionCodesForUser, sent with /login, /refresh and /me);
//   - the permission keys the server enforces (PermissionCache.HasFor, used
//     by RequirePermission / RequireAnyPermission): a key mapped from an
//     overridden code is on when any code mapped to it is on for the user.

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sort"
	"time"

	"gorm.io/gorm"
)

// UserPermissionOverride is one template code a user has switched on or off
// against their role.
type UserPermissionOverride struct {
	ID        uint      `json:"-" gorm:"primaryKey"`
	UserID    uint      `json:"-" gorm:"not null;uniqueIndex:idx_user_permission_override"`
	Code      string    `json:"code" gorm:"not null;size:128;uniqueIndex:idx_user_permission_override"`
	Value     bool      `json:"value" gorm:"not null"`
	CreatedAt time.Time `json:"-"`
	UpdatedAt time.Time `json:"-"`
}

// TableName pins the table name.
func (UserPermissionOverride) TableName() string { return "user_permission_overrides" }

// MigrateUserPermissions creates the overrides table. Safe on every boot.
func MigrateUserPermissions(db *gorm.DB) error {
	return db.AutoMigrate(&UserPermissionOverride{})
}

// roleCodeValues is every catalog code with whether roleName switches it on
// (PermissionBypassRole: the whole catalog bar bypassExcludedCodes, plus its
// stored Permissions). Catalog codes the role never lists are false.
func roleCodeValues(ctx context.Context, db *gorm.DB, roleName string) (map[string]bool, error) {
	var catalog []string
	if err := db.WithContext(ctx).Model(&RolePermissionTemplate{}).
		Pluck("code", &catalog).Error; err != nil {
		return nil, err
	}
	on := make(map[string]bool, len(catalog))
	for _, code := range catalog {
		on[code] = roleName == PermissionBypassRole && !bypassExcludedCodes[code]
	}

	var role Role
	if err := db.WithContext(ctx).Where("name = ?", roleName).Limit(1).Find(&role).Error; err != nil {
		return nil, err
	}
	if role.ID != 0 && len(role.Permissions) > 0 {
		var selections []RolePermissionSelection
		if err := json.Unmarshal(role.Permissions, &selections); err != nil {
			return nil, fmt.Errorf("role %s permissions: %w", roleName, err)
		}
		// Like EffectivePermissionCodes, a code the role stores counts even
		// when the catalog doesn't list it (yet).
		for _, s := range selections {
			on[s.Code] = on[s.Code] || s.Value
		}
	}
	return on, nil
}

// RoleCodeSelections is roleCodeValues as a list in code order — what the
// User Permission page shows as the role's defaults.
func RoleCodeSelections(ctx context.Context, db *gorm.DB, roleName string) ([]RolePermissionSelection, error) {
	on, err := roleCodeValues(ctx, db, roleName)
	if err != nil {
		return nil, err
	}
	out := make([]RolePermissionSelection, 0, len(on))
	for code, v := range on {
		out = append(out, RolePermissionSelection{Code: code, Value: v})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Code < out[j].Code })
	return out, nil
}

// UserOverrides is userID's stored overrides, by code.
func UserOverrides(ctx context.Context, db *gorm.DB, userID uint) (map[string]bool, error) {
	// No table yet (MigrateUserPermissions not run, as in a test schema):
	// no overrides.
	if !db.Migrator().HasTable(&UserPermissionOverride{}) {
		return map[string]bool{}, nil
	}
	var rows []UserPermissionOverride
	if err := db.WithContext(ctx).Where("user_id = ?", userID).Find(&rows).Error; err != nil {
		return nil, err
	}
	out := make(map[string]bool, len(rows))
	for _, r := range rows {
		out[r.Code] = r.Value
	}
	return out, nil
}

// EffectivePermissionCodesForUser is EffectivePermissionCodes with userID's
// overrides applied on top of roleName's codes. Sorted, never nil.
func EffectivePermissionCodesForUser(ctx context.Context, db *gorm.DB, roleName string, userID uint) ([]string, error) {
	on, err := roleCodeValues(ctx, db, roleName)
	if err != nil {
		return nil, err
	}
	if userID != 0 {
		overrides, err := UserOverrides(ctx, db, userID)
		if err != nil {
			return nil, err
		}
		for code, v := range overrides {
			if _, inCatalog := on[code]; inCatalog {
				on[code] = v
			}
		}
	}
	return switchedOnCodes(on), nil
}

// switchedOnCodes is the codes on in on, after a sidebar entry switched on
// opens its page (sidebarPageCodes). Sorted, never nil.
func switchedOnCodes(on map[string]bool) []string {
	for navCode, pageCode := range sidebarPageCodes {
		if on[navCode] {
			on[pageCode] = true
		}
	}
	codes := make([]string, 0, len(on))
	for code, v := range on {
		if v {
			codes = append(codes, code)
		}
	}
	sort.Strings(codes)
	return codes
}

// SetUserOverrides stores the permissions an admin chose for userID (code ->
// on), keeping only the codes that differ from roleName; a code not in the
// catalog is rejected. Replaces whatever was stored before, so choosing the
// role's own values clears every override.
func SetUserOverrides(ctx context.Context, db *gorm.DB, userID uint, roleName string, chosen map[string]bool) error {
	roleOn, err := roleCodeValues(ctx, db, roleName)
	if err != nil {
		return err
	}
	rows := make([]UserPermissionOverride, 0)
	for code, v := range chosen {
		def, inCatalog := roleOn[code]
		if !inCatalog {
			return fmt.Errorf("%w: unknown permission code %q", ErrInvalidOverride, code)
		}
		if v != def {
			rows = append(rows, UserPermissionOverride{UserID: userID, Code: code, Value: v})
		}
	}
	return db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Where("user_id = ?", userID).Delete(&UserPermissionOverride{}).Error; err != nil {
			return err
		}
		if len(rows) == 0 {
			return nil
		}
		return tx.Create(&rows).Error
	})
}

// ErrInvalidOverride marks a bad SetUserOverrides input (a 422, not a 500).
var ErrInvalidOverride = errors.New("invalid permission override")

// userKeyOverrides works out, for every user with overrides, the permission
// keys their overrides change: a key mapped from an overridden code is on
// when any code mapped to it is on for the user (role value, or the
// override). Keys no override touches are left to the role.
func userKeyOverrides(ctx context.Context, db *gorm.DB) (map[uint]map[string]bool, error) {
	// A database without the table yet (MigrateUserPermissions not run, as
	// in a test schema) simply has no overrides.
	if !db.Migrator().HasTable(&UserPermissionOverride{}) {
		return map[uint]map[string]bool{}, nil
	}
	var rows []UserPermissionOverride
	if err := db.WithContext(ctx).Find(&rows).Error; err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return map[uint]map[string]bool{}, nil
	}
	byUser := map[uint]map[string]bool{}
	for _, r := range rows {
		if byUser[r.UserID] == nil {
			byUser[r.UserID] = map[string]bool{}
		}
		byUser[r.UserID][r.Code] = r.Value
	}

	ids := make([]uint, 0, len(byUser))
	for id := range byUser {
		ids = append(ids, id)
	}
	var users []struct {
		ID   uint
		Role string
	}
	if err := db.WithContext(ctx).Table("users").Select("id, role").
		Where("id IN ?", ids).Scan(&users).Error; err != nil {
		return nil, err
	}

	codesByKey := map[string][]string{}
	for code, key := range templatePermissionKeys {
		codesByKey[key] = append(codesByKey[key], code)
	}

	roleCache := map[string]map[string]bool{}
	out := make(map[uint]map[string]bool, len(users))
	for _, u := range users {
		roleOn, ok := roleCache[u.Role]
		if !ok {
			var err error
			if roleOn, err = roleCodeValues(ctx, db, u.Role); err != nil {
				return nil, err
			}
			roleCache[u.Role] = roleOn
		}
		overrides := byUser[u.ID]
		keys := map[string]bool{}
		for code := range overrides {
			key, mapped := templatePermissionKeys[code]
			if !mapped {
				continue
			}
			on := false
			for _, c := range codesByKey[key] {
				v, overridden := overrides[c]
				if !overridden {
					v = roleOn[c]
				}
				on = on || v
			}
			keys[key] = on
		}
		if len(keys) > 0 {
			out[u.ID] = keys
		}
	}
	return out, nil
}
