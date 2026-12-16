package models

import (
	"fmt"
	"sort"
	"strings"

	"gorm.io/gorm"
)

// buyer_factory_approval.go: whether a buyer approves the factory an order
// is allocated to (#1854, spec: client-approved factories). It only warns:
// an order may still be saved with a factory the buyer hasn't approved.

// How a factory stands against a buyer's approved factories.
const (
	// FactoryApprovalNone: nothing to check: no factory picked, or the
	// buyer keeps no approved factories for the order's brand.
	FactoryApprovalNone = "none"
	// FactoryApprovalApproved: the factory is on the list.
	FactoryApprovalApproved = "approved"
	// FactoryApprovalExpired: on the list, but its expiry / review date
	// has passed.
	FactoryApprovalExpired = "expired"
	// FactoryApprovalNotApproved: the buyer keeps a list and the factory
	// isn't on it.
	FactoryApprovalNotApproved = "not_approved"
)

// FactoryApproval is the answer for one buyer, brand and factory.
type FactoryApproval struct {
	Status  string `json:"status"`
	Factory string `json:"factory"`
	Brand   string `json:"brand"`
	// Warning is what to tell the user; empty for none and approved.
	Warning string `json:"warning"`
	// ApprovedFactories: the factories the buyer approves for the brand
	// (still in date), by name.
	ApprovedFactories []string `json:"approvedFactories"`
	// ExpiryReview: for an expired approval, the latest expiry / review
	// date the factory had.
	ExpiryReview string `json:"expiryReview,omitempty"`
}

// CheckFactoryApproval answers how factory (as an order names it: a
// factory's short or full name) stands against buyerID's approved
// factories for an order of brand on date (YYYY-MM-DD). A row with a brand
// covers that brand only; a row's factory is its FactoryID's names or its
// own text, compared ignoring case.
func CheckFactoryApproval(db *gorm.DB, buyerID uint, factory, brand, date string) (FactoryApproval, error) {
	out := FactoryApproval{Status: FactoryApprovalNone, Factory: strings.TrimSpace(factory),
		Brand: strings.TrimSpace(brand), ApprovedFactories: []string{}}
	if out.Factory == "" {
		return out, nil
	}
	var rows []BuyerApprovedFactory
	if err := db.Where("buyer_id = ?", buyerID).Order("id ASC").Find(&rows).Error; err != nil {
		return out, err
	}
	var applicable []BuyerApprovedFactory
	for _, r := range rows {
		if b := strings.TrimSpace(r.Brand); b == "" || strings.EqualFold(b, out.Brand) {
			applicable = append(applicable, r)
		}
	}
	if len(applicable) == 0 {
		return out, nil
	}

	var ids []uint
	for _, r := range applicable {
		if r.FactoryID != nil {
			ids = append(ids, *r.FactoryID)
		}
	}
	masters := map[uint]Factory{}
	if len(ids) > 0 {
		var fs []Factory
		if err := db.Select("id", "full_name", "short_name").Where("id IN ?", ids).Find(&fs).Error; err != nil {
			return out, err
		}
		for _, f := range fs {
			masters[f.ID] = f
		}
	}
	// names: what the row's factory is called; label: how to show it.
	names := func(r BuyerApprovedFactory) (map[string]bool, string) {
		set := map[string]bool{}
		label := strings.TrimSpace(r.Factory)
		if r.FactoryID != nil {
			if f, ok := masters[*r.FactoryID]; ok {
				for _, n := range []string{f.ShortName, f.FullName} {
					if k := nominationKey(n); k != "" {
						set[k] = true
					}
				}
				if s := strings.TrimSpace(f.ShortName); s != "" {
					label = s
				} else if label == "" {
					label = strings.TrimSpace(f.FullName)
				}
			}
		}
		if k := nominationKey(r.Factory); k != "" {
			set[k] = true
		}
		return set, label
	}

	want := nominationKey(out.Factory)
	matched, live := false, false
	approved := map[string]bool{}
	for _, r := range applicable {
		set, label := names(r)
		inDate := r.ExpiryReview == "" || date == "" || r.ExpiryReview >= date
		if inDate && label != "" {
			approved[label] = true
		}
		if !set[want] {
			continue
		}
		matched = true
		if inDate {
			live = true
		} else if r.ExpiryReview > out.ExpiryReview {
			out.ExpiryReview = r.ExpiryReview
		}
	}
	for name := range approved {
		out.ApprovedFactories = append(out.ApprovedFactories, name)
	}
	sort.Slice(out.ApprovedFactories, func(i, j int) bool {
		return strings.ToLower(out.ApprovedFactories[i]) < strings.ToLower(out.ApprovedFactories[j])
	})

	forBrand := ""
	if out.Brand != "" {
		forBrand = " for " + out.Brand
	}
	switch {
	case live:
		out.Status = FactoryApprovalApproved
	case matched:
		out.Status = FactoryApprovalExpired
		out.Warning = fmt.Sprintf("The buyer's approval of %s%s expired (review date %s).", out.Factory, forBrand, out.ExpiryReview)
	default:
		out.Status = FactoryApprovalNotApproved
		out.Warning = fmt.Sprintf("%s is not on the buyer's approved factories%s.", out.Factory, forBrand)
		if len(out.ApprovedFactories) > 0 {
			out.Warning += " Approved: " + strings.Join(out.ApprovedFactories, ", ") + "."
		}
	}
	return out, nil
}
