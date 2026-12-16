package models_test

// Compile-time proof that every BaseModel-embedding domain model still
// satisfies dbmodel.Model[T] (GetID/GetOUId/GetOrigin/SetOrigin/BumpVersion,
// via BaseModel's method promotion) after the Phase 2 rework — this is what
// lets a single GenericService[T,PT,DTO] work across all of them. If a
// future edit to BaseModel or to one of these models breaks the contract,
// this file fails to compile rather than surfacing as a runtime generics
// error deep in some controller.
//
// dbmodel.Model[T] embeds *T as a core type, so (unlike a plain interface)
// it can only be used as a type-parameter constraint, not as an ordinary
// variable type — assertModel's instantiation is the compile-time check.
import (
	"testing"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

func assertModel[T any, PT dbmodel.Model[T]]() {}

func TestModelsSatisfyDBModelContract(t *testing.T) {
	assertModel[models.Buyer, *models.Buyer]()
	assertModel[models.FeasibilityModel, *models.FeasibilityModel]()
	assertModel[models.FeasibilitySubModel, *models.FeasibilitySubModel]()
	assertModel[models.FileApproval, *models.FileApproval]()
	assertModel[models.Item, *models.Item]()
	assertModel[models.ItemSets, *models.ItemSets]()
	assertModel[models.RevisionLogUpdateOrder, *models.RevisionLogUpdateOrder]()
	assertModel[models.OrderBreak, *models.OrderBreak]()
	assertModel[models.OrderProjection, *models.OrderProjection]()
	assertModel[models.PI, *models.PI]()
	assertModel[models.PriceQuotation, *models.PriceQuotation]()
	assertModel[models.CostSheet, *models.CostSheet]()
	assertModel[models.Efficiency, *models.Efficiency]()
	assertModel[models.EfficiencyOther, *models.EfficiencyOther]()
	assertModel[models.ReviewInformation, *models.ReviewInformation]()
	assertModel[models.User, *models.User]()
}
