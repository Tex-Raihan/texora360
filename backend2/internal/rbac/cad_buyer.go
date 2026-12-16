package rbac

import (
	"context"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// CAD buyer assignment: Head of CAD picks, per CAD user, which buyers' cost
// sheets that user sees and works on.
//
// Each pick is one Assignment row:
//
//	ResourceType   = ResourceBuyer
//	ResourceID     = buyers.id
//	AssigneeUserID = the CAD user
//	Role           = CadBuyerGrantRole
//
// A cost sheet belongs to a buyer by name (cost_sheets.buyer is the buyer's
// display name, copied from the Order Book), compared ignoring case and
// surrounding spaces. The CAD user then holds CadBuyerGrantRole's cost sheet
// permissions on every sheet of that buyer, including sheets created after
// the assignment, exactly as if each sheet had been shared with them. It only
// counts while the user's role is still RoleCAD.
//
// Nothing here is cached: assignments are read live, so a change takes effect
// on the CAD user's next request.
const (
	RoleCAD       = "CAD"
	RoleHeadOfCAD = "Head of CAD"

	// ResourceBuyer is the Assignment.ResourceType of a CAD buyer assignment.
	ResourceBuyer = "buyer"

	// CadBuyerGrantRole is the role whose cost sheet permissions a CAD user
	// gets on an assigned buyer's sheets: view, edit and save, never delete
	// or share.
	CadBuyerGrantRole = RoleGrantEditor

	// PermCadAssignBuyer lets a role assign buyers to CAD users (the
	// "cs_assign_cad_buyer" template; Head of CAD has it by default).
	PermCadAssignBuyer = "cad:assign_buyer"

	AuditCadBuyerSet = "cad_buyer.set"
)

// cadBuyerSheetsSQL selects the ids of the cost sheets userID (the single
// bind) reaches through a CAD buyer assignment.
const cadBuyerSheetsSQL = `SELECT cs.id FROM cost_sheets cs
JOIN buyers b ON LOWER(TRIM(b.buyer_name)) = LOWER(TRIM(COALESCE(cs.buyer, ''))) AND b.deleted_at IS NULL
JOIN assignments a ON a.resource_id = b.id AND a.resource_type = '` + ResourceBuyer + `' AND a.deleted_at IS NULL
JOIN users u ON u.id = a.assignee_user_id AND u.role = '` + RoleCAD + `' AND u.deleted_at IS NULL
WHERE a.assignee_user_id = ? AND cs.deleted_at IS NULL`

// CadBuyerSheetIDs returns a subquery of the cost sheet ids userID reaches
// through CAD buyer assignments, for use as "<id column> IN (?)", or nil when
// they have none (so callers skip the extra condition).
func CadBuyerSheetIDs(ctx context.Context, db *gorm.DB, userID uint) *gorm.DB {
	var n int64
	if err := db.WithContext(ctx).Model(&Assignment{}).
		Where("resource_type = ? AND assignee_user_id = ?", ResourceBuyer, userID).
		Count(&n).Error; err != nil || n == 0 {
		return nil
	}
	return db.WithContext(ctx).Raw(cadBuyerSheetsSQL, userID)
}

// CadBuyerRoleFor reports the role userID holds on costSheetID through a CAD
// buyer assignment, if any.
func CadBuyerRoleFor(ctx context.Context, db *gorm.DB, costSheetID, userID uint) (string, bool) {
	if costSheetID == 0 || userID == 0 {
		return "", false
	}
	var roles []string
	err := db.WithContext(ctx).Raw(`SELECT a.role FROM cost_sheets cs
JOIN buyers b ON LOWER(TRIM(b.buyer_name)) = LOWER(TRIM(COALESCE(cs.buyer, ''))) AND b.deleted_at IS NULL
JOIN assignments a ON a.resource_id = b.id AND a.resource_type = ? AND a.deleted_at IS NULL
JOIN users u ON u.id = a.assignee_user_id AND u.role = ? AND u.deleted_at IS NULL
WHERE cs.id = ? AND a.assignee_user_id = ? AND cs.deleted_at IS NULL AND a.role <> ''
LIMIT 1`, ResourceBuyer, RoleCAD, costSheetID, userID).Scan(&roles).Error
	if err != nil || len(roles) == 0 {
		return "", false
	}
	return roles[0], true
}

// withCadBuyerAccess extends a cost sheet policy's row check: a row the
// caller is otherwise refused is allowed when a CAD buyer assignment gives
// them a role holding the action on the row's cost sheet (RowRef.CostSheetID,
// else GrantID). A refusal from the inner check is returned unchanged, so the
// role-string fallback still runs for callers it did not handle.
func withCadBuyerAccess(policy dbmodel.AccessPolicy, db *gorm.DB, perms *PermissionCache, resource string) dbmodel.AccessPolicy {
	inner := policy.AllowRow
	policy.AllowRow = func(ctx context.Context, allAction, mineAction string, row dbmodel.RowRef, userID uint) (bool, bool) {
		allowed, handled := false, false
		if inner != nil {
			allowed, handled = inner(ctx, allAction, mineAction, row, userID)
		}
		if allowed {
			return true, true
		}
		sheetID := row.CostSheetID
		if sheetID == 0 {
			sheetID = row.GrantID
		}
		if role, ok := CadBuyerRoleFor(ctx, db, sheetID, userID); ok {
			for _, action := range []string{allAction, mineAction} {
				if action != "" && perms.Has(role, key(resource, action)) {
					return true, true
				}
			}
		}
		return allowed, handled
	}
	return policy
}

// CadUser is one CAD user on the assignment page, with the buyers assigned.
type CadUser struct {
	ID       uint   `json:"id"`
	Name     string `json:"name"`
	Email    string `json:"email"`
	BuyerIDs []uint `json:"buyerIds"`
}

// CadBuyer is one buyer Head of CAD can assign.
type CadBuyer struct {
	ID        uint   `json:"id"`
	BuyerName string `json:"buyerName"`
	BuyerCode string `json:"buyerCode"`
}

// CadBuyerAssignments is everything the assignment page shows.
type CadBuyerAssignments struct {
	Users  []CadUser  `json:"users"`
	Buyers []CadBuyer `json:"buyers"`
}

// ListCadBuyerAssignments returns every CAD user with their assigned buyer
// ids, and every buyer, both by name.
func ListCadBuyerAssignments(ctx context.Context, db *gorm.DB) (CadBuyerAssignments, error) {
	out := CadBuyerAssignments{Users: []CadUser{}, Buyers: []CadBuyer{}}
	db = db.WithContext(ctx)

	var users []struct {
		ID    uint
		Name  string
		Email string
	}
	if err := db.Table("users").Select("id, name, email").
		Where("role = ? AND deleted_at IS NULL", RoleCAD).
		Order("LOWER(name), id").Scan(&users).Error; err != nil {
		return out, err
	}
	for _, u := range users {
		out.Users = append(out.Users, CadUser{ID: u.ID, Name: u.Name, Email: u.Email})
	}
	if err := db.Table("buyers").Select("id, buyer_name, buyer_code").
		Where("deleted_at IS NULL AND TRIM(COALESCE(buyer_name, '')) <> ''").
		Order("LOWER(buyer_name), id").Scan(&out.Buyers).Error; err != nil {
		return out, err
	}

	var rows []Assignment
	if err := db.Where("resource_type = ?", ResourceBuyer).Find(&rows).Error; err != nil {
		return out, err
	}
	byUser := map[uint][]uint{}
	for _, a := range rows {
		byUser[a.AssigneeUserID] = append(byUser[a.AssigneeUserID], a.ResourceID)
	}
	for i := range out.Users {
		ids := byUser[out.Users[i].ID]
		sort.Slice(ids, func(a, b int) bool { return ids[a] < ids[b] })
		if ids == nil {
			ids = []uint{}
		}
		out.Users[i].BuyerIDs = ids
	}
	return out, nil
}

// SetCadUserBuyers replaces userID's assigned buyers with buyerIDs (empty
// clears them), recording who did it in access_audit. userID must be a CAD
// user and every id an existing buyer.
func SetCadUserBuyers(ctx context.Context, db *gorm.DB, actorUserID, userID uint, buyerIDs []uint) (CadUser, error) {
	want := map[uint]bool{}
	for _, id := range buyerIDs {
		if id == 0 {
			return CadUser{}, dbmodel.Invalid("buyerIds must not contain 0")
		}
		want[id] = true
	}

	var user CadUser
	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var users []struct {
			ID    uint
			Name  string
			Email string
			Role  string
		}
		if err := tx.Table("users").Select("id, name, email, role").
			Where("id = ? AND deleted_at IS NULL", userID).Scan(&users).Error; err != nil {
			return err
		}
		if len(users) == 0 {
			return dbmodel.ErrNotFound
		}
		if users[0].Role != RoleCAD {
			return dbmodel.Invalid("buyers can only be assigned to users with the %s role", RoleCAD)
		}
		user = CadUser{ID: users[0].ID, Name: users[0].Name, Email: users[0].Email}

		if len(want) > 0 {
			ids := make([]uint, 0, len(want))
			for id := range want {
				ids = append(ids, id)
			}
			var n int64
			if err := tx.Table("buyers").Where("id IN ? AND deleted_at IS NULL", ids).Count(&n).Error; err != nil {
				return err
			}
			if int(n) != len(ids) {
				return dbmodel.Invalid("one or more buyers do not exist")
			}
		}

		var current []Assignment
		if err := tx.Where("resource_type = ? AND assignee_user_id = ?", ResourceBuyer, userID).
			Find(&current).Error; err != nil {
			return err
		}
		have := map[uint]bool{}
		var removed []uint
		for _, a := range current {
			have[a.ResourceID] = true
			if !want[a.ResourceID] {
				removed = append(removed, a.ResourceID)
				// Hard delete: the unique index covers soft-deleted rows, so a
				// soft-deleted pick could never be made again. The history is
				// in access_audit.
				if err := tx.Unscoped().Delete(&Assignment{}, a.ID).Error; err != nil {
					return err
				}
			}
		}
		var added []uint
		for id := range want {
			if have[id] {
				continue
			}
			a := Assignment{ResourceType: ResourceBuyer, ResourceID: id, AssigneeUserID: userID, Role: CadBuyerGrantRole}
			a.OUId = actorUserID
			if err := tx.Create(&a).Error; err != nil {
				return err
			}
			added = append(added, id)
		}

		final := make([]uint, 0, len(want))
		for id := range want {
			final = append(final, id)
		}
		sort.Slice(final, func(i, j int) bool { return final[i] < final[j] })
		user.BuyerIDs = final

		if len(added) == 0 && len(removed) == 0 {
			return nil
		}
		sort.Slice(added, func(i, j int) bool { return added[i] < added[j] })
		sort.Slice(removed, func(i, j int) bool { return removed[i] < removed[j] })
		return writeAudit(tx, actorUserID, AuditCadBuyerSet, "user", userID,
			map[string]any{"addedBuyerIds": added, "removedBuyerIds": removed})
	})
	return user, err
}

