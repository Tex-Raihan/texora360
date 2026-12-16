package models

type ComplianceInfo struct {
	AuditRequirements 		string 	`json:"auditRequirements"`
	CodeOfConduct 			string 	`json:"codeOfConduct"`
	SupplierAgreement 		string `json:"supplierAgreement"` 
}
