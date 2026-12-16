package rbac

import (
	"context"
	"errors"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// MembershipService manages group_members: which users belong to which
// groups, in which role.
type MembershipService struct {
	db   *gorm.DB
	auth *Authorizer
}

func NewMembershipService(db *gorm.DB, auth *Authorizer) *MembershipService {
	return &MembershipService{db: db, auth: auth}
}

func (s *MembershipService) invalidate() {
	if s.auth != nil {
		s.auth.Invalidate()
	}
}

func (s *MembershipService) roleID(tx *gorm.DB, roleName string) (uint, error) {
	var r Role
	if err := tx.Where("name = ?", roleName).First(&r).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return 0, dbmodel.Invalid("unknown role %q", roleName)
		}
		return 0, err
	}
	return r.ID, nil
}

// Add makes userID a member of groupID with roleName. Adding the same user
// to the same group twice is a conflict; use ChangeRole to change the role.
func (s *MembershipService) Add(ctx context.Context, actorUserID, userID, groupID uint, roleName string) (*GroupMember, error) {
	var m GroupMember
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var g Group
		if err := tx.First(&g, groupID).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return dbmodel.Invalid("group %d does not exist", groupID)
			}
			return err
		}
		roleID, err := s.roleID(tx, roleName)
		if err != nil {
			return err
		}
		var existing int64
		if err := tx.Model(&GroupMember{}).Where("user_id = ? AND group_id = ?", userID, groupID).Count(&existing).Error; err != nil {
			return err
		}
		if existing > 0 {
			return gorm.ErrDuplicatedKey
		}
		m = GroupMember{UserID: userID, GroupID: groupID, RoleID: roleID}
		if err := tx.Create(&m).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditMemberAdd, "user", userID, map[string]any{"group": groupID, "role": roleName})
	})
	if err != nil {
		return nil, err
	}
	s.invalidate()
	return &m, nil
}

// ChangeRole switches the user's role inside one group.
func (s *MembershipService) ChangeRole(ctx context.Context, actorUserID, userID, groupID uint, roleName string) error {
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		roleID, err := s.roleID(tx, roleName)
		if err != nil {
			return err
		}
		res := tx.Model(&GroupMember{}).Where("user_id = ? AND group_id = ?", userID, groupID).UpdateColumn("role_id", roleID)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return gorm.ErrRecordNotFound
		}
		return writeAudit(tx, actorUserID, AuditMemberChangeRole, "user", userID, map[string]any{"group": groupID, "role": roleName})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

// Remove takes the user out of the group.
func (s *MembershipService) Remove(ctx context.Context, actorUserID, userID, groupID uint) error {
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		res := tx.Where("user_id = ? AND group_id = ?", userID, groupID).Delete(&GroupMember{})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return gorm.ErrRecordNotFound
		}
		return writeAudit(tx, actorUserID, AuditMemberRemove, "user", userID, map[string]any{"group": groupID})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

// MemberView is a membership joined with its group and role names.
type MemberView struct {
	UserID    uint   `json:"userId"`
	GroupID   uint   `json:"groupId"`
	GroupName string `json:"groupName"`
	RoleID    uint   `json:"roleId"`
	RoleName  string `json:"roleName"`
}

// ListForUser lists the user's memberships.
func (s *MembershipService) ListForUser(ctx context.Context, userID uint) ([]MemberView, error) {
	return s.list(ctx, "group_members.user_id = ?", userID)
}

// PrimaryMembership is the one membership a user acts under by default:
// their earliest-joined live one (group_members.id order, the same order
// ListForUser uses). Returns false when the user is in no group.
//
// It exists for the audit log, which stamps every activity row with the
// group role its actor actually holds — the role an admin assigned through
// a group, as opposed to users.role, which is what the caller's token
// carries (see docs/activity.md). It reads one row rather than going
// through ListForUser, because it runs on the write path.
//
// A user in several groups has one of them picked here. That is a
// simplification: claims don't carry a group yet, so there is no "the
// group this request was made in" to consult — the same assumption
// AccessPolicy.OwnerGroup already makes when it stamps a new row's group.
func PrimaryMembership(db *gorm.DB, userID uint) (MemberView, bool) {
	if db == nil || userID == 0 {
		return MemberView{}, false
	}
	var out MemberView
	err := db.Table("group_members").
		Select("group_members.user_id, group_members.group_id, groups.name AS group_name, group_members.role_id, roles.name AS role_name").
		Joins("JOIN groups ON groups.id = group_members.group_id").
		Joins("JOIN roles ON roles.id = group_members.role_id").
		Where("group_members.deleted_at IS NULL AND group_members.user_id = ?", userID).
		Order("group_members.id").
		Limit(1).
		Scan(&out).Error
	if err != nil || out.RoleName == "" {
		return MemberView{}, false
	}
	return out, true
}

// ListForGroup lists the group's direct members.
func (s *MembershipService) ListForGroup(ctx context.Context, groupID uint) ([]MemberView, error) {
	return s.list(ctx, "group_members.group_id = ?", groupID)
}

func (s *MembershipService) list(ctx context.Context, cond string, arg uint) ([]MemberView, error) {
	var out []MemberView
	err := s.db.WithContext(ctx).Table("group_members").
		Select("group_members.user_id, group_members.group_id, groups.name AS group_name, group_members.role_id, roles.name AS role_name").
		Joins("JOIN groups ON groups.id = group_members.group_id").
		Joins("JOIN roles ON roles.id = group_members.role_id").
		Where("group_members.deleted_at IS NULL").
		Where(cond, arg).
		Order("group_members.id").
		Scan(&out).Error
	return out, err
}
