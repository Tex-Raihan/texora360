package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// accessEnv is a small merchant hierarchy behind the real routes:
//
//	Super ── M1 ── (merch1, head1)
//	     └── M2 ── (merch2, head2)
//	boss is Head of Merchant in Super.
type accessEnv struct {
	router                             *gin.Engine
	issuer                             *authn.TokenIssuer
	super                              rbac.Group
	m1, m2                             rbac.Group
	boss, head1, head2, merch1, merch2 uint
}

func setupAccessEnv(t *testing.T) *accessEnv {
	t.Helper()
	gin.SetMode(gin.TestMode)
	ctx := context.Background()

	db := testutil.SetupDB(t, append(append(rbac.AccessModels(),
		&models.User{}, &models.CostSheet{}, &models.Item{}, &models.ItemSets{}, &models.OrderBreak{},
		&models.FeasibilityModel{}, &models.FeasibilitySubModel{},
		&models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{}, &models.FileApproval{}),
		models.BuyerModels()...)...)
	config.DB = db
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	e := &accessEnv{issuer: authn.NewTokenIssuer("test-secret", time.Hour)}
	groups := rbac.NewGroupService(db, rbac.Auth)
	members := rbac.NewMembershipService(db, rbac.Auth)

	mk := func(g *rbac.Group, name, kind string, parent uint) {
		*g = rbac.Group{Name: name, Kind: kind, ParentGroupID: parent}
		require.NoError(t, groups.Create(ctx, 1, g))
	}
	mk(&e.super, "Super", rbac.GroupKindSuperMerchant, 0)
	mk(&e.m1, "M1", rbac.GroupKindMerchant, e.super.ID)
	mk(&e.m2, "M2", rbac.GroupKindMerchant, e.super.ID)

	user := func(email, role string, group uint) uint {
		u := models.User{Name: email, Email: email, Role: role}
		require.NoError(t, db.Create(&u).Error)
		_, err := members.Add(ctx, 1, u.ID, group, role)
		require.NoError(t, err)
		return u.ID
	}
	e.boss = user("boss@x.com", "Head of Merchant", e.super.ID)
	e.head1 = user("head1@x.com", "Head of Merchant", e.m1.ID)
	e.head2 = user("head2@x.com", "Head of Merchant", e.m2.ID)
	e.merch1 = user("merch1@x.com", "Merchandiser", e.m1.ID)
	e.merch2 = user("merch2@x.com", "Merchandiser", e.m2.ID)

	e.router = gin.New()
	protected := e.router.Group("")
	protected.Use(authz.AuthMiddleware(e.issuer))
	protected.GET("/cost-sheets/summary", controllers.GetCostSheetSummaries)
	protected.GET("/cost-sheets/:id", controllers.GetCostSheet)
	protected.POST("/cost-sheets", controllers.CreateCostSheet)
	protected.PUT("/cost-sheets/:id", controllers.UpdateCostSheet)
	protected.DELETE("/cost-sheets/:id", controllers.DeleteCostSheet)
	protected.POST("/cost-sheets/:id/shares", controllers.ShareCostSheet)
	protected.GET("/cost-sheets/:id/shares", controllers.GetCostSheetShares)
	protected.DELETE("/cost-sheets/:id/shares/:grantId", controllers.RevokeCostSheetShare)
	protected.GET("/buyers/summary", controllers.GetBuyerSummaries)
	protected.GET("/buyers/:id", controllers.GetBuyer)
	protected.POST("/buyers", controllers.CreateBuyer)
	controllers.NewGenericControllers(db).RegisterRoutes(protected)
	return e
}

// do sends a request as userID. The role claim is deliberately the stale
// users.role string: group-aware decisions must come from memberships.
func (e *accessEnv) do(userID uint, method, path string, body any) *httptest.ResponseRecorder {
	w := httptest.NewRecorder()
	e.router.ServeHTTP(w, authedCostSheetRequest(e.issuer, userID, "Merchandiser", method, path, body))
	return w
}

