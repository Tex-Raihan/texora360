package rbac

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// Access groups (GID): head / partial access by buyer and by factory.
//
// An access group is made for one role (MemberRoleID) and holds a set of
// buyers and a set of factories, either of which may be empty. Only users
// whose users.role is that role can be members.
//
//   - partial: the user is in at least one active access group made for their
//     current role.
//   - head: the user is in no such group. They keep everything their role
//     allows.
//
// Buyers and factories narrow separately (AccessScope):
//
//   - A partial user is limited by buyer when at least one of their groups
//     holds a buyer; they then see only the buyers of those groups (the
//     union). Groups holding no buyer do not widen that.
//   - Factories work the same way, on their own.
//   - A record that has both a buyer and a factory must pass both checks.
//   - A group holding neither limits nothing.
//
// Role names are whatever the admin creates; nothing here names a role.
// A buyer may be in any number of groups, and a user in any number of
// groups.
//
// Access groups are kept apart from Group/GroupMember on purpose: a
// GroupMember row enrolls a user in the group-tree authorizer
// (snapshot.isEnrolled), which switches them off their role-string access.
// Access groups only narrow by buyer.
//
// Nothing here is cached: UserAccessScope reads live, so a change applies on
// the user's next request.

// PermBuyerGroupManage lets a role create and edit access groups (the
// "sys_manage_buyer_group" template). Which roles act as heads is the
// admin's choice on the Role Permission page.
const PermBuyerGroupManage = "buyer_group:manage"

// Audit actions for access groups, written to access_audit.
const (
	AuditAccessGroupCreate    = "access_group.create"
	AuditAccessGroupUpdate    = "access_group.update"
	AuditAccessGroupBuyers    = "access_group.set_buyers"
	AuditAccessGroupFactories = "access_group.set_factories"
	AuditAccessGroupMembers   = "access_group.set_members"
	AuditAccessGroupDelete    = "access_group.delete"
	AuditAccessGroupLeave     = "access_group.role_changed"
)

// AccessGroup is one GID.
type AccessGroup struct {
	dbmodel.Base
	// GroupCode is "GID-<id padded to 4>", set right after insert.
	GroupCode    string `json:"groupCode" gorm:"size:20;not null;default:'';uniqueIndex:ux_access_groups_group_code,where:deleted_at IS NULL AND group_code <> ''"`
	Name         string `json:"name" gorm:"size:100;not null;uniqueIndex:ux_access_groups_name,where:deleted_at IS NULL" validate:"required,max=100"`
	Description  string `json:"description" gorm:"not null;default:''"`
	MemberRoleID uint   `json:"memberRoleId" gorm:"index:idx_access_groups_member_role_id;not null" validate:"required"`
	IsActive     bool   `json:"isActive" gorm:"not null;default:true"`
}

func (AccessGroup) TableName() string { return "access_groups" }

func (g *AccessGroup) Validate() error               { return models.Validate(g) }
func (g *AccessGroup) BeforeCreate(_ *gorm.DB) error { return g.Validate() }
func (g *AccessGroup) BeforeUpdate(_ *gorm.DB) error { return g.Validate() }

// AccessGroupBuyer puts one buyer in one group. OUId is who added it.
type AccessGroupBuyer struct {
	ID            uint      `json:"id" gorm:"primaryKey;autoIncrement"`
	AccessGroupID uint      `json:"accessGroupId" gorm:"uniqueIndex:ux_access_group_buyer;not null"`
	BuyerID       uint      `json:"buyerId" gorm:"uniqueIndex:ux_access_group_buyer;index:idx_access_group_buyers_buyer_id;not null"`
	OUId          uint      `json:"ouId" gorm:"column:ou_id;not null;default:0"`
	CreatedAt     time.Time `json:"createdAt"`
}

func (AccessGroupBuyer) TableName() string { return "access_group_buyers" }

// AccessGroupFactory puts one factory in one group. OUId is who added it.
type AccessGroupFactory struct {
	ID            uint      `json:"id" gorm:"primaryKey;autoIncrement"`
	AccessGroupID uint      `json:"accessGroupId" gorm:"uniqueIndex:ux_access_group_factory;not null"`
	FactoryID     uint      `json:"factoryId" gorm:"uniqueIndex:ux_access_group_factory;index:idx_access_group_factories_factory_id;not null"`
	OUId          uint      `json:"ouId" gorm:"column:ou_id;not null;default:0"`
	CreatedAt     time.Time `json:"createdAt"`
}

func (AccessGroupFactory) TableName() string { return "access_group_factories" }

// AccessGroupMember puts one user in one group. OUId is who added them.
type AccessGroupMember struct {
	ID            uint      `json:"id" gorm:"primaryKey;autoIncrement"`
	AccessGroupID uint      `json:"accessGroupId" gorm:"uniqueIndex:ux_access_group_member;not null"`
	UserID        uint      `json:"userId" gorm:"uniqueIndex:ux_access_group_member;index:idx_access_group_members_user_id;not null"`
	OUId          uint      `json:"ouId" gorm:"column:ou_id;not null;default:0"`
	CreatedAt     time.Time `json:"createdAt"`
}

func (AccessGroupMember) TableName() string { return "access_group_members" }

// AccessGroupModels lists the access group tables, for test setups.
func AccessGroupModels() []any {
	return []any{&AccessGroup{}, &AccessGroupBuyer{}, &AccessGroupFactory{}, &AccessGroupMember{}}
}

// GroupCodeFor formats an access group's GID.
func GroupCodeFor(id uint) string { return fmt.Sprintf("GID-%04d", id) }

