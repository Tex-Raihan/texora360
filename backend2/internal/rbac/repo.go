package rbac

import (
	"context"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// RolePermissionRepo manages the Role<->Permission join as a set: grant,
// revoke, and the two listings the permission cache (cache.go) needs.
// Role/Permission/Group/Assignment themselves don't need an equivalent
// wrapper — they're plain dbmodel.Model[T] types, so
// dbmodel.NewGormRepo[Role](db, ...) etc. is already a complete repo for
// them (see Phase 5's controller wiring).
type RolePermissionRepo struct {
	db *gorm.DB
}

func NewRolePermissionRepo(db *gorm.DB) *RolePermissionRepo {
	return &RolePermissionRepo{db: db}
}

// Grant gives roleName permissionKey, idempotently — granting a permission
// a role already has is a no-op, not a duplicate-key error.
func (r *RolePermissionRepo) Grant(ctx context.Context, roleName, permissionKey string) error {
	rp := RolePermission{RoleName: roleName, PermissionKey: permissionKey}
	return r.db.WithContext(ctx).
		Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "role_name"}, {Name: "permission_key"}}, DoNothing: true}).
		Create(&rp).Error
}

// Revoke removes one role/permission grant, if present.
func (r *RolePermissionRepo) Revoke(ctx context.Context, roleName, permissionKey string) error {
	return r.db.WithContext(ctx).
		Where("role_name = ? AND permission_key = ?", roleName, permissionKey).
		Delete(&RolePermission{}).Error
}

// PermissionsForRole lists every permission key roleName currently holds.
func (r *RolePermissionRepo) PermissionsForRole(ctx context.Context, roleName string) ([]string, error) {
	var keys []string
	err := r.db.WithContext(ctx).Model(&RolePermission{}).
		Where("role_name = ?", roleName).
		Pluck("permission_key", &keys).Error
	return keys, err
}

// ListAll returns every grant — used once at boot to build the whole
// PermissionCache in a single query instead of one query per role.
func (r *RolePermissionRepo) ListAll(ctx context.Context) ([]RolePermission, error) {
	var rows []RolePermission
	err := r.db.WithContext(ctx).Find(&rows).Error
	return rows, err
}

// AssignmentRepo backs dbmodel.AccessPolicy.AssignedRole (see
// PermissionCache.AccessPolicyFor): a plain read of the Assignment table,
// keyed off its (resource_type, resource_id, assignee_user_id) unique
// index, so "is this caller resource-scoped-assigned a role here" is a
// single indexed lookup, not a table scan.
type AssignmentRepo struct {
	db *gorm.DB
}

func NewAssignmentRepo(db *gorm.DB) *AssignmentRepo {
	return &AssignmentRepo{db: db}
}

// RoleFor reports the role assigned to userID on (resourceType, resourceID),
// if any. An assignment with an empty Role (a plain "has access, no
// particular capacity" record) reports ok=false — it composes with nothing
// under the current permission scheme, which needs a real role name to look
// up grants for (see model.go's Assignment.Role doc).
func (r *AssignmentRepo) RoleFor(ctx context.Context, resourceType string, resourceID, userID uint) (string, bool) {
	var a Assignment
	err := r.db.WithContext(ctx).
		Where("resource_type = ? AND resource_id = ? AND assignee_user_id = ?", resourceType, resourceID, userID).
		First(&a).Error
	if err != nil || a.Role == "" {
		return "", false
	}
	return a.Role, true
}
