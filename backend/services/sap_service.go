package services

import (
	"context"
	models "crud-api/model"
	"errors"
	"fmt"
	"strconv"
	"strings"

	"github.com/xuri/excelize/v2"
	"gorm.io/gorm"
)

type SapService struct {
	db *gorm.DB
}

func NewSapService(db *gorm.DB) *SapService {
	return &SapService{db: db}
}

// ImportBomFromExcel imports BOM data from Excel file
func (s *SapService) ImportBomFromExcel(ctx context.Context, filePath string) (*models.BulkUploadResponse, error) {
	f, err := excelize.OpenFile(filePath)
	if err != nil {
		return nil, fmt.Errorf("failed to open excel file: %w", err)
	}
	defer f.Close()

	sheetName := f.GetSheetName(0)
	rows, err := f.GetRows(sheetName)
	if err != nil {
		return nil, fmt.Errorf("failed to read rows: %w", err)
	}

	if len(rows) < 2 {
		return nil, errors.New("excel file must contain headers and at least one data row")
	}

	headers := rows[0]
	if err := validateBomHeaders(headers); err != nil {
		return nil, err
	}
	headerMap := make(map[string]int)
	for i, header := range headers {
		headerMap[strings.TrimSpace(header)] = i
	}

	response := &models.BulkUploadResponse{
		Success:      true,
		TotalRecords: len(rows) - 1,
		Errors:       []string{},
	}

	// Use transaction for better performance
	tx := s.db.WithContext(ctx).Begin()
	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
		}
	}()

	for rowIdx, row := range rows[1:] {
		bom := &models.SapBomModel{}

		if idx, ok := headerMap["FG/SFG MATERIAL"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				bom.FgSfgMaterial = &val
			}
		}

		if idx, ok := headerMap["PLANT"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				bom.Plant = &val
			}
		}

		if idx, ok := headerMap["BOM USAGE"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				bom.BomUsage = &val
			}
		}

		if idx, ok := headerMap["VALID FROM"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				bom.ValidFrom = &val
			}
		}

		if idx, ok := headerMap["COMPONENT"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				bom.Component = &val
			}
		}

		if idx, ok := headerMap["CONSUMPTION QTY"]; ok && idx < len(row) {
			if floatVal, err := parseFloat(row[idx]); err == nil {
				bom.ConsumptionQty = &floatVal
			}
		}

		if idx, ok := headerMap["Wsatage %"]; ok && idx < len(row) {
			if floatVal, err := parseFloat(row[idx]); err == nil {
				bom.WastagePercent = &floatVal
			}
		}

		// Check if exact same BOM already exists
		var existing models.SapBomModel
		result := tx.Where(
			"fg_sfg_material = ? AND plant = ? AND component = ? AND bom_usage = ? AND valid_from = ?",
			bom.FgSfgMaterial, bom.Plant, bom.Component, bom.BomUsage, bom.ValidFrom,
		).First(&existing)

		if result.Error == nil {
			// Record already exists, skip
			response.Skipped++
			continue
		}

		// Insert new record
		if err := tx.Create(bom).Error; err != nil {
			response.Failed++
			response.Errors = append(response.Errors,
				fmt.Sprintf("Row %d: %v", rowIdx+2, err.Error()))
		} else {
			response.Inserted++
		}
	}

	if err := tx.Commit().Error; err != nil {
		return nil, fmt.Errorf("failed to commit transaction: %w", err)
	}

	if response.Failed > 0 {
		response.Success = response.Failed < response.TotalRecords
		response.Message = fmt.Sprintf("Imported %d records with %d failures",
			response.Inserted, response.Failed)
	} else {
		response.Message = fmt.Sprintf("Successfully imported %d new records, skipped %d duplicates", response.Inserted, response.Skipped)
	}

	return response, nil
}