// ---- views ---------------------------------------------------------------

// AccessGroupUser is one member as the group page shows it.
type AccessGroupUser struct {
	ID    uint   `json:"id"`
	Name  string `json:"name"`
	Email string `json:"email"`
}

// AccessGroupView is one group with its role, buyers, factories and members.
type AccessGroupView struct {
	ID             uint              `json:"id"`
	GroupCode      string            `json:"groupCode"`
	Name           string            `json:"name"`
	Description    string            `json:"description"`
	MemberRoleID   uint              `json:"memberRoleId"`
	MemberRoleName string            `json:"memberRoleName"`
	IsActive       bool              `json:"isActive"`
	BuyerIDs       []uint            `json:"buyerIds"`
	FactoryIDs     []uint            `json:"factoryIds"`
	Members        []AccessGroupUser `json:"members"`
	Version        int               `json:"version"`
	CreatedAt      time.Time         `json:"createdAt"`
	UpdatedAt      time.Time         `json:"updatedAt"`
}

// AccessGroupInput creates a group. BuyerIDs, FactoryIDs and MemberIDs may
// be empty.
type AccessGroupInput struct {
	Name         string `json:"name"`
	Description  string `json:"description"`
	MemberRoleID uint   `json:"memberRoleId"`
	BuyerIDs     []uint `json:"buyerIds"`
	FactoryIDs   []uint `json:"factoryIds"`
	MemberIDs    []uint `json:"memberIds"`
}

// AccessGroupUpdate changes a group's own fields; nil leaves one unchanged.
// The member role cannot change: members were checked against it.
type AccessGroupUpdate struct {
	Name        *string `json:"name"`
	Description *string `json:"description"`
	IsActive    *bool   `json:"isActive"`
}

// ---- reads ---------------------------------------------------------------

// ListAccessGroups returns every access group, or only those made for roleID
// when it is non-zero, ordered by name.
func ListAccessGroups(ctx context.Context, db *gorm.DB, roleID uint) ([]AccessGroupView, error) {
	db = db.WithContext(ctx)
	q := db.Model(&AccessGroup{})
	if roleID != 0 {
		q = q.Where("member_role_id = ?", roleID)
	}
	var groups []AccessGroup
	if err := q.Order("LOWER(name), id").Find(&groups).Error; err != nil {
		return nil, err
	}
	return buildViews(db, groups)
}

// GetAccessGroup returns one access group, or dbmodel.ErrNotFound.
func GetAccessGroup(ctx context.Context, db *gorm.DB, id uint) (AccessGroupView, error) {
	g, err := loadAccessGroup(db.WithContext(ctx), id)
	if err != nil {
		return AccessGroupView{}, err
	}
	views, err := buildViews(db.WithContext(ctx), []AccessGroup{g})
	if err != nil {
		return AccessGroupView{}, err
	}
	return views[0], nil
}

func loadAccessGroup(tx *gorm.DB, id uint) (AccessGroup, error) {
	var g AccessGroup
	if err := tx.First(&g, id).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return g, dbmodel.ErrNotFound
		}
		return g, err
	}
	return g, nil
}

// buildViews adds role names, buyer ids, factory ids and members to groups,
// in four queries whatever the number of groups.
func buildViews(db *gorm.DB, groups []AccessGroup) ([]AccessGroupView, error) {
	out := make([]AccessGroupView, 0, len(groups))
	if len(groups) == 0 {
		return out, nil
	}
	groupIDs := make([]uint, 0, len(groups))
	roleIDs := make([]uint, 0, len(groups))
	for _, g := range groups {
		groupIDs = append(groupIDs, g.ID)
		roleIDs = append(roleIDs, g.MemberRoleID)
	}

	var roles []Role
	if err := db.Unscoped().Where("id IN ?", roleIDs).Find(&roles).Error; err != nil {
		return nil, err
	}
	roleName := map[uint]string{}
	for _, r := range roles {
		roleName[r.ID] = r.Name
	}

	var buyers []AccessGroupBuyer
	if err := db.Where("access_group_id IN ?", groupIDs).Order("buyer_id").Find(&buyers).Error; err != nil {
		return nil, err
	}
	buyersBy := map[uint][]uint{}
	for _, b := range buyers {
		buyersBy[b.AccessGroupID] = append(buyersBy[b.AccessGroupID], b.BuyerID)
	}

	var factories []AccessGroupFactory
	if err := db.Where("access_group_id IN ?", groupIDs).Order("factory_id").Find(&factories).Error; err != nil {
		return nil, err
	}
	factoriesBy := map[uint][]uint{}
	for _, f := range factories {
		factoriesBy[f.AccessGroupID] = append(factoriesBy[f.AccessGroupID], f.FactoryID)
	}

	var members []struct {
		AccessGroupID uint
		ID            uint
		Name          string
		Email         string
	}
	if err := db.Raw(`SELECT m.access_group_id, u.id, u.name, u.email
FROM access_group_members m
JOIN users u ON u.id = m.user_id AND u.deleted_at IS NULL
WHERE m.access_group_id IN ?
ORDER BY LOWER(u.name), u.id`, groupIDs).Scan(&members).Error; err != nil {
		return nil, err
	}
	membersBy := map[uint][]AccessGroupUser{}
	for _, m := range members {
		membersBy[m.AccessGroupID] = append(membersBy[m.AccessGroupID], AccessGroupUser{ID: m.ID, Name: m.Name, Email: m.Email})
	}

	for _, g := range groups {
		v := AccessGroupView{
			ID: g.ID, GroupCode: g.GroupCode, Name: g.Name, Description: g.Description,
			MemberRoleID: g.MemberRoleID, MemberRoleName: roleName[g.MemberRoleID],
			IsActive: g.IsActive, BuyerIDs: buyersBy[g.ID], FactoryIDs: factoriesBy[g.ID], Members: membersBy[g.ID],
			Version: g.Version, CreatedAt: g.CreatedAt, UpdatedAt: g.UpdatedAt,
		}
		if v.BuyerIDs == nil {
			v.BuyerIDs = []uint{}
		}
		if v.FactoryIDs == nil {
			v.FactoryIDs = []uint{}
		}
		if v.Members == nil {
			v.Members = []AccessGroupUser{}
		}
		out = append(out, v)
	}
	return out, nil
}

