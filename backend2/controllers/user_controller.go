package controllers

// user_controller.go is the admin side of a user account: list the users,
// and change which role one of them holds.
//
// Why this exists: until now nothing in backend2 could change users.role.
// It was set once, at registration, to defaultRegisterRole
// ("Merchandiser" — see auth.go), or by the RBAC seed/backfill. An admin
// could change someone's *group* role (rbac.GroupMember, see
// access_controller.go's ChangeGroupMemberRole), but that is a different
// field and never reached users.role — which is what the login flow puts
// in the token's `role` claim, and therefore what every permission check
// and every audit row reads. So a role an admin "changed" was not the role
// the user actually acted under.

import (
	"fmt"
	"net/http"
	"net/mail"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
	"backend2/utils"
)

// userResource is this domain's name in the activity log and in
// dbmodel.RecordRevision, matching the vocabulary every other resource uses.
const userResource = "user"

// UserListItem is one row of GET /users: the safe profile plus the user's
// access group access (internal/rbac/access_group.go).
type UserListItem struct {
	dto.UserProfileDTO
	// AccessLevel is "head" or "partial".
	AccessLevel string `json:"accessLevel"`
	// AccessGroups are the active groups that make the user partial, by GID;
	// empty for a head.
	AccessGroups []rbac.AccessGroupRef `json:"accessGroups"`
}

// GetUsers handles GET /api/v0.1/users — the account list behind the
// role-permission screen. Returns UserProfileDTO, never the raw model
// (which carries the password hash, the verification code and the password
// reset token), plus each user's head/partial level and GIDs. Requires
// user:manage, same as every other route here.
func GetUsers(c *gin.Context) {
	var users []models.User
	if err := config.DB.Order("id ASC").Find(&users).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	groups, err := rbac.ActiveAccessGroupsByUser(c.Request.Context(), config.DB, nil)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	out := make([]UserListItem, len(users))
	for i := range users {
		item := UserListItem{
			UserProfileDTO: dto.ToUserProfileDTO(&users[i]),
			AccessLevel:    rbac.AccessLevelHead,
			AccessGroups:   groups[users[i].ID],
		}
		if len(item.AccessGroups) > 0 {
			item.AccessLevel = rbac.AccessLevelPartial
		} else {
			item.AccessGroups = []rbac.AccessGroupRef{}
		}
		out[i] = item
	}
	httpx.OK(c, out)
}

// GetUser handles GET /api/v0.1/users/:id.
func GetUser(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var user models.User
	if err := config.DB.First(&user, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, dto.ToUserProfileDTO(&user))
}

// userRoleRequest is the body of PatchUserRole.
type userRoleRequest struct {
	Role string `json:"role"`
	// ChangeReason is recorded on the activity row's metadata — a role
	// change is the kind of thing someone asks "why" about later.
	ChangeReason string `json:"changeReason"`
}

// UserRoleResponse is PatchUserRole's body. It reports the token situation
// explicitly rather than leaving the caller to assume the change is live
// everywhere (see the comment in PatchUserRole).
type UserRoleResponse struct {
	User dto.UserProfileDTO `json:"user"`
	// PreviousRole is what the user held before this call.
	PreviousRole string `json:"previousRole"`
	// RefreshTokensRevoked is how many of the user's refresh tokens were
	// revoked, so they cannot extend the current session under the old role.
	RefreshTokensRevoked int64 `json:"refreshTokensRevoked"`
	// EffectiveNote spells out the remaining window — see PatchUserRole.
	EffectiveNote string `json:"effectiveNote"`
	// LeftAccessGroupIDs are the access groups (made for the previous role)
	// the user was removed from; a user in none is head again.
	LeftAccessGroupIDs []uint `json:"leftAccessGroupIds"`
}

