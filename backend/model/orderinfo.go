package models

type OrderInfo struct {
	ShipmentMode 			string 	`json:"shipmentMode"`
	ProductCategory 		string 	`json:"productCategory"`
	OrderAddress 			string `json:"orderAddress"`
	QualityStandard        	string 	`json:"qualityStandard"`
	OrderQuantity 			string 	`json:"orderQuantity"`
	LeadTime 				string 	`json:"leadTime"`
}