// ---- writes --------------------------------------------------------------

// CreateAccessGroup creates a group for in.MemberRoleID with its buyers,
// factories and members, and gives it its GID.
func CreateAccessGroup(ctx context.Context, db *gorm.DB, actorUserID uint, in AccessGroupInput) (AccessGroupView, error) {
	name := strings.TrimSpace(in.Name)
	if name == "" {
		return AccessGroupView{}, dbmodel.Invalid("name is required")
	}
	if in.MemberRoleID == 0 {
		return AccessGroupView{}, dbmodel.Invalid("memberRoleId is required")
	}
	buyerIDs, err := uniqueIDs("buyerIds", in.BuyerIDs)
	if err != nil {
		return AccessGroupView{}, err
	}
	factoryIDs, err := uniqueIDs("factoryIds", in.FactoryIDs)
	if err != nil {
		return AccessGroupView{}, err
	}
	memberIDs, err := uniqueIDs("memberIds", in.MemberIDs)
	if err != nil {
		return AccessGroupView{}, err
	}

	var id uint
	err = db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		roleName, err := roleNameByID(tx, in.MemberRoleID)
		if err != nil {
			return err
		}
		if err := checkNameFree(tx, name, 0); err != nil {
			return err
		}
		if err := checkBuyersExist(tx, buyerIDs); err != nil {
			return err
		}
		if err := checkFactoriesExist(tx, factoryIDs); err != nil {
			return err
		}
		if err := checkMembersHaveRole(tx, memberIDs, roleName); err != nil {
			return err
		}

		g := AccessGroup{Name: name, Description: strings.TrimSpace(in.Description), MemberRoleID: in.MemberRoleID, IsActive: true}
		g.OUId = actorUserID
		if err := tx.Create(&g).Error; err != nil {
			return err
		}
		g.GroupCode = GroupCodeFor(g.ID)
		if err := tx.Model(&g).UpdateColumn("group_code", g.GroupCode).Error; err != nil {
			return err
		}
		id = g.ID

		for _, b := range buyerIDs {
			if err := tx.Create(&AccessGroupBuyer{AccessGroupID: g.ID, BuyerID: b, OUId: actorUserID}).Error; err != nil {
				return err
			}
		}
		for _, f := range factoryIDs {
			if err := tx.Create(&AccessGroupFactory{AccessGroupID: g.ID, FactoryID: f, OUId: actorUserID}).Error; err != nil {
				return err
			}
		}
		for _, u := range memberIDs {
			if err := tx.Create(&AccessGroupMember{AccessGroupID: g.ID, UserID: u, OUId: actorUserID}).Error; err != nil {
				return err
			}
		}
		return writeAudit(tx, actorUserID, AuditAccessGroupCreate, "access_group", g.ID, map[string]any{
			"groupCode": g.GroupCode, "name": g.Name, "memberRole": roleName,
			"buyerIds": buyerIDs, "factoryIds": factoryIDs, "memberIds": memberIDs,
		})
	})
	if err != nil {
		return AccessGroupView{}, err
	}
	return GetAccessGroup(ctx, db, id)
}

// UpdateAccessGroup changes a group's name, description or active state.
// Deactivating a group makes its members head again unless they are in
// another active group.
func UpdateAccessGroup(ctx context.Context, db *gorm.DB, actorUserID, id uint, in AccessGroupUpdate) (AccessGroupView, error) {
	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		g, err := loadAccessGroup(tx, id)
		if err != nil {
			return err
		}
		changes := map[string]any{}
		if in.Name != nil {
			name := strings.TrimSpace(*in.Name)
			if name == "" {
				return dbmodel.Invalid("name must not be empty")
			}
			if name != g.Name {
				if err := checkNameFree(tx, name, g.ID); err != nil {
					return err
				}
				changes["name"] = name
			}
		}
		if in.Description != nil {
			if d := strings.TrimSpace(*in.Description); d != g.Description {
				changes["description"] = d
			}
		}
		if in.IsActive != nil && *in.IsActive != g.IsActive {
			changes["is_active"] = *in.IsActive
		}
		if len(changes) == 0 {
			return nil
		}
		changes["version"] = gorm.Expr("version + 1")
		changes["updated_at"] = time.Now()
		if err := tx.Model(&AccessGroup{}).Where("id = ?", g.ID).UpdateColumns(changes).Error; err != nil {
			return err
		}
		delete(changes, "version")
		delete(changes, "updated_at")
		return writeAudit(tx, actorUserID, AuditAccessGroupUpdate, "access_group", g.ID, changes)
	})
	if err != nil {
		return AccessGroupView{}, err
	}
	return GetAccessGroup(ctx, db, id)
}

