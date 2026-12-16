package dto

import "backend2/models"

// UserProfileDTO is what's safe to return for a User row — unlike the raw
// model, it never carries Password, VerificationCode, or
// PasswordResetToken. Matches backend3's user.ProfileDTO convention.
type UserProfileDTO struct {
	ID      uint   `json:"id"`
	Name    string `json:"name"`
	Email   string `json:"email"`
	Role    string `json:"role"`
	Status  string `json:"status"`
	GroupID uint   `json:"groupId"`
}

func ToUserProfileDTO(u *models.User) UserProfileDTO {
	return UserProfileDTO{
		ID:      u.ID,
		Name:    u.Name,
		Email:   u.Email,
		Role:    u.Role,
		Status:  u.Status,
		GroupID: u.GroupID,
	}
}