// isCadBuyerAssignment reports whether a is a CAD buyer assignment rather
// than a legacy per-row one.
func isCadBuyerAssignment(a Assignment) bool {
	return strings.EqualFold(a.ResourceType, ResourceBuyer)
}

// CadUserNamesByBuyer returns, for each of buyerNames, the names of the CAD
// users assigned to it, sorted. Keys are the buyer names lower-cased and
// trimmed (NormalizeBuyerName), the same match the access rule uses; a buyer
// nobody is assigned to is absent.
func CadUserNamesByBuyer(ctx context.Context, db *gorm.DB, buyerNames []string) (map[string][]string, error) {
	out := map[string][]string{}
	keys := make([]string, 0, len(buyerNames))
	seen := map[string]bool{}
	for _, n := range buyerNames {
		k := NormalizeBuyerName(n)
		if k != "" && !seen[k] {
			seen[k] = true
			keys = append(keys, k)
		}
	}
	if len(keys) == 0 {
		return out, nil
	}
	var rows []struct {
		BuyerKey string
		UserName string
	}
	if err := db.WithContext(ctx).Raw(`SELECT LOWER(TRIM(b.buyer_name)) AS buyer_key, u.name AS user_name
FROM assignments a
JOIN buyers b ON b.id = a.resource_id AND b.deleted_at IS NULL
JOIN users u ON u.id = a.assignee_user_id AND u.role = ? AND u.deleted_at IS NULL
WHERE a.resource_type = ? AND a.deleted_at IS NULL AND LOWER(TRIM(b.buyer_name)) IN ?
ORDER BY u.name`, RoleCAD, ResourceBuyer, keys).Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.BuyerKey] = append(out[r.BuyerKey], r.UserName)
	}
	return out, nil
}