// SetAccessGroupBuyers replaces the group's buyers with buyerIDs (empty
// clears them). A buyer may be in other groups too.
func SetAccessGroupBuyers(ctx context.Context, db *gorm.DB, actorUserID, id uint, buyerIDs []uint) (AccessGroupView, error) {
	want, err := uniqueIDs("buyerIds", buyerIDs)
	if err != nil {
		return AccessGroupView{}, err
	}
	err = db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if _, err := loadAccessGroup(tx, id); err != nil {
			return err
		}
		if err := checkBuyersExist(tx, want); err != nil {
			return err
		}
		var current []AccessGroupBuyer
		if err := tx.Where("access_group_id = ?", id).Find(&current).Error; err != nil {
			return err
		}
		have := make([]uint, 0, len(current))
		for _, c := range current {
			have = append(have, c.BuyerID)
		}
		added, removed := diffIDs(have, want)
		if len(added) == 0 && len(removed) == 0 {
			return nil
		}
		if len(removed) > 0 {
			if err := tx.Where("access_group_id = ? AND buyer_id IN ?", id, removed).Delete(&AccessGroupBuyer{}).Error; err != nil {
				return err
			}
		}
		for _, b := range added {
			if err := tx.Create(&AccessGroupBuyer{AccessGroupID: id, BuyerID: b, OUId: actorUserID}).Error; err != nil {
				return err
			}
		}
		if err := bumpAccessGroup(tx, id); err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditAccessGroupBuyers, "access_group", id,
			map[string]any{"addedBuyerIds": added, "removedBuyerIds": removed})
	})
	if err != nil {
		return AccessGroupView{}, err
	}
	return GetAccessGroup(ctx, db, id)
}

// SetAccessGroupFactories replaces the group's factories with factoryIDs
// (empty clears them). A factory may be in other groups too.
func SetAccessGroupFactories(ctx context.Context, db *gorm.DB, actorUserID, id uint, factoryIDs []uint) (AccessGroupView, error) {
	want, err := uniqueIDs("factoryIds", factoryIDs)
	if err != nil {
		return AccessGroupView{}, err
	}
	err = db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if _, err := loadAccessGroup(tx, id); err != nil {
			return err
		}
		if err := checkFactoriesExist(tx, want); err != nil {
			return err
		}
		var have []uint
		if err := tx.Model(&AccessGroupFactory{}).Where("access_group_id = ?", id).Pluck("factory_id", &have).Error; err != nil {
			return err
		}
		added, removed := diffIDs(have, want)
		if len(added) == 0 && len(removed) == 0 {
			return nil
		}
		if len(removed) > 0 {
			if err := tx.Where("access_group_id = ? AND factory_id IN ?", id, removed).Delete(&AccessGroupFactory{}).Error; err != nil {
				return err
			}
		}
		for _, f := range added {
			if err := tx.Create(&AccessGroupFactory{AccessGroupID: id, FactoryID: f, OUId: actorUserID}).Error; err != nil {
				return err
			}
		}
		if err := bumpAccessGroup(tx, id); err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditAccessGroupFactories, "access_group", id,
			map[string]any{"addedFactoryIds": added, "removedFactoryIds": removed})
	})
	if err != nil {
		return AccessGroupView{}, err
	}
	return GetAccessGroup(ctx, db, id)
}

// SetAccessGroupMembers replaces the group's members with userIDs (empty
// clears them). Every user must have the group's role. A user may be in
// other groups too.
func SetAccessGroupMembers(ctx context.Context, db *gorm.DB, actorUserID, id uint, userIDs []uint) (AccessGroupView, error) {
	want, err := uniqueIDs("memberIds", userIDs)
	if err != nil {
		return AccessGroupView{}, err
	}
	err = db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		g, err := loadAccessGroup(tx, id)
		if err != nil {
			return err
		}
		roleName, err := roleNameByID(tx, g.MemberRoleID)
		if err != nil {
			return err
		}
		if err := checkMembersHaveRole(tx, want, roleName); err != nil {
			return err
		}
		var current []AccessGroupMember
		if err := tx.Where("access_group_id = ?", id).Find(&current).Error; err != nil {
			return err
		}
		have := make([]uint, 0, len(current))
		for _, c := range current {
			have = append(have, c.UserID)
		}
		added, removed := diffIDs(have, want)
		if len(added) == 0 && len(removed) == 0 {
			return nil
		}
		if len(removed) > 0 {
			if err := tx.Where("access_group_id = ? AND user_id IN ?", id, removed).Delete(&AccessGroupMember{}).Error; err != nil {
				return err
			}
		}
		for _, u := range added {
			if err := tx.Create(&AccessGroupMember{AccessGroupID: id, UserID: u, OUId: actorUserID}).Error; err != nil {
				return err
			}
		}
		if err := bumpAccessGroup(tx, id); err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditAccessGroupMembers, "access_group", id,
			map[string]any{"addedUserIds": added, "removedUserIds": removed})
	})
	if err != nil {
		return AccessGroupView{}, err
	}
	return GetAccessGroup(ctx, db, id)
}

