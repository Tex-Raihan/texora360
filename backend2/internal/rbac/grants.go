package rbac

import (
	"context"
	"errors"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// GrantService shares one row with a user or a group under a role.
//
// Authorising the *caller* (do they hold share on this row?) is the
// controller's job, through the resource's access policy; this service
// validates the grant itself and records it.
type GrantService struct {
	db    *gorm.DB
	perms *PermissionCache
}

func NewGrantService(db *gorm.DB, perms *PermissionCache) *GrantService {
	return &GrantService{db: db, perms: perms}
}

// ShareInput describes a new grant.
type ShareInput struct {
	ResourceType string
	ResourceID   uint
	GranteeType  string
	GranteeID    uint
	RoleName     string
	ExpiresAt    *time.Time
}

// Share creates (or replaces) the live grant for the grantee on the row.
// Granting again to the same grantee swaps the role/expiry and keeps one
// live grant per (row, grantee).
//
// The role must not itself hold share on the resource, so a grantee cannot
// pass the access on further.
func (s *GrantService) Share(ctx context.Context, actorUserID uint, in ShareInput) (*ResourceGrant, error) {
	if in.GranteeType != GranteeUser && in.GranteeType != GranteeGroup {
		return nil, dbmodel.Invalid("granteeType must be %q or %q", GranteeUser, GranteeGroup)
	}
	if in.ExpiresAt != nil && !in.ExpiresAt.After(time.Now()) {
		return nil, dbmodel.Invalid("expiresAt must be in the future")
	}

	var grant ResourceGrant
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var role Role
		if err := tx.Where("name = ?", in.RoleName).First(&role).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return dbmodel.Invalid("unknown role %q", in.RoleName)
			}
			return err
		}
		for _, action := range []string{dbmodel.ActionShareMine, dbmodel.ActionShareAny} {
			if s.perms.Has(role.Name, in.ResourceType+":"+action) {
				return dbmodel.Invalid("role %q can share and cannot be used for a grant", role.Name)
			}
		}

		switch in.GranteeType {
		case GranteeGroup:
			var n int64
			if err := tx.Model(&Group{}).Where("id = ? AND is_active = ?", in.GranteeID, true).Count(&n).Error; err != nil {
				return err
			}
			if n == 0 {
				return dbmodel.Invalid("group %d does not exist or is inactive", in.GranteeID)
			}
		case GranteeUser:
			var n int64
			if err := tx.Model(&models.User{}).Where("id = ?", in.GranteeID).Count(&n).Error; err != nil {
				return err
			}
			if n == 0 {
				return dbmodel.Invalid("user %d does not exist", in.GranteeID)
			}
		}

		// Retire any live grant for the same grantee, then add the new one.
		now := time.Now()
		if err := tx.Model(&ResourceGrant{}).
			Where("resource_type = ? AND resource_id = ? AND grantee_type = ? AND grantee_id = ? AND revoked_at IS NULL",
				in.ResourceType, in.ResourceID, in.GranteeType, in.GranteeID).
			UpdateColumn("revoked_at", now).Error; err != nil {
			return err
		}

		grant = ResourceGrant{
			ResourceType: in.ResourceType,
			ResourceID:   in.ResourceID,
			GranteeType:  in.GranteeType,
			GranteeID:    in.GranteeID,
			RoleID:       role.ID,
			GrantedBy:    actorUserID,
			ExpiresAt:    in.ExpiresAt,
		}
		grant.OUId = actorUserID
		if err := tx.Create(&grant).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditGrantCreate, in.ResourceType, in.ResourceID, map[string]any{
			"grantId": grant.ID, "granteeType": in.GranteeType, "granteeId": in.GranteeID, "role": role.Name,
		})
	})
	if err != nil {
		return nil, err
	}
	return &grant, nil
}

// Revoke ends a grant on the given row. The grant row stays for the audit
// trail. A grant that belongs to a different row is reported as not found.
func (s *GrantService) Revoke(ctx context.Context, actorUserID uint, resourceType string, resourceID, grantID uint) error {
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		res := tx.Model(&ResourceGrant{}).
			Where("id = ? AND resource_type = ? AND resource_id = ? AND revoked_at IS NULL", grantID, resourceType, resourceID).
			UpdateColumn("revoked_at", time.Now())
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return gorm.ErrRecordNotFound
		}
		return writeAudit(tx, actorUserID, AuditGrantRevoke, resourceType, resourceID, map[string]any{"grantId": grantID})
	})
}

// GrantView is a grant with its role name, for API responses.
type GrantView struct {
	ID          uint       `json:"id"`
	GranteeType string     `json:"granteeType"`
	GranteeID   uint       `json:"granteeId"`
	RoleID      uint       `json:"roleId"`
	RoleName    string     `json:"roleName"`
	GrantedBy   uint       `json:"grantedBy"`
	GrantedAt   time.Time  `json:"grantedAt"`
	ExpiresAt   *time.Time `json:"expiresAt"`
	RevokedAt   *time.Time `json:"revokedAt"`
}

// List returns the row's grants, newest first. Pass activeOnly to hide
// revoked and expired ones.
func (s *GrantService) List(ctx context.Context, resourceType string, resourceID uint, activeOnly bool) ([]GrantView, error) {
	q := s.db.WithContext(ctx).Table("resource_grants").
		Select("resource_grants.id, resource_grants.grantee_type, resource_grants.grantee_id, resource_grants.role_id, roles.name AS role_name, "+
			"resource_grants.granted_by, resource_grants.created_at AS granted_at, resource_grants.expires_at, resource_grants.revoked_at").
		Joins("JOIN roles ON roles.id = resource_grants.role_id").
		Where("resource_grants.resource_type = ? AND resource_grants.resource_id = ? AND resource_grants.deleted_at IS NULL", resourceType, resourceID)
	if activeOnly {
		q = q.Where("resource_grants.revoked_at IS NULL AND (resource_grants.expires_at IS NULL OR resource_grants.expires_at > ?)", time.Now())
	}
	var out []GrantView
	err := q.Order("resource_grants.id desc").Scan(&out).Error
	return out, err
}
