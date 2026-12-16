package models

type PaymentInfo struct {
	PaymentSystem 		string `json:"paymentSystem"`
	CreditTerms      	string `json:"creditTerms"`
	BankDetails       	string `json:"bankDetails"`
	CurrencyPreference 	string `json:"currencyPreference"`
}
