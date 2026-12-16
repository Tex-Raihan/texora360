package models

type ContactInfo struct {
	KeyContactPerson string `json:"keyContactPerson"`
	PhoneNumber      string `json:"phoneNumber"`
	Email            string `json:"email"`
	CommunicationApp string `json:"communicationApp"`
}
