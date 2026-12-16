// // // file: migration/migrate_items_from_json.go
package migration

// import (
// 	"encoding/json"
// 	"fmt"
// 	"math/rand"
// 	"time"

// 	models "crud-api/model"

// 	"gorm.io/gorm"
// )

// func MigrateItemsFromJSON(db *gorm.DB) error {
// 	var products []models.Product

// 	// Select only id and JSON columns to reduce memory & mapping issues
// 	if err := db.Find(&products).Error; err != nil {
// 		return fmt.Errorf("failed to query products: %w", err)
// 	}

// 	fmt.Println("[INFO] Total products found:", len(products))

// 	for _, p := range products {
// 		fmt.Println("[MIGRATING PRODUCT]", p.ID)

// 		// run each product migration in its own transaction
// 		if err := db.Transaction(func(tx *gorm.DB) error {

// 			// === FABRICS === (Must complete first)
// 			fmt.Println("  [PHASE 1: Fabrics]")
// 			if len(p.FabricsJSON) > 0 {
// 				// Try to parse as array first
// 				var fabricArray []interface{}
// 				if err := json.Unmarshal(p.FabricsJSON, &fabricArray); err != nil {
// 					fmt.Println("  ! Error unmarshalling fabrics JSON array:", err)
// 				} else if len(fabricArray) == 0 {
// 					fmt.Println("  - Fabrics array is empty (length: 0)")
// 				} else {
// 					fmt.Println("  - Fabrics to process:", len(fabricArray))

// 					for i, fabricItem := range fabricArray {
// 						// Convert each item back to JSON
// 						fabricJSON, err := json.Marshal(fabricItem)
// 						if err != nil {
// 							fmt.Printf("    ! Error marshalling fabric %d: %v\n", i, err)
// 							continue
// 						}

// 						// Parse into map first to handle type mismatches
// 						var fabricMap map[string]interface{}
// 						if err := json.Unmarshal(fabricJSON, &fabricMap); err != nil {
// 							fmt.Printf("    ! Error parsing fabric %d into map: %v\n", i, err)
// 							continue
// 						}

// 						// Ensure default values for missing fields
// 						if _, ok := fabricMap["orderNo"]; !ok {
// 							fabricMap["orderNo"] = [][]string{}
// 						}
// 						if _, ok := fabricMap["unorderNo"]; !ok {
// 							fabricMap["unorderNo"] = [][]string{}
// 						}
// 						if _, ok := fabricMap["piList"]; !ok {
// 							fabricMap["piList"] = []interface{}{}
// 						}
// 						if _, ok := fabricMap["supplierDataModel"]; !ok {
// 							fabricMap["supplierDataModel"] = []interface{}{}
// 						}
// 						if _, ok := fabricMap["ieInformationModel"]; !ok {
// 							fabricMap["ieInformationModel"] = []interface{}{}
// 						}
// 						if _, ok := fabricMap["cadInformationModel"]; !ok {
// 							fabricMap["cadInformationModel"] = []interface{}{}
// 						}

// 						// Fix approvedPrice type mismatch and handle pointer field
// 						if approvedPrice, ok := fabricMap["approvedPrice"]; ok {
// 							converted := convertToFloat64(approvedPrice)
// 							// The struct field is ApprovedPrices (with 's'), not approvedPrice
// 							fabricMap["approvedPrice"] = converted
// 						} else {
// 							// Set default if missing
// 							fabricMap["approvedPrice"] = 0.0
// 						}

// 						// Fix other potential numeric fields that might be arrays or strings
// 						numericFields := []string{"price", "cost", "yy", "wastage", "totalReq", "total",
// 							"totalPiQty", "totalPiPrice", "totalPiValue", "totalProjectedAmount", "sumTotalReq", "perPcsValue"}
// 						for _, field := range numericFields {
// 							if val, ok := fabricMap[field]; ok {
// 								fabricMap[field] = convertToFloat64(val)
// 							}
// 						}

