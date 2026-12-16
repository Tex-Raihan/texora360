package models

type Buyerinfo struct {
	Name 				string 	`json:"name"`
	BusinessType 		string 	`json:"businessType"`
	Address 			string 	`json:"address"`
	IndustryCategory 	string 	`json:"industryCategory"`
	Country 			string 	`json:"country"`
	WebsiteSocialLink 	string 	`json:"websiteSocialLink"`
}