// DeleteAccessGroup soft-deletes the group and removes its buyers,
// factories and members. Its members become head again unless they are in another group.
func DeleteAccessGroup(ctx context.Context, db *gorm.DB, actorUserID, id uint) error {
	return db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		g, err := loadAccessGroup(tx, id)
		if err != nil {
			return err
		}
		var memberIDs []uint
		if err := tx.Model(&AccessGroupMember{}).Where("access_group_id = ?", id).Order("user_id").Pluck("user_id", &memberIDs).Error; err != nil {
			return err
		}
		var buyerIDs []uint
		if err := tx.Model(&AccessGroupBuyer{}).Where("access_group_id = ?", id).Order("buyer_id").Pluck("buyer_id", &buyerIDs).Error; err != nil {
			return err
		}
		var factoryIDs []uint
		if err := tx.Model(&AccessGroupFactory{}).Where("access_group_id = ?", id).Order("factory_id").Pluck("factory_id", &factoryIDs).Error; err != nil {
			return err
		}
		if err := tx.Where("access_group_id = ?", id).Delete(&AccessGroupMember{}).Error; err != nil {
			return err
		}
		if err := tx.Where("access_group_id = ?", id).Delete(&AccessGroupBuyer{}).Error; err != nil {
			return err
		}
		if err := tx.Where("access_group_id = ?", id).Delete(&AccessGroupFactory{}).Error; err != nil {
			return err
		}
		if err := tx.Delete(&AccessGroup{}, id).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditAccessGroupDelete, "access_group", id, map[string]any{
			"groupCode": g.GroupCode, "name": g.Name, "buyerIds": buyerIDs, "factoryIds": factoryIDs, "memberIds": memberIDs,
		})
	})
}

// RemoveUserFromOtherRoleGroups removes userID from every access group not
// made for newRole, inside the caller's tx. Call it when a user's role
// changes. UserAccessScope already ignores those memberships; this keeps the
// group page accurate. It returns the group ids the user left.
func RemoveUserFromOtherRoleGroups(tx *gorm.DB, actorUserID, userID uint, newRole string) ([]uint, error) {
	var groupIDs []uint
	if err := tx.Raw(`SELECT m.access_group_id
FROM access_group_members m
JOIN access_groups g ON g.id = m.access_group_id
LEFT JOIN roles r ON r.id = g.member_role_id
WHERE m.user_id = ? AND (r.name IS NULL OR r.name <> ?)
ORDER BY m.access_group_id`, userID, newRole).Scan(&groupIDs).Error; err != nil {
		return nil, err
	}
	if len(groupIDs) == 0 {
		return nil, nil
	}
	if err := tx.Where("user_id = ? AND access_group_id IN ?", userID, groupIDs).Delete(&AccessGroupMember{}).Error; err != nil {
		return nil, err
	}
	if err := writeAudit(tx, actorUserID, AuditAccessGroupLeave, "user", userID,
		map[string]any{"newRole": newRole, "removedFromGroupIds": groupIDs}); err != nil {
		return nil, err
	}
	return groupIDs, nil
}

// ---- head / partial ------------------------------------------------------

// Access levels reported by UserAccessScope.
const (
	AccessLevelHead    = "head"
	AccessLevelPartial = "partial"
)

// AccessScope is what a user may see by buyer and by factory.
type AccessScope struct {
	// Level is AccessLevelHead or AccessLevelPartial (in at least one
	// active group). A partial user is narrowed only by the kinds their
	// groups hold: see BuyersRestricted and FactoriesRestricted.
	Level string `json:"level"`
	// GroupIDs are the active groups that make the user partial.
	GroupIDs []uint `json:"groupIds"`
	// BuyersRestricted: at least one of those groups holds a buyer, so the
	// user sees only BuyerIDs (the union of those groups' buyers; empty
	// means no buyer at all).
	BuyersRestricted bool   `json:"buyersRestricted"`
	BuyerIDs         []uint `json:"buyerIds"`
	// FactoriesRestricted / FactoryIDs: the same for factories.
	FactoriesRestricted bool   `json:"factoriesRestricted"`
	FactoryIDs          []uint `json:"factoryIds"`
}

// IsHead reports whether the user is in no active group.
func (s AccessScope) IsHead() bool { return s.Level != AccessLevelPartial }

// AllowsBuyer reports whether the scope reaches buyerID.
func (s AccessScope) AllowsBuyer(buyerID uint) bool {
	return !s.BuyersRestricted || dbmodel.ContainsID(s.BuyerIDs, buyerID)
}

// AllowsFactory reports whether the scope reaches factoryID.
func (s AccessScope) AllowsFactory(factoryID uint) bool {
	return !s.FactoriesRestricted || dbmodel.ContainsID(s.FactoryIDs, factoryID)
}

// UserAccessScope reports whether userID is head or partial and, if partial,
// which buyers and factories they reach. A membership counts only while the
// group is active and made for the user's current role, so a role change
// takes effect at once.
//
// A group still limits a kind when the buyers or factories it holds have
// since been deleted: the user then reaches none of that kind, rather than
// all of it.
func UserAccessScope(ctx context.Context, db *gorm.DB, userID uint) (AccessScope, error) {
	scope := AccessScope{Level: AccessLevelHead, GroupIDs: []uint{}, BuyerIDs: []uint{}, FactoryIDs: []uint{}}
	if userID == 0 {
		return scope, nil
	}
	db = db.WithContext(ctx)
	// Every access check asks this, and most users are in no group: answer
	// them from one indexed lookup before the join.
	var memberships int64
	if err := db.Model(&AccessGroupMember{}).Where("user_id = ?", userID).
		Limit(1).Count(&memberships).Error; err != nil {
		return scope, err
	}
	if memberships == 0 {
		return scope, nil
	}
	var groupIDs []uint
	if err := db.Raw(`SELECT g.id
FROM access_group_members m
JOIN access_groups g ON g.id = m.access_group_id AND g.deleted_at IS NULL AND g.is_active = ?
JOIN roles r ON r.id = g.member_role_id AND r.deleted_at IS NULL
JOIN users u ON u.id = m.user_id AND u.deleted_at IS NULL AND u.role = r.name
WHERE m.user_id = ?
ORDER BY g.id`, true, userID).Scan(&groupIDs).Error; err != nil {
		return scope, err
	}
	if len(groupIDs) == 0 {
		return scope, nil
	}
	scope.Level = AccessLevelPartial
	scope.GroupIDs = groupIDs

	var err error
	if scope.BuyersRestricted, scope.BuyerIDs, err = groupHoldings(db, groupIDs,
		"access_group_buyers", "buyer_id", "buyers"); err != nil {
		return scope, err
	}
	if scope.FactoriesRestricted, scope.FactoryIDs, err = groupHoldings(db, groupIDs,
		"access_group_factories", "factory_id", "factories"); err != nil {
		return scope, err
	}
	return scope, nil
}

