package controllers

// import (
//     "crud-api/config"
//     models "crud-api/model"
//     "fmt"
//     "net/http"

//     "github.com/gin-gonic/gin"
// )

// // GetUpdatedItemRowData calculates and returns updated row data with PI information
// // GET /products/itemrowdata
// func GetUpdatedItemRowData(c *gin.Context) {
//     var req models.PISubmissionRequest

//     if err := c.ShouldBindJSON(&req); err != nil {
//         c.JSON(http.StatusBadRequest, gin.H{
//             "error":   "Invalid request payload",
//             "details": err.Error(),
//         })
//         return
//     }

//     fmt.Printf("========== GET UPDATED ITEM ROW DATA ==========\n")
//     fmt.Printf("📋 Items Count: %d\n", len(req.ItemsData))
//     fmt.Printf("💰 PI Qty: %.2f, Price: %.2f\n", req.PIData.PIQty, req.PIData.Price)

//     if len(req.ItemsData) == 0 {
//         c.JSON(http.StatusBadRequest, gin.H{"error": "No items provided"})
//         return
//     }

//     var results []gin.H
//     var errors []string

//     // Process each item
//     for _, itemData := range req.ItemsData {
//         fmt.Printf("\n🔍 Processing Product ID: %d, Category: %s, Item: %s\n",
//             itemData.ProductID, itemData.Category, itemData.ItemName)

//         // Extract pure item name
//         pureItemName := extractItemName(itemData.ItemName)
//         fmt.Printf("   📝 Extracted Item Name: '%s'\n", pureItemName)

//         // Get the product with all related items
//         var product models.Product
//         err := config.DB.
//             Preload("Fabrics").
//             Preload("Fabrics.SupplierDataModel").
//             Preload("Fabrics.PIData").
//             Preload("Trims").
//             Preload("Trims.SupplierDataModel").
//             Preload("Trims.PIData").
//             Preload("Packing").
//             Preload("Packing.SupplierDataModel").
//             Preload("Packing.PIData").
//             Preload("Mis").
//             Preload("Mis.SupplierDataModel").
//             Preload("Mis.PIData").
//             Preload("Other").
//             Preload("Other.SupplierDataModel").
//             Preload("Other.PIData").
//             First(&product, itemData.ProductID).Error

//         if err != nil {
//             errorMsg := fmt.Sprintf("Product ID %d not found", itemData.ProductID)
//             errors = append(errors, errorMsg)
//             fmt.Printf("❌ %s\n", errorMsg)
//             continue
//         }

//         // Normalize category
//         category := normalizeCategoryName(itemData.Category)

//         var rowData []string
//         var found bool

//         // Find and calculate row data based on category
//         switch category {
//         case "fabric":
//             rowData, found = calculateFabricRowData(product, pureItemName, req.PIData)
//         case "trim":
//             rowData, found = calculateTrimRowData(product, pureItemName, req.PIData)
//         case "packing":
//             rowData, found = calculatePackingRowData(product, pureItemName, req.PIData)
//         case "mis":
//             rowData, found = calculateMisRowData(product, pureItemName, req.PIData)
//         case "other":
//             rowData, found = calculateOtherRowData(product, pureItemName, req.PIData)
//         default:
//             errorMsg := fmt.Sprintf("Product ID %d: Invalid category: %s", itemData.ProductID, itemData.Category)
//             errors = append(errors, errorMsg)
//             continue
//         }

//         if !found {
//             errorMsg := fmt.Sprintf("Product %d: Item '%s' not found in category '%s'",
//                 itemData.ProductID, pureItemName, category)
//             errors = append(errors, errorMsg)
//             fmt.Printf("⚠️ %s\n", errorMsg)
//             continue
//         }

//         results = append(results, gin.H{
//             "product_id": itemData.ProductID,
//             "order_no":   product.OrderNo,
//             "category":   category,
//             "item_name":  pureItemName,
//             "row_data":   rowData,
//         })

//         fmt.Printf("✅ Row data calculated for Product %d\n", itemData.ProductID)
//     }

//     response := gin.H{
//         "results":       results,
//         "total_items":   len(req.ItemsData),
//         "success_count": len(results),
//     }

//     if len(errors) > 0 {
//         response["errors"] = errors
//     }

//     c.JSON(http.StatusOK, response)
// }