// 						// Clean up any null or invalid nested structures
// 						for key, val := range fabricMap {
// 							if val == nil {
// 								// Set appropriate defaults based on field type
// 								if key == "orderNo" || key == "unorderNo" {
// 									fabricMap[key] = [][]string{}
// 								} else if key == "piList" || key == "supplierDataModel" ||
// 									key == "ieInformationModel" || key == "cadInformationModel" {
// 									fabricMap[key] = []interface{}{}
// 								}
// 							}
// 						}

// 						// Re-marshal with fixed types
// 						fixedJSON, err := json.Marshal(fabricMap)
// 						if err != nil {
// 							fmt.Printf("    ! Error re-marshalling fabric %d: %v\n", i, err)
// 							continue
// 						}

// 						// Now unmarshal into the struct
// 						var f models.Fabric
// 						if err := json.Unmarshal(fixedJSON, &f); err != nil {
// 							fmt.Printf("    ! Error unmarshalling fabric %d into struct: %v\n", i, err)
// 							fmt.Printf("    ! Fabric JSON: %s\n", string(fixedJSON[:min(200, len(fixedJSON))]))

// 							// Try to salvage by creating with minimal required fields
// 							f = models.Fabric{
// 								FabricName:   getString(fabricMap, "fabricName"),
// 								Usn:          getString(fabricMap, "usn"),
// 								Source:       getString(fabricMap, "source"),
// 								Count:        getString(fabricMap, "count"),
// 								Construction: getString(fabricMap, "construction"),
// 								Um:           getString(fabricMap, "um"),
// 								Price:        convertToFloat64(fabricMap["price"]),
// 								Yy:           convertToFloat64(fabricMap["yy"]),
// 								Total:        convertToFloat64(fabricMap["total"]),
// 								TotalReq:     convertToFloat64(fabricMap["totalReq"]),
// 								Cost:         convertToFloat64(fabricMap["cost"]),
// 								Wastage:      convertToFloat64(fabricMap["wastage"]),
// 								Status:       getString(fabricMap, "status"),
// 							}

// 							// Set approvedPrice as pointer
// 							if approvedPrice, ok := fabricMap["approvedPrice"]; ok {
// 								val := convertToFloat64(approvedPrice)
// 								f.ApprovedPrices = &val
// 							}

// 							fmt.Printf("    - Created fabric with minimal fields\n")
// 						} else {
// 							// Ensure ApprovedPrices pointer is set correctly
// 							if approvedPrice, ok := fabricMap["approvedPrice"]; ok {
// 								val := convertToFloat64(approvedPrice)
// 								f.ApprovedPrices = &val
// 							}
// 						}

// 						f.ProductID = p.ID

// 						// ensure USN exists & unique
// 						if f.Usn == "" {
// 							f.Usn = generateNewUniqueUSN(tx, "fabrics", p.ID, "F")
// 							fmt.Printf("    - Generated new USN: %s\n", f.Usn)
// 						} else {
// 							f.Usn = prefixUSNIfNeeded(f.Usn, "F", p.ID)
// 						}

// 						// find existing by usn
// 						var existing models.Fabric
// 						err = tx.Where("usn = ?", f.Usn).First(&existing).Error
// 						if err == nil {
// 							fmt.Println("    - Fabric already exists:", f.Usn)
// 							continue
// 						}

// 						if err != nil && err != gorm.ErrRecordNotFound {
// 							fmt.Println("    ! Error checking fabric existence:", err)
// 							continue
// 						}

// 						// create new fabric
// 						if err := tx.Create(&f).Error; err != nil {
// 							fmt.Printf("    ! Error creating fabric (USN: %s): %v\n", f.Usn, err)
// 							continue
// 						}

