// Package rbac is requirement #4's net-new domain: role/permission/group/
// assignment functionality that doesn't exist anywhere in backend, backend2,
// or backend3 today (backend only has informal, scattered privileged-role
// string maps repeated in every controller; backend3 anticipated a
// GroupID field but never built a Group domain — see dbmodel.Base's
// comment). It's built on the same platform primitives as everything else:
// every model here embeds dbmodel.Base, so it plugs into the generic
// GenericService[T,PT,DTO]/BaseController[T] from Phase 1/5 exactly like
// backend2's 14 pre-existing models do.
package rbac

import (
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// Role is the canonical registry a User.Role string is checked against.
// backend/backend2's Role was (and on the User struct itself, still is) an
// unconstrained free string — this doesn't change that column, it gives it
// a source of truth an admin UI can list/edit instead of role names living
// only as string literals scattered across controllers.
type Role struct {
	dbmodel.Base
	Name        string `json:"name" gorm:"uniqueIndex;not null" validate:"required"`
	Description string `json:"description"`
	// Permissions is what the role may do: one {code, value} per
	// RolePermissionTemplate, true and false alike. Writes go through
	// role_definition.go, which validates the codes, completes the list from
	// the catalog and keeps RolePermission grants in step. Null means "never
	// configured".
	Permissions datatypes.JSON `json:"permissions" gorm:"type:jsonb"`
}

// ImmutableFields: RolePermission.RoleName and User.Role refer to a role by
// name, so a name is chosen at create and never changed.
func (r *Role) ImmutableFields() []string { return []string{"name"} }

func (r *Role) Validate() error               { return models.Validate(r) }
func (r *Role) BeforeCreate(_ *gorm.DB) error { return r.Validate() }
func (r *Role) BeforeUpdate(_ *gorm.DB) error { return r.Validate() }

// Permission is one fine-grained capability, keyed by convention as
// "<resource>:<action>" (e.g. "buyer:write") rather than an enum, so a new
// domain can register a permission without a schema change.
type Permission struct {
	dbmodel.Base
	Key         string `json:"key" gorm:"uniqueIndex;not null" validate:"required"`
	Description string `json:"description"`
}

func (p *Permission) Validate() error               { return models.Validate(p) }
func (p *Permission) BeforeCreate(_ *gorm.DB) error { return p.Validate() }
func (p *Permission) BeforeUpdate(_ *gorm.DB) error { return p.Validate() }

// RolePermissionTemplate is the catalog of every permission a role can have,
// described for an admin UI: a stable code, a question-style name, where it
// sits (Section / SubSection) and whether it is on by default (Value).
//
// Code is the permission's "enum" and follows one format — lower snake_case,
// <section prefix>_<verb>_<subject> (e.g. sys_create_group, cs_view_all),
// enforced by the permcode validator in models/validation.go. It is the
// stable id other tables should reference, so it cannot be changed after
// create. Section stays an open string (like Permission.Key) so a new domain
// can add its own without a schema change.
//
// This is a catalog only: it does not itself grant anything. The authorizer
// still reads Permission/RolePermission keys.
type RolePermissionTemplate struct {
	dbmodel.Base
	Code        string `json:"code" gorm:"uniqueIndex;not null" validate:"required,max=64,permcode"`
	Name        string `json:"name" gorm:"not null" validate:"required"`
	Description string `json:"description" gorm:"not null;default:''"`
	Section     string `json:"section" gorm:"index:idx_rpt_section;not null" validate:"required"`
	SubSection  string `json:"subSection" gorm:"index:idx_rpt_section;not null;default:''"`
	// Value is the template's default granted state.
	Value bool `json:"value" gorm:"not null;default:false"`
}

func (t *RolePermissionTemplate) Validate() error               { return models.Validate(t) }
func (t *RolePermissionTemplate) BeforeCreate(_ *gorm.DB) error { return t.Validate() }
func (t *RolePermissionTemplate) BeforeUpdate(_ *gorm.DB) error { return t.Validate() }

// ImmutableFields: a code is referenced by id elsewhere, so it is chosen at
// create and never changed.
func (t *RolePermissionTemplate) ImmutableFields() []string { return []string{"code"} }

// RolePermission is the Role<->Permission join — which permissions a role
// grants. It's managed as a set (see repo.go's Grant/Revoke), not through
// the generic CRUD controller, so it doesn't need dbmodel.Base/Model[T].
type RolePermission struct {
	ID            uint   `json:"id" gorm:"primaryKey;autoIncrement"`
	RoleName      string `json:"roleName" gorm:"uniqueIndex:ux_role_permission;not null" validate:"required"`
	PermissionKey string `json:"permissionKey" gorm:"uniqueIndex:ux_role_permission;not null" validate:"required"`
}

func (rp *RolePermission) Validate() error               { return models.Validate(rp) }
func (rp *RolePermission) BeforeCreate(_ *gorm.DB) error { return rp.Validate() }

// Group kinds describe a group's place in the business hierarchy:
// a super merchant contains merchants, which contain buyer groups. The kind
// is informational (UI, validation of sensible nesting); access follows the
// tree (Path), not the kind.
const (
	GroupKindSuperMerchant = "SUPER_MERCHANT"
	GroupKindMerchant      = "MERCHANT"
	GroupKindBuyerGroup    = "BUYER_GROUP"
)

// Group is a node in the group tree. Every row carries its owning group in
// dbmodel.Base.OUGid, and a user reaches a group through GroupMember.
//
// ParentGroupID 0 means root (the repo-wide "0 means none" convention).
// Path is the materialized path of ancestor ids, e.g. "/1/4/9/" for group 9
// under 4 under 1; a group's subtree is every group whose Path starts with
// its own. GroupService (groups.go) is the only writer of Path.
type Group struct {
	dbmodel.Base
	Name          string `json:"name" gorm:"uniqueIndex:ux_group_parent_name;not null" validate:"required"`
	Description   string `json:"description"`
	ParentGroupID uint   `json:"parentGroupId" gorm:"uniqueIndex:ux_group_parent_name;not null;default:0"`
	Path          string `json:"path" gorm:"not null;default:''"`
	Kind          string `json:"kind" gorm:"not null;default:MERCHANT" validate:"omitempty,oneof=SUPER_MERCHANT MERCHANT BUYER_GROUP"`
	IsActive      bool   `json:"isActive" gorm:"not null;default:true"`
}

func (g *Group) Validate() error               { return models.Validate(g) }
func (g *Group) BeforeCreate(_ *gorm.DB) error { return g.Validate() }
func (g *Group) BeforeUpdate(_ *gorm.DB) error { return g.Validate() }

// GroupPermission is one entry of a group's permission ceiling: a member's
// effective permissions in the group are their role's permissions
// intersected with this set. Managed as a set like RolePermission.
type GroupPermission struct {
	ID            uint   `json:"id" gorm:"primaryKey;autoIncrement"`
	GroupID       uint   `json:"groupId" gorm:"uniqueIndex:ux_group_permission;not null" validate:"required"`
	PermissionKey string `json:"permissionKey" gorm:"uniqueIndex:ux_group_permission;not null" validate:"required"`
}

func (gp *GroupPermission) Validate() error               { return models.Validate(gp) }
func (gp *GroupPermission) BeforeCreate(_ *gorm.DB) error { return gp.Validate() }

// GroupMember says UserID belongs to GroupID with RoleID. A user can have
// many memberships (one per group); it replaces User.GroupID/User.Role.
type GroupMember struct {
	dbmodel.Base
	UserID  uint `json:"userId" gorm:"uniqueIndex:ux_group_member;not null" validate:"required"`
	GroupID uint `json:"groupId" gorm:"uniqueIndex:ux_group_member;index;not null" validate:"required"`
	RoleID  uint `json:"roleId" gorm:"not null" validate:"required"`
}

func (m *GroupMember) Validate() error               { return models.Validate(m) }
func (m *GroupMember) BeforeCreate(_ *gorm.DB) error { return m.Validate() }
func (m *GroupMember) BeforeUpdate(_ *gorm.DB) error { return m.Validate() }

// Grantee kinds for ResourceGrant.
const (
	GranteeUser  = "user"
	GranteeGroup = "group"
)

// ResourceGrant shares one row (ResourceType + ResourceID) with a user or a
// whole group under a role: the grantee gets exactly that role's
// permissions on that row, nothing more. The owner group keeps ownership.
// Revoking sets RevokedAt (the row stays for audit); ExpiresAt is optional.
type ResourceGrant struct {
	dbmodel.Base
	ResourceType string     `json:"resourceType" gorm:"index:idx_resource_grants_resource;not null" validate:"required"`
	ResourceID   uint       `json:"resourceId" gorm:"index:idx_resource_grants_resource;not null" validate:"required"`
	GranteeType  string     `json:"granteeType" gorm:"index:idx_resource_grants_grantee;not null" validate:"required,oneof=user group"`
	GranteeID    uint       `json:"granteeId" gorm:"index:idx_resource_grants_grantee;not null" validate:"required"`
	RoleID       uint       `json:"roleId" gorm:"not null" validate:"required"`
	GrantedBy    uint       `json:"grantedBy" gorm:"not null;default:0"`
	ExpiresAt    *time.Time `json:"expiresAt"`
	RevokedAt    *time.Time `json:"revokedAt"`
}

func (g *ResourceGrant) Validate() error               { return models.Validate(g) }
func (g *ResourceGrant) BeforeCreate(_ *gorm.DB) error { return g.Validate() }
func (g *ResourceGrant) BeforeUpdate(_ *gorm.DB) error { return g.Validate() }

// Active reports whether the grant currently confers access.
func (g *ResourceGrant) Active(now time.Time) bool {
	if g.RevokedAt != nil {
		return false
	}
	return g.ExpiresAt == nil || g.ExpiresAt.After(now)
}

// AccessAudit is the append-only log of RBAC changes (grants, revokes,
// membership and permission edits) — what the legacy backend's
// assign_activities table did for cost-sheet assignment only.
type AccessAudit struct {
	ID          uint           `json:"id" gorm:"primaryKey;autoIncrement"`
	CreatedAt   time.Time      `json:"createdAt"`
	ActorUserID uint           `json:"actorUserId" gorm:"index;not null;default:0"`
	Action      string         `json:"action" gorm:"not null"`
	SubjectType string         `json:"subjectType" gorm:"index:idx_access_audit_subject;not null"`
	SubjectID   uint           `json:"subjectId" gorm:"index:idx_access_audit_subject;not null;default:0"`
	Detail      datatypes.JSON `json:"detail"`
}

// Assignment records that AssigneeUserID has been given a role/capacity
// over one specific resource (ResourceType + ResourceID) — one generic
// table standing in for what would otherwise be a bespoke many2many per
// resource pair. It directly supersedes backend2's dead
// User.AssignedCostSheets/CostSheet.AssignedUsers many2many (wired at the
// model level in models/user.go and models/cost_sheet.go but never exposed
// at the API layer) and generalizes backend's flat, Product-only
// AssignActivity audit table into something query-able across every
// resource type, not just cost sheets.
//
// There's no separate AssignedByUserID field: dbmodel.Base's OUId (stamped
// automatically by GenericService.Create from the caller's identity — see
// internal/platform/dbmodel/service.go) already records who created the
// row, i.e. who made the assignment, so a second field would just
// duplicate it.
type Assignment struct {
	dbmodel.Base
	ResourceType   string `json:"resourceType" gorm:"uniqueIndex:ux_assignment;not null" validate:"required"`
	ResourceID     uint   `json:"resourceId" gorm:"uniqueIndex:ux_assignment;not null" validate:"required"`
	AssigneeUserID uint   `json:"assigneeUserId" gorm:"index;uniqueIndex:ux_assignment;not null" validate:"required"`
	// Role is the capacity being assigned in (e.g. "reviewer", "owner") —
	// optional; leave empty for a plain "has access to this resource"
	// assignment with no finer distinction.
	Role string `json:"role" gorm:"uniqueIndex:ux_assignment"`
}

func (a *Assignment) Validate() error               { return models.Validate(a) }
func (a *Assignment) BeforeCreate(_ *gorm.DB) error { return a.Validate() }
func (a *Assignment) BeforeUpdate(_ *gorm.DB) error { return a.Validate() }

// TableName matches migration 0036 (GORM would pluralise to access_audits).
func (AccessAudit) TableName() string { return "access_audit" }

// AccessModels lists every table the group-aware authorizer reads, so test
// setups (and AutoMigrate callers) can create them in one go.
func AccessModels() []any {
	return []any{&Role{}, &Permission{}, &RolePermission{}, &Assignment{},
		&Group{}, &GroupPermission{}, &GroupMember{}, &ResourceGrant{}, &AccessAudit{}}
}
