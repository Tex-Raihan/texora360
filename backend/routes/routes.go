package routes

import (
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"crud-api/controllers"
	"crud-api/fileuploader"
	"crud-api/middleware"
	models "crud-api/model"
	"crud-api/services"

	// "crud-api/services"
	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

//

func RegisterRoutes(router *gin.Engine, db *gorm.DB) {
	// router.Use(middleware.RequestLogger())
	userController := controllers.BaseController[models.User]{DB: db}
	productController := controllers.BaseController[models.Product]{DB: db}
	fabricController := controllers.BaseController[models.Fabric]{DB: db}
	trimController := controllers.BaseController[models.Trim]{DB: db}
	packingController := controllers.BaseController[models.Packing]{DB: db}
	misController := controllers.BaseController[models.Mis]{DB: db}
	otherController := controllers.BaseController[models.Other]{DB: db}
	piController := controllers.BaseController[models.PI]{DB: db}
	piDataController := controllers.BaseController[models.PIData]{DB: db}
	cadInformationController := controllers.BaseController[models.CADInformation]{DB: db}
	ieInformationController := controllers.BaseController[models.IEInformation]{DB: db}
	itemSetsController := controllers.BaseController[models.ItemSets]{DB: db}
	orderBreakController := controllers.BaseController[models.OrderBreak]{DB: db}
	feasibilityModelController := controllers.BaseController[models.FeasibilityModel]{DB: db}
	feasibilitySubModelController := controllers.BaseController[models.FeasibilitySubModel]{DB: db}
	groupController := controllers.BaseController[models.GroupItem]{DB: db}
	buyerAllInfoController := controllers.BaseController[models.BuyerAllInfo]{DB: db}
	activityPController := controllers.BaseController[models.Activity]{DB: db}
	supplierController := controllers.BaseController[models.Supplier]{DB: db}
	supplierListController := controllers.BaseController[models.PriceQuotation]{DB: db}
	efficiencyreqController := controllers.BaseController[models.EfficiencyReqModel]{DB: db}
	changeController := controllers.BaseController[models.ChangeModel]{DB: db}
	performanceController := controllers.BaseController[models.Performance]{DB: db}
	materialReqController := controllers.BaseController[models.MaterialRequest]{DB: db}
	sapBaseController := controllers.BaseController[models.SapMaterialMasterModel]{DB: db}
	sapService := services.NewSapService(db)
	sapController := controllers.NewSapController(sapService)

	activityController := controllers.NewActivityController(db)
	version := strings.TrimSpace(os.Getenv("VERSION"))
	if version == "" {
		version = "v0.1"
	}
	// Apply globally — catches all /api/* routes
	router.Use(middleware.VersionMiddleware(version))

	// Public routes group (No Auth required here)
	api := router.Group(fmt.Sprintf("api/%s", version))

	{
		api.GET("/public/products/:public_id", controllers.GetPublicProduct(db))
		api.POST("/public/products/:public_id/send-quote", controllers.SendPublicProductQuote(db))
		api.POST("/public/products/:public_id/costing-access", controllers.BeginCostingAccess(db))
		api.POST("/costing-access/exchange", controllers.ExchangeCostingAccess(db))
		api.GET("/public/email-assets/:name", controllers.GetEmailAsset)
		api.POST("/login", controllers.Login)
		api.POST("/register", controllers.Register)
		api.POST("/forget_password", controllers.ForgotPassword)
		api.POST("/reset_password", controllers.ResetPassword)
		api.GET("/verify", controllers.VerifyEmail)
		api.POST("/user", userController.Create)                // User creation route (no auth required)
		api.GET("/users", userController.GetAll)                //see all user
		api.POST("/auth/google", controllers.GoogleAuthHandler) //google auth
		api.POST("/logout", controllers.Logout)                 // Logout route (no auth required)
		api.POST("/refresh", controllers.RefreshAccessToken)    // Exchange refresh token for new access token
		api.GET("/dropdown", controllers.DropdownHandler)
		api.GET("/filter_data", controllers.FilterDataHandler)
		api.GET("/report", controllers.ReportItemChildrenCountHandler(db))
	}

	// Protected routes group with authentication middleware
	protected := api.Group("/")
	protected.Use(middleware.AuthMiddleware()) // Auth middleware applied only here
	{

		protected.POST("/group_items/re_insert", controllers.ReInsertGroupItems())
		protected.POST("/pq/insert", controllers.ReInsertPriceQuotations())
		// protected.GET("/pq/verify", controllers.VerifyPriceQuotations())

		// Sync Status routes
		protected.POST("/sync_status", controllers.UpdateSyncStatus)
		protected.GET("/sync_status", controllers.GetSyncStatus)

		//MARK: SSE - Server-Sent Events for Real-Time Updates
		//protected.GET("/sync_status/stream", controllers.StreamSyncStatus)
		protected.GET("/updates/stream", controllers.StreamUpdates)
		// api.GET("/ping", func(c *gin.Context) {
		// 	c.JSON(200, gin.H{
		// 		"message": "pong",
		// 	})
		// })

		// MARK: Dynamic Filtering
		filterGroup := protected.Group("/filter")
		// 1. DROPDOWN ENDPOINT - Get distinct values for dropdowns
		// GET /api/filter/dropdown?model=products&field=buyer&search=nike
		// GET /api/filter/dropdown?model=products&field=fabrics.status
		filterGroup.GET("/dropdown", controllers.GetDropdownValuesHandler)
		// 2. FILTER RECORDS - Get filtered records with AND operations
		// POST /api/filter
		// Body: {
		//   "model": "products",
		//   "filters": {
		//     "buyer": "Nike",
		//     "status": "Active",
		//     "fabrics.status": "Approved"
		//   },
		//   "limit": 50,
		//   "offset": 0
		// }
		filterGroup.POST("", controllers.FilterRecordsHandler)

		// 3. PROGRESSIVE FILTERING - Get available options based on current filters
		// POST /api/filter/options
		// Body: {
		//   "model": "product",
		//   "filters": {
		//     "buyer": "Nike"
		//   },
		//   "fields": ["status", "style", "fabrics.status"]
		// }
		filterGroup.POST("/options", controllers.GetFilterOptionsHandler)

		//MARK: Dashboard Filter
		protected.GET("/dropdown_filter", controllers.FilterDistinct)

		// MARK:🧑 Users
		protected.GET("/user", userController.GetAllByUser)
		protected.GET("/user/:id", userController.GetByID)
		protected.GET("/user/name/:userid", controllers.GetUserNameByUserId)
		protected.PUT("/user/:id", userController.Update)
		protected.DELETE("/user/:id", userController.Delete)

		//Mark: Dashboards
		protected.POST("/merchant_dashboard/calculate", controllers.CalculateMerchantDashboard)
		protected.GET("/merchant_dashboard", controllers.GetMerchantDashboard)
		protected.POST("/merchant_dashboard/audit", controllers.AuditDashboardCalculation)

		//LIST OF MERCHANTS
		protected.GET("/merchandisers", controllers.GetMerchandisers)

		//product
		protected.GET("/short_products", controllers.FetchShortProducts)
		protected.POST("/products", productController.Create)
		protected.PUT("/multiple_product", controllers.UpdateMultipleProduct)
		protected.GET("/products", productController.GetAllRoleBased)
		protected.GET("/products/:id", productController.GetByID)
		protected.PUT("/products/:id", productController.Update)
		protected.DELETE("/products/:id", productController.Delete)
		protected.PUT("/products/:id/status", controllers.UpdateProductStatus)
		protected.POST("/products/:id/publish", controllers.PublishProduct)
		protected.GET("/products/:id/costing-view", controllers.GetProductForCostingAccess)
		protected.POST("/products/latest-public-ids", controllers.GetLatestPublicIDs)
		protected.PUT("/products/:id/items/status", controllers.UpdateProductItemStatus)
		protected.POST("/order_break", orderBreakController.AddOrderBreak)

		//MARK: CEO Approval bulk endpoint
		protected.POST("/cost_sheets/bulk_approve", controllers.BulkApproveCostSheets(db))

		protected.PUT("/products/:id/assignments", controllers.UpdateProductAssignments)
		protected.GET("/products/:id/assignments", controllers.GetProductAssignments)
		protected.POST("/assign-activities", controllers.CreateAssignActivity)
		protected.GET("/assign-activities", controllers.GetAssignActivities)
		protected.GET("/filter_options", controllers.FilterDistinctHandler)
		protected.POST("/dynamic_filtering", controllers.GetProductIDsHandler)
		protected.POST("/group_products/details", controllers.GetProductDetailsHandler)

		protected.POST("/products/filter", controllers.GetFilteredProductsHandler)
		protected.POST("/products/filter-options", controllers.GetAvailableFilterOptionsHandler)

		// Alternative: GET endpoint with query parameters
		protected.GET("/products/filter", controllers.GetFilteredProductsQueryHandler)

		//MARK: PI ROUTES
		protected.GET("/suppliers/list", controllers.GetSupplierList)
		protected.GET("/products/orderno", controllers.GetOrderNoList)
		protected.GET("/products/style", controllers.GetStyleNoList)
		protected.GET("/products/product_info", controllers.GetProductInfoList)
		protected.GET("/products/itemdata", controllers.GetProductItemData)

		protected.PUT("/submit_pi", controllers.SubmitPI)
		protected.PUT("/edit_pi/:piId", controllers.EditPI)
		protected.DELETE("/pi/:piId/item", controllers.DeletePIItem)
		protected.DELETE("/pi_delete/:piId", controllers.DeletePI)
		protected.GET("/multipi_data/:piId", controllers.GetAllPIData)
		protected.GET("/pi_list", controllers.GetPIList)
		// Add these routes to your router setup
		protected.POST("/send_back_pi", controllers.UpdatePICommentAndStatus)
		protected.POST("/pi/bulk_approve", controllers.BulkApprovePI)
		protected.PUT("/pi_item_comment", controllers.UpdatePIItemComment)

		// MARK: PQ routes
		//protected.POST("/products/itemrowdata", controllers.GetUpdatedItemRowData)
		protected.POST("/supplier_data/add_to_items", controllers.AddSupplierToItems())
		protected.PUT("/supplier_data/bulk_update", controllers.BulkUpdateSupplierAcrossProducts())
		protected.POST("/group_items/bulk_status_update", controllers.BulkUpdateGroupItemStatus())
		protected.POST("/pq/bulk_status_update", controllers.BulkUpdatePQStatus())
		protected.PUT("/supplier_data/bulk_delete", controllers.BulkDeleteSupplierAcrossProducts())
		protected.GET("/pq/:pq_id", controllers.GetPriceQuotationsByPQId())

		//MARK: PO ROUTES

		// ── Booking CRUD ───────────────────────────────────────────────────────────────
		protected.GET("/products/itemdata_style", controllers.GetProductItemStyleData)
		protected.PUT("/submit_booking", controllers.SubmitBooking)
		protected.GET("/booking_data/:bookingId", controllers.GetAllBookingData)
		protected.GET("/booking_list", controllers.GetBookingList)
		protected.POST("/send_back_booking", controllers.UpdateBookingCommentAndStatus)
		protected.PUT("/edit_booking/:bookingId", controllers.EditBooking)
		protected.DELETE("/booking_delete/:bookingId", controllers.DeleteBooking)

		// ── PO CRUD ────────────────────────────────────────────────────────────────────
		protected.PUT("/submit_po", controllers.SubmitPO)
		protected.GET("/po_data/:poId", controllers.GetAllPOData)
		protected.GET("/po_list", controllers.GetPOList)
		protected.GET("/multipi/*piNumber", controllers.GetAllPIDataByPINumber)
		protected.POST("/send_back_po", controllers.UpdatePOCommentAndStatus)
		protected.PUT("/edit_po/:poId", controllers.EditPO)
		protected.DELETE("/po_delete/:poId", controllers.DeletePO)

		//MARK: DELETE ENDPOINT
		protected.DELETE("/fabrics/:id", fabricController.Delete)
		protected.DELETE("/trims/:id", trimController.Delete)
		protected.DELETE("/packing/:id", packingController.Delete)
		protected.DELETE("/mis/:id", misController.Delete)
		protected.DELETE("/other/:id", otherController.Delete)

		protected.DELETE("/pi_record/:id", piController.Delete)
		protected.DELETE("/pi_data/:id", piDataController.Delete)
		protected.DELETE("/cad/:id", cadInformationController.Delete)
		protected.DELETE("/ie/:id", ieInformationController.Delete)
		protected.DELETE("/item_sets/:id", itemSetsController.Delete)
		protected.DELETE("/order_break/:id", orderBreakController.Delete)
		protected.DELETE("/feasibility/:id", feasibilityModelController.Delete)
		protected.DELETE("/feasibility_sub/:id", feasibilitySubModelController.Delete)

		//MARK: PUT ENDPOINT
		protected.PUT("/fabrics/:id", fabricController.Update)
		protected.PUT("/trims/:id", trimController.Update)
		protected.PUT("/packing/:id", packingController.Update)
		protected.PUT("/mis/:id", misController.Update)
		protected.PUT("/other/:id", otherController.Update)
		protected.PUT("/order_break/:id", orderBreakController.Update)

		//MARK: Task Count
		protected.GET("/task_count", controllers.GetTaskCount)
		////change
		//BuyerAllInfo
		protected.POST("/change", changeController.Create)
		protected.GET("/change", changeController.GetAll)
		//protected.GET("/change", changeController.GetAllByUser)
		protected.GET("/change/:id", changeController.GetByID)
		protected.PUT("/change/:id", changeController.Update)
		protected.DELETE("/change/:id", changeController.Delete)

		//BuyerAllInfo
		protected.POST("/buyerAllInfo", buyerAllInfoController.Create)
		protected.GET("/buyerAllInfo", buyerAllInfoController.GetAll)
		//protected.GET("/buyerAllInfo", buyerAllInfoController.GetAllByUser)
		protected.GET("/buyerAllInfo/:id", buyerAllInfoController.GetByID)
		protected.PUT("/buyerAllInfo/:id", buyerAllInfoController.Update)
		protected.DELETE("/buyerAllInfo/:id", buyerAllInfoController.Delete)

		//Sourching
		protected.POST("/supplier", supplierController.Create)
		protected.GET("/supplier", supplierController.GetAll)
		protected.GET("/supplier/:id", supplierController.GetByID)
		protected.PUT("/supplier/:id", supplierController.Update)
		protected.DELETE("/supplier/:id", supplierController.Delete)

		//SupplierList
		protected.POST("/supplierList", supplierListController.Create)
		protected.GET("/supplierList", supplierListController.GetAll)
		protected.GET("/supplierList/:id", supplierListController.GetByID)
		// protected.PUT("/supplierList/:id", supplierListController.Update)
		protected.DELETE("/supplierList/:id", supplierListController.Delete)

		//Efficiency
		protected.POST("/efficiencyreq", efficiencyreqController.Create)
		protected.GET("/efficiencyreq", efficiencyreqController.GetAll)
		protected.GET("/efficiencyreq/:id", efficiencyreqController.GetByID)
		protected.PUT("/efficiencyreq/:id", efficiencyreqController.Update)
		protected.DELETE("/efficiencyreq/:id", efficiencyreqController.Delete)

		//Group Item
		protected.POST("/group_item", groupController.Create)
		protected.GET("/group_item", groupController.GetAll)
		protected.GET("/group_item/:id", groupController.GetByID)
		protected.PUT("/group_item/:id", groupController.Update)
		protected.DELETE("/group_item/:id", groupController.Delete)

		//Activity
		protected.POST("/activities", activityPController.Create)
		// New activity routes
		protected.GET("/activities", activityController.GetAllActivities)
		protected.GET("/activities/stats", activityController.GetActivityStats)
		protected.GET("/products/:id/activities", activityController.GetActivitiesForProduct)
		protected.GET("/users/:id/activities", activityController.GetActivitiesForUser)
		protected.GET("/activities/:id/:type", controllers.GetActivityByEntityId)

		//PERFORMANCE
		protected.POST("/performances", performanceController.Create)
		protected.GET("/performances", performanceController.GetAll)
		protected.GET("/performances/:id", performanceController.GetByID)
		protected.PUT("/performances/:id", performanceController.Update)
		protected.DELETE("/performances/:id", performanceController.Delete)

		// 📁 File Uploads
		// 📁 File Uploads
		// protected.POST("/upload", fileuploader.UploadFile) // Existing upload route (can be for local or hybrid)
		protected.POST("/upload/firebase", fileuploader.UploadFileToFirebase)
		protected.GET("/upload", fileuploader.GetUploadsByUser)
		protected.GET("/upload/:filename", func(c *gin.Context) {
			filePath := filepath.Join("uploadedfiles", c.Param("filename"))
			fmt.Println("Fetching file:", filePath)

			if _, err := os.Stat(filePath); os.IsNotExist(err) {
				c.JSON(http.StatusNotFound, gin.H{"error": "File not found"})
				return
			}

			c.File(filePath)
		})

		sap := protected.Group("/sap")
		{
			// BOM routes
			bom := sap.Group("/bom")
			{
				bom.POST("/upload", sapController.UploadBomExcel)
				bom.GET("", sapController.GetBomList)
				bom.GET("/:id", sapController.GetBomById)
				bom.DELETE("/:id", sapController.DeleteBom)
				bom.DELETE("/clear", sapController.ClearAllBom)
			}

			// Material Master routes
			materials := sap.Group("/materials")
			{
				materials.POST("/upload", sapController.UploadMaterialMasterExcel)
				materials.POST("", sapBaseController.Create)
				materials.GET("", sapController.GetMaterialList)
				materials.GET("/:id", sapController.GetMaterialById)
				materials.GET("/by-code/:material", sapController.GetMaterialByCode)
				materials.DELETE("/:id", sapController.DeleteMaterial)
				materials.DELETE("/clear", sapController.ClearAllMaterials)
			}
		}

		//Quote Scans (public QR "Email Me" sends)
		protected.GET("/quote-scans", controllers.GetAllQuoteScans(db))

		//Material Request
		protected.POST("/material_request", materialReqController.Create)
		protected.GET("/material_request", materialReqController.GetAll)
		protected.GET("/material_request/:id", materialReqController.GetByID)
		protected.PUT("/material_request/:id", materialReqController.Update)
		protected.DELETE("/material_request/:id", materialReqController.Delete)

	}
}