// // calculateFabricRowData calculates updated row data for fabric items with PI information
// func calculateFabricRowData(product models.Product, itemName string, piData models.PIData) ([]string, bool) {
//     for _, fabric := range product.Fabrics {
//         if fabric.FabricName == itemName {
//             totalOrderQty := float64(product.Qty)
            
//             // Get approved supplier and price
//             approvedSupplier := piData.SupplierName
//             approvedPrice := piData.ApprovedPrice

//             // Calculate base quantities
//             reviseConsumption := fabric.Yy
//             baseQty := totalOrderQty * reviseConsumption
//             allowedQty := baseQty + (baseQty * (fabric.Wastage / 100))

//             // Calculate earlier PI quantity
//             earlierPiQty := calculateEarlierPIQty(fabric.PIData)
            
//             // Calculate totals with new PI
//             totalPiQty := earlierPiQty + piData.PIQty
//             totalPiPrice := piData.Price
//             totalPiValue := totalPiQty * totalPiPrice

//             // Calculate initial costing values
//             totalQtyInitialCS := totalOrderQty * fabric.Yy
//             costingValue := fabric.Yy * fabric.Price

//             // Calculate excess/short
//             excessShort := totalPiQty - allowedQty

//             fullItemName := fabric.FabricName + " - fabrics"

//             return []string{
//                 product.Style,                          // 0: Style No
//                 product.OrderNo,                        // 1: CS Number
//                 fullItemName,                           // 2: Item Name
//                 "",                                     // 3: Item Description
//                 fabric.Usn,                             // 4: USN
//                 fabric.Um,                              // 5: UM
//                 fmt.Sprintf("%.0f", totalOrderQty),     // 6: Garments Order Qty
//                 fmt.Sprintf("%.4f", fabric.Yy),         // 7: Costing Consumption
//                 fmt.Sprintf("$%.4f", fabric.Price),     // 8: Costing Price
//                 fmt.Sprintf("%.4f%%", fabric.Wastage),  // 9: Wastage
//                 fmt.Sprintf("%.4f", totalQtyInitialCS), // 10: Total Qty as per initial CS
//                 fmt.Sprintf("$%.4f", costingValue),     // 11: Costing Value
//                 fmt.Sprintf("%.4f", approvedPrice),     // 12: Approved Price
//                 approvedSupplier,                       // 13: Approved Supplier
//                 fmt.Sprintf("%.4f", reviseConsumption), // 14: Approved Booking Consumption
//                 fmt.Sprintf("%.4f", earlierPiQty),      // 15: Earlier PI Qty
//                 fmt.Sprintf("%.4f", allowedQty),        // 16: Total Allowed Qty With UM
//                 piData.PIItem,                          // 17: Item Name As per PI
//                 fmt.Sprintf("%.2f", piData.PIQty),        // 18: PI Qty
//                 piData.UM,                              // 19: PI UM
//                 fmt.Sprintf("$%.2f", piData.Price),     // 20: PI Price
//                 fmt.Sprintf("$%.2f", totalPiValue),     // 21: Total PI Value
//                 fmt.Sprintf("%.4f", totalPiQty),        // 22: Total PI Qty As of Now
//                 fmt.Sprintf("%.4f", excessShort),       // 23: Excess / Short
//             }, true
//         }
//     }
//     return nil, false
// }

// // calculateTrimRowData calculates updated row data for trim items with PI information
// func calculateTrimRowData(product models.Product, itemName string, piData models.PIData) ([]string, bool) {
//     for _, trim := range product.Trims {
//         if trim.Item == itemName {
//             totalOrderQty := float64(product.Qty)
            
//             approvedSupplier := piData.SupplierName
//             approvedPrice := piData.ApprovedPrice

//             reviseConsumption := trim.Yy
//             baseQty := totalOrderQty * reviseConsumption
//             allowedQty := baseQty + (baseQty * (trim.Wastage / 100))

//             earlierPiQty := calculateEarlierPIQty(trim.PIData)
//             totalPiQty := earlierPiQty + piData.PIQty
//             totalPiPrice := piData.Price
//             totalPiValue := totalPiQty * totalPiPrice

//             totalQtyInitialCS := totalOrderQty * trim.Yy
//             costingValue := trim.Yy * trim.Price
//             excessShort := totalPiQty - allowedQty

