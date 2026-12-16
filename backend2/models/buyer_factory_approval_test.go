package models

import (
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"
)

// #1854: an order's factory is checked against the buyer's approved
// factories: by the factory master's names or the row's own text, ignoring
// case; a branded row covers its brand only; a past expiry / review date
// is an expired approval. No list for the brand: nothing to warn about.
func TestCheckFactoryApproval(t *testing.T) {
	db := setupOrderRulesDB(t)
	require.NoError(t, db.AutoMigrate(&Factory{}))
	raw := db.Session(&gorm.Session{SkipHooks: true})
	b := seedTestBuyer(t, db, activeBuyer("Nordic"))
	other := seedTestBuyer(t, db, activeBuyer("Acme"))
	require.NoError(t, db.Where("buyer_id IN ?", []uint{b.ID, other.ID}).Delete(&BuyerApprovedFactory{}).Error)

	f1 := Factory{FullName: "Texora Unit One", ShortName: "F1"}
	f2 := Factory{FullName: "Texora Unit Two", ShortName: "F2"}
	require.NoError(t, raw.Create(&f1).Error)
	require.NoError(t, raw.Create(&f2).Error)
	row := func(factoryID *uint, factory, brand, expiry string) {
		r := BuyerApprovedFactory{FactoryID: factoryID, Factory: factory, Brand: brand, ExpiryReview: expiry}
		r.BuyerID = b.ID
		require.NoError(t, raw.Create(&r).Error)
	}
	row(&f1.ID, "", "", "")                    // F1, all brands
	row(nil, "Partner Mill", "", "2026-12-31") // by name, in date
	row(&f2.ID, "", "Kids", "2026-06-30")      // F2 for Kids, expired
	row(nil, "Kids Only Mill", "Kids", "")     // Kids only
	row(nil, "Old Mill", "", "2025-01-31")     // expired for everyone

	const today = "2026-12-13"
	check := func(factory, brand string) FactoryApproval {
		got, err := CheckFactoryApproval(db, b.ID, factory, brand, today)
		require.NoError(t, err)
		return got
	}

	require.Equal(t, FactoryApprovalApproved, check("F1", "Men").Status)
	require.Equal(t, FactoryApprovalApproved, check(" texora unit one ", "Men").Status, "the full name, any case")
	require.Equal(t, FactoryApprovalApproved, check("partner mill", "").Status)
	require.Equal(t, FactoryApprovalApproved, check("Kids Only Mill", "kids").Status)

	got := check("Kids Only Mill", "Men")
	require.Equal(t, FactoryApprovalNotApproved, got.Status, "approved for Kids only")
	require.Equal(t, []string{"F1", "Partner Mill"}, got.ApprovedFactories)
	require.Equal(t, "Kids Only Mill is not on the buyer's approved factories for Men. Approved: F1, Partner Mill.", got.Warning)

	got = check("F2", "Kids")
	require.Equal(t, FactoryApprovalExpired, got.Status)
	require.Equal(t, "2026-06-30", got.ExpiryReview)
	require.Contains(t, got.Warning, "expired (review date 2026-06-30)")
	require.Equal(t, FactoryApprovalExpired, check("Old Mill", "Men").Status)

	require.Equal(t, FactoryApprovalNotApproved, check("F3", "Kids").Status)
	require.Equal(t, []string{"F1", "Kids Only Mill", "Partner Mill"}, check("F3", "Kids").ApprovedFactories)

	// Nothing to check: no factory, or a buyer with no list.
	require.Equal(t, FactoryApprovalNone, check("  ", "Men").Status)
	none, err := CheckFactoryApproval(db, other.ID, "F3", "Men", today)
	require.NoError(t, err)
	require.Equal(t, FactoryApprovalNone, none.Status)
	require.Empty(t, none.Warning)
	require.Equal(t, []string{}, none.ApprovedFactories)

	// A list for another brand only is no list for this one.
	require.NoError(t, db.Where("buyer_id = ? AND brand = ''", b.ID).Delete(&BuyerApprovedFactory{}).Error)
	require.Equal(t, FactoryApprovalNone, check("F3", "Men").Status)
	require.Equal(t, FactoryApprovalNotApproved, check("F3", "Kids").Status)
}