// 						fmt.Printf("    ✓ Created fabric: %s (id: %d, name: %s)\n", f.Usn, f.ID, f.FabricName)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - FabricsJSON is empty or null")
// 			}
// 			fmt.Println("  [PHASE 1: Fabrics COMPLETE]")

// 			// === TRIMS === (After Fabrics)
// 			fmt.Println("  [PHASE 2: Trims]")
// 			if len(p.TrimsJSON) > 0 {
// 				var trimArray []interface{}
// 				if err := json.Unmarshal(p.TrimsJSON, &trimArray); err != nil {
// 					fmt.Println("  ! Error unmarshalling trims JSON array:", err)
// 				} else if len(trimArray) == 0 {
// 					fmt.Println("  - Trims array is empty")
// 				} else {
// 					fmt.Println("  - Trims to process:", len(trimArray))

// 					for i, trimItem := range trimArray {
// 						trimJSON, _ := json.Marshal(trimItem)

// 						var trimMap map[string]interface{}
// 						if err := json.Unmarshal(trimJSON, &trimMap); err != nil {
// 							fmt.Printf("    ! Error parsing trim %d: %v\n", i, err)
// 							continue
// 						}

// 						// Ensure default values for missing nested fields
// 						if _, ok := trimMap["orderNo"]; !ok {
// 							trimMap["orderNo"] = [][]string{}
// 						}
// 						if _, ok := trimMap["unorderNo"]; !ok {
// 							trimMap["unorderNo"] = [][]string{}
// 						}
// 						if _, ok := trimMap["piList"]; !ok {
// 							trimMap["piList"] = []interface{}{}
// 						}
// 						if _, ok := trimMap["supplierDataModel"]; !ok {
// 							trimMap["supplierDataModel"] = []interface{}{}
// 						}

// 						// Fix numeric fields
// 						if approvedPrice, ok := trimMap["approvedPrice"]; ok {
// 							converted := convertToFloat64(approvedPrice)
// 							trimMap["approvedPrice"] = converted
// 						} else {
// 							trimMap["approvedPrice"] = 0.0
// 						}

// 						numericFields := []string{"price", "cost", "qty", "wastage", "totalReq", "total", "perPcsValue"}
// 						for _, field := range numericFields {
// 							if val, ok := trimMap[field]; ok {
// 								trimMap[field] = convertToFloat64(val)
// 							}
// 						}

// 						// Clean up nulls
// 						for key, val := range trimMap {
// 							if val == nil {
// 								if key == "orderNo" || key == "unorderNo" {
// 									trimMap[key] = [][]string{}
// 								} else if key == "piList" || key == "supplierDataModel" {
// 									trimMap[key] = []interface{}{}
// 								}
// 							}
// 						}

// 						fixedJSON, _ := json.Marshal(trimMap)
// 						var t models.Trim
// 						if err := json.Unmarshal(fixedJSON, &t); err != nil {
// 							fmt.Printf("    ! Error unmarshalling trim %d: %v\n", i, err)
// 							fmt.Printf("    ! Trim JSON: %s\n", string(fixedJSON[:min(200, len(fixedJSON))]))
// 							continue
// 						}

// 						// Set approvedPrice pointer if needed
// 						if approvedPrice, ok := trimMap["approvedPrice"]; ok {
// 							val := convertToFloat64(approvedPrice)
// 							t.ApprovedPrice = &val
// 						}

// 						t.ProductID = p.ID

// 						if t.Usn == "" {
// 							t.Usn = generateNewUniqueUSN(tx, "trims", p.ID, "T")
// 						} else {
// 							t.Usn = prefixUSNIfNeeded(t.Usn, "T", p.ID)
// 						}

// 						var existing models.Trim
// 						if err := tx.Where("usn = ?", t.Usn).First(&existing).Error; err == nil {
// 							fmt.Println("    - Trim exists:", t.Usn)
// 							continue
// 						}

// 						if err := tx.Create(&t).Error; err != nil {
// 							fmt.Println("    ! Error creating trim:", err)
// 							continue
// 						}