// PatchUserRole handles PATCH /api/v0.1/users/:id/role {"role": "IE"} —
// changes which role a user account holds. Requires user:manage.
//
// The role must be one of the seeded rbac.Role rows, so a typo can't leave
// an account holding a role no permission is ever granted to (which would
// silently lock the user out of everything).
//
// **When it takes effect.** The role lives in the user's already-issued
// access token, and authz.AuthMiddleware deliberately never reads the
// database on the request path (see its doc comment), so an outstanding
// token keeps asserting the old role until it expires —
// AccessTokenTTL is 3 days. This handler therefore revokes the user's
// refresh tokens, so the session cannot be extended under the old role,
// and reports the situation in its response. Closing the window entirely
// would need a token-invalidation check in the middleware (e.g. rejecting
// tokens issued before a per-user "credentials changed at" timestamp),
// which is a deliberate change to that no-DB-reads design and is not done
// here. For an urgent revocation, treat this as "revoke and have them log
// in again".
func PatchUserRole(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var req userRoleRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req.Role = strings.TrimSpace(req.Role)
	if req.Role == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "role is required")
		return
	}

	// The role has to exist, or the account ends up holding something no
	// permission is granted to.
	var roleCount int64
	if err := config.DB.Model(&rbac.Role{}).Where("name = ?", req.Role).Count(&roleCount).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if roleCount == 0 {
		httpx.Fail(c, http.StatusUnprocessableEntity, "unknown_role",
			"no role named "+req.Role+" exists; see GET /rbac/roles")
		return
	}

	var user models.User
	if err := config.DB.First(&user, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	previousRole := user.Role
	if previousRole == req.Role {
		// Nothing to do — don't revoke their tokens over a no-op.
		httpx.OK(c, UserRoleResponse{
			User: dto.ToUserProfileDTO(&user), PreviousRole: previousRole,
			EffectiveNote: "role unchanged",
		})
		return
	}

	// The audit snapshot is of the safe projection, not the raw model: a
	// User marshals its password hash, verification code and reset token,
	// and none of those belong in a log more people can read than can read
	// the row. (activity's redact list covers them too, as a backstop.)
	beforeJSON := activity.Snapshot(dto.ToUserProfileDTO(&user))

	// The role and the access groups go together: a access group only takes
	// users of its own role, so the user leaves every group made for
	// another role in the same transaction.
	var leftGroups []uint
	if err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&user).Update("role", req.Role).Error; err != nil {
			return err
		}
		claims, _ := authz.ClaimsFromContext(c)
		var actorID uint
		if claims != nil {
			actorID = claims.UserID
		}
		left, err := rbac.RemoveUserFromOtherRoleGroups(tx, actorID, user.ID, req.Role)
		leftGroups = left
		return err
	}); err != nil {
		writeServiceError(c, err)
		return
	}
	if leftGroups == nil {
		leftGroups = []uint{}
	}
	user.Role = req.Role

	// Revoked refresh tokens are keyed by the user's public uuid, not the
	// numeric id (see models.RefreshToken.UserId).
	revoked := config.DB.Model(&models.RefreshToken{}).
		Where("user_id = ? AND revoked = ?", user.UserId.String(), false).
		Update("revoked", true)
	if revoked.Error != nil {
		// The role change itself succeeded; failing the request now would
		// report a false failure. Log it and say so in the response.
		writeServiceError(c, revoked.Error)
		return
	}

	// The user's own permission overrides are worked out against their
	// role, so the server-side cache needs them again for the new one.
	if rbac.Cache != nil {
		_ = rbac.Cache.Reload(c.Request.Context())
	}

	after := dto.ToUserProfileDTO(&user)
	publishResourceChange(userResource, user.ID, 0, "patch", after)
	logRequestActivity(c, activityEntry{
		EntityType: userResource, EntityID: user.ID, EntityLabel: user.Name,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: after,
		ChangedKeys: []string{"role"},
		Message:     userActivityMessage(actorName(c), activity.ActionPatch, user.Name, previousRole, req.Role),
		Metadata: map[string]any{
			"previousRole": previousRole, "newRole": req.Role,
			"changeReason": req.ChangeReason, "refreshTokensRevoked": revoked.RowsAffected,
			"leftAccessGroupIds": leftGroups,
		},
	})

	httpx.OK(c, UserRoleResponse{
		User:                 after,
		PreviousRole:         previousRole,
		RefreshTokensRevoked: revoked.RowsAffected,
		LeftAccessGroupIDs:   leftGroups,
		EffectiveNote: "the user's refresh tokens were revoked; any access token they already hold " +
			"keeps the previous role until it expires (up to 3 days) — have them log in again for it to apply immediately",
	})
}