// ImportMaterialMasterFromExcel imports Material Master data from Excel file
func (s *SapService) ImportMaterialMasterFromExcel(ctx context.Context, filePath string, fileName string) (*models.BulkUploadResponse, error) {
	f, err := excelize.OpenFile(filePath)
	if err != nil {
		return nil, fmt.Errorf("failed to open excel file: %w", err)
	}
	defer f.Close()

	sheetName := f.GetSheetName(0)
	rows, err := f.GetRows(sheetName)
	if err != nil {
		return nil, fmt.Errorf("failed to read rows: %w", err)
	}

	if len(rows) < 2 {
		return nil, errors.New("excel file must contain headers and at least one data row")
	}

	headers := rows[0]

	if err := validateMaterialHeaders(headers); err != nil {
		return nil, err
	}
	headerMap := make(map[string]int)
	for i, header := range headers {
		headerMap[strings.TrimSpace(header)] = i
	}

	response := &models.BulkUploadResponse{
		Success:      true,
		TotalRecords: len(rows) - 1,
		Errors:       []string{},
	}

	tx := s.db.WithContext(ctx).Begin()
	defer func() {
		if r := recover(); r != nil {
			tx.Rollback()
		}
	}()

	for rowIdx, row := range rows[1:] {
		material := &models.SapMaterialMasterModel{}

		if idx, ok := headerMap["Plant"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.Plant = &val
			}
		}

		if idx, ok := headerMap["Purchasing Group"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.PurchasingGroup = &val
			}
		}

		if idx, ok := headerMap["MRP Type"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.MrpType = &val
			}
		}

		if idx, ok := headerMap["Material Group"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.MaterialGroup = &val
			}
		}

		if idx, ok := headerMap["Material"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.Material = &val
			}
		}

		if idx, ok := headerMap["Material Description"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.MaterialDescription = &val
			}
		}

		if idx, ok := headerMap["Price"]; ok && idx < len(row) {
			if floatVal, err := parseFloat(row[idx]); err == nil {
				material.Price = &floatVal
			}
		}

		if idx, ok := headerMap["Material Type"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.MaterialType = &val
			}
		}

		if idx, ok := headerMap["Valuation Class"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.ValuationClass = &val
			}
		}

		if idx, ok := headerMap["Price control"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.PriceControl = &val
			}
		}

		if idx, ok := headerMap["Price Unit"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.PriceUnit = &val
			}
		}

		if idx, ok := headerMap["Base Unit of Measure"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.BaseUnitOfMeasure = &val
			}
		}

		if idx, ok := headerMap["Currency"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.Currency = &val
			}
		}

		if idx, ok := headerMap["Valuation Type"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.ValuationType = &val
			}
		}

		if idx, ok := headerMap["ABC Indicator"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.AbcIndicator = &val
			}
		}

		if idx, ok := headerMap["Created by"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.CreatedBy = &val
			}
		}

		if idx, ok := headerMap["Last Change"]; ok && idx < len(row) {
			val := strings.TrimSpace(row[idx])
			if val != "" {
				material.LastChange = &val
			}
		}

		// Check if material already exists (upsert logic)
		var existing models.SapMaterialMasterModel
if material.Material != nil {
    result := tx.Where("material = ?", *material.Material).First(&existing)
    if result.Error == nil {
        // Check if data is exactly same
        if isMaterialSame(&existing, material) {
            response.Skipped++
            continue
        }
        // Update existing
        if err := tx.Model(&existing).Updates(material).Error; err != nil {
            response.Failed++
            response.Errors = append(response.Errors, 
                fmt.Sprintf("Row %d: %v", rowIdx+2, err.Error()))
        } else {
            response.Updated++
        }
        continue
    }
}

		// Insert new
		if err := tx.Create(material).Error; err != nil {
			response.Failed++
			response.Errors = append(response.Errors,
				fmt.Sprintf("Row %d: %v", rowIdx+2, err.Error()))
		} else {
			response.Inserted++
		}
	}

	if err := tx.Commit().Error; err != nil {
		return nil, fmt.Errorf("failed to commit transaction: %w", err)
	}

	if response.Failed > 0 {
		response.Success = response.Failed < response.TotalRecords
		response.Message = fmt.Sprintf("Imported %d, updated %d with %d failures",
			response.Inserted, response.Updated, response.Failed)
	} else {
		response.Message = fmt.Sprintf("Successfully imported %d and updated %d records",
			response.Inserted, response.Updated)
	}

	return response, nil
}

// Add these helper functions to sap_service.go

// validateBomHeaders checks if Excel headers match required BOM fields
func validateBomHeaders(headers []string) error {
	requiredHeaders := map[string]bool{
		"FG/SFG MATERIAL": false,
		"PLANT":           false,
		"BOM USAGE":       false,
		"VALID FROM":      false,
		"COMPONENT":       false,
		"CONSUMPTION QTY": false,
		"Wsatage %":       false,
	}

	for _, header := range headers {
		cleanHeader := strings.TrimSpace(header)
		if _, exists := requiredHeaders[cleanHeader]; exists {
			requiredHeaders[cleanHeader] = true
		}
	}

	var missing []string
	for header, found := range requiredHeaders {
		if !found {
			missing = append(missing, header)
		}
	}

	if len(missing) > 0 {
		return fmt.Errorf("missing required columns: %s", strings.Join(missing, ", "))
	}

	return nil
}

// validateMaterialHeaders checks if Excel headers match required Material Master fields
func validateMaterialHeaders(headers []string) error {
	requiredHeaders := map[string]bool{
		"Plant":                false,
		"Purchasing Group":     false,
		"MRP Type":             false,
		"Material Group":       false,
		"Material":             false,
		"Material Description": false,
		"Price":                false,
		"Material Type":        false,
		"Valuation Class":      false,
		"Price control":        false,
		"Price Unit":           false,
		"Base Unit of Measure": false,
		"Currency":             false,
		"Valuation Type":       false,
		"ABC Indicator":        false,
		"Created by":           false,
		"Last Change":          false,
	}

	for _, header := range headers {
		cleanHeader := strings.TrimSpace(header)
		if _, exists := requiredHeaders[cleanHeader]; exists {
			requiredHeaders[cleanHeader] = true
		}
	}

	var missing []string
	for header, found := range requiredHeaders {
		if !found {
			missing = append(missing, header)
		}
	}

	if len(missing) > 0 {
		return fmt.Errorf("missing required columns: %s", strings.Join(missing, ", "))
	}

	return nil
}