// groupHoldings reads one kind the groups hold (joinTable.column, pointing at
// masterTable): restricted is true when any group holds any row of it, and
// ids are the union of those still live, sorted. masterTable is read only
// when the groups hold something.
func groupHoldings(db *gorm.DB, groupIDs []uint, joinTable, column, masterTable string) (restricted bool, ids []uint, err error) {
	var held []uint
	if err := db.Table(joinTable).Where("access_group_id IN ?", groupIDs).
		Distinct(column).Pluck(column, &held).Error; err != nil {
		return false, nil, err
	}
	if len(held) == 0 {
		return false, []uint{}, nil
	}
	var live []uint
	if err := db.Table(masterTable).Where("id IN ? AND deleted_at IS NULL", held).
		Pluck("id", &live).Error; err != nil {
		return true, nil, err
	}
	set := map[uint]bool{}
	for _, id := range live {
		set[id] = true
	}
	return true, sortedIDs(set), nil
}

// AccessGroupRef names one group a user is in.
type AccessGroupRef struct {
	ID        uint   `json:"id"`
	GroupCode string `json:"groupCode"`
	Name      string `json:"name"`
}

// ActiveAccessGroupsByUser returns, per user, the groups that make them
// partial (the same rule as UserAccessScope: active group, made for the
// user's current role), ordered by GID. userIDs nil means every user. A user
// absent from the map is head.
func ActiveAccessGroupsByUser(ctx context.Context, db *gorm.DB, userIDs []uint) (map[uint][]AccessGroupRef, error) {
	out := map[uint][]AccessGroupRef{}
	if userIDs != nil && len(userIDs) == 0 {
		return out, nil
	}
	q := `SELECT m.user_id, g.id, g.group_code, g.name
FROM access_group_members m
JOIN access_groups g ON g.id = m.access_group_id AND g.deleted_at IS NULL AND g.is_active = ?
JOIN roles r ON r.id = g.member_role_id AND r.deleted_at IS NULL
JOIN users u ON u.id = m.user_id AND u.deleted_at IS NULL AND u.role = r.name`
	args := []any{true}
	if userIDs != nil {
		q += " WHERE m.user_id IN ?"
		args = append(args, userIDs)
	}
	q += " ORDER BY m.user_id, g.id"
	var rows []struct {
		UserID    uint
		ID        uint
		GroupCode string
		Name      string
	}
	if err := db.WithContext(ctx).Raw(q, args...).Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.UserID] = append(out[r.UserID], AccessGroupRef{ID: r.ID, GroupCode: r.GroupCode, Name: r.Name})
	}
	return out, nil
}

// AccessGroupRoleOption is a role a group can be made for.
type AccessGroupRoleOption struct {
	ID   uint   `json:"id"`
	Name string `json:"name"`
}

// AccessGroupBuyerOption is a buyer a group can hold.
type AccessGroupBuyerOption struct {
	ID        uint   `json:"id"`
	BuyerName string `json:"buyerName"`
	BuyerCode string `json:"buyerCode"`
}

// AccessGroupFactoryOption is a factory a group can hold.
type AccessGroupFactoryOption struct {
	ID        uint   `json:"id"`
	FullName  string `json:"fullName"`
	ShortName string `json:"shortName"`
}

// AccessGroupUserOption is a user who can join a group of the chosen role.
type AccessGroupUserOption struct {
	ID    uint   `json:"id"`
	Name  string `json:"name"`
	Email string `json:"email"`
	Role  string `json:"role"`
}

// AccessGroupOptions is everything the group page picks from, so it needs no
// other permission to load.
type AccessGroupOptions struct {
	Roles     []AccessGroupRoleOption    `json:"roles"`
	Buyers    []AccessGroupBuyerOption   `json:"buyers"`
	Factories []AccessGroupFactoryOption `json:"factories"`
	// Users are the users of RoleID; empty when no role was asked for.
	Users []AccessGroupUserOption `json:"users"`
}

// ListAccessGroupOptions returns the roles a group can be made for (every
// role), every buyer, every factory, and the users of roleID when it is
// non-zero.
func ListAccessGroupOptions(ctx context.Context, db *gorm.DB, roleID uint) (AccessGroupOptions, error) {
	out := AccessGroupOptions{Roles: []AccessGroupRoleOption{}, Buyers: []AccessGroupBuyerOption{},
		Factories: []AccessGroupFactoryOption{}, Users: []AccessGroupUserOption{}}
	db = db.WithContext(ctx)

	if err := db.Model(&Role{}).Select("id, name").
		Order("LOWER(name), id").Scan(&out.Roles).Error; err != nil {
		return out, err
	}
	if err := db.Table("buyers").Select("id, buyer_name, buyer_code").
		Where("deleted_at IS NULL AND TRIM(COALESCE(buyer_name, '')) <> ''").
		Order("LOWER(buyer_name), id").Scan(&out.Buyers).Error; err != nil {
		return out, err
	}
	if err := db.Table("factories").Select("id, full_name, short_name").
		Where("deleted_at IS NULL").
		Order("LOWER(full_name), id").Scan(&out.Factories).Error; err != nil {
		return out, err
	}
	if roleID == 0 {
		return out, nil
	}
	roleName, err := roleNameByID(db, roleID)
	if err != nil {
		return out, err
	}
	if err := db.Table("users").Select("id, name, email, role").
		Where("role = ? AND deleted_at IS NULL", roleName).
		Order("LOWER(name), id").Scan(&out.Users).Error; err != nil {
		return out, err
	}
	return out, nil
}