// 						fmt.Printf("    ✓ Created trim: %s\n", t.Usn)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - TrimsJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 2: Trims COMPLETE]")

// 			// === PACKING === (After Trims)
// 			fmt.Println("  [PHASE 3: Packing]")
// 			if len(p.PackingJSON) > 0 {
// 				var packingArray []interface{}
// 				if err := json.Unmarshal(p.PackingJSON, &packingArray); err != nil {
// 					fmt.Println("  ! Error unmarshalling packing JSON:", err)
// 				} else if len(packingArray) == 0 {
// 					fmt.Println("  - Packing array is empty")
// 				} else {
// 					fmt.Println("  - Packing to process:", len(packingArray))

// 					for i, packingItem := range packingArray {
// 						packingJSON, _ := json.Marshal(packingItem)

// 						var packingMap map[string]interface{}
// 						if err := json.Unmarshal(packingJSON, &packingMap); err != nil {
// 							fmt.Printf("    ! Error parsing packing %d: %v\n", i, err)
// 							continue
// 						}

// 						// Ensure defaults for nested fields
// 						if _, ok := packingMap["orderNo"]; !ok {
// 							packingMap["orderNo"] = [][]string{}
// 						}
// 						if _, ok := packingMap["unorderNo"]; !ok {
// 							packingMap["unorderNo"] = [][]string{}
// 						}
// 						if _, ok := packingMap["piList"]; !ok {
// 							packingMap["piList"] = []interface{}{}
// 						}
// 						if _, ok := packingMap["supplierDataModel"]; !ok {
// 							packingMap["supplierDataModel"] = []interface{}{}
// 						}

// 						if approvedPrice, ok := packingMap["approvedPrice"]; ok {
// 							converted := convertToFloat64(approvedPrice)
// 							packingMap["approvedPrice"] = converted
// 						} else {
// 							packingMap["approvedPrice"] = 0.0
// 						}

// 						numericFields := []string{"price", "cost", "qty", "wastage", "totalReq", "total", "perPcsValue"}
// 						for _, field := range numericFields {
// 							if val, ok := packingMap[field]; ok {
// 								packingMap[field] = convertToFloat64(val)
// 							}
// 						}

// 						// Clean nulls
// 						for key, val := range packingMap {
// 							if val == nil {
// 								if key == "orderNo" || key == "unorderNo" {
// 									packingMap[key] = [][]string{}
// 								} else if key == "piList" || key == "supplierDataModel" {
// 									packingMap[key] = []interface{}{}
// 								}
// 							}
// 						}

// 						fixedJSON, _ := json.Marshal(packingMap)
// 						var pp models.Packing
// 						if err := json.Unmarshal(fixedJSON, &pp); err != nil {
// 							fmt.Printf("    ! Error unmarshalling packing %d: %v\n", i, err)
// 							fmt.Printf("    ! Packing JSON: %s\n", string(fixedJSON[:min(200, len(fixedJSON))]))
// 							continue
// 						}

// 						if approvedPrice, ok := packingMap["approvedPrice"]; ok {
// 							val := convertToFloat64(approvedPrice)
// 							pp.ApprovedPrice = &val
// 						}

// 						pp.ProductID = p.ID

// 						if pp.Usn == "" {
// 							pp.Usn = generateNewUniqueUSN(tx, "packings", p.ID, "P")
// 						} else {
// 							pp.Usn = prefixUSNIfNeeded(pp.Usn, "P", p.ID)
// 						}

// 						var existing models.Packing
// 						if err := tx.Where("usn = ?", pp.Usn).First(&existing).Error; err == nil {
// 							fmt.Println("    - Packing exists:", pp.Usn)
// 							continue
// 						}

// 						if err := tx.Create(&pp).Error; err != nil {
// 							fmt.Println("    ! Error creating packing:", err)
// 							continue
// 						}