// isMaterialSame checks if two materials have identical data
func isMaterialSame(a, b *models.SapMaterialMasterModel) bool {
    return equalPtr(a.Plant, b.Plant) &&
        equalPtr(a.PurchasingGroup, b.PurchasingGroup) &&
        equalPtr(a.MaterialDescription, b.MaterialDescription) &&
        equalFloatPtr(a.Price, b.Price) &&
        equalPtr(a.MaterialType, b.MaterialType)
    // Add more fields as needed for comparison
}

func equalPtr(a, b *string) bool {
    if a == nil && b == nil {
        return true
    }
    if a == nil || b == nil {
        return false
    }
    return *a == *b
}

func equalFloatPtr(a, b *float64) bool {
    if a == nil && b == nil {
        return true
    }
    if a == nil || b == nil {
        return false
    }
    return *a == *b
}

// GetAllBom retrieves all BOM records with pagination and search
func (s *SapService) GetAllBom(ctx context.Context, page, pageSize int, search string) ([]models.SapBomModel, int64, error) {
	var boms []models.SapBomModel
	var total int64

	query := s.db.WithContext(ctx).Model(&models.SapBomModel{})

	// Add search filter
	if search != "" {
		searchPattern := "%" + search + "%"
		query = query.Where(
			"fg_sfg_material LIKE ? OR plant LIKE ? OR component LIKE ?",
			searchPattern, searchPattern, searchPattern,
		)
	}

	if err := query.Count(&total).Error; err != nil {
		return nil, 0, err
	}

	offset := (page - 1) * pageSize
	if err := query.Offset(offset).Limit(pageSize).Order("created_at DESC").Find(&boms).Error; err != nil {
		return nil, 0, err
	}

	return boms, total, nil
}

// GetAllMaterials retrieves all material master records with pagination and search
func (s *SapService) GetAllMaterials(ctx context.Context, page, pageSize int, search string) ([]models.SapMaterialMasterModel, int64, error) {
	var materials []models.SapMaterialMasterModel
	var total int64

	query := s.db.WithContext(ctx).Model(&models.SapMaterialMasterModel{})

	// Add search filter
	if search != "" {
		searchPattern := "%" + search + "%"
		query = query.Where(
			"material LIKE ? OR material_description LIKE ? OR plant LIKE ?",
			searchPattern, searchPattern, searchPattern,
		)
	}

	if err := query.Count(&total).Error; err != nil {
		return nil, 0, err
	}

	offset := (page - 1) * pageSize
	if err := query.Offset(offset).Limit(pageSize).Order("created_at DESC").Find(&materials).Error; err != nil {
		return nil, 0, err
	}

	return materials, total, nil
}

// GetBomById retrieves a single BOM record by ID
func (s *SapService) GetBomById(ctx context.Context, id uint) (*models.SapBomModel, error) {
	var bom models.SapBomModel
	if err := s.db.WithContext(ctx).First(&bom, id).Error; err != nil {
		return nil, err
	}
	return &bom, nil
}

// GetMaterialById retrieves a single Material Master record by ID
func (s *SapService) GetMaterialById(ctx context.Context, id uint) (*models.SapMaterialMasterModel, error) {
	var material models.SapMaterialMasterModel
	if err := s.db.WithContext(ctx).First(&material, id).Error; err != nil {
		return nil, err
	}
	return &material, nil
}

// GetMaterialByCode retrieves a single Material Master record by material code
func (s *SapService) GetMaterialByCode(ctx context.Context, materialCode string) (*models.SapMaterialMasterModel, error) {
	var material models.SapMaterialMasterModel
	if err := s.db.WithContext(ctx).Where("material = ?", materialCode).First(&material).Error; err != nil {
		return nil, err
	}
	return &material, nil
}
// DeleteBom deletes a BOM record
func (s *SapService) DeleteBom(ctx context.Context, id uint) error {
	return s.db.WithContext(ctx).Delete(&models.SapBomModel{}, id).Error
}

// DeleteMaterial deletes a Material Master record
func (s *SapService) DeleteMaterial(ctx context.Context, id uint) error {
	return s.db.WithContext(ctx).Delete(&models.SapMaterialMasterModel{}, id).Error
}

// ClearAllBom deletes all BOM records
func (s *SapService) ClearAllBom(ctx context.Context) (int64, error) {
	result := s.db.WithContext(ctx).Where("1 = 1").Delete(&models.SapBomModel{})
	return result.RowsAffected, result.Error
}

// ClearAllMaterials deletes all Material Master records
func (s *SapService) ClearAllMaterials(ctx context.Context) (int64, error) {
	result := s.db.WithContext(ctx).Where("1 = 1").Delete(&models.SapMaterialMasterModel{})
	return result.RowsAffected, result.Error
}

// Helper function to parse float from string
func parseFloat(s string) (float64, error) {
	s = strings.TrimSpace(s)
	s = strings.ReplaceAll(s, ",", "")
	if s == "" {
		return 0, errors.New("empty string")
	}
	return strconv.ParseFloat(s, 64)
}