//             fullItemName := trim.Item + " - trims"

//             return []string{
//                 product.Style,
//                 product.OrderNo,
//                 fullItemName,
//                 "",
//                 trim.Usn,
//                 trim.Um,
//                 fmt.Sprintf("%.0f", totalOrderQty),
//                 fmt.Sprintf("%.4f", trim.Yy),
//                 fmt.Sprintf("$%.4f", trim.Price),
//                 fmt.Sprintf("%.4f%%", trim.Wastage),
//                 fmt.Sprintf("%.4f", totalQtyInitialCS),
//                 fmt.Sprintf("$%.4f", costingValue),
//                 fmt.Sprintf("%.4f", approvedPrice),
//                 approvedSupplier,
//                 fmt.Sprintf("%.4f", reviseConsumption),
//                 fmt.Sprintf("%.4f", earlierPiQty),
//                 fmt.Sprintf("%.4f", allowedQty),
//                 piData.PIItem,
//                 fmt.Sprintf("%.2f", totalPiQty),
//                 piData.UM,
//                 fmt.Sprintf("$%.2f", totalPiPrice),
//                 fmt.Sprintf("$%.2f", totalPiValue),
//                 fmt.Sprintf("%.4f", totalPiQty),
//                 fmt.Sprintf("%.4f", excessShort),
//             }, true
//         }
//     }
//     return nil, false
// }

// // calculatePackingRowData calculates updated row data for packing items with PI information
// func calculatePackingRowData(product models.Product, itemName string, piData models.PIData) ([]string, bool) {
//     for _, packing := range product.Packing {
//         if packing.Item == itemName {
//             totalOrderQty := float64(product.Qty)
            
//             approvedSupplier := piData.SupplierName
//             approvedPrice := piData.ApprovedPrice

//             reviseConsumption := packing.Yy
//             baseQty := totalOrderQty * reviseConsumption
//             allowedQty := baseQty + (baseQty * (packing.Wastage / 100))

//             earlierPiQty := calculateEarlierPIQty(packing.PIData)
//             totalPiQty := earlierPiQty + piData.PIQty
//             totalPiPrice := piData.Price
//             totalPiValue := totalPiQty * totalPiPrice

//             totalQtyInitialCS := totalOrderQty * packing.Yy
//             costingValue := packing.Yy * packing.Price
//             excessShort := totalPiQty - allowedQty

//             fullItemName := packing.Item + " - packing"

//             return []string{
//                 product.Style,
//                 product.OrderNo,
//                 fullItemName,
//                 "",
//                 packing.Usn,
//                 packing.Um,
//                 fmt.Sprintf("%.0f", totalOrderQty),
//                 fmt.Sprintf("%.4f", packing.Yy),
//                 fmt.Sprintf("$%.4f", packing.Price),
//                 fmt.Sprintf("%.4f%%", packing.Wastage),
//                 fmt.Sprintf("%.4f", totalQtyInitialCS),
//                 fmt.Sprintf("$%.4f", costingValue),
//                 fmt.Sprintf("%.4f", approvedPrice),
//                 approvedSupplier,
//                 fmt.Sprintf("%.4f", reviseConsumption),
//                 fmt.Sprintf("%.4f", earlierPiQty),
//                 fmt.Sprintf("%.4f", allowedQty),
//                 piData.PIItem,
//                 fmt.Sprintf("%.2f", totalPiQty),
//                 piData.UM,
//                 fmt.Sprintf("$%.2f", totalPiPrice),
//                 fmt.Sprintf("$%.2f", totalPiValue),
//                 fmt.Sprintf("%.4f", totalPiQty),
//                 fmt.Sprintf("%.4f", excessShort),
//             }, true
//         }
//     }
//     return nil, false
// }

// // calculateMisRowData calculates updated row data for MIS items with PI information
// func calculateMisRowData(product models.Product, itemName string, piData models.PIData) ([]string, bool) {
//     for _, mis := range product.Mis {
//         if mis.ItemType == itemName {
//             totalOrderQty := float64(product.Qty)
            
//             approvedSupplier := piData.SupplierName
//             approvedPrice := piData.ApprovedPrice

//             reviseConsumption := mis.Yy
//             baseQty := totalOrderQty * reviseConsumption
//             // MIS typically has 0 wastage
//             allowedQty := baseQty