// 						fmt.Printf("    ✓ Created packing: %s\n", pp.Usn)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - PackingJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 3: Packing COMPLETE]")

// 			// === MIS === (After Packing)
// 			fmt.Println("  [PHASE 4: MIS]")
// 			if len(p.MisJSON) > 0 {
// 				var misArray []interface{}
// 				if err := json.Unmarshal(p.MisJSON, &misArray); err != nil {
// 					fmt.Println("  ! Error unmarshalling mis JSON:", err)
// 				} else if len(misArray) == 0 {
// 					fmt.Println("  - MIS array is empty")
// 				} else {
// 					fmt.Println("  - MIS to process:", len(misArray))

// 					for i, misItem := range misArray {
// 						misJSON, _ := json.Marshal(misItem)

// 						var misMap map[string]interface{}
// 						if err := json.Unmarshal(misJSON, &misMap); err != nil {
// 							fmt.Printf("    ! Error parsing mis %d: %v\n", i, err)
// 							continue
// 						}

// 						// Ensure defaults
// 						if _, ok := misMap["orderNo"]; !ok {
// 							misMap["orderNo"] = [][]string{}
// 						}
// 						if _, ok := misMap["unorderNo"]; !ok {
// 							misMap["unorderNo"] = [][]string{}
// 						}
// 						if _, ok := misMap["piList"]; !ok {
// 							misMap["piList"] = []interface{}{}
// 						}
// 						if _, ok := misMap["supplierDataModel"]; !ok {
// 							misMap["supplierDataModel"] = []interface{}{}
// 						}

// 						if approvedPrice, ok := misMap["approvedPrice"]; ok {
// 							converted := convertToFloat64(approvedPrice)
// 							misMap["approvedPrice"] = converted
// 						} else {
// 							misMap["approvedPrice"] = 0.0
// 						}

// 						numericFields := []string{"price", "cost", "qty", "wastage", "totalReq", "total", "perPcsValue"}
// 						for _, field := range numericFields {
// 							if val, ok := misMap[field]; ok {
// 								misMap[field] = convertToFloat64(val)
// 							}
// 						}

// 						for key, val := range misMap {
// 							if val == nil {
// 								if key == "orderNo" || key == "unorderNo" {
// 									misMap[key] = [][]string{}
// 								} else if key == "piList" || key == "supplierDataModel" {
// 									misMap[key] = []interface{}{}
// 								}
// 							}
// 						}

// 						fixedJSON, _ := json.Marshal(misMap)
// 						var m models.Mis
// 						if err := json.Unmarshal(fixedJSON, &m); err != nil {
// 							fmt.Printf("    ! Error unmarshalling mis %d: %v\n", i, err)
// 							fmt.Printf("    ! MIS JSON: %s\n", string(fixedJSON[:min(200, len(fixedJSON))]))
// 							continue
// 						}

// 						if approvedPrice, ok := misMap["approvedPrice"]; ok {
// 							val := convertToFloat64(approvedPrice)
// 							m.ApprovedPrice = &val
// 						}

// 						m.ProductID = p.ID

// 						if m.Usn == "" {
// 							m.Usn = generateNewUniqueUSN(tx, "mis", p.ID, "S")
// 						} else {
// 							m.Usn = prefixUSNIfNeeded(m.Usn, "S", p.ID)
// 						}

// 						var existing models.Mis
// 						if err := tx.Where("usn = ?", m.Usn).First(&existing).Error; err == nil {
// 							fmt.Println("    - MIS exists:", m.Usn)
// 							continue
// 						}

// 						if err := tx.Create(&m).Error; err != nil {
// 							fmt.Println("    ! Error creating mis:", err)
// 							continue
// 						}

// 						fmt.Printf("    ✓ Created mis: %s\n", m.Usn)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - MisJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 4: MIS COMPLETE]")

