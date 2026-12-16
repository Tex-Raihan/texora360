package rbac

import (
	"context"
	"errors"
	"strconv"
	"strings"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// kindRank orders the group kinds top-down: a group may only contain kinds
// ranked below its own (super merchant > merchant > buyer group).
var kindRank = map[string]int{
	GroupKindSuperMerchant: 0,
	GroupKindMerchant:      1,
	GroupKindBuyerGroup:    2,
}

// GroupService maintains the group tree. It is the only writer of
// Group.Path, which the authorizer relies on to find a group's subtree.
type GroupService struct {
	db   *gorm.DB
	auth *Authorizer
}

func NewGroupService(db *gorm.DB, auth *Authorizer) *GroupService {
	return &GroupService{db: db, auth: auth}
}

func (s *GroupService) invalidate() {
	if s.auth != nil {
		s.auth.Invalidate()
	}
}

// Create adds a group under parentID (0 = a root group) and sets its path.
func (s *GroupService) Create(ctx context.Context, actorUserID uint, g *Group) error {
	if g.Kind == "" {
		g.Kind = GroupKindMerchant
	}
	g.IsActive = true
	g.Path = ""

	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		parentPath := "/"
		if g.ParentGroupID != 0 {
			var parent Group
			if err := tx.First(&parent, g.ParentGroupID).Error; err != nil {
				if errors.Is(err, gorm.ErrRecordNotFound) {
					return dbmodel.Invalid("parent group %d does not exist", g.ParentGroupID)
				}
				return err
			}
			if !parent.IsActive {
				return dbmodel.Invalid("parent group %d is inactive", parent.ID)
			}
			if err := checkNesting(parent.Kind, g.Kind); err != nil {
				return err
			}
			parentPath = parent.Path
		}
		if err := tx.Create(g).Error; err != nil {
			return err
		}
		g.Path = parentPath + strconv.FormatUint(uint64(g.ID), 10) + "/"
		if err := tx.Model(g).UpdateColumn("path", g.Path).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditGroupCreate, "group", g.ID, map[string]any{"parent": g.ParentGroupID, "kind": g.Kind})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

func checkNesting(parentKind, childKind string) error {
	pr, pok := kindRank[parentKind]
	cr, cok := kindRank[childKind]
	if !pok || !cok {
		return dbmodel.Invalid("unknown group kind")
	}
	if cr <= pr {
		return dbmodel.Invalid("a %s group cannot be placed under a %s group", childKind, parentKind)
	}
	return nil
}

// Move re-parents group id under newParentID (0 = root) and rewrites the
// path of its whole subtree. Rows keep pointing at their group id, so no row
// data changes — only who can reach them.
func (s *GroupService) Move(ctx context.Context, actorUserID, id, newParentID uint) error {
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var g Group
		if err := tx.First(&g, id).Error; err != nil {
			return err
		}
		newPath := "/"
		if newParentID != 0 {
			var parent Group
			if err := tx.First(&parent, newParentID).Error; err != nil {
				if errors.Is(err, gorm.ErrRecordNotFound) {
					return dbmodel.Invalid("parent group %d does not exist", newParentID)
				}
				return err
			}
			if strings.HasPrefix(parent.Path, g.Path) {
				return dbmodel.Invalid("a group cannot be moved under itself or its own subtree")
			}
			if err := checkNesting(parent.Kind, g.Kind); err != nil {
				return err
			}
			newPath = parent.Path
		}
		oldPath := g.Path
		newPath += strconv.FormatUint(uint64(g.ID), 10) + "/"

		// substr/length/|| behave the same on Postgres and SQLite.
		if err := tx.Exec(
			"UPDATE groups SET path = ? || substr(path, length(?) + 1) WHERE path LIKE ?",
			newPath, oldPath, oldPath+"%",
		).Error; err != nil {
			return err
		}
		if err := tx.Model(&Group{}).Where("id = ?", id).UpdateColumn("parent_group_id", newParentID).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditGroupMove, "group", id, map[string]any{"from": oldPath, "to": newPath})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

// SetActive enables or disables a group. An inactive group, and everything
// below it, stops conferring access.
func (s *GroupService) SetActive(ctx context.Context, actorUserID, id uint, active bool) error {
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		res := tx.Model(&Group{}).Where("id = ?", id).UpdateColumn("is_active", active)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return gorm.ErrRecordNotFound
		}
		return writeAudit(tx, actorUserID, AuditGroupActive, "group", id, map[string]any{"active": active})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

// Descendants lists id and every group below it, ordered by path.
func (s *GroupService) Descendants(ctx context.Context, id uint) ([]Group, error) {
	var g Group
	if err := s.db.WithContext(ctx).First(&g, id).Error; err != nil {
		return nil, err
	}
	var out []Group
	err := s.db.WithContext(ctx).Where("path LIKE ?", g.Path+"%").Order("path asc").Find(&out).Error
	return out, err
}

// Tree lists every group ordered by path, so a parent always precedes its
// children — enough for a client to build the tree.
func (s *GroupService) Tree(ctx context.Context) ([]Group, error) {
	var out []Group
	err := s.db.WithContext(ctx).Order("path asc").Find(&out).Error
	return out, err
}

// GrantCeiling adds key to the group's permission ceiling. A key the parent
// chain does not allow is rejected: a child can never exceed its ancestors.
func (s *GroupService) GrantCeiling(ctx context.Context, actorUserID, groupID uint, permissionKey string) error {
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var g Group
		if err := tx.First(&g, groupID).Error; err != nil {
			return err
		}
		var perm Permission
		if err := tx.Where("key = ?", permissionKey).First(&perm).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return dbmodel.Invalid("unknown permission %q", permissionKey)
			}
			return err
		}
		for _, ancestor := range parsePath(g.Path) {
			if ancestor == groupID {
				continue
			}
			var n int64
			if err := tx.Model(&GroupPermission{}).Where("group_id = ?", ancestor).Count(&n).Error; err != nil {
				return err
			}
			if n == 0 {
				continue // unrestricted ancestor
			}
			var has int64
			if err := tx.Model(&GroupPermission{}).Where("group_id = ? AND permission_key = ?", ancestor, permissionKey).Count(&has).Error; err != nil {
				return err
			}
			if has == 0 {
				return dbmodel.Invalid("permission %q is not allowed by ancestor group %d", permissionKey, ancestor)
			}
		}
		gp := GroupPermission{GroupID: groupID, PermissionKey: permissionKey}
		if err := tx.Where(gp).FirstOrCreate(&gp).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditCeilingGrant, "group", groupID, map[string]any{"permission": permissionKey})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

// RevokeCeiling removes key from the group's ceiling. Removing the last key
// makes the group unrestricted again (an empty ceiling means "no limit").
func (s *GroupService) RevokeCeiling(ctx context.Context, actorUserID, groupID uint, permissionKey string) error {
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Where("group_id = ? AND permission_key = ?", groupID, permissionKey).Delete(&GroupPermission{}).Error; err != nil {
			return err
		}
		return writeAudit(tx, actorUserID, AuditCeilingRevoke, "group", groupID, map[string]any{"permission": permissionKey})
	})
	if err == nil {
		s.invalidate()
	}
	return err
}

// Ceiling lists the permission keys in the group's own ceiling.
func (s *GroupService) Ceiling(ctx context.Context, groupID uint) ([]string, error) {
	var keys []string
	err := s.db.WithContext(ctx).Model(&GroupPermission{}).Where("group_id = ?", groupID).Order("permission_key").Pluck("permission_key", &keys).Error
	return keys, err
}
