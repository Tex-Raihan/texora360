package controllers

import (
	"crud-api/services"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
)

type SapController struct {
    sapService *services.SapService
}

func NewSapController(sapService *services.SapService) *SapController {
    return &SapController{
        sapService: sapService,
        
    }
}

// UploadBomExcel handles BOM Excel file upload
// @Summary Upload BOM Excel file
// @Description Upload and process SAP BOM Excel file
// @Tags SAP
// @Accept multipart/form-data
// @Produce json
// @Param file formData file true "Excel file"
// @Success 200 {object} models.BulkUploadResponse
// @Router /api/sap/bom/upload [post]
func (ctrl *SapController) UploadBomExcel(c *gin.Context) {
    file, err := c.FormFile("file")
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "No file uploaded",
            "error":   err.Error(),
        })
        return
    }

    // Validate file extension
    ext := strings.ToLower(filepath.Ext(file.Filename))
    if ext != ".xlsx" && ext != ".xls" {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Only .xlsx and .xls files are allowed",
        })
        return
    }

    // Validate file size (max 10MB)
    if file.Size > 10*1024*1024 {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "File size must be less than 10MB",
        })
        return
    }

    // Create uploads directory
    uploadDir := "./uploads/sap/bom"
    if err := os.MkdirAll(uploadDir, os.ModePerm); err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to create upload directory",
            "error":   err.Error(),
        })
        return
    }

    // Save file temporarily
    filePath := filepath.Join(uploadDir, file.Filename)
    if err := c.SaveUploadedFile(file, filePath); err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to save file",
            "error":   err.Error(),
        })
        return
    }

    // Process the Excel file
    response, err := ctrl.sapService.ImportBomFromExcel(c.Request.Context(), filePath)
    
    // Clean up file after processing
    defer os.Remove(filePath)

    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to process Excel file",
            "name" : file.Filename,
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, response)
}

// UploadMaterialMasterExcel handles Material Master Excel file upload
// @Summary Upload Material Master Excel file
// @Description Upload and process SAP Material Master Excel file
// @Tags SAP
// @Accept multipart/form-data
// @Produce json
// @Param file formData file true "Excel file"
// @Success 200 {object} models.BulkUploadResponse
// @Router /api/sap/materials/upload [post]
func (ctrl *SapController) UploadMaterialMasterExcel(c *gin.Context) {
    file, err := c.FormFile("file")
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "No file uploaded",
            "error":   err.Error(),
        })
        return
    }

    // Validate file extension
   ext := strings.ToLower(filepath.Ext(file.Filename))
    if ext != ".xlsx" && ext != ".xls" {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Only .xlsx and .xls files are allowed",
        })
        return
    }

    // Validate file size (max 10MB)
    if file.Size > 10*1024*1024 {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "File size must be less than 10MB",
        })
        return
    }

    uploadDir := "./uploads/sap/materials"
    if err := os.MkdirAll(uploadDir, os.ModePerm); err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to create upload directory",
            "error":   err.Error(),
        })
        return
    }

    filePath := filepath.Join(uploadDir, file.Filename)
    if err := c.SaveUploadedFile(file, filePath); err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to save file",
            "error":   err.Error(),
        })
        return
    }

    response, err := ctrl.sapService.ImportMaterialMasterFromExcel(c.Request.Context(), filePath, file.Filename)
    
    defer os.Remove(filePath)

    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to process Excel file",
            
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, response)
}

// GetBomList retrieves paginated BOM list
// @Summary Get BOM list
// @Description Get paginated list of SAP BOM records
// @Tags SAP
// @Produce json
// @Param page query int false "Page number" default(1)
// @Param page_size query int false "Page size" default(50)
// @Param search query string false "Search term"
// @Success 200 {object} map[string]interface{}
// @Router /api/sap/bom [get]
func (ctrl *SapController) GetBomList(c *gin.Context) {
    page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
    pageSize, _ := strconv.Atoi(c.DefaultQuery("page_size", "50"))
    search := c.Query("search")

    if page < 1 {
        page = 1
    }
    if pageSize < 1 || pageSize > 100 {
        pageSize = 50
    }

    boms, total, err := ctrl.sapService.GetAllBom(c.Request.Context(), page, pageSize, search)
    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to retrieve BOM data",
            "error":   err.Error(),
        })
        return
    }

    totalPages := (total + int64(pageSize) - 1) / int64(pageSize)

    c.JSON(http.StatusOK, gin.H{
        "success":     true,
        "data":        boms,
        "total":       total,
        "page":        page,
        "page_size":   pageSize,
        "total_pages": totalPages,
    })
}

// GetMaterialList retrieves paginated Material Master list
// @Summary Get Material Master list
// @Description Get paginated list of SAP Material Master records
// @Tags SAP
// @Produce json
// @Param page query int false "Page number" default(1)
// @Param page_size query int false "Page size" default(50)
// @Param search query string false "Search term"
// @Success 200 {object} map[string]interface{}
// @Router /api/sap/materials [get]
func (ctrl *SapController) GetMaterialList(c *gin.Context) {
    page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
    pageSize, _ := strconv.Atoi(c.DefaultQuery("page_size", "50"))
    search := c.Query("search")

    if page < 1 {
        page = 1
    }
    if pageSize < 1 || pageSize > 100 {
        pageSize = 50
    }

    materials, total, err := ctrl.sapService.GetAllMaterials(c.Request.Context(), page, pageSize, search)
    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to retrieve material data",
            "error":   err.Error(),
        })
        return
    }

    totalPages := (total + int64(pageSize) - 1) / int64(pageSize)

    c.JSON(http.StatusOK, gin.H{
        "success":     true,
        "data":        materials,
        "total":       total,
        "page":        page,
        "page_size":   pageSize,
        "total_pages": totalPages,
    })
}