// 			// === OTHER === (After MIS)
// 			fmt.Println("  [PHASE 5: Other]")
// 			if len(p.OtherJSON) > 0 {
// 				var otherArray []interface{}
// 				if err := json.Unmarshal(p.OtherJSON, &otherArray); err != nil {
// 					fmt.Println("  ! Error unmarshalling other JSON:", err)
// 				} else if len(otherArray) == 0 {
// 					fmt.Println("  - Other array is empty")
// 				} else {
// 					fmt.Println("  - Other to process:", len(otherArray))

// 					for i, otherItem := range otherArray {
// 						otherJSON, _ := json.Marshal(otherItem)

// 						var otherMap map[string]interface{}
// 						if err := json.Unmarshal(otherJSON, &otherMap); err != nil {
// 							fmt.Printf("    ! Error parsing other %d: %v\n", i, err)
// 							continue
// 						}

// 						// Ensure defaults
// 						if _, ok := otherMap["orderNo"]; !ok {
// 							otherMap["orderNo"] = [][]string{}
// 						}
// 						if _, ok := otherMap["unorderNo"]; !ok {
// 							otherMap["unorderNo"] = [][]string{}
// 						}
// 						if _, ok := otherMap["piList"]; !ok {
// 							otherMap["piList"] = []interface{}{}
// 						}
// 						if _, ok := otherMap["supplierDataModel"]; !ok {
// 							otherMap["supplierDataModel"] = []interface{}{}
// 						}

// 						if approvedPrice, ok := otherMap["approvedPrice"]; ok {
// 							converted := convertToFloat64(approvedPrice)
// 							otherMap["approvedPrice"] = converted
// 						} else {
// 							otherMap["approvedPrice"] = 0.0
// 						}

// 						numericFields := []string{"price", "cost", "qty", "wastage", "totalReq", "total", "perPcsValue"}
// 						for _, field := range numericFields {
// 							if val, ok := otherMap[field]; ok {
// 								otherMap[field] = convertToFloat64(val)
// 							}
// 						}

// 						for key, val := range otherMap {
// 							if val == nil {
// 								if key == "orderNo" || key == "unorderNo" {
// 									otherMap[key] = [][]string{}
// 								} else if key == "piList" || key == "supplierDataModel" {
// 									otherMap[key] = []interface{}{}
// 								}
// 							}
// 						}

// 						fixedJSON, _ := json.Marshal(otherMap)
// 						var o models.Other
// 						if err := json.Unmarshal(fixedJSON, &o); err != nil {
// 							fmt.Printf("    ! Error unmarshalling other %d: %v\n", i, err)
// 							fmt.Printf("    ! Other JSON: %s\n", string(fixedJSON[:min(200, len(fixedJSON))]))
// 							continue
// 						}

// 						if approvedPrice, ok := otherMap["approvedPrice"]; ok {
// 							val := convertToFloat64(approvedPrice)
// 							o.ApprovedPrice = &val
// 						}

// 						o.ProductID = p.ID

// 						if o.Usn == "" {
// 							o.Usn = generateNewUniqueUSN(tx, "others", p.ID, "O")
// 						} else {
// 							o.Usn = prefixUSNIfNeeded(o.Usn, "O", p.ID)
// 						}

// 						var existing models.Other
// 						if err := tx.Where("usn = ?", o.Usn).First(&existing).Error; err == nil {
// 							fmt.Println("    - Other exists:", o.Usn)
// 							continue
// 						}

// 						if err := tx.Create(&o).Error; err != nil {
// 							fmt.Println("    ! Error creating other:", err)
// 							continue
// 						}

// 						fmt.Printf("    ✓ Created other: %s\n", o.Usn)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - OtherJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 5: Other COMPLETE]")