// ---- enforcement ---------------------------------------------------------

// WithAccessGroupScope adds the access group narrowing to a cost sheet policy:
// BuyerScope / FactoryScope report a partial user's buyers and factories,
// and BuyerOfRow reads a row's buyer from its cost sheet
// (RowRef.CostSheetID, else GrantID). Cost sheets name no factory, so only
// models that set GenericService.FactoryOf (order book, order projection)
// are checked by factory. It only narrows; dbmodel.AllowRow applies it after
// every other rule. A failed lookup fails closed (nothing reachable).
func WithAccessGroupScope(policy dbmodel.AccessPolicy, db *gorm.DB) dbmodel.AccessPolicy {
	policy.BuyerScope = func(ctx context.Context, userID uint) ([]uint, bool) {
		scope, err := UserAccessScope(ctx, db, userID)
		if err != nil {
			return nil, true
		}
		return scope.BuyerIDs, scope.BuyersRestricted
	}
	policy.FactoryScope = func(ctx context.Context, userID uint) ([]uint, bool) {
		scope, err := UserAccessScope(ctx, db, userID)
		if err != nil {
			return nil, true
		}
		return scope.FactoryIDs, scope.FactoriesRestricted
	}
	policy.BuyerOfRow = func(ctx context.Context, row dbmodel.RowRef) (uint, bool) {
		sheetID := row.CostSheetID
		if sheetID == 0 {
			sheetID = row.GrantID
		}
		if sheetID == 0 {
			return 0, false
		}
		return CostSheetBuyerID(ctx, db, sheetID), true
	}
	return policy
}

// CostSheetBuyerID is the buyer of a cost sheet, 0 when it has none or does
// not exist.
func CostSheetBuyerID(ctx context.Context, db *gorm.DB, costSheetID uint) uint {
	var ids []*uint
	if err := db.WithContext(ctx).Table("cost_sheets").Where("id = ?", costSheetID).
		Pluck("buyer_id", &ids).Error; err != nil || len(ids) == 0 || ids[0] == nil {
		return 0
	}
	return *ids[0]
}

// Buyer expressions for list filters: the buyer of a row reached through
// its cost sheet, or through its item's cost sheet.
const (
	costSheetBuyerSQL = "(SELECT bcs.buyer_id FROM cost_sheets bcs WHERE bcs.id = %s)"
	itemBuyerSQL      = "(SELECT bcs.buyer_id FROM items bi JOIN cost_sheets bcs ON bcs.id = bi.cost_sheet_id WHERE bi.id = %s)"
)

// BuyerViaCostSheet is the buyer expression for a row whose cost sheet id is
// costSheetIDExpr (e.g. "items.cost_sheet_id").
func BuyerViaCostSheet(costSheetIDExpr string) string {
	return fmt.Sprintf(costSheetBuyerSQL, costSheetIDExpr)
}

// BuyerViaItem is the buyer expression for a row whose item id is itemIDExpr.
func BuyerViaItem(itemIDExpr string) string {
	return fmt.Sprintf(itemBuyerSQL, itemIDExpr)
}

// RestrictQueryToUserBuyers ANDs "buyerExpr IN (the user's buyers)" onto q
// when userID is limited by buyer, and returns q unchanged otherwise. For
// queries that do not go through an AccessPolicy (buyers, sourcing,
// dashboards).
func RestrictQueryToUserBuyers(ctx context.Context, db, q *gorm.DB, userID uint, buyerExpr string) (*gorm.DB, error) {
	scope, err := UserAccessScope(ctx, db, userID)
	if err != nil {
		return nil, err
	}
	if !scope.BuyersRestricted {
		return q, nil
	}
	return dbmodel.RestrictToBuyers(q, buyerExpr, scope.BuyerIDs), nil
}

// RestrictQueryToUserFactories narrows q to rows whose free-text factory
// column (factoryNameExpr, e.g. "orderbook.factory") names one of the
// user's factories, when userID is limited by factory (FactoryNameFilter
// has the matching rule). It returns q unchanged otherwise.
func RestrictQueryToUserFactories(ctx context.Context, db, q *gorm.DB, userID uint, factoryNameExpr string) (*gorm.DB, error) {
	scope, err := UserAccessScope(ctx, db, userID)
	if err != nil {
		return nil, err
	}
	if !scope.FactoriesRestricted {
		return q, nil
	}
	return FactoryNameFilter(factoryNameExpr)(q, scope.FactoryIDs), nil
}