// GetBomById retrieves a single BOM record by ID
// @Summary Get BOM by ID
// @Description Get a single SAP BOM record by ID
// @Tags SAP
// @Produce json
// @Param id path int true "BOM ID"
// @Success 200 {object} models.SapBomModel
// @Router /api/sap/bom/{id} [get]
func (ctrl *SapController) GetBomById(c *gin.Context) {
    id, err := strconv.ParseUint(c.Param("id"), 10, 32)
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Invalid ID",
        })
        return
    }

    bom, err := ctrl.sapService.GetBomById(c.Request.Context(), uint(id))
    if err != nil {
        c.JSON(http.StatusNotFound, gin.H{
            "success": false,
            "message": "BOM not found",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "data":    bom,
    })
}

// GetMaterialById retrieves a single Material Master record by ID
// @Summary Get Material by ID
// @Description Get a single SAP Material Master record by ID
// @Tags SAP
// @Produce json
// @Param id path int true "Material ID"
// @Success 200 {object} models.SapMaterialMasterModel
// @Router /api/sap/materials/{id} [get]
func (ctrl *SapController) GetMaterialById(c *gin.Context) {
    id, err := strconv.ParseUint(c.Param("id"), 10, 32)
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Invalid ID",
        })
        return
    }

    material, err := ctrl.sapService.GetMaterialById(c.Request.Context(), uint(id))
    if err != nil {
        c.JSON(http.StatusNotFound, gin.H{
            "success": false,
            "message": "Material not found",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "data":    material,
    })
}


// GetMaterialByCode retrieves a single Material Master record by material code
// @Summary Get Material by Code
// @Description Get a single SAP Material Master record by material code
// @Tags SAP
// @Produce json
// @Param material path string true "Material Code"
// @Success 200 {object} models.SapMaterialMasterModel
// @Router /api/sap/materials/by-code/{material} [get]
func (ctrl *SapController) GetMaterialByCode(c *gin.Context) {
    materialCode := c.Param("material")
    
    if materialCode == "" {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Material code is required",
        })
        return
    }

    material, err := ctrl.sapService.GetMaterialByCode(c.Request.Context(), materialCode)
    if err != nil {
        c.JSON(http.StatusNotFound, gin.H{
            "success": false,
            "message": "Material not found",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "data":    material,
    })
}

// DeleteBom deletes a BOM record
// @Summary Delete BOM
// @Description Delete a SAP BOM record by ID
// @Tags SAP
// @Produce json
// @Param id path int true "BOM ID"
// @Success 200 {object} map[string]interface{}
// @Router /api/sap/bom/{id} [delete]
func (ctrl *SapController) DeleteBom(c *gin.Context) {
    id, err := strconv.ParseUint(c.Param("id"), 10, 32)
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Invalid ID",
        })
        return
    }

    if err := ctrl.sapService.DeleteBom(c.Request.Context(), uint(id)); err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to delete BOM",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "message": "BOM deleted successfully",
    })
}

// DeleteMaterial deletes a Material Master record
// @Summary Delete Material
// @Description Delete a SAP Material Master record by ID
// @Tags SAP
// @Produce json
// @Param id path int true "Material ID"
// @Success 200 {object} map[string]interface{}
// @Router /api/sap/materials/{id} [delete]
func (ctrl *SapController) DeleteMaterial(c *gin.Context) {
    id, err := strconv.ParseUint(c.Param("id"), 10, 32)
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{
            "success": false,
            "message": "Invalid ID",
        })
        return
    }

    if err := ctrl.sapService.DeleteMaterial(c.Request.Context(), uint(id)); err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to delete material",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "message": "Material deleted successfully",
    })
}

// ClearAllBom deletes all BOM records
// @Summary Clear all BOM records
// @Description Delete all SAP BOM records from database
// @Tags SAP
// @Produce json
// @Success 200 {object} map[string]interface{}
// @Router /api/sap/bom/clear [delete]
func (ctrl *SapController) ClearAllBom(c *gin.Context) {
    count, err := ctrl.sapService.ClearAllBom(c.Request.Context())
    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to clear BOM data",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "message": "All BOM records cleared successfully",
        "deleted_count": count,
    })
}

// ClearAllMaterials deletes all Material Master records
// @Summary Clear all Material Master records
// @Description Delete all SAP Material Master records from database
// @Tags SAP
// @Produce json
// @Success 200 {object} map[string]interface{}
// @Router /api/sap/materials/clear [delete]
func (ctrl *SapController) ClearAllMaterials(c *gin.Context) {
    count, err := ctrl.sapService.ClearAllMaterials(c.Request.Context())
    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{
            "success": false,
            "message": "Failed to clear material data",
            "error":   err.Error(),
        })
        return
    }

    c.JSON(http.StatusOK, gin.H{
        "success": true,
        "message": "All material records cleared successfully",
        "deleted_count": count,
    })
}