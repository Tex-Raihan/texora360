package routes

import (
	"fmt"
	"os"
	"strings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/controllers"
	"backend2/fileuploader"
	"backend2/internal/platform/authz"
	"backend2/internal/rbac"
	"backend2/middleware"
)

// RegisterRoutes wires every backend2 route. The protected group below is
// what backend2's previous routes.go only ever wrote as a comment (see git
// history) — every business route now actually requires a valid access
// token via authz.AuthMiddleware, and mutating routes additionally require
// the relevant rbac permission (requirement #3/#4). Only the handful of
// auth endpoints that exist to *establish* identity stay public.
func RegisterRoutes(router *gin.Engine, db *gorm.DB) {
	version := strings.TrimSpace(os.Getenv("VERSION"))
	if version == "" {
		version = "v0.1"
	}
	// Apply globally — catches all /api/* routes
	router.Use(middleware.VersionMiddleware(version))

	api := router.Group(fmt.Sprintf("api/%s", version))

	// Public — no token required, because these are how a caller gets one
	// (or resets a forgotten one) in the first place.
	{
		api.POST("/login", controllers.Login)
		api.POST("/register", controllers.Register)
		api.POST("/refresh", controllers.RefreshAccessToken)
		api.POST("/forget_password", controllers.ForgotPassword)
		api.POST("/reset_password", controllers.ResetPassword)
		api.GET("/verify", controllers.VerifyEmail)

		// External supplier sign-up (controllers/supplier_portal_controller.go):
		// creates a Supplier-role login plus its external draft supplier,
		// then verifies the email with a 6-digit code. verify-otp answers
		// like /login, so the supplier is signed in from then on.
		api.POST("/supplier/register", controllers.SupplierRegister)
		api.POST("/supplier/verify-otp", controllers.SupplierVerifyOtp)
		api.POST("/supplier/resend-otp", controllers.SupplierResendOtp)

		// Email one-time-code sign-in for an existing account
		// (controllers/otp_controller.go): request a 6-digit code by email,
		// then verify-otp answers like /login. Both answer 503 until
		// OTP_HMAC_SECRET is set.
		api.POST("/auth/request-otp", controllers.RequestOTP)
		api.POST("/auth/verify-otp", controllers.VerifyOTP)
	}

	// Supplier portal: a signed-in external supplier's own application. Only
	// the Supplier role gets in, and every handler acts on the supplier row
	// linked to the caller's login, never on an id from the request.
	portal := api.Group("/supplier-portal")
	portal.Use(authz.StrictAuthMiddleware(controllers.Issuer()), authz.RequireRole(rbac.RoleSupplier))
	{
		portal.GET("/me", controllers.GetMySupplier)
		portal.PATCH("/me/general", controllers.PatchMySupplierGeneral)
		portal.PUT("/me/commercial", controllers.PutMySupplierCommercial)
		portal.POST("/me/submit", controllers.SubmitMySupplier)
		// An approved supplier's own Business Configuration changes, each
		// waiting on Source -> Audit -> CEO before it reaches the live rows
		// (controllers/supplier_business_change_controller.go).
		portal.GET("/me/business-config-changes", controllers.GetMyBusinessConfigChanges)
		portal.POST("/me/business-config-changes", controllers.PostMyBusinessConfigChange)
		portal.DELETE("/me/business-config-changes/:id", controllers.DeleteMyBusinessConfigChange)
		// The trims material master list (read-only catalogue): Business
		// Configuration's sub-categories for the trim sections, which the
		// staff /material-master-list route refuses the supplier role.
		portal.GET("/material-master-list", controllers.GetMaterialMasterList)
		// Item names cost sheets already use in Value Addition / Other
		// Charge: those sections' Business Configuration sub-categories.
		portal.GET("/business-item-names", controllers.GetBusinessItemNames)
		// Same uploader as staff's /upload/firebase, for the document slots.
		portal.POST("/upload", fileuploader.UploadFileToFirebase)
		// Bidding — the bid lists: controllers/supplier_portal_bids_controller.go.
		// Server-side filtered bid lists: <list>/list, /values, /export.
		controllers.MountPortalServerLists(portal)
		// The merchandiser's bookings with the supplier, to confirm or reject.
		controllers.MountPortalMaterialBookings(portal)
		// The PIs it issues for the bookings it confirmed.
		controllers.MountPortalPis(portal)
		portal.GET("/bids/waiting", controllers.GetMyWaitingBids)
		portal.GET("/bids/opted-out", controllers.GetMyOptedOutBids)
		portal.GET("/bids/active", controllers.GetMyActiveBids)
		// One bid and the supplier's own bid on it:
		// controllers/supplier_portal_bid_details_controller.go.
		portal.GET("/bids/:id", controllers.GetMyBid)
		portal.GET("/bids/:id/messages", controllers.GetMyBidMessages)
		portal.POST("/bids/:id/messages", controllers.PostMyBidMessage)
		portal.GET("/bids/:id/messages/events", controllers.MyBidMessagesSSE)
		portal.GET("/notifications/events", controllers.NotificationsSSE)
		portal.PUT("/bids/:id/offer", controllers.PutMyBid)
		portal.DELETE("/bids/:id/offer", controllers.WithdrawMyBid)
		portal.POST("/bids/:id/join", controllers.JoinMyBid)
		portal.POST("/bids/:id/opt-out", controllers.OptOutOfBid)
		// Dashboard and notifications:
		// controllers/supplier_portal_dashboard_controller.go.
		// Approved Price List: controllers/supplier_portal_approved_prices_controller.go.
		portal.GET("/approved-prices", controllers.GetMyApprovedPrices)
		portal.GET("/dashboard", controllers.GetMyDashboard)
		portal.GET("/notifications", controllers.GetMyNotifications)
		portal.POST("/notifications/read", controllers.MarkMyNotificationsRead)
	}

	// Protected — authz.AuthMiddleware reads claims straight from the
	// token (no per-request DB lookup, unlike backend2's old, never-wired
	// middleware.AuthMiddleware — see middleware/auth.go). AUTH_DISABLED=true
	// in the environment switches verification off (every caller is ADMIN).
	protected := api.Group("")
	protected.Use(authz.AuthMiddleware(controllers.Issuer()))
	{
		protected.GET("/me", controllers.GetCurrentUser)
		protected.POST("/logout", controllers.Logout)

		// Everything registered below is staff-only. A Supplier token is
		// valid here (so /me and /logout above work for it), but many staff
		// reads need nothing more than a token, so the Supplier role is
		// turned away from the rest explicitly. gin applies Use only to
		// routes registered after it.
		protected.Use(authz.DenyRole(rbac.RoleSupplier))

		// Head or partial (controllers/access_group_controller.go): the
		// caller's access groups and the buyers they reach. Token only.
		protected.GET("/me/access", controllers.GetMyAccess)

		// SSE (see internal/platform/sse and controllers/sse_controller.go):
		// /events/notifications is a caller's personal feed; /events is the
		// generic record-scoped subscription (?topics=orderbook:1,costsheet:2).
		protected.GET("/events/notifications", controllers.NotificationsSSE)
		protected.GET("/events", controllers.TopicsSSE)

		// Generic file uploader (backend2/fileuploader) — used e.g. to get a
		// hosted URL for one of Buyer.Documents' six upload slots before
		// PATCHing it onto /buyers/:id.
		protected.POST("/upload/firebase", fileuploader.UploadFileToFirebase)
		protected.GET("/upload", fileuploader.GetUploadsByUser)

		// OrderBook style images: uploads and converts one image to WebP
		// (plus a WebP thumbnail) per call — the frontend calls this up to
		// twice, then PATCHes both resulting URL arrays onto
		// OrderBook.StyleImages/StyleImageThumbnails (models/orderbook.go),
		// which caps at 2 entries.
		protected.POST("/upload/orderbook-style-image", fileuploader.UploadOrderBookStyleImage)

		// Item images: uploads and converts one image to WebP per call —
		// the frontend then PATCHes the returned URL onto Item.ItemImage
		// (models/item.go).
		protected.POST("/upload/item-image", fileuploader.UploadItemImage)

		// Streams one of our own hosted files back as an attachment, so the
		// web client can save it instead of the browser just opening it.
		protected.GET("/files/download", fileuploader.DownloadFile)
		// The same file streamed inline for the in-app attachment viewer
		// (Order Book attachments are view-only — no download action).
		protected.GET("/files/view", fileuploader.ViewFile)

		// Activity log (controllers/activity_controller.go): audit rows
		// are written by the server from what actually happened
		// (controllers/activity_log.go), never posted by a client — the
		// only client write is a comment, below. Reads need only a valid token; what comes back is scoped
		// to the caller's own writes plus the records their group owns,
		// and rbac.PermActivityRead widens that to every row.
		//
		// The static /activities/stats is registered before the
		// /activities/:entityType/:entityId wildcard, same precedent as
		// /buyers/summary below.
		protected.GET("/activities", controllers.GetActivities)
		protected.GET("/activities/stats", controllers.GetActivityStats)
		protected.GET("/activities/:entityType/:entityId", controllers.GetRecordActivities)
		protected.GET("/cost-sheets/:id/activities", controllers.GetCostSheetActivities)
		// Comments and replies on a cost sheet / item line's timeline
		// (controllers/activity_comment_controller.go) — the one thing a
		// client may add to the log, always as action=comment.
		protected.POST("/activities/:entityType/:entityId/comments", controllers.PostActivityComment)
		// The caller has read the record's comments up to now (unread dots).
		protected.POST("/activities/:entityType/:entityId/read", controllers.MarkActivityRead)
		protected.GET("/items/:id/activities", controllers.GetItemActivities)
		protected.GET("/users/:id/activities", controllers.GetUserActivities)

		// User accounts (controllers/user_controller.go) — the account list
		// and the role change behind the role-permission screen. All of it
		// needs user:manage: who holds which role is not ordinary data.
		//
		// PATCH /users/:id/role is what makes users.role editable at all;
		// before it, a user kept the role they were registered with forever
		// (see that handler's doc, including when the change takes effect).
		// Reading the list and its log needs "Can open the User List?"
		// (user:view) or user:manage; changing a role needs user:manage.
		userView := protected.Group("")
		userView.Use(rbac.RequireAnyPermission(rbac.Cache, rbac.PermUserView, rbac.PermUserManage))
		{
			userView.GET("/users", controllers.GetUsers)
			// The Role List's conversation log: accounts created and role
			// changes. Static, so it is matched before /users/:id.
			userView.GET("/users/activities", controllers.GetUserAccountActivities)
		}
		userManage := protected.Group("")
		userManage.Use(rbac.RequirePermission(rbac.Cache, rbac.PermUserManage))
		{
			userManage.GET("/users/:id", controllers.GetUser)
			userManage.PATCH("/users/:id/role", controllers.PatchUserRole)
			// One user's own permissions on top of their role
			// (controllers/user_permission_controller.go).
			userManage.GET("/users/:id/permissions", controllers.GetUserPermissions)
			userManage.PUT("/users/:id/permissions", controllers.PutUserPermissions)
		}

		// Create User on the Role List (controllers/user_controller.go): its
		// own permission, given per role by "Can create a user?", so a role
		// can create accounts without listing users or changing their roles.
		userCreate := protected.Group("")
		userCreate.Use(rbac.RequirePermission(rbac.Cache, rbac.PermUserCreate))
		{
			userCreate.POST("/users", controllers.CreateUser)
		}

		// Consumption Control › Fabric Review list: the fabric lines of the
		// cost sheets the caller may see (controllers/fabric_review_controller.go).
		protected.GET("/fabric-reviews", controllers.GetFabricReviews)
		// Fabric Review Details
		protected.GET("/fabric-reviews/:id", controllers.GetFabricReviewDetails)
		// A CAD user submits fabric line :id's review (the Task history's "Reviewed By").
		protected.POST("/fabric-reviews/:id/submit", controllers.SubmitFabricReview)
		// The "Queries with merchant" card (controllers/fabric_review_query_controller.go):
		// the same query threads as Trims And Others, answered, read and
		// confirmed through /item-queries/:id/... below.
		protected.GET("/fabric-reviews/:id/queries", controllers.GetFabricReviewQueries)
		protected.POST("/fabric-reviews/:id/queries", controllers.CreateFabricReviewQuery)
		// The "Supporting documents" card (controllers/fabric_review_document_controller.go):
		// rows of document name + uploaded file, read-only once the line is submitted.
		protected.GET("/fabric-reviews/:id/documents", controllers.GetFabricReviewDocuments)
		protected.POST("/fabric-reviews/:id/documents", controllers.CreateFabricReviewDocument)
		protected.PATCH("/fabric-reviews/:id/documents/:docId", controllers.UpdateFabricReviewDocument)
		protected.DELETE("/fabric-reviews/:id/documents/:docId", controllers.DeleteFabricReviewDocument)

		// Trims and others review list: the trims and others lines of the cost sheets the caller may see (controllers/trims_review_controller.go).
		protected.GET("/trims-and-others", controllers.GetTrimsReviews)
		// The details page opened from a list row by its orderBookId.
		protected.GET("/trims-and-others/order-book/:id", controllers.GetTrimsReviewDetailsByOrderBook)
		protected.POST("/trims-and-others/order-book/:id/submit", controllers.SubmitTrimsReviewByOrderBook)
		protected.GET("/trims-and-others/:id", controllers.GetTrimsReviewDetails)
		protected.POST("/trims-and-others/:id/submit", controllers.SubmitTrimsReview)
		protected.PATCH("/trims-and-others/items/:id", controllers.PatchTrimsReviewItem)
		protected.GET("/trims-and-others/items/:id/queries", controllers.GetItemQueries)
		protected.POST("/trims-and-others/items/:id/queries", controllers.CreateItemQuery)
		protected.POST("/item-queries/:id/answer", controllers.AnswerItemQuery)
		protected.POST("/item-queries/:id/read", controllers.MarkItemQueryRead)
		protected.POST("/item-queries/:id/confirm", controllers.ConfirmItemQuery)
		// The CAD Dashboard's "Open Tasks" tab (controllers/cad_dashboard_controller.go): the cost sheets the caller may see that have pending actions for them, grouped by task type. The list is scoped like every cost sheet list (scopeCostSheetTable): a CAD user sees the sheets of the buyers Head of CAD assigned them (plus their own); with ?scope=all a caller holding "Can view every cost sheet?" (Head of CAD, Audit, CEO) sees all.
		protected.GET("/cad-dashboard/open-tasks", controllers.GetCadOpenTasks)

		// CAD Buyer Assignment (Head of CAD): which buyers' cost sheets each
		// CAD user sees and works on (controllers/cad_buyer_assignment_controller.go).
		cadAssign := protected.Group("")
		cadAssign.Use(rbac.RequirePermission(rbac.Cache, rbac.PermCadAssignBuyer))
		{
			cadAssign.GET("/cad-buyer-assignments", controllers.GetCadBuyerAssignments)
			cadAssign.PUT("/cad-buyer-assignments/:id", controllers.PutCadBuyerAssignments)
		}

		// Access groups (GID): a head picks, per role, which buyers and/or
		// factories a group of users sees; members become partial
		// (controllers/access_group_controller.go, internal/rbac/access_group.go).
		accessGroups := protected.Group("")
		accessGroups.Use(rbac.RequirePermission(rbac.Cache, rbac.PermBuyerGroupManage))
		{
			accessGroups.GET("/access-groups", controllers.GetAccessGroups)
			// Static, so it is matched before /access-groups/:id.
			accessGroups.GET("/access-groups/options", controllers.GetAccessGroupOptions)
			accessGroups.GET("/access-groups/:id", controllers.GetAccessGroup)
			accessGroups.POST("/access-groups", controllers.PostAccessGroup)
			accessGroups.PATCH("/access-groups/:id", controllers.PatchAccessGroup)
			accessGroups.PUT("/access-groups/:id/buyers", controllers.PutAccessGroupBuyers)
			accessGroups.PUT("/access-groups/:id/factories", controllers.PutAccessGroupFactories)
			accessGroups.PUT("/access-groups/:id/members", controllers.PutAccessGroupMembers)
			accessGroups.DELETE("/access-groups/:id", controllers.DeleteAccessGroup)
		}

		// CostSheet: reads need only a valid token (results are scoped to
		// what the caller is allowed to see inside the handler); writes
		// additionally require costsheet:write.
		protected.GET("/cost-sheets/summary", controllers.GetCostSheetSummaries)
		protected.GET("/cost-sheets/list", controllers.GetCostSheetList)
		// Static "order-numbers" segment, registered before the "/:id"
		// wildcard below — the Order Book list and details pages read an
		// order's OAN (which is its cost sheet number) from here.
		protected.GET("/cost-sheets/order-numbers", controllers.GetCostSheetOrderNumbers)
		protected.GET("/cost-sheets/order-book/:id", controllers.GetOrderCostSheet)
		protected.PUT("/cost-sheets/order-book/:id", controllers.SaveOrderCostSheet)
		protected.POST("/cost-sheets/order-book/:id/rows", controllers.AddOrderCostSheetRows)
		protected.DELETE("/cost-sheets/order-book/:id/rows", controllers.DeleteOrderCostSheetRows)
		protected.PUT("/cost-sheets/order-book/:id/rows", controllers.UpdateOrderCostSheetRows)
		// The Revision Log's own workflow, one row at a time: the merchant
		// submits a revision to Audit, Audit accepts it or sends it back.
		protected.PATCH("/cost-sheets/order-book/:id/revisions/:itemId", controllers.UpdateCostSheetRevisionStatus)
		// The Revision Log's third tab, "Update Order Information": an
		// order-level FOB or SMV change, with a flow of its own — the
		// merchant submits, Audit checks it, then the CEO. Once submitted
		// a row can no longer be deleted; see
		// controllers/revision_log_update_order_controller.go.
		protected.GET("/cost-sheets/order-book/:id/order-revisions", controllers.ListRevisionOrderChanges)
		protected.POST("/cost-sheets/order-book/:id/order-revisions", controllers.CreateRevisionOrderChange)
		protected.PATCH("/cost-sheets/order-book/:id/order-revisions/:rowId", controllers.UpdateRevisionOrderChange)
		protected.PATCH("/cost-sheets/order-book/:id/order-revisions/:rowId/status", controllers.UpdateRevisionOrderChangeStatus)
		protected.DELETE("/cost-sheets/order-book/:id/order-revisions/:rowId", controllers.DeleteRevisionOrderChange)
		protected.GET("/cost-sheets/:id", controllers.GetCostSheet)
		protected.GET("/cost-sheets/:id/messages", controllers.GetCostSheetMessages)
		protected.POST("/cost-sheets/:id/messages", controllers.PostCostSheetMessage)
		// The caller has read the sheet's chat up to now (the Merchant
		// Dashboard's Conversation unread counts).
		protected.POST("/cost-sheets/:id/messages/read", controllers.MarkCostSheetMessagesRead)
		protected.POST("/cost-sheets", controllers.CreateCostSheet)
		protected.PUT("/cost-sheets/:id", controllers.UpdateCostSheet)
		protected.PATCH("/cost-sheets/:id", controllers.PatchCostSheet)
		protected.DELETE("/cost-sheets/:id", controllers.DeleteCostSheet)

		// Sharing a cost sheet (and its items etc.) with another user or
		// group under a role — see controllers/access_controller.go.
		protected.POST("/cost-sheets/:id/shares", controllers.ShareCostSheet)
		protected.GET("/cost-sheets/:id/shares", controllers.GetCostSheetShares)
		protected.DELETE("/cost-sheets/:id/shares/:grantId", controllers.RevokeCostSheetShare)

		// Buyer: same split, gated on buyer:write.
		protected.GET("/buyers/summary", controllers.GetBuyerSummaries)
		protected.GET("/buyers/:id", controllers.RequireBuyerReach, controllers.GetBuyer)
		protected.GET("/buyers/:id/setup", controllers.RequireBuyerReach, controllers.GetBuyerSetup)
		protected.GET("/buyers/:id/order-context", controllers.RequireBuyerReach, controllers.GetBuyerOrderContext)
		protected.GET("/buyers/:id/factory-approval", controllers.RequireBuyerReach, controllers.GetBuyerFactoryApproval)
		protected.GET("/buyers/:id/costing-defaults", controllers.RequireBuyerReach, controllers.GetBuyerCostingDefaults)
		protected.GET("/buyers/:id/nomination-picks", controllers.RequireBuyerReach, controllers.GetBuyerNominationPicks)
		// The nominated items change history and the bids / PIs it flagged (#1918).
		protected.GET("/buyers/:id/nomination-changes", controllers.RequireBuyerReach, controllers.GetBuyerNominationChanges)
		protected.GET("/buyers/:id/nomination-reviews", controllers.RequireBuyerReach, controllers.GetBuyerNominationReviews)
		protected.POST("/buyers/check-duplicates", controllers.CheckBuyerDuplicates)
		buyerWrite := protected.Group("")
		buyerWrite.Use(rbac.RequirePermission(rbac.Cache, rbac.PermBuyerWrite))
		{
			buyerWrite.POST("/buyers", controllers.CreateBuyer)
			buyerWrite.PUT("/buyers/:id", controllers.RequireBuyerReach, controllers.UpdateBuyer)
			buyerWrite.PATCH("/buyers/:id", controllers.RequireBuyerReach, controllers.PatchBuyer)
			buyerWrite.DELETE("/buyers/:id", controllers.RequireBuyerReach, controllers.DeleteBuyer)
			// Section-by-section setup (Merchant / Finance / Compliance), and
			// the status changes: no approval step, an editor activates
			// (Draft or Inactive -> Active, setup complete) or deactivates.
			buyerWrite.PUT("/buyers/:id/sections/:section", controllers.RequireBuyerReach, controllers.UpdateBuyerSection)
			buyerWrite.PUT("/buyers/:id/section-owners", controllers.RequireBuyerReach, controllers.UpdateBuyerSectionOwners)
			buyerWrite.POST("/buyers/:id/activate", controllers.RequireBuyerReach, controllers.ActivateBuyer)
			buyerWrite.POST("/buyers/:id/deactivate", controllers.RequireBuyerReach, controllers.DeactivateBuyer)
			buyerWrite.POST("/buyers/:id/nomination-reviews/:flagId/review", controllers.RequireBuyerReach, controllers.ReviewBuyerNominationFlag)
		}

		// Supplier: the Add Supplier page and Suppliers List
		// (controllers/supplier_controller.go). Reads need only a valid
		// token, like Buyer. Adding needs supplier:create ("Can add a
		// supplier?"), editing supplier:write ("Can edit a supplier?") and
		// deleting supplier:delete ("Can delete a supplier?").
		protected.GET("/suppliers/summary", controllers.GetSupplierSummaries)
		// Server-side filtered ERP lists (controllers/server_lists.go):
		// <list>, <list>/values, <list>/export next to each existing list.
		controllers.MountServerLists(protected)
		// A PI a supplier submitted, opened from PI Management.
		protected.GET("/supplier-pis/:id", controllers.GetSupplierPi)
		// Materials Booking (controllers/materials_booking_controller.go).
		controllers.MountMaterialsBooking(protected)
		// Server-side filtered Suppliers List (internal/platform/listquery).
		protected.GET("/suppliers/list", controllers.GetSupplierList)
		protected.GET("/suppliers/list/values", controllers.GetSupplierListValues)
		protected.GET("/suppliers/list/export", controllers.ExportSupplierList)
		protected.GET("/suppliers/:id/insights", controllers.GetSupplierInsights)
		protected.GET("/suppliers/:id/buyer-nominations", controllers.GetSupplierBuyerNominations)
		protected.GET("/suppliers/:id", controllers.GetSupplier)
		// A supplier's own Business Configuration changes and their trail.
		protected.GET("/suppliers/:id/business-config-changes", controllers.GetSupplierBusinessConfigChanges)
		supplierWrite := protected.Group("")
		supplierWrite.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierWrite))
		{
			supplierWrite.PUT("/suppliers/:id", controllers.UpdateSupplier)
			supplierWrite.PATCH("/suppliers/:id", controllers.PatchSupplier)
			// The supplier page's side of the buyers' Nominated items: it changes
			// buyers' rows too, so buyer:write as well.
			supplierWrite.PUT("/suppliers/:id/buyer-nominations",
				rbac.RequirePermission(rbac.Cache, rbac.PermBuyerWrite), controllers.ReplaceSupplierBuyerNominations)
			// An approved internal supplier's supplier-portal login.
			supplierWrite.POST("/suppliers/:id/portal-invite", controllers.SendSupplierPortalInvite)
		}
		protected.POST("/suppliers",
			rbac.RequirePermission(rbac.Cache, rbac.PermSupplierCreate), controllers.CreateSupplier)
		// The Add/Edit Supplier form checks whether a name, email, ... is
		// taken, so either permission may ask.
		protected.POST("/suppliers/check-taken",
			rbac.RequireAnyPermission(rbac.Cache, rbac.PermSupplierCreate, rbac.PermSupplierWrite), controllers.CheckSupplierTaken)
		protected.DELETE("/suppliers/:id",
			rbac.RequirePermission(rbac.Cache, rbac.PermSupplierDelete), controllers.DeleteSupplier)
		// The approval trail on Supplier Details (supplier_approval_controller.go):
		// Source accepts/rejects a submitted external supplier, then Audit
		// sends it (or a pending internal one) for approval, then CEO
		// approves it. Each handler also checks the caller's role.
		// The old one-step POST /suppliers/:id/approve|reject are no longer
		// mounted: an external supplier must go Source -> Audit -> CEO.
		supplierReview := protected.Group("")
		supplierReview.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSupplierApprove))
		{
			supplierReview.POST("/suppliers/:id/source-review", controllers.SourceReviewSupplier)
			supplierReview.POST("/suppliers/:id/send-for-approval", controllers.SendSupplierForApproval)
			supplierReview.POST("/suppliers/:id/final-approve", controllers.FinalApproveSupplier)
			// Source, Audit or CEO approves or rejects a supplier's own
			// Business Configuration changes; the CEO's approval applies them.
			supplierReview.POST("/suppliers/:id/business-config-changes/review",
				controllers.ReviewSupplierBusinessConfigChanges)
		}

		// SAP (controllers/sap_controller.go), brought over from the old
		// backend's texora_accsap app: the Bill of Materials and Material
		// Master imported from SAP's Excel exports, and material requests
		// approved into the Material Master. Reads need only a staff token;
		// importing and adding requests need sap:write, deleting sap:delete,
		// approving/rejecting sap:request.decide. The static "upload" and
		// "by-code" segments sit beside the /:id wildcards, same as
		// /buyers/summary.
		// Trims Material Master (controllers/material_master_list_controller.go):
		// reference data behind Add Stitching Trim's suggestions. Managed on
		// SAP Data's Material List tab (/sap/material-master-list below).
		protected.GET("/material-master-list", controllers.GetMaterialMasterList)
		// The staff Add Supplier page's Business Configuration, as the
		// supplier portal's /supplier-portal/business-item-names.
		protected.GET("/business-item-names", controllers.GetBusinessItemNames)
		protected.GET("/sap/bom", controllers.GetSapBom)
		protected.GET("/sap/materials", controllers.GetSapMaterials)
		protected.GET("/sap/materials/by-code/:material", controllers.GetSapMaterialByCode)
		// The same material master list, paged for the MM List page's
		// Material List tab (column filters, Export Current List), where it
		// can also be replaced by an Excel upload.
		protected.GET("/sap/material-master-list", controllers.GetSapMaterialMasterList)
		protected.GET("/sap/material-master-list/filter-values", controllers.GetSapMaterialMasterListFilterValues)
		protected.GET("/sap/material-master-list/export", controllers.ExportSapMaterialMasterList)
		protected.GET("/material-requests", controllers.GetMaterialRequests)
		// Anyone adding a Stitching Trim may ask for a missing Category; the
		// SAP team decides it like any other request (sapDecide below).
		protected.POST("/material-requests/trim-category", controllers.RequestTrimCategory)
		sapWrite := protected.Group("")
		sapWrite.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSapWrite))
		{
			sapWrite.POST("/sap/bom/upload", controllers.UploadSapBom)
			sapWrite.POST("/sap/materials/upload", controllers.UploadSapMaterials)
			sapWrite.POST("/sap/material-master-list/upload", controllers.UploadSapMaterialMasterList)
			sapWrite.PUT("/sap/material-master-list/:id", controllers.UpdateSapMaterialMasterList)
			sapWrite.POST("/material-requests", controllers.CreateMaterialRequest)
		}
		sapDelete := protected.Group("")
		sapDelete.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSapDelete))
		{
			sapDelete.DELETE("/sap/bom/:id", controllers.DeleteSapBom)
			sapDelete.DELETE("/sap/bom", controllers.ClearSapBom)
			sapDelete.DELETE("/sap/materials/:id", controllers.DeleteSapMaterial)
			sapDelete.DELETE("/sap/materials", controllers.ClearSapMaterials)
			sapDelete.DELETE("/sap/material-master-list/:id", controllers.DeleteSapMaterialMasterList)
		}
		sapDecide := protected.Group("")
		sapDecide.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSapDecideRequest))
		{
			sapDecide.POST("/material-requests/:id/approve", controllers.ApproveMaterialRequest)
			sapDecide.POST("/material-requests/:id/reject", controllers.RejectMaterialRequest)
		}

		// Sourcing (controllers/item_group_controller.go): the USN Pool —
		// lines of CEO-approved cost sheets not in a group yet — and Item's
		// Groups. Reads need only a token; grouping needs
		// sourcing:group.write.
		protected.GET("/uns-pool", controllers.GetUnsPool)
		protected.GET("/uns-pool/:id/status", controllers.RequireUsnBuyerReach, controllers.GetUnsStatus)
		protected.GET("/items/:id/approved-awards", controllers.GetItemApprovedAwards)
		protected.GET("/uns-pool/:id/matching-groups", controllers.RequireUsnBuyerReach, controllers.GetUnsMatchingGroups)
		protected.GET("/item-groups", controllers.GetItemGroups)
		protected.GET("/item-groups/:id/suggestions", controllers.RequireItemGroupBuyerReach, controllers.GetItemGroupSuggestions)
		// Launch Bidding's "System Suggest Suppliers" popup for a group that
		// is not a bid yet (the picks are invited when the bid is saved).
		protected.GET("/item-groups/:id/supplier-suggestions", controllers.RequireItemGroupBuyerReach, controllers.GetItemGroupSupplierSuggestions)
		// The same for one pool USN that is not a bid yet.
		protected.GET("/uns-pool/:id/supplier-suggestions", controllers.RequireUsnBuyerReach, controllers.GetUnsSupplierSuggestions)
		// The offers Add Supplier saved against groups, before they are bid.
		protected.GET("/item-group-offers", controllers.GetGroupOffers)
		// Suppliers a cancelled bid left on a pool USN, until they are deleted.
		protected.GET("/item-held-offers", controllers.GetHeldOffers)
		// The USNs sent to the merchandiser to verify
		// (controllers/uns_verify_controller.go): the dashboard's "UNS
		// Verification" open-tasks tab.
		protected.GET("/uns-verifications", controllers.GetUnsVerifications)
		// Answering one is the merchandiser's own action, so it has its
		// own permission rather than Sourcing's.
		usnVerify := protected.Group("")
		usnVerify.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSourcingVerifyUsn))
		usnVerify.POST("/uns-verifications/:id/verify", controllers.ConfirmUnsVerify)
		usnVerify.PATCH("/uns-verifications/:id/fields", controllers.UpdateUnsQueryFields)
		groupWrite := protected.Group("")
		groupWrite.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSourcingGroupWrite))
		{
			groupWrite.POST("/uns-pool/:id/add-to-group", controllers.RequireUsnBuyerReach, controllers.AddUnsToGroup)
			groupWrite.POST("/uns-pool/:id/verify-request", controllers.RequireUsnBuyerReach, controllers.RequestUnsVerify)
			groupWrite.POST("/uns-pool/:id/query", controllers.RequireUsnBuyerReach, controllers.RequestUnsQuery)
			groupWrite.DELETE("/uns-pool/:id/verify-request", controllers.RequireUsnBuyerReach, controllers.CancelUnsVerify)
			groupWrite.POST("/item-groups/:id/items", controllers.RequireItemGroupBuyerReach, controllers.AddItemToGroup)
			groupWrite.DELETE("/item-groups/:id/items/:itemId", controllers.RequireItemGroupBuyerReach, controllers.RemoveItemFromGroup)
		}

		// Launch Bidding (controllers/bidding_event_controller.go): picked
		// USNs or groups saved as a draft, scheduled or launched bidding
		// event, and its supplier offers from the Add Supplier popup
		// (bidding_offer_controller.go). Reads need only a token; writes
		// need sourcing:bid.write.
		protected.GET("/bidding-events", controllers.GetBiddingEvents)
		protected.GET("/bidding-events/:id", controllers.GetBiddingEvent)
		protected.GET("/bidding-events/:id/offers", controllers.GetBiddingOffers)
		// The Active Bidding details page in one read, and the event's
		// invited suppliers (controllers/bidding_details_controller.go,
		// docs/bidding-details.md).
		protected.GET("/bidding-events/:id/details", controllers.GetBiddingEventDetails)
		protected.GET("/bidding-events/:id/invites", controllers.GetBiddingInvites)
		// Launch Bidding's "System Suggest Suppliers" popup; its "Add Now"
		// is POST .../invites below.
		protected.GET("/bidding-events/:id/supplier-suggestions", controllers.GetBiddingSupplierSuggestions)
		// The Complete Bid List and the Approved Quotation List, and the
		// detail both open (controllers/bid_quotation_controller.go,
		// docs/bid-quotations.md).
		protected.GET("/bid-quotations/complete", controllers.GetCompleteBids)
		protected.GET("/bid-quotations/approved", controllers.GetApprovedQuotations)
		// The Awarded List: CEO-approved bids only (controllers/awarded_list_controller.go).
		protected.GET("/awarded-bids", controllers.GetAwardedBids)
		protected.GET("/awarded-bids/:id", controllers.GetAwardedBid)
		protected.GET("/bidding-events/:id/quotation", controllers.GetBidQuotation)
		// Audit, then the CEO, approve or send a quotation back.
		protected.POST("/bid-quotations/:id/audit/approve",
			rbac.RequirePermission(rbac.Cache, rbac.PermQuotationAuditApprove), controllers.AuditApproveBidQuotation)
		protected.POST("/bid-quotations/:id/audit/send-back",
			rbac.RequirePermission(rbac.Cache, rbac.PermQuotationAuditSendBack), controllers.AuditSendBackBidQuotation)
		protected.POST("/bid-quotations/:id/ceo/approve",
			rbac.RequirePermission(rbac.Cache, rbac.PermQuotationCeoApprove), controllers.CeoApproveBidQuotation)
		protected.POST("/bid-quotations/:id/ceo/send-back",
			rbac.RequirePermission(rbac.Cache, rbac.PermQuotationCeoSendBack), controllers.CeoSendBackBidQuotation)
		bidWrite := protected.Group("")
		bidWrite.Use(rbac.RequirePermission(rbac.Cache, rbac.PermSourcingBidWrite))
		{
			bidWrite.POST("/bidding-events", controllers.CreateBiddingEvent)
			bidWrite.PUT("/bidding-events/:id", controllers.UpdateBiddingEvent)
			bidWrite.POST("/bidding-events/:id/schedule", controllers.ScheduleBiddingEvent)
			bidWrite.POST("/bidding-events/:id/launch", controllers.LaunchBiddingEvent)
			bidWrite.POST("/bidding-events/:id/cancel", controllers.CancelBiddingEvent)
			bidWrite.POST("/bidding-events/:id/close", controllers.CloseBiddingEvent)
			bidWrite.DELETE("/bidding-events/:id", controllers.DeleteBiddingEvent)
			bidWrite.POST("/bidding-events/:id/offers", controllers.AddBiddingOffers)
			bidWrite.PUT("/bidding-events/:id/offers/:offerId", controllers.UpdateBiddingOffer)
			bidWrite.DELETE("/bidding-events/:id/offers/:offerId", controllers.DeleteBiddingOffer)
			bidWrite.DELETE("/item-held-offers/:offerId", controllers.DeleteHeldOffer)
			bidWrite.POST("/item-groups/:id/offers", controllers.RequireItemGroupBuyerReach, controllers.AddGroupOffers)
			bidWrite.PUT("/item-groups/:id/offers/:offerId", controllers.RequireItemGroupBuyerReach, controllers.UpdateGroupOffer)
			bidWrite.DELETE("/item-groups/:id/offers/:offerId", controllers.RequireItemGroupBuyerReach, controllers.DeleteGroupOffer)
			// "Bid Off" / "Bid On" on the details page.
			bidWrite.POST("/bidding-events/:id/pause", controllers.PauseBiddingEvent)
			bidWrite.POST("/bidding-events/:id/resume", controllers.ResumeBiddingEvent)
			bidWrite.POST("/bidding-events/:id/invites", controllers.AddBiddingInvites)
			bidWrite.DELETE("/bidding-events/:id/invites/:supplierId", controllers.DeleteBiddingInvite)
			// A completed bid: Save Draft, Send for CEO Approval, Re-Launch.
			bidWrite.PUT("/bidding-events/:id/quotation", controllers.SaveBidQuotation)
			bidWrite.POST("/bidding-events/:id/quotation/submit", controllers.SubmitBidQuotation)
			bidWrite.POST("/bidding-events/:id/relaunch", controllers.RelaunchBiddingEvent)
		}

		// Procurement Dashboard: aggregated stats, category timeline,
		// scheduled bidding releases and consolidation opportunities.
		protected.GET("/procurement/dashboard", controllers.GetProcurementDashboard)

		// Merchant (Merchandising) Dashboard in one read (controllers/
		// merchant_dashboard_controller.go, docs/merchant-dashboard.md):
		// stat cards + Cost Sheet Data, Order Breakdown, Price Approval,
		// Conversation and Order Track List, each with its counts and first
		// rows. Scoped like the cost sheet list (own rows, ?scope=all with
		// costsheet:view.all). "View All" opens each section's list page.
		protected.GET("/merchant/dashboard", controllers.GetMerchantDashboard)
		protected.GET("/merchant/dashboard/stats", controllers.GetMerchantDashboardStats)

		// One-to-one staff chat behind the dashboard's Conversation panel:
		// the caller's people (latest message first), one conversation,
		// send (text and/or uploaded attachment URLs), mark read. Pushed
		// live on /events/notifications as direct_message.created/.read.
		protected.GET("/conversations", controllers.GetConversations)
		protected.GET("/conversation-people", controllers.GetConversationPeople)
		protected.GET("/conversations/:userId/messages", controllers.GetConversationMessages)
		protected.POST("/conversations/:userId/messages", controllers.PostConversationMessage)
		protected.POST("/conversations/:userId/read", controllers.MarkConversationRead)

		// Factory: minimal full-name/short-name master record behind the
		// Company List page — read needs only a valid token, same as
		// Buyer/CostSheet reads; no separate write permission yet (say the
		// word if Factory should get its own rbac key like buyer:write).
		protected.GET("/factories", controllers.GetFactories)
		protected.GET("/factories/:id", controllers.GetFactory)
		protected.POST("/factories", controllers.CreateFactory)
		protected.PATCH("/factories/:id", controllers.PatchFactory)
		protected.DELETE("/factories/:id", controllers.DeleteFactory)

		// Efficiency Report
		protected.GET("/efficiencies", controllers.GetEfficiencies)
		protected.POST("/efficiencies", controllers.CreateEfficiency)
		protected.PUT("/efficiencies/:id", controllers.UpdateEfficiency)
		protected.DELETE("/efficiencies/:id", controllers.DeleteEfficiency)

		// Efficiency Report — Other Data (dollar rate, cost/month, workdays, workhours)
		protected.GET("/efficiency-other", controllers.GetEfficiencyOther)
		protected.POST("/efficiency-other", controllers.CreateEfficiencyOther)
		protected.PUT("/efficiency-other/:id", controllers.UpdateEfficiencyOther)

		// Every model that previously had zero controller/route surface
		// (Item, PI, PriceQuotation, ReviewInformation, FeasibilityModel,
		// FeasibilitySubModel, OrderBreak, ItemSets, OrderBook) plus the
		// RBAC domain itself (Role/Permission/Group/Assignment) — see
		// controllers/registry.go for the full route list and the
		// per-model read/write permission split.
		gc := controllers.NewGenericControllers(db)
		gc.RegisterRoutes(protected)
		// Merchandising Dashboard "Order Breakdown" tasks: orders booked with
		// "Add size later" still waiting on sizes (models.OrderBook.SizeLater).
		// Static segment alongside the generic /orderbook/:id — gin resolves
		// the two without conflict, same as /po-orderbook/summary below.
		protected.GET("/orderbook/pending-breakdown", controllers.GetOrderBookPendingBreakdown)
		// New Order page's "Auto Extract": reads a PO sheet with Gemini
		// (internal/poextract) and returns sizes/colours/POs to pre-fill the
		// form. Stores nothing; answers 503 until GEMINI_API_KEY is set.
		protected.POST("/orderbook/auto-extract", controllers.AutoExtractPoSheet)
		// The same as a background job (controllers/po_extract_job_controller.go):
		// POST starts it and returns a job id at once, GET polls it. The app
		// uses these so a slow Gemini read never hits the proxy's timeout.
		protected.POST("/orderbook/auto-extract/jobs", controllers.StartAutoExtractJob)
		protected.GET("/orderbook/auto-extract/jobs/:id", controllers.GetAutoExtractJob)
		// Order Book page's "Import": books every row of the Order Book
		// Excel template as an order + PO, skipping rows already stored
		// (controllers/orderbook_import_controller.go).
		protected.POST("/orderbook/import", controllers.ImportOrderBookExcel)
		// Order Book page's "Template": the caller's orders as an .xlsx in
		// that same template layout (controllers/orderbook_export_controller.go).
		protected.GET("/orderbook/export", controllers.ExportOrderBookExcel)

		// PoOrderBook: PO rows attached to an OrderBook (order no.) — PO
		// number/destination/dates/PO-sheet+sales-contract uploads plus the
		// colour x size x qty booking matrix (backend2/models/
		// po_orderbook.go). Registered explicitly here with named handler
		// functions (controllers/po_orderbook_controller.go), the same
		// visible style as the CostSheet/Buyer routes above, instead of
		// going through the registerScoped/RegisterRoutes generic-controller
		// loop.
		//
		// Writes are still gated by CostSheet's 9-action permission scheme
		// (costsheet:create/update.*/delete.*), enforced inside
		// GenericService via costSheetScoped — same as OrderBook/Item/
		// OrderBreak above — since each handler function below still
		// delegates onto that same GenericService-backed controller. No
		// separate middleware needed here (unlike the buyerWrite group
		// above, which is Buyer's older, flat-permission scheme — see
		// rbac/seed.go's doc comment on why Buyer hasn't moved onto the
		// 9-action one yet).
		protected.GET("/po-orderbook", controllers.GetPoOrderBookSummaries)
		// Static "summary" segment registered before the "/:id" wildcard,
		// same precedent as /buyers/summary above — gin resolves the two
		// without conflict.
		protected.GET("/po-orderbook/summary", controllers.GetPoOrderBookOrderSummaries)
		protected.GET("/po-orderbook/:id", controllers.GetPoOrderBook)
		protected.POST("/po-orderbook", controllers.CreatePoOrderBook)
		protected.PUT("/po-orderbook/:id", controllers.UpdatePoOrderBook)
		protected.PATCH("/po-orderbook/:id", controllers.PatchPoOrderBook)
		protected.DELETE("/po-orderbook/:id", controllers.DeletePoOrderBook)

		// PO approval flow (controllers/po_workflow_controller.go,
		// models/po_status.go). A PO's status is read-only on the routes
		// above; these are its only writers.
		//   check-duplicates: the (buyer, PO number) check every save runs,
		//     for the form and AI Extract to warn before saving.
		//   approvals: Audit's queue — pending POs and edit requests.
		//   submit: Draft → Pending Approval, refused until the order's
		//     cost sheet is approved. submit-pos does it for a whole order.
		//   approve/reject: Audit's decision (po:audit.approve / .reject),
		//     which sends the PO to the CEO; then the CEO's final decision
		//     (po:ceo.approve / .reject). Only a CEO-approved PO's qty counts
		//     towards the cost sheet and capacity.
		//   cancel: the merchant drops a Draft PO.
		//   change-requests: edit requests on an Approved PO (qty, FOB,
		//     PO number, cancellation), each decided by Audit.
		protected.POST("/po-orderbook/check-duplicates", controllers.CheckPoDuplicates)
		protected.GET("/po-orderbook/approvals", controllers.GetPoApprovals)
		protected.POST("/po-orderbook/:id/submit", controllers.SubmitPoOrderBook)
		protected.POST("/po-orderbook/:id/approve", controllers.ApprovePoOrderBook)
		protected.POST("/po-orderbook/:id/reject", controllers.RejectPoOrderBook)
		protected.POST("/po-orderbook/:id/cancel", controllers.CancelPoOrderBook)
		protected.GET("/po-orderbook/:id/change-requests", controllers.GetPoChangeRequests)
		protected.POST("/po-orderbook/:id/change-requests", controllers.CreatePoChangeRequest)
		protected.POST("/po-change-requests/:id/approve",
			rbac.RequirePermission(rbac.Cache, rbac.PermPoAuditApprove), controllers.ApprovePoChangeRequest)
		protected.POST("/po-change-requests/:id/reject",
			rbac.RequirePermission(rbac.Cache, rbac.PermPoAuditReject), controllers.RejectPoChangeRequest)
		protected.POST("/orderbook/:id/submit-pos", controllers.SubmitOrderPos)

		// Monthly Capacity Overview / Performance Overview: per-factory,
		// per-year 12-month data-entry grids (backend2/models/
		// monthly_capacity.go, monthly_performance.go) — raw inputs only,
		// no derived columns (Total Monthly Capacity (Min) / P&L ($M) are
		// computed on the frontend). Bespoke handlers (not
		// BaseController/registry.go's generic loop) since PUT upserts a
		// whole year's array of month rows in one transaction rather than
		// one row per request. Factory selection reuses the existing
		// /factories list above (controllers/factory_controller.go) — no
		// separate factory endpoints are added here.
		// Path param is named :id, not :factoryId — gin's router rejects
		// two different wildcard names at the same tree position, and
		// /factories/:id is already registered above (GetFactory).
		protected.GET("/factories/:id/capacity/:year", controllers.GetMonthlyCapacity)
		protected.PUT("/factories/:id/capacity/:year", controllers.PutMonthlyCapacity)
		protected.GET("/factories/:id/performance/:year", controllers.GetMonthlyPerformance)
		protected.PUT("/factories/:id/performance/:year", controllers.PutMonthlyPerformance)
		protected.GET("/factories/:id/overview/:year", controllers.GetMonthlyOverview)

		// Add Factory Configuration page's create action — seeds a
		// fresh zero-valued factory+year configuration (both capacity
		// and performance) and 409s if one already exists, unlike the
		// PUTs above which upsert (controllers/
		// monthly_capacity_configuration_controller.go).
		protected.POST("/factories/:id/configuration/:year", controllers.CreateFactoryConfiguration)

		// Factory Configuration list page's row Delete action —
		// soft-deletes that factory+year's capacity and performance rows
		// (same controller file), so the pair disappears from
		// GET /factory-configurations but nothing is erased.
		protected.DELETE("/factories/:id/configuration/:year", controllers.DeleteFactoryConfiguration)

		// Factory Configuration list page's data source — every
		// (factory, year) with saved capacity data, across every
		// factory, one row per pair (controllers/
		// monthly_capacity_list_controller.go). Not scoped under
		// /factories/:id since it spans all factories at once.
		protected.GET("/factory-configurations", controllers.GetMonthlyCapacityConfigurations)

		// Capacity Board: the whole dashboard in one read-only aggregate
		// (controllers/capacity_board_controller.go) — capacity from
		// monthly_capacity, booked figures from the PO Order Book
		// (confirmed) and Order Projection (projection), performance from
		// monthly_performance. ?factoryId=&year=&quarter=&month=
		protected.GET("/capacity-board", controllers.GetCapacityBoard)
		// The whole fiscal year for every factory and period at once, so
		// the page filters client-side. ?year=
		protected.GET("/capacity-board/year", controllers.GetCapacityBoardYear)
	}
}