// FactoryNameFilter is the list filter for a model whose rows name their
// factory in free text (factoryNameExpr): it keeps rows whose name matches
// the full or short name of one of factoryIDs (trimmed, ignoring case, the
// same rule as the capacity board), and rows that name no factory yet,
// which are not narrowed by factory (see dbmodel.FactoryAllowed). For
// GenericService.FactoryRestrict.
func FactoryNameFilter(factoryNameExpr string) func(q *gorm.DB, factoryIDs []uint) *gorm.DB {
	return func(q *gorm.DB, factoryIDs []uint) *gorm.DB {
		unset := fmt.Sprintf("TRIM(COALESCE(%s, '')) = ''", factoryNameExpr)
		if len(factoryIDs) == 0 {
			return q.Where(unset)
		}
		return q.Where(fmt.Sprintf(`(%s OR LOWER(TRIM(%s)) IN (
SELECT LOWER(TRIM(af.full_name)) FROM factories af WHERE af.id IN ? AND af.deleted_at IS NULL
UNION
SELECT LOWER(TRIM(af.short_name)) FROM factories af WHERE af.id IN ? AND af.deleted_at IS NULL AND TRIM(COALESCE(af.short_name, '')) <> ''))`,
			unset, factoryNameExpr), factoryIDs, factoryIDs)
	}
}

// FactoryIDByName resolves a free-text factory name to its factory, the
// same way FactoryNameFilter matches: known=false for an empty name (not
// narrowed), id 0 for a name that matches no live factory. For
// GenericService.FactoryOf. A failed lookup reads as id 0 (fails closed).
func FactoryIDByName(db *gorm.DB, name string) (factoryID uint, known bool) {
	key := strings.ToLower(strings.TrimSpace(name))
	if key == "" {
		return 0, false
	}
	var ids []uint
	if err := db.Table("factories").
		Where("deleted_at IS NULL AND (LOWER(TRIM(short_name)) = ? OR LOWER(TRIM(full_name)) = ?)", key, key).
		Order("id").Limit(1).Pluck("id", &ids).Error; err != nil || len(ids) == 0 {
		return 0, true
	}
	return ids[0], true
}

// ---- helpers -------------------------------------------------------------

func roleNameByID(tx *gorm.DB, roleID uint) (string, error) {
	var r Role
	if err := tx.First(&r, roleID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return "", dbmodel.Invalid("role %d does not exist", roleID)
		}
		return "", err
	}
	return r.Name, nil
}

// checkNameFree refuses a name another live group already uses, ignoring
// case. exceptID is the group being renamed (0 on create).
func checkNameFree(tx *gorm.DB, name string, exceptID uint) error {
	var n int64
	if err := tx.Model(&AccessGroup{}).
		Where("LOWER(name) = ? AND id <> ?", strings.ToLower(name), exceptID).
		Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		return dbmodel.Invalid("an access group named %q already exists", name)
	}
	return nil
}

func checkFactoriesExist(tx *gorm.DB, ids []uint) error {
	if len(ids) == 0 {
		return nil
	}
	var n int64
	if err := tx.Table("factories").Where("id IN ? AND deleted_at IS NULL", ids).Count(&n).Error; err != nil {
		return err
	}
	if int(n) != len(ids) {
		return dbmodel.Invalid("one or more factories do not exist")
	}
	return nil
}

func checkBuyersExist(tx *gorm.DB, ids []uint) error {
	if len(ids) == 0 {
		return nil
	}
	var n int64
	if err := tx.Table("buyers").Where("id IN ? AND deleted_at IS NULL", ids).Count(&n).Error; err != nil {
		return err
	}
	if int(n) != len(ids) {
		return dbmodel.Invalid("one or more buyers do not exist")
	}
	return nil
}

// checkMembersHaveRole refuses any user who does not exist or whose role is
// not roleName, naming them.
func checkMembersHaveRole(tx *gorm.DB, ids []uint, roleName string) error {
	if len(ids) == 0 {
		return nil
	}
	var users []struct {
		ID   uint
		Name string
		Role string
	}
	if err := tx.Table("users").Select("id, name, role").
		Where("id IN ? AND deleted_at IS NULL", ids).Scan(&users).Error; err != nil {
		return err
	}
	if len(users) != len(ids) {
		return dbmodel.Invalid("one or more users do not exist")
	}
	var wrong []string
	for _, u := range users {
		if u.Role != roleName {
			wrong = append(wrong, fmt.Sprintf("%s (%s)", u.Name, u.Role))
		}
	}
	if len(wrong) > 0 {
		sort.Strings(wrong)
		return dbmodel.Invalid("only users with the %s role can join this group: %s", roleName, strings.Join(wrong, ", "))
	}
	return nil
}

func bumpAccessGroup(tx *gorm.DB, id uint) error {
	return tx.Model(&AccessGroup{}).Where("id = ?", id).
		UpdateColumns(map[string]any{"version": gorm.Expr("version + 1"), "updated_at": time.Now()}).Error
}

// uniqueIDs de-duplicates ids, sorted, refusing 0. nil becomes empty.
func uniqueIDs(field string, ids []uint) ([]uint, error) {
	set := map[uint]bool{}
	for _, id := range ids {
		if id == 0 {
			return nil, dbmodel.Invalid("%s must not contain 0", field)
		}
		set[id] = true
	}
	return sortedIDs(set), nil
}

// diffIDs returns what want adds to have and what it removes, both sorted.
func diffIDs(have, want []uint) (added, removed []uint) {
	h := map[uint]bool{}
	for _, id := range have {
		h[id] = true
	}
	w := map[uint]bool{}
	for _, id := range want {
		w[id] = true
		if !h[id] {
			added = append(added, id)
		}
	}
	for _, id := range have {
		if !w[id] {
			removed = append(removed, id)
		}
	}
	sort.Slice(added, func(i, j int) bool { return added[i] < added[j] })
	sort.Slice(removed, func(i, j int) bool { return removed[i] < removed[j] })
	return added, removed
}

func sortedIDs(set map[uint]bool) []uint {
	out := make([]uint, 0, len(set))
	for id := range set {
		out = append(out, id)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}
