package rbac

import (
	"context"
	"encoding/json"
	"fmt"
	"sort"

	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/internal/platform/dbmodel"
)

// RolePermissionSelection is one entry of Role.Permissions.
type RolePermissionSelection struct {
	Code  string `json:"code"`
	Value bool   `json:"value"`
}

// templatePermissionKeys maps a template code to the Permission key the
// authorizer checks. Several codes may share a key (it is granted when any of
// them is on). A code that is not listed is only stored on the role: it has
// no authorizer effect yet.
var templatePermissionKeys = map[string]string{
	"cs_view_less":   ResourceCostSheet + ":" + dbmodel.ActionViewLess,
	"cs_view_all":    ResourceCostSheet + ":" + dbmodel.ActionViewAll,
	"cs_patch_less":  ResourceCostSheet + ":" + dbmodel.ActionPatchLess,
	"cs_patch_all":   ResourceCostSheet + ":" + dbmodel.ActionPatchAll,
	"cs_create":      ResourceCostSheet + ":" + dbmodel.ActionCreate,
	"cs_update_mine": ResourceCostSheet + ":" + dbmodel.ActionUpdateMine,
	"cs_update_any":  ResourceCostSheet + ":" + dbmodel.ActionUpdateAny,
	"cs_delete_mine": ResourceCostSheet + ":" + dbmodel.ActionDeleteMine,
	"cs_delete_any":  ResourceCostSheet + ":" + dbmodel.ActionDeleteAny,
	"cs_share_mine":  ResourceCostSheet + ":" + dbmodel.ActionShareMine,
	"cs_share_any":   ResourceCostSheet + ":" + dbmodel.ActionShareAny,

	"cs_assign_cad_buyer": PermCadAssignBuyer,

	"sys_manage_buyer_group": PermBuyerGroupManage,

	"sys_create_group":  PermRBACManage,
	"sys_manage_group":  PermRBACManage,
	"sys_manage_member": PermRBACManage,
	"sys_manage_role":   PermRBACManage,
	"sys_view_user":     PermUserView,
	"sys_manage_user":   PermUserManage,
	"sys_create_user":   PermUserCreate,

	"sup_approve_application": PermSupplierApprove,

	"sap_upload_data":    PermSapWrite,
	"sap_create_request": PermSapWrite,
	"sap_delete_data":    PermSapDelete,
	"sap_decide_request": PermSapDecideRequest,

	"src_manage_group": PermSourcingGroupWrite,
	"src_manage_bid":   PermSourcingBidWrite,
	"src_verify_usn":   PermSourcingVerifyUsn,

	"src_create_supplier": PermSupplierCreate,
	"src_edit_supplier":   PermSupplierWrite,
	"src_delete_supplier": PermSupplierDelete,

	"cs_ie_approve":      PermCostSheetIeApprove,
	"cs_ie_send_back":    PermCostSheetIeSendBack,
	"cs_audit_approve":   PermCostSheetAuditApprove,
	"cs_audit_send_back": PermCostSheetAuditSendBack,
	"cs_ceo_approve":     PermCostSheetCeoApprove,
	"cs_ceo_send_back":   PermCostSheetCeoSendBack,

	"po_audit_approve": PermPoAuditApprove,
	"po_audit_reject":  PermPoAuditReject,
	"po_ceo_approve":   PermPoCeoApprove,
	"po_ceo_reject":    PermPoCeoReject,

	"pi_audit_approve": PermPiAuditApprove,
	"pi_audit_return":  PermPiAuditReturn,
	"pi_ceo_approve":   PermPiCeoApprove,
	"pi_ceo_return":    PermPiCeoReturn,

	"pq_audit_approve":   PermQuotationAuditApprove,
	"pq_audit_send_back": PermQuotationAuditSendBack,
	"pq_ceo_approve":     PermQuotationCeoApprove,
	"pq_ceo_send_back":   PermQuotationCeoSendBack,
}