// createUserRequest is the body of CreateUser.
type createUserRequest struct {
	Name     string `json:"name"`
	Email    string `json:"email"`
	Password string `json:"password"`
	Role     string `json:"role"`
}

// minUserPasswordLength matches the min on models.User.Password.
const minUserPasswordLength = 6

// userVerificationTTL is how long the verification link of an account an
// administrator created works. Longer than self-registration's 15 minutes:
// the user didn't ask for the email, so may not open it at once.
const userVerificationTTL = 7 * 24 * time.Hour

// sendUserCreatedEmail delivers CreateUser's verification email. A var so
// tests can stub SMTP.
var sendUserCreatedEmail = utils.SendUserCreatedVerificationEmail

// CreateUser handles POST /api/v0.1/users {"name", "email", "password",
// "role"} — "Create User" on the Role List page. Requires user:manage.
//
// The administrator sets the password (stored only as a bcrypt hash) and
// shares it with the user; the account starts unverified and the user is
// emailed a verification link. Login refuses the account until that link
// is opened (see authenticatePasswordUser).
func CreateUser(c *gin.Context) {
	var req createUserRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req.Name = strings.TrimSpace(req.Name)
	req.Email = strings.ToLower(strings.TrimSpace(req.Email))
	req.Role = strings.TrimSpace(req.Role)

	switch {
	case req.Name == "":
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "Name is required")
		return
	case utf8.RuneCountInString(req.Name) > maxUserNameLength:
		httpx.Fail(c, http.StatusBadRequest, "invalid_body",
			fmt.Sprintf("Name must be at most %d characters", maxUserNameLength))
		return
	case req.Email == "":
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "Email is required")
		return
	case !isValidEmail(req.Email):
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "Enter a valid email address")
		return
	case len(req.Password) < minUserPasswordLength:
		httpx.Fail(c, http.StatusBadRequest, "invalid_body",
			fmt.Sprintf("Password must be at least %d characters", minUserPasswordLength))
		return
	case len(req.Password) > 72:
		// bcrypt ignores everything past 72 bytes.
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "Password must be at most 72 characters")
		return
	case req.Role == "":
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "Role is required")
		return
	}

	// The role has to exist, as in PatchUserRole.
	var roleCount int64
	if err := config.DB.Model(&rbac.Role{}).Where("name = ?", req.Role).Count(&roleCount).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if roleCount == 0 {
		httpx.Fail(c, http.StatusUnprocessableEntity, "unknown_role", "no role named "+req.Role+" exists")
		return
	}

	// Deleted accounts included: the unique index on email covers them too.
	var taken int64
	if err := config.DB.Unscoped().Model(&models.User{}).Where("LOWER(email) = ?", req.Email).Count(&taken).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if taken > 0 {
		httpx.Fail(c, http.StatusConflict, "email_in_use", "A user with this email already exists")
		return
	}

	hashed, err := bcrypt.GenerateFromPassword([]byte(req.Password), 14)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "password_hash_failed", "Failed to process password")
		return
	}

	code := uuid.NewString()
	user := models.User{
		UserId:              uuid.New(),
		Name:                req.Name,
		Email:               req.Email,
		Password:            string(hashed),
		Role:                req.Role,
		IsVerified:          false,
		VerificationCode:    code,
		VerificationExpires: time.Now().Add(userVerificationTTL),
		// The administrator chose this password on purpose; nothing forces
		// a change on first login.
		MustResetPassword: false,
	}
	user.Visibility = true
	if err := config.DB.Create(&user).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	after := dto.ToUserProfileDTO(&user)
	publishResourceChange(userResource, user.ID, 0, "create", after)
	logRequestActivity(c, activityEntry{
		EntityType: userResource, EntityID: user.ID, EntityLabel: user.Name,
		Action: activity.ActionCreate, After: after,
		Message:  userActivityMessage(actorName(c), activity.ActionCreate, user.Name, "", req.Role),
		Metadata: map[string]any{"role": req.Role},
	})

	email, name, role, link := user.Email, user.Name, user.Role, verificationURL(code)
	sendMailAsync("user verification", func() error {
		sendUserCreatedEmail(email, name, role, link)
		return nil
	})

	httpx.Created(c, after)
}