// CadBuyerAssignment is one CAD user assigned to a buyer: who, when Head of
// CAD made the assignment, and who made it.
type CadBuyerAssignment struct {
	UserID         uint
	UserName       string
	AssignedAt     time.Time
	AssignedByName string
}

// CadAssignmentsForBuyer is the CAD users assigned to the buyer named
// buyerName (matched as NormalizeBuyerName), earliest assignment first.
func CadAssignmentsForBuyer(ctx context.Context, db *gorm.DB, buyerName string) ([]CadBuyerAssignment, error) {
	key := NormalizeBuyerName(buyerName)
	out := []CadBuyerAssignment{}
	if key == "" {
		return out, nil
	}
	if err := db.WithContext(ctx).Raw(`SELECT u.id AS user_id, u.name AS user_name, a.created_at AS assigned_at,
	COALESCE(actor.name, '') AS assigned_by_name
FROM assignments a
JOIN buyers b ON b.id = a.resource_id AND b.deleted_at IS NULL
JOIN users u ON u.id = a.assignee_user_id AND u.role = ? AND u.deleted_at IS NULL
LEFT JOIN users actor ON actor.id = a.ou_id
WHERE a.resource_type = ? AND a.deleted_at IS NULL AND LOWER(TRIM(b.buyer_name)) = ?
ORDER BY a.created_at, u.name`, RoleCAD, ResourceBuyer, key).Scan(&out).Error; err != nil {
		return nil, err
	}
	return out, nil
}

// NormalizeBuyerName is how a cost sheet's buyer text is matched to a buyer
// row: lower-cased, surrounding spaces trimmed.
func NormalizeBuyerName(s string) string { return strings.ToLower(strings.TrimSpace(s)) }