// bypassExcludedCodes are the template codes PermissionBypassRole does not
// get automatically: the cost sheet, bid quotation, PO and PI approval codes, whose keys are never
// granted to ADMIN by default, so the app would otherwise show it Approve /
// Send Back buttons the server then rejects. ADMIN holds one of these only
// when its own stored Permissions switch it on — same as any other role.
var bypassExcludedCodes = map[string]bool{
	"cs_ie_approve": true, "cs_ie_send_back": true,
	"cs_audit_approve": true, "cs_audit_send_back": true,
	"cs_ceo_approve": true, "cs_ceo_send_back": true,
	"pq_audit_approve": true, "pq_audit_send_back": true,
	"pq_ceo_approve": true, "pq_ceo_send_back": true,
	"po_audit_approve": true, "po_audit_reject": true,
	"po_ceo_approve": true, "po_ceo_reject": true,
	"pi_audit_approve": true, "pi_audit_return": true,
	"pi_ceo_approve": true, "pi_ceo_return": true,
}

// SyncRoleDefinition makes role.Permissions complete and consistent, inside
// the caller's transaction:
//   - every code must be a known template, once (else a 422);
//   - a template the client left out keeps the value the role had before
//     (its catalog default for a new role);
//   - the stored list is the whole catalog, ordered by code;
//   - RolePermission grants for the mapped keys follow the selection. Keys
//     outside templatePermissionKeys (buyer:*, activity:read, ...) are never
//     touched.
//
// Called by the Role service after a create, put or patch, so a failure rolls
// the role write back.
func SyncRoleDefinition(tx *gorm.DB, role, before *Role) error {
	var in []RolePermissionSelection
	if len(role.Permissions) > 0 {
		if err := json.Unmarshal(role.Permissions, &in); err != nil {
			return dbmodel.Invalid("permissions must be an array of {code, value}")
		}
	}

	var catalog []RolePermissionTemplate
	if err := tx.Order("code").Find(&catalog).Error; err != nil {
		return err
	}
	chosen := make(map[string]bool, len(in))
	for _, s := range in {
		if _, dup := chosen[s.Code]; dup {
			return dbmodel.Invalid("permission %q is listed twice", s.Code)
		}
		chosen[s.Code] = s.Value
	}
	known := make(map[string]bool, len(catalog))
	for _, t := range catalog {
		known[t.Code] = true
	}
	for code := range chosen {
		if !known[code] {
			return dbmodel.Invalid("unknown permission %q", code)
		}
	}

	previous := map[string]bool{}
	if before != nil && len(before.Permissions) > 0 {
		var old []RolePermissionSelection
		if err := json.Unmarshal(before.Permissions, &old); err == nil {
			for _, s := range old {
				previous[s.Code] = s.Value
			}
		}
	}

	full := make([]RolePermissionSelection, 0, len(catalog))
	for _, t := range catalog {
		v, ok := chosen[t.Code]
		if !ok {
			if v, ok = previous[t.Code]; !ok {
				v = t.Value
			}
		}
		full = append(full, RolePermissionSelection{Code: t.Code, Value: v})
	}
	raw, err := json.Marshal(full)
	if err != nil {
		return err
	}
	role.Permissions = datatypes.JSON(raw)
	if err := tx.Model(&Role{}).Where("id = ?", role.ID).
		UpdateColumn("permissions", role.Permissions).Error; err != nil {
		return err
	}

	// A key is on when any template mapped to it is on.
	wanted := map[string]bool{}
	for _, s := range full {
		if key, ok := templatePermissionKeys[s.Code]; ok {
			wanted[key] = wanted[key] || s.Value
		}
	}
	keys := make([]string, 0, len(wanted))
	for k := range wanted {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, key := range keys {
		if wanted[key] {
			rp := RolePermission{RoleName: role.Name, PermissionKey: key}
			if err := tx.Clauses(clause.OnConflict{
				Columns:   []clause.Column{{Name: "role_name"}, {Name: "permission_key"}},
				DoNothing: true,
			}).Create(&rp).Error; err != nil {
				return fmt.Errorf("grant %s to %s: %w", key, role.Name, err)
			}
			continue
		}
		if err := tx.Where("role_name = ? AND permission_key = ?", role.Name, key).
			Delete(&RolePermission{}).Error; err != nil {
			return err
		}
	}
	return nil
}

// PermissionBypassRole gets every template code from
// EffectivePermissionCodes, whatever its stored Permissions say — except
// bypassExcludedCodes, which follow its stored Permissions.
const PermissionBypassRole = "ADMIN"

// EffectivePermissionCodes is the template codes switched on for roleName —
// what the frontend checks with can('code') to show or hide a page or
// action. PermissionBypassRole gets the whole catalog bar
// bypassExcludedCodes; any role gets its Permissions entries with value
// true. An unknown role, or one never configured, gets none. Sorted, never
// nil.
func EffectivePermissionCodes(ctx context.Context, db *gorm.DB, roleName string) ([]string, error) {
	on := map[string]bool{}
	if roleName == PermissionBypassRole {
		var catalog []string
		if err := db.WithContext(ctx).Model(&RolePermissionTemplate{}).
			Pluck("code", &catalog).Error; err != nil {
			return nil, err
		}
		for _, code := range catalog {
			if !bypassExcludedCodes[code] {
				on[code] = true
			}
		}
	}

	var role Role
	err := db.WithContext(ctx).Where("name = ?", roleName).Limit(1).Find(&role).Error
	if err != nil {
		return nil, err
	}
	if role.ID != 0 && len(role.Permissions) > 0 {
		var selections []RolePermissionSelection
		if err := json.Unmarshal(role.Permissions, &selections); err != nil {
			return nil, fmt.Errorf("role %s permissions: %w", roleName, err)
		}
		for _, s := range selections {
			if s.Value {
				on[s.Code] = true
			}
		}
	}
	// A sidebar entry switched on opens its page (sidebarPageCodes), whatever
	// that page's own "Can open …" tick says; permissions inside the page
	// are not affected.
	for navCode, pageCode := range sidebarPageCodes {
		if on[navCode] {
			on[pageCode] = true
		}
	}

	codes := make([]string, 0, len(on))
	for code := range on {
		codes = append(codes, code)
	}
	sort.Strings(codes)
	return codes, nil
}

// RemoveRoleGrants drops every RolePermission row of a deleted role.
func RemoveRoleGrants(tx *gorm.DB, role *Role) error {
	return tx.Where("role_name = ?", role.Name).Delete(&RolePermission{}).Error
}

// BackfillRoleDefinitions fills Role.Permissions for roles that never had it
// (permissions IS NULL), from the grants they already hold: a template is on
// when its mapped key is granted, and off when it has no mapped key. Roles
// that were configured are left alone, so it is safe on every boot. Call it
// after Seed and SeedPermissionTemplates.
func BackfillRoleDefinitions(ctx context.Context, db *gorm.DB) error {
	var roles []Role
	if err := db.WithContext(ctx).Where("permissions IS NULL").Find(&roles).Error; err != nil {
		return err
	}
	if len(roles) == 0 {
		return nil
	}
	var catalog []RolePermissionTemplate
	if err := db.WithContext(ctx).Order("code").Find(&catalog).Error; err != nil {
		return err
	}
	repo := NewRolePermissionRepo(db)
	for _, role := range roles {
		keys, err := repo.PermissionsForRole(ctx, role.Name)
		if err != nil {
			return err
		}
		granted := make(map[string]bool, len(keys))
		for _, k := range keys {
			granted[k] = true
		}
		defaults := map[string]bool{}
		for _, code := range roleTemplateDefaults[role.Name] {
			defaults[code] = true
		}
		full := make([]RolePermissionSelection, 0, len(catalog))
		for _, t := range catalog {
			key, mapped := templatePermissionKeys[t.Code]
			full = append(full, RolePermissionSelection{
				Code: t.Code,
				// Sidebar entries start shown — the staff sidebar for a staff
				// role, the supplier portal's for RoleSupplier.
				Value: (mapped && granted[key]) || defaults[t.Code] || sidebarDefaultOn(t.Section, role.Name),
			})
		}
		raw, err := json.Marshal(full)
		if err != nil {
			return err
		}
		if err := db.WithContext(ctx).Model(&Role{}).Where("id = ?", role.ID).
			UpdateColumn("permissions", datatypes.JSON(raw)).Error; err != nil {
			return err
		}
		if err := grantDefaultKeys(ctx, repo, role.Name, roleTemplateDefaults[role.Name]); err != nil {
			return err
		}
	}
	return nil
}

// grantDefaultKeys grants the Permission key mapped to each of codes — a
// default code switched on has to grant its key too, or the frontend would
// offer an action the server refuses. Called only at the moment a default
// is switched on, so an admin revoking it later is never undone.
func grantDefaultKeys(ctx context.Context, repo *RolePermissionRepo, roleName string, codes []string) error {
	for _, code := range codes {
		key, ok := templatePermissionKeys[code]
		if !ok {
			continue
		}
		if err := repo.Grant(ctx, roleName, key); err != nil {
			return fmt.Errorf("grant %s to %s: %w", key, roleName, err)
		}
	}
	return nil
}

// SeedRoleTemplateDefaults switches on roleTemplateDefaults' codes that an
// already-defined role doesn't list yet — e.g. the SAP codes for ACC_SAP
// when the SAP pages were added — and grants each added code's mapped key.
// A code the role already lists is left as it is, so an admin's choice on
// the Role Permission page stands. Safe on
// every boot; call it after BackfillRoleDefinitions.
func SeedRoleTemplateDefaults(ctx context.Context, db *gorm.DB) error {
	for name, codes := range roleTemplateDefaults {
		var role Role
		if err := db.WithContext(ctx).Where("name = ?", name).Limit(1).Find(&role).Error; err != nil {
			return err
		}
		if role.ID == 0 || len(role.Permissions) == 0 {
			continue // no such role, or BackfillRoleDefinitions builds it
		}
		var selections []RolePermissionSelection
		if err := json.Unmarshal(role.Permissions, &selections); err != nil {
			return fmt.Errorf("role %s permissions: %w", name, err)
		}
		listed := make(map[string]bool, len(selections))
		for _, s := range selections {
			listed[s.Code] = true
		}
		var added []string
		for _, code := range codes {
			if !listed[code] {
				selections = append(selections, RolePermissionSelection{Code: code, Value: true})
				added = append(added, code)
			}
		}
		if len(added) == 0 {
			continue
		}
		sort.Slice(selections, func(i, j int) bool { return selections[i].Code < selections[j].Code })
		raw, err := json.Marshal(selections)
		if err != nil {
			return err
		}
		if err := db.WithContext(ctx).Model(&Role{}).Where("id = ?", role.ID).
			UpdateColumn("permissions", datatypes.JSON(raw)).Error; err != nil {
			return err
		}
		if err := grantDefaultKeys(ctx, NewRolePermissionRepo(db), name, added); err != nil {
			return err
		}
	}
	return nil
}

// SeedNewTemplateCodesFromGrants lists, on every role whose definition is
// already stored, each permission-mapped template code it doesn't list yet —
// switched on when the role already holds the code's key, off otherwise. So
// a new tick on the Role Permission page (e.g. "Can delete a supplier?")
// starts out matching what the role could already do, the app shows the
// matching buttons, and saving the role later doesn't revoke the key.
// Codes a role already lists are never changed. Safe on every boot; call it
// after SeedRoleTemplateDefaults.
func SeedNewTemplateCodesFromGrants(ctx context.Context, db *gorm.DB) error {
	var catalog []RolePermissionTemplate
	if err := db.WithContext(ctx).Order("code").Find(&catalog).Error; err != nil {
		return err
	}
	var roles []Role
	if err := db.WithContext(ctx).Where("permissions IS NOT NULL").Find(&roles).Error; err != nil {
		return err
	}
	repo := NewRolePermissionRepo(db)
	for _, role := range roles {
		if len(role.Permissions) == 0 {
			continue
		}
		var selections []RolePermissionSelection
		if err := json.Unmarshal(role.Permissions, &selections); err != nil {
			return fmt.Errorf("role %s permissions: %w", role.Name, err)
		}
		listed := make(map[string]bool, len(selections))
		for _, s := range selections {
			listed[s.Code] = true
		}
		var granted map[string]bool
		added := false
		for _, t := range catalog {
			key, mapped := templatePermissionKeys[t.Code]
			if listed[t.Code] || !mapped {
				continue
			}
			if granted == nil {
				keys, err := repo.PermissionsForRole(ctx, role.Name)
				if err != nil {
					return err
				}
				granted = make(map[string]bool, len(keys))
				for _, k := range keys {
					granted[k] = true
				}
			}
			selections = append(selections, RolePermissionSelection{Code: t.Code, Value: granted[key]})
			added = true
		}
		if !added {
			continue
		}
		sort.Slice(selections, func(i, j int) bool { return selections[i].Code < selections[j].Code })
		raw, err := json.Marshal(selections)
		if err != nil {
			return err
		}
		if err := db.WithContext(ctx).Model(&Role{}).Where("id = ?", role.ID).
			UpdateColumn("permissions", datatypes.JSON(raw)).Error; err != nil {
			return err
		}
	}
	return nil
}
