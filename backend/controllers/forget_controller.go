package controllers

import (
    "bytes"
    "crud-api/config"
	models "crud-api/model"
    "crud-api/utils"
    "io"
    "log"
    "net/http"
    "os"
    "time"

    "github.com/gin-gonic/gin"
    "github.com/google/uuid"
    "golang.org/x/crypto/bcrypt"
    "gorm.io/gorm"
)

func ForgotPassword(c *gin.Context) {
    var input struct {
        Email string `json:"email" binding:"required,email"`
    }
    bodyBytes, err := io.ReadAll(c.Request.Body)
    if err != nil {
        c.JSON(http.StatusBadRequest, gin.H{"error": "Failed to read request body"})
        return
    }

    // Debug raw input
    println("Raw JSON:", string(bodyBytes))

    // Restore body so ShouldBindJSON can use it
    c.Request.Body = io.NopCloser(bytes.NewBuffer(bodyBytes))

    if err := c.ShouldBindJSON(&input); err != nil {
        c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid email format"})
        return
    }

    // Check if user exists
    var user models.User
    if err := config.DB.Where("email = ?", input.Email).First(&user).Error; err != nil {
        // Don't reveal whether user exists or not for security
        c.JSON(http.StatusOK, gin.H{"message": "If the email exists, a password reset link has been sent"})
        return
    }

    // Generate password reset token
    resetToken := uuid.New().String()
    resetExpires := time.Now().Add(30 * time.Minute) // Token expires in 30 minutes

    // Update user with reset token and expiry
    user.PasswordResetToken = resetToken
    user.PasswordResetExpires = resetExpires

    if err := config.DB.Save(&user).Error; err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to process request"})
        return
    }

    // Send password reset email asynchronously
    baseURL := os.Getenv("WEB_URL")
    resetURL := getRoleBasedResetURL(baseURL, user.Role, resetToken)
    go utils.SendPasswordResetEmail(user.Email, resetURL)

    c.JSON(http.StatusOK, gin.H{"message": "If the email exists, a password reset link has been sent"})
}

// Helper function to generate role-based reset URLs
func getRoleBasedResetURL(baseURL, role, token string) string {
    var rolePath string
    
    switch role {
    case "Merchandiser":
        rolePath = "/merchant"
    case "Audit":
        rolePath = "/audit"
    case "IE":
        rolePath = "/ie"
    case "CEO":
        rolePath = "/ceo"
    case "CAD":
        rolePath = "/cad"
    case "Source":
        rolePath = "/sourcing"
    default:
        rolePath = ""
    }
    
    return baseURL + rolePath + "/#/activate?token=" + token
}

func ResetPassword(c *gin.Context) {
    var req models.AcceptInviteRequest
    if err := c.ShouldBindJSON(&req); err != nil {
        c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid input. Password must be at least 6 characters"})
        return
    }

    if req.Password != req.RetypePassword {
        c.JSON(http.StatusBadRequest, gin.H{"error": "Passwords do not match"})
        return
    }

    // if ok, msg := isPasswordStrong(req.Password); !ok {
    //     c.JSON(http.StatusBadRequest, gin.H{"error": msg})
    //     return
    // }

    // Find user by reset token
    var user models.User
    if err := config.DB.Where("password_reset_token = ?", req.Token).First(&user).Error; err != nil {
        if err == gorm.ErrRecordNotFound {
            c.JSON(http.StatusBadRequest, gin.H{"error": "Invalid or expired invite token"})
            return
        }
        log.Printf("DB lookup error: %v", err)
        c.JSON(http.StatusInternalServerError, gin.H{"error": "Database error"})
        return
    }

    // Check if token is expired
    if time.Now().After(user.PasswordResetExpires) {
        c.JSON(http.StatusBadRequest, gin.H{"error": "Reset token has expired"})
        return
    }

    // Hash the new password
    hashedPassword, err := bcrypt.GenerateFromPassword([]byte(req.Password), 14)
    if err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to process password"})
        return
    }

    // Update user password and clear reset token
    user.Password = string(hashedPassword)
    user.PasswordResetToken = ""
    user.PasswordResetExpires = time.Time{} // Set to zero time

    if err := config.DB.Save(&user).Error; err != nil {
        c.JSON(http.StatusInternalServerError, gin.H{"error": "Failed to update password"})
        return
    }

    c.JSON(http.StatusOK, gin.H{"message": "Password reset successfully"})
}