//             earlierPiQty := calculateEarlierPIQty(mis.PIData)
//             totalPiQty := earlierPiQty + piData.PIQty
//             totalPiPrice := piData.Price
//             totalPiValue := totalPiQty * totalPiPrice

//             totalQtyInitialCS := totalOrderQty * mis.Yy
//             costingValue := mis.Yy * mis.Price
//             excessShort := totalPiQty - allowedQty

//             fullItemName := mis.ItemType + " - mis"

//             return []string{
//                 product.Style,
//                 product.OrderNo,
//                 fullItemName,
//                 "",
//                 mis.Usn,
//                 mis.Um,
//                 fmt.Sprintf("%.0f", totalOrderQty),
//                 fmt.Sprintf("%.4f", mis.Yy),
//                 fmt.Sprintf("$%.4f", mis.Price),
//                 "0.0000%", // MIS typically has no wastage
//                 fmt.Sprintf("%.4f", totalQtyInitialCS),
//                 fmt.Sprintf("$%.4f", costingValue),
//                 fmt.Sprintf("%.4f", approvedPrice),
//                 approvedSupplier,
//                 fmt.Sprintf("%.4f", reviseConsumption),
//                 fmt.Sprintf("%.4f", earlierPiQty),
//                 fmt.Sprintf("%.4f", allowedQty),
//                 piData.PIItem,
//                 fmt.Sprintf("%.2f", totalPiQty),
//                 piData.UM,
//                 fmt.Sprintf("$%.2f", totalPiPrice),
//                 fmt.Sprintf("$%.2f", totalPiValue),
//                 fmt.Sprintf("%.4f", totalPiQty),
//                 fmt.Sprintf("%.4f", excessShort),
//             }, true
//         }
//     }
//     return nil, false
// }

// // calculateOtherRowData calculates updated row data for Other items with PI information
// func calculateOtherRowData(product models.Product, itemName string, piData models.PIData) ([]string, bool) {
//     for _, other := range product.Other {
//         if other.ItemType == itemName {
//             totalOrderQty := float64(product.Qty)
            
//             approvedSupplier := piData.SupplierName
//             approvedPrice := piData.ApprovedPrice

//             reviseConsumption := other.Yy
//             baseQty := totalOrderQty * reviseConsumption
//             // Other typically has 0 wastage
//             allowedQty := baseQty

//             earlierPiQty := calculateEarlierPIQty(other.PIData)
//             totalPiQty := earlierPiQty + piData.PIQty
//             totalPiPrice := piData.Price
//             totalPiValue := totalPiQty * totalPiPrice

//             totalQtyInitialCS := totalOrderQty * other.Yy
//             costingValue := other.Yy * other.Price
//             excessShort := totalPiQty - allowedQty

//             fullItemName := other.ItemType + " - other"

//             return []string{
//                 product.Style,
//                 product.OrderNo,
//                 fullItemName,
//                 "",
//                 other.Usn,
//                 other.Um,
//                 fmt.Sprintf("%.0f", totalOrderQty),
//                 fmt.Sprintf("%.4f", other.Yy),
//                 fmt.Sprintf("$%.4f", other.Price),
//                 "0.0000%", // Other typically has no wastage
//                 fmt.Sprintf("%.4f", totalQtyInitialCS),
//                 fmt.Sprintf("$%.4f", costingValue),
//                 fmt.Sprintf("%.4f", approvedPrice),
//                 approvedSupplier,
//                 fmt.Sprintf("%.4f", reviseConsumption),
//                 fmt.Sprintf("%.4f", earlierPiQty),
//                 fmt.Sprintf("%.4f", allowedQty),
//                 piData.PIItem,
//                 fmt.Sprintf("%.2f", totalPiQty),
//                 piData.UM,
//                 fmt.Sprintf("$%.2f", totalPiPrice),
//                 fmt.Sprintf("$%.2f", totalPiValue),
//                 fmt.Sprintf("%.4f", totalPiQty),
//                 fmt.Sprintf("%.4f", excessShort),
//             }, true
//         }
//     }
//     return nil, false
// }

// // calculateEarlierPIQty calculates the total quantity from existing PI records
// func calculateEarlierPIQty(piDataList []models.PIData) float64 {
//     var total float64
//     for _, pi := range piDataList {
//         total += pi.PIQty
//     }
//     return total
// }