// isValidEmail is a light shape check; the verification email is what
// proves the address.
func isValidEmail(email string) bool {
	addr, err := mail.ParseAddress(email)
	return err == nil && addr.Address == email
}

// GetUserAccountActivities handles GET /api/v0.1/users/activities — the
// Role List page's conversation log: every user account created and every
// role change, newest first. Requires user:manage, like the rest of the
// account screens, and reads every user row rather than the activity feed's
// "rows I wrote or own" scope: an account row is owned by nobody, so that
// scope would hide one administrator's changes from another.
func GetUserAccountActivities(c *gin.Context) {
	query, ok := activityFilters(c, config.DB.Model(&models.Activity{}).
		Where("entity_type = ? AND parent_id IS NULL", userResource))
	if !ok {
		return
	}
	// Rows written before userActivityMessage existed read "Admin updated
	// Role from 'A' to 'B'" without saying whose role; rebuild the sentence
	// from the row's own change list so every row names the user.
	respondActivityPage(c, query, func(row *dto.ActivitySummaryDTO) {
		var oldRole, newRole string
		for _, change := range row.Changes {
			if change.Path != "role" {
				continue
			}
			oldRole, _ = change.OldValue.(string)
			newRole, _ = change.NewValue.(string)
		}
		if row.Action == activity.ActionPatch && newRole == "" {
			return // not a role change; keep the stored sentence
		}
		row.Message = userActivityMessage(row.ActorName, row.Action, row.EntityLabel, oldRole, newRole)
	})
}

// userActivityMessage is the feed sentence for a user-account change:
// "Admin created user Esrat Jahan with role IE", "Admin changed Esrat
// Jahan's role from Merchandiser to IE". The generic diff sentence ("Admin
// updated Role from 'A' to 'B'") doesn't say whose role it was.
func userActivityMessage(actor, action, userName, oldRole, newRole string) string {
	if actor = strings.TrimSpace(actor); actor == "" {
		actor = "Someone"
	}
	if userName = strings.TrimSpace(userName); userName == "" {
		userName = "a user"
	}
	switch action {
	case activity.ActionCreate:
		if newRole == "" {
			return fmt.Sprintf("%s created user %s", actor, userName)
		}
		return fmt.Sprintf("%s created user %s with role %s", actor, userName, newRole)
	case activity.ActionDelete:
		return fmt.Sprintf("%s deleted user %s", actor, userName)
	}
	if oldRole == "" {
		return fmt.Sprintf("%s set %s's role to %s", actor, userName, newRole)
	}
	return fmt.Sprintf("%s changed %s's role from %s to %s", actor, userName, oldRole, newRole)
}

// actorName is the signed-in caller's name, for a sentence written before
// logRequestActivity fills the actor in.
func actorName(c *gin.Context) string {
	if claims, ok := authz.ClaimsFromContext(c); ok {
		return claims.Name
	}
	return ""
}