// 			// === ItemSets === (After Other)
// 			fmt.Println("  [PHASE 6: ItemSets]")
// 			if len(p.ItemSetsJSON) > 0 {
// 				var itemSets []models.ItemSets
// 				if err := json.Unmarshal(p.ItemSetsJSON, &itemSets); err != nil {
// 					fmt.Println("  ! Error unmarshalling itemSets JSON:", err)
// 				} else {
// 					fmt.Println("  - ItemSets to create:", len(itemSets))
// 					for i := range itemSets {
// 						o := &itemSets[i]
// 						o.ProductID = p.ID

// 						var existing models.ItemSets
// 						if err := tx.Where("product_id = ? AND item_name = ?", o.ProductID, o.ItemName).
// 							First(&existing).Error; err == nil {
// 							fmt.Println("    - ItemSet exists:", o.ItemName)
// 							continue
// 						}

// 						if err := tx.Create(o).Error; err != nil {
// 							fmt.Println("    ! Error creating ItemSet:", err)
// 							continue
// 						}

// 						fmt.Println("    ✓ Created ItemSet:", o.ItemName)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - ItemSetsJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 6: ItemSets COMPLETE]")

// 			// === OrderBreakdown === (After ItemSets)
// 			fmt.Println("  [PHASE 7: OrderBreakdown]")
// 			if len(p.OrderBreakJSON) > 0 {
// 				var orderBreak []models.OrderBreak
// 				if err := json.Unmarshal(p.OrderBreakJSON, &orderBreak); err != nil {
// 					fmt.Println("  ! Error unmarshalling orderBreak JSON:", err)
// 				} else {
// 					fmt.Println("  - OrderBreak to create:", len(orderBreak))
// 					for i := range orderBreak {
// 						o := &orderBreak[i]
// 						o.ProductID = p.ID

// 						var existing models.OrderBreak
// 						if err := tx.Where(
// 							"product_id = ? AND po = ? AND color = ? AND size = ? AND qty = ? ",
// 							o.ProductID, o.Po, o.Color, o.Size, o.Qty,
// 						).First(&existing).Error; err == nil {
// 							fmt.Println("    - OrderBreak exists:", o.Po, o.Color, o.Size)
// 							continue
// 						}

// 						if err := tx.Create(o).Error; err != nil {
// 							fmt.Println("    ! Error creating OrderBreak:", err)
// 							continue
// 						}

// 						fmt.Println("    ✓ Created OrderBreak:", o.Po, o.Color, o.Size)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - OrderBreakJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 7: OrderBreakdown COMPLETE]")

// 			// === Feasibility === (After OrderBreakdown)
// 			fmt.Println("  [PHASE 8: Feasibility]")
// 			if len(p.FeasibilityJSON) > 0 {
// 				var feasibility []models.FeasibilityModel
// 				if err := json.Unmarshal(p.FeasibilityJSON, &feasibility); err != nil {
// 					fmt.Println("  ! Error unmarshalling Feasibility JSON:", err)
// 				} else {
// 					fmt.Println("  - Feasibility to create:", len(feasibility))
// 					for i := range feasibility {
// 						o := &feasibility[i]
// 						o.ProductID = p.ID

// 						var existing models.FeasibilityModel
// 						if err := tx.Where("product_id = ?", o.ProductID).
// 							First(&existing).Error; err == nil {
// 							fmt.Println("    - Feasibility exists for product:", p.ID)
// 							continue
// 						}

// 						if err := tx.Create(o).Error; err != nil {
// 							fmt.Println("    ! Error creating Feasibility:", err)
// 							continue
// 						}

// 						fmt.Println("    ✓ Created Feasibility for product:", p.ID)
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - FeasibilityJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 8: Feasibility COMPLETE]")

