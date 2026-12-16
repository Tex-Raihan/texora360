package rbac

import (
	"context"
	"errors"

	"gorm.io/gorm"

	"backend2/models"
)

// DefaultGroupName is the root group migration 0036 creates for data that
// predates groups.
const DefaultGroupName = "Default"

// Backfill carries the pre-group model into the new one. It is idempotent
// and safe on every boot:
//
//   - every user without a membership gets one, from users.group_id when it
//     points at a real group (else the Default group) and from users.role;
//   - every legacy assignments row with a role becomes a user grant, unless
//     an equivalent grant already exists.
//
// Run it after Seed, which creates the roles it points at.
func Backfill(ctx context.Context, db *gorm.DB, auth *Authorizer) error {
	if err := backfillMemberships(ctx, db); err != nil {
		return err
	}
	if err := backfillAssignments(ctx, db); err != nil {
		return err
	}
	if auth != nil {
		auth.Invalidate()
	}
	return nil
}

func defaultGroupID(ctx context.Context, db *gorm.DB) (uint, error) {
	var g Group
	err := db.WithContext(ctx).Where("parent_group_id = 0 AND name = ?", DefaultGroupName).First(&g).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return 0, nil
	}
	return g.ID, err
}

func backfillMemberships(ctx context.Context, db *gorm.DB) error {
	defaultGID, err := defaultGroupID(ctx, db)
	if err != nil || defaultGID == 0 {
		return err // no Default group: the migration has not run, nothing to attach to
	}

	var roles []Role
	if err := db.WithContext(ctx).Find(&roles).Error; err != nil {
		return err
	}
	roleID := make(map[string]uint, len(roles))
	for _, r := range roles {
		roleID[r.Name] = r.ID
	}
	var groups []Group
	if err := db.WithContext(ctx).Select("id").Find(&groups).Error; err != nil {
		return err
	}
	groupExists := make(map[uint]bool, len(groups))
	for _, g := range groups {
		groupExists[g.ID] = true
	}

	var users []models.User
	if err := db.WithContext(ctx).
		Select("id", "role", "group_id").
		Where("id NOT IN (?)", db.Model(&GroupMember{}).Select("user_id")).
		Find(&users).Error; err != nil {
		return err
	}
	for _, u := range users {
		rid, ok := roleID[u.Role]
		if !ok {
			continue // unknown role name: leave the user on the role-string fallback
		}
		gid := defaultGID
		if u.GroupID != 0 && groupExists[u.GroupID] {
			gid = u.GroupID
		}
		m := GroupMember{UserID: u.ID, GroupID: gid, RoleID: rid}
		if err := db.WithContext(ctx).Create(&m).Error; err != nil {
			return err
		}
	}
	return nil
}

func backfillAssignments(ctx context.Context, db *gorm.DB) error {
	var roles []Role
	if err := db.WithContext(ctx).Find(&roles).Error; err != nil {
		return err
	}
	roleID := make(map[string]uint, len(roles))
	for _, r := range roles {
		roleID[r.Name] = r.ID
	}

	var assignments []Assignment
	if err := db.WithContext(ctx).Find(&assignments).Error; err != nil {
		return err
	}
	for _, a := range assignments {
		// A CAD buyer assignment covers every sheet of a buyer and is read
		// live (cad_buyer.go); it is not a share of one row.
		if isCadBuyerAssignment(a) {
			continue
		}
		rid, ok := roleID[a.Role]
		if !ok {
			continue
		}
		var n int64
		if err := db.WithContext(ctx).Model(&ResourceGrant{}).
			Where("resource_type = ? AND resource_id = ? AND grantee_type = ? AND grantee_id = ? AND revoked_at IS NULL",
				a.ResourceType, a.ResourceID, GranteeUser, a.AssigneeUserID).
			Count(&n).Error; err != nil {
			return err
		}
		if n > 0 {
			continue
		}
		g := ResourceGrant{
			ResourceType: a.ResourceType,
			ResourceID:   a.ResourceID,
			GranteeType:  GranteeUser,
			GranteeID:    a.AssigneeUserID,
			RoleID:       rid,
			GrantedBy:    a.OUId,
		}
		g.OUId = a.OUId
		if err := db.WithContext(ctx).Create(&g).Error; err != nil {
			return err
		}
	}
	return nil
}