func (e *accessEnv) createSheet(t *testing.T, userID uint) uint {
	t.Helper()
	w := e.do(userID, http.MethodPost, "/cost-sheets", map[string]any{"orderNo": "ORD-1", "buyerId": acmeBuyerID(t), "style": "S-1"})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var out struct {
		ID    uint `json:"id"`
		OUGid uint `json:"ouGid"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
	return out.ID
}

func TestAccess_NewRowsBelongToCreatorsGroupAndGroupsIsolate(t *testing.T) {
	e := setupAccessEnv(t)
	id := e.createSheet(t, e.merch1)

	var cs models.CostSheet
	require.NoError(t, config.DB.First(&cs, id).Error)
	require.Equal(t, e.m1.ID, cs.OUGid, "a cost sheet is stamped with its creator's group")

	path := "/cost-sheets/" + itoa(id)
	require.Equal(t, http.StatusOK, e.do(e.merch1, http.MethodGet, path, nil).Code, "owner")
	require.Equal(t, http.StatusOK, e.do(e.head1, http.MethodGet, path, nil).Code, "head of the same group")
	require.Equal(t, http.StatusOK, e.do(e.boss, http.MethodGet, path, nil).Code, "super merchant reaches the merchant below")
	require.Equal(t, http.StatusForbidden, e.do(e.head2, http.MethodGet, path, nil).Code, "head of a sibling group")
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodGet, path, nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head2, http.MethodDelete, path, nil).Code)

	// Lists follow the same boundaries.
	list := func(uid uint, q string) int {
		w := e.do(uid, http.MethodGet, "/cost-sheets/summary"+q, nil)
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		var rows []map[string]any
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
		return len(rows)
	}
	require.Equal(t, 1, list(e.merch1, ""))
	require.Equal(t, 0, list(e.merch2, ""))
	require.Equal(t, 1, list(e.head1, "?scope=all"))
	require.Equal(t, 1, list(e.boss, "?scope=all"))
	require.Equal(t, 0, list(e.head2, "?scope=all"))
	require.Equal(t, http.StatusForbidden, e.do(e.merch1, http.MethodGet, "/cost-sheets/summary?scope=all", nil).Code,
		"a merchandiser holds no view.all")
}

func TestAccess_ShareCostSheetWithAnotherGroup(t *testing.T) {
	e := setupAccessEnv(t)
	id := e.createSheet(t, e.merch1)
	path := "/cost-sheets/" + itoa(id)

	// An item under the sheet, created by its owner: it joins the sheet's group.
	w := e.do(e.merch1, http.MethodPost, "/items", map[string]any{"costSheetId": id, "category": "fabric", "itemName": "Twill"})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var item models.Item
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &item))
	require.Equal(t, e.m1.ID, item.OUGid)
	itemPath := "/items/" + itoa(item.ID)
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodGet, itemPath, nil).Code)

	// Only someone who can share the sheet may share it.
	body := map[string]any{"granteeType": "group", "granteeId": e.m2.ID, "role": "Viewer"}
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodPost, path+"/shares", body).Code, "no access at all")
	require.Equal(t, http.StatusForbidden, e.do(e.head2, http.MethodPost, path+"/shares", body).Code, "other group's head")
	require.Equal(t, http.StatusUnprocessableEntity, e.do(e.merch1, http.MethodPost, path+"/shares",
		map[string]any{"granteeType": "group", "granteeId": e.m2.ID, "role": "Head of Merchant"}).Code,
		"a role that can itself share is not a valid grant role")

	w = e.do(e.merch1, http.MethodPost, path+"/shares", body)
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var grant rbac.ResourceGrant
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &grant))

	// Merch2, in M2, can now read the sheet and its item — and nothing else.
	require.Equal(t, http.StatusOK, e.do(e.merch2, http.MethodGet, path, nil).Code)
	require.Equal(t, http.StatusOK, e.do(e.merch2, http.MethodGet, itemPath, nil).Code, "children follow the sheet's grant")
	require.Equal(t, http.StatusOK, e.do(e.head2, http.MethodGet, path, nil).Code, "any member of the grantee group")
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodDelete, path, nil).Code, "a viewer cannot delete")
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodPut, path, map[string]any{"orderNo": "X", "buyer": "B", "style": "S"}).Code, "a viewer cannot edit")
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodDelete, itemPath, nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodPost, path+"/shares", body).Code, "a viewer cannot pass it on")

	// The shared sheet shows up in the grantee's own list.
	w = e.do(e.merch2, http.MethodGet, "/cost-sheets/summary", nil)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var rows []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)

	// The owner can see who has access, then withdraw it.
	w = e.do(e.merch1, http.MethodGet, path+"/shares", nil)
	require.Equal(t, http.StatusOK, w.Code)
	var views []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &views))
	require.Len(t, views, 1)
	require.Equal(t, "Viewer", views[0]["roleName"])

	require.Equal(t, http.StatusNoContent, e.do(e.merch1, http.MethodDelete, path+"/shares/"+itoa(grant.ID), nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodGet, path, nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodGet, itemPath, nil).Code)
	w = e.do(e.merch2, http.MethodGet, "/cost-sheets/summary", nil)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Empty(t, rows)
}

func TestAccess_EditorGrantAllowsUpdateOnly(t *testing.T) {
	e := setupAccessEnv(t)
	id := e.createSheet(t, e.merch1)
	path := "/cost-sheets/" + itoa(id)

	require.Equal(t, http.StatusCreated, e.do(e.merch1, http.MethodPost, path+"/shares",
		map[string]any{"granteeType": "user", "granteeId": e.merch2, "role": "Editor"}).Code)

	w := e.do(e.merch2, http.MethodPut, path, map[string]any{"orderNo": "ORD-1", "buyer": "Renamed", "style": "S-1", "status": "125_dn_draft"})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodDelete, path, nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head2, http.MethodGet, path, nil).Code, "a user grant does not reach their colleagues")
}

func TestAccess_GroupAdminAPI(t *testing.T) {
	e := setupAccessEnv(t)

	// A merchant head manages their own subtree...
	w := e.do(e.head1, http.MethodPost, "/rbac/groups", map[string]any{"name": "B1", "kind": "BUYER_GROUP", "parentGroupId": e.m1.ID})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var b1 rbac.Group
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &b1))
	require.Equal(t, e.m1.Path+itoa(b1.ID)+"/", b1.Path)

	// ...but not a sibling's, and a merchandiser manages nothing.
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodPost, "/rbac/groups",
		map[string]any{"name": "X", "kind": "BUYER_GROUP", "parentGroupId": e.m2.ID}).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.merch1, http.MethodPost, "/rbac/groups",
		map[string]any{"name": "Y", "kind": "BUYER_GROUP", "parentGroupId": e.m1.ID}).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodPost, "/rbac/groups",
		map[string]any{"name": "Root", "kind": "SUPER_MERCHANT"}).Code, "a root group needs authority over every group")
	require.Equal(t, http.StatusUnprocessableEntity, e.do(e.boss, http.MethodPost, "/rbac/groups",
		map[string]any{"name": "Bad", "kind": "SUPER_MERCHANT", "parentGroupId": e.m1.ID}).Code, "kinds nest top-down")

	// Membership.
	u := models.User{Name: "new", Email: "new@x.com"}
	require.NoError(t, config.DB.Create(&u).Error)
	require.Equal(t, http.StatusCreated, e.do(e.head1, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/members",
		map[string]any{"userId": u.ID, "role": "Merchandiser"}).Code)
	require.Equal(t, http.StatusConflict, e.do(e.head1, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/members",
		map[string]any{"userId": u.ID, "role": "Merchandiser"}).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head2, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/members",
		map[string]any{"userId": u.ID, "role": "Merchandiser"}).Code)
	require.Equal(t, http.StatusUnprocessableEntity, e.do(e.head1, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/members",
		map[string]any{"userId": 9999, "role": "Merchandiser"}).Code)
	require.Equal(t, http.StatusOK, e.do(e.u(u.ID), http.MethodGet, "/rbac/users/"+itoa(u.ID)+"/memberships", nil).Code, "own memberships")
	require.Equal(t, http.StatusForbidden, e.do(e.merch1, http.MethodGet, "/rbac/users/"+itoa(u.ID)+"/memberships", nil).Code)

	// The new member reaches only the new group: a row there, not M1's.
	// (Checked through the authorizer rather than another round trip.)
	ids, handled := rbac.Auth.VisibleGroups(context.Background(), u.ID)
	require.True(t, handled)
	require.Equal(t, []uint{b1.ID}, ids)

	// Ceiling edits are judged one level up: head1 may not loosen M1's own
	// limit, the boss (who sits above M1) may set it.
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodPost, "/rbac/groups/"+itoa(e.m1.ID)+"/permissions",
		map[string]any{"permission": "costsheet:view.all"}).Code)
	require.Equal(t, http.StatusNoContent, e.do(e.boss, http.MethodPost, "/rbac/groups/"+itoa(e.m1.ID)+"/permissions",
		map[string]any{"permission": "costsheet:view.all"}).Code)
	require.Equal(t, http.StatusNoContent, e.do(e.boss, http.MethodPost, "/rbac/groups/"+itoa(e.m1.ID)+"/permissions",
		map[string]any{"permission": "costsheet:create"}).Code)

	// The ceiling takes effect at once: head1's role holds update.any but M1
	// no longer permits it.
	id := e.createSheet(t, e.merch1)
	path := "/cost-sheets/" + itoa(id)
	require.Equal(t, http.StatusOK, e.do(e.head1, http.MethodGet, path, nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodPut, path, map[string]any{"orderNo": "O", "buyer": "B", "style": "S"}).Code)
	// Children of M1 cannot exceed it either.
	require.Equal(t, http.StatusUnprocessableEntity, e.do(e.boss, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/permissions",
		map[string]any{"permission": "costsheet:delete.any"}).Code)

	// Move B1 under M2: M1's head loses it, M2's head gains it.
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/move", map[string]any{"parentGroupId": e.m2.ID}).Code,
		"head1 cannot place a group inside a sibling")
	require.Equal(t, http.StatusNoContent, e.do(e.boss, http.MethodPost, "/rbac/groups/"+itoa(b1.ID)+"/move", map[string]any{"parentGroupId": e.m2.ID}).Code)
	require.Equal(t, http.StatusOK, e.do(e.head2, http.MethodGet, "/rbac/groups/"+itoa(b1.ID)+"/members", nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodGet, "/rbac/groups/"+itoa(b1.ID)+"/members", nil).Code)

	// Everyone can read the tree.
	w = e.do(e.merch1, http.MethodGet, "/rbac/groups/tree", nil)
	require.Equal(t, http.StatusOK, w.Code)
	var tree []rbac.Group
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &tree))
	require.Len(t, tree, 4)
}

func TestAccess_RolePermissionsAreGlobalAndLive(t *testing.T) {
	e := setupAccessEnv(t)
	var role rbac.Role
	require.NoError(t, config.DB.Where("name = ?", "Merchandiser").First(&role).Error)
	path := "/rbac/roles/" + itoa(role.ID) + "/permissions"

	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodGet, path, nil).Code, "a group admin cannot edit roles")
	require.Equal(t, http.StatusOK, e.do(e.boss, http.MethodGet, path, nil).Code)

	// Merchandisers cannot list everything...
	require.Equal(t, http.StatusForbidden, e.do(e.merch1, http.MethodGet, "/cost-sheets/summary?scope=all", nil).Code)
	// ...until the role is given view.all — effective immediately.
	require.Equal(t, http.StatusNoContent, e.do(e.boss, http.MethodPost, path, map[string]any{"permission": "costsheet:view.all"}).Code)
	require.Equal(t, http.StatusOK, e.do(e.merch1, http.MethodGet, "/cost-sheets/summary?scope=all", nil).Code)
	require.Equal(t, http.StatusNoContent, e.do(e.boss, http.MethodDelete, path+"/costsheet:view.all", nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.merch1, http.MethodGet, "/cost-sheets/summary?scope=all", nil).Code)
}

func TestAccess_BuyersFollowGroups(t *testing.T) {
	e := setupAccessEnv(t)
	create := func(uid uint, name string) uint {
		w := e.do(uid, http.MethodPost, "/buyers", map[string]any{"buyerName": name})
		require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
		var b models.Buyer
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &b))
		return b.ID
	}
	b1 := create(e.merch1, "Buyer One")
	create(e.merch2, "Buyer Two")

	names := func(uid uint) []string {
		w := e.do(uid, http.MethodGet, "/buyers/summary", nil)
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		var rows []struct {
			BuyerName string `json:"buyerName"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
		out := []string{}
		for _, r := range rows {
			out = append(out, r.BuyerName)
		}
		return out
	}
	require.ElementsMatch(t, []string{"Buyer One"}, names(e.merch1))
	require.ElementsMatch(t, []string{"Buyer One"}, names(e.head1))
	require.ElementsMatch(t, []string{"Buyer Two"}, names(e.merch2))
	require.ElementsMatch(t, []string{"Buyer One", "Buyer Two"}, names(e.boss))
	require.Equal(t, http.StatusForbidden, e.do(e.merch2, http.MethodGet, "/buyers/"+itoa(b1), nil).Code)
	require.Equal(t, http.StatusOK, e.do(e.boss, http.MethodGet, "/buyers/"+itoa(b1), nil).Code)

	// "Assign buyers to a merchant": the boss moves Buyer One under M2.
	require.Equal(t, http.StatusForbidden, e.do(e.merch1, http.MethodPost, "/rbac/groups/"+itoa(e.m2.ID)+"/buyers",
		map[string]any{"buyerId": b1}).Code)
	require.Equal(t, http.StatusNoContent, e.do(e.boss, http.MethodPost, "/rbac/groups/"+itoa(e.m2.ID)+"/buyers",
		map[string]any{"buyerId": b1}).Code)
	require.Equal(t, http.StatusOK, e.do(e.merch2, http.MethodGet, "/buyers/"+itoa(b1), nil).Code)
	require.Equal(t, http.StatusForbidden, e.do(e.head1, http.MethodGet, "/buyers/"+itoa(b1), nil).Code)
}

// u is an identity helper so the table above reads in terms of user ids.
func (e *accessEnv) u(id uint) uint { return id }