// 			// === FeasibilitySub === (After Feasibility)
// 			fmt.Println("  [PHASE 9: FeasibilitySub]")
// 			if len(p.FeasibilitySubJSON) > 0 {
// 				var feasibilitySubs []models.FeasibilitySubModel
// 				if err := json.Unmarshal(p.FeasibilitySubJSON, &feasibilitySubs); err != nil {
// 					fmt.Println("  ! Error unmarshalling FeasibilitySub JSON:", err)
// 				} else {
// 					fmt.Println("  - FeasibilitySub to create:", len(feasibilitySubs))
// 					for i := range feasibilitySubs {
// 						o := &feasibilitySubs[i]
// 						o.ProductID = p.ID

// 						var existing models.FeasibilitySubModel
// 						if err := tx.Where(
// 							"product_id = ? AND days = ?",
// 							o.ProductID, o.Days,
// 						).First(&existing).Error; err == nil {
// 							fmt.Println("    - FeasibilitySub exists (day:", o.Days, ")")
// 							continue
// 						}

// 						if err := tx.Create(o).Error; err != nil {
// 							fmt.Println("    ! Error creating FeasibilitySub:", err)
// 							continue
// 						}

// 						fmt.Println("    ✓ Created FeasibilitySub (day:", o.Days, ")")
// 					}
// 				}
// 			} else {
// 				fmt.Println("  - FeasibilitySubJSON is empty")
// 			}
// 			fmt.Println("  [PHASE 9: FeasibilitySub COMPLETE]")

// 			return nil
// 		}); err != nil {
// 			fmt.Println("  ! Transaction failed for product", p.ID, ":", err)
// 		}
// 	}

// 	fmt.Println("Migration finished.")
// 	return nil
// }

// // convertToFloat64 handles numeric type mismatches
// // Converts [1.01] or "1.01" or 1.01 to float64
// func convertToFloat64(value interface{}) float64 {
// 	switch v := value.(type) {
// 	case float64:
// 		return v
// 	case float32:
// 		return float64(v)
// 	case int:
// 		return float64(v)
// 	case int64:
// 		return float64(v)
// 	case string:
// 		var f float64
// 		fmt.Sscanf(v, "%f", &f)
// 		return f
// 	case []interface{}:
// 		// Handle array case like [1.01]
// 		if len(v) > 0 {
// 			return convertToFloat64(v[0])
// 		}
// 		return 0.0
// 	default:
// 		return 0.0
// 	}
// }

// // getString safely extracts string from map
// func getString(m map[string]interface{}, key string) string {
// 	if val, ok := m[key]; ok {
// 		if str, ok := val.(string); ok {
// 			return str
// 		}
// 	}
// 	return ""
// }

// // min helper function
// func min(a, b int) int {
// 	if a < b {
// 		return a
// 	}
// 	return b
// }

// // helper: add prefix if not present
// func prefixUSNIfNeeded(orig string, prefix string, productID uint) string {
// 	targetPrefix := fmt.Sprintf("%s%d-", prefix, productID)

// 	if len(orig) >= len(targetPrefix) && orig[:len(targetPrefix)] == targetPrefix {
// 		return orig
// 	}

// 	// if len(orig) >= len(prefix) && orig[:len(prefix)] == prefix {
// 	// 	return orig
// 	// }

// 	return fmt.Sprintf("%s%d-%s", prefix, productID, orig)
// }

// // generate a new unique USN (guaranteed unique by checking DB)
// func generateNewUniqueUSN(db *gorm.DB, tableName string, productID uint, prefix string) string {
// 	rand.Seed(time.Now().UnixNano())
// 	const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

// 	for attempt := 0; attempt < 200; attempt++ {
// 		suffix := make([]byte, 6)
// 		for i := range suffix {
// 			suffix[i] = chars[rand.Intn(len(chars))]
// 		}
// 		candidate := fmt.Sprintf("%s%d-%s", prefix, productID, string(suffix))
// 		var cnt int64
// 		db.Table(tableName).Where("usn = ?", candidate).Count(&cnt)
// 		if cnt == 0 {
// 			return candidate
// 		}
// 	}
// 	return fmt.Sprintf("%s%d-%d", prefix, productID, time.Now().UnixNano())
// }
