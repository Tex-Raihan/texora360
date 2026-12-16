package models

import (
	"strings"
	"unicode"

	"gorm.io/gorm"
)

// buyer_duplicates.go: finds existing buyers that may be the same legal
// entity as one being entered. There are two strengths of match:
//
//   - legal name + country (names normalised, see BuyerNameKey): a
//     warning, shown before saving. Two buyers can legitimately share a
//     name in one country.
//   - registration number or tax ID within the same country (IDs reduced
//     to letters and digits, see BuyerIDKey): a hard duplicate. A save is
//     refused with 409 duplicate_buyer.
//
// Group scope is ignored on purpose, as in the PO duplicate check: a
// duplicate in another merchant's group is still a duplicate. Only the
// identifying fields are returned.

// Match kinds (BuyerDuplicateMatch.MatchedOn).
const (
	BuyerMatchLegalName      = "legalName+country"
	BuyerMatchRegistrationNo = "registrationNo"
	BuyerMatchTaxID          = "taxId"
)

// legalSuffixes are dropped from the end of a name before comparing:
// "Acme Apparel Ltd." and "ACME APPAREL LIMITED" are the same buyer.
var legalSuffixes = map[string]bool{
	"ltd": true, "limited": true, "inc": true, "incorporated": true, "llc": true, "llp": true,
	"plc": true, "gmbh": true, "ag": true, "co": true, "company": true, "corp": true,
	"corporation": true, "sa": true, "sas": true, "srl": true, "bv": true, "nv": true,
	"pvt": true, "private": true, "pte": true, "pty": true, "ab": true, "as": true, "oy": true,
}

// BuyerNameKey normalises a legal name for comparison: lower case, periods
// dropped, other punctuation turned into spaces, spaces collapsed, and
// trailing legal-form words (ltd, limited, gmbh, ...) dropped.
func BuyerNameKey(s string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(s) {
		switch {
		case unicode.IsLetter(r) || unicode.IsDigit(r):
			b.WriteRune(r)
		case r == '&':
			b.WriteString(" and ")
		case r == '.':
			// Dropped, not spaced, so abbreviations close up:
			// "G.m.b.H." -> "gmbh", "S.A." -> "sa".
		default:
			b.WriteRune(' ')
		}
	}
	words := strings.Fields(b.String())
	for len(words) > 1 && legalSuffixes[words[len(words)-1]] {
		words = words[:len(words)-1]
	}
	return strings.Join(words, " ")
}

// BuyerIDKey reduces a registration number or tax ID to upper-case letters
// and digits, so "12-345 678/A" equals "12345678a".
func BuyerIDKey(s string) string {
	var b strings.Builder
	for _, r := range strings.ToUpper(s) {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
		}
	}
	return b.String()
}

func countryKey(s string) string {
	key := strings.ToLower(strings.TrimSpace(s))
	// Short names saved by earlier versions of the buyer form.
	switch key {
	case "us", "usa":
		return "united states"
	case "uk":
		return "united kingdom"
	case "uae":
		return "united arab emirates"
	}
	return key
}

// BuyerDuplicateQuery is the identity being checked. ExcludeID is the
// buyer's own id when editing (0 for a new buyer).
type BuyerDuplicateQuery struct {
	ExcludeID       uint
	ClientLegalName string
	Country         string
	RegistrationNo  string
	TaxID           string
}

// BuyerDuplicateMatch is one existing buyer that matched.
type BuyerDuplicateMatch struct {
	ID              uint     `json:"id"`
	BuyerCode       string   `json:"buyerCode"`
	BuyerName       string   `json:"buyerName"`
	ClientLegalName string   `json:"clientLegalName"`
	Country         string   `json:"country"`
	Status          string   `json:"status"`
	MatchedOn       []string `json:"matchedOn"`
}

// Hard reports whether the match blocks a save (an ID match).
func (m BuyerDuplicateMatch) Hard() bool {
	for _, k := range m.MatchedOn {
		if k == BuyerMatchRegistrationNo || k == BuyerMatchTaxID {
			return true
		}
	}
	return false
}

// FindBuyerDuplicates returns every live buyer matching q. Matching happens
// in Go, because the normalisation isn't portable SQL. Only the identity
// columns are loaded, and the buyer master is small.
func FindBuyerDuplicates(db *gorm.DB, q BuyerDuplicateQuery) ([]BuyerDuplicateMatch, error) {
	nameKey := BuyerNameKey(q.ClientLegalName)
	regKey := BuyerIDKey(q.RegistrationNo)
	taxKey := BuyerIDKey(q.TaxID)
	country := countryKey(q.Country)
	if nameKey == "" && regKey == "" && taxKey == "" {
		return []BuyerDuplicateMatch{}, nil
	}

	var rows []Buyer
	query := db.Model(&Buyer{}).
		Select("id", "buyer_code", "buyer_name", "client_legal_name", "country", "status", "registration_no", "tax_id")
	if q.ExcludeID != 0 {
		query = query.Where("id <> ?", q.ExcludeID)
	}
	if err := query.Order("id ASC").Find(&rows).Error; err != nil {
		return nil, err
	}

	out := []BuyerDuplicateMatch{}
	for _, r := range rows {
		sameCountry := country != "" && countryKey(r.Country) == country
		var on []string
		if nameKey != "" && sameCountry && (BuyerNameKey(r.ClientLegalName) == nameKey || BuyerNameKey(r.BuyerName) == nameKey) {
			on = append(on, BuyerMatchLegalName)
		}
		if regKey != "" && sameCountry && BuyerIDKey(r.RegistrationNo) == regKey {
			on = append(on, BuyerMatchRegistrationNo)
		}
		if taxKey != "" && sameCountry && BuyerIDKey(r.TaxID) == taxKey {
			on = append(on, BuyerMatchTaxID)
		}
		if len(on) == 0 {
			continue
		}
		out = append(out, BuyerDuplicateMatch{
			ID: r.ID, BuyerCode: r.BuyerCode, BuyerName: r.BuyerName, ClientLegalName: r.ClientLegalName,
			Country: r.Country, Status: NormalizeBuyerStatus(r.Status), MatchedOn: on,
		})
	}
	return out, nil
}

// DuplicateBuyerError refuses a save that would create a second buyer with
// the same registration number or tax ID in a country.
type DuplicateBuyerError struct {
	Matches []BuyerDuplicateMatch
}

func (e *DuplicateBuyerError) Error() string {
	m := e.Matches[0]
	return "another buyer (" + m.BuyerCode + " " + m.BuyerName + ") already has this " +
		strings.Join(m.MatchedOn, " / ") + " in " + m.Country
}

// CheckHardBuyerDuplicates returns a *DuplicateBuyerError when b's
// registration number or tax ID is already held by another buyer in the
// same country.
func CheckHardBuyerDuplicates(db *gorm.DB, b *Buyer) error {
	if BuyerIDKey(b.RegistrationNo) == "" && BuyerIDKey(b.TaxID) == "" {
		return nil
	}
	matches, err := FindBuyerDuplicates(db, BuyerDuplicateQuery{
		ExcludeID: b.ID, Country: b.Country, RegistrationNo: b.RegistrationNo, TaxID: b.TaxID,
	})
	if err != nil {
		return err
	}
	var hard []BuyerDuplicateMatch
	for _, m := range matches {
		if m.Hard() {
			hard = append(hard, m)
		}
	}
	if len(hard) == 0 {
		return nil
	}
	return &DuplicateBuyerError{Matches: hard}
}
