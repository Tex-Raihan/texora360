package controllers

import (
	"github.com/gin-gonic/gin"
)

// fabric_review_query_controller.go is the Fabric Review Details page's
// "Queries with merchant" card: Consumption Control raises a query on a
// fabric line (a title — one of the line's field names, or a new one the
// user typed — and a description), the merchandiser of that cost sheet
// answers it, and the asker may then raise another.
//
// It is the same query thread Trims And Others has (models.ItemQuery, one
// row per query with its answer on it), so both screens share one table and
// the answer / read / confirm endpoints:
//
//	GET  /fabric-reviews/:id/queries   every query on fabric line :id, oldest first
//	POST /fabric-reviews/:id/queries   {title, description} — raise one
//	POST /item-queries/:id/answer      {answer, attachmentUrl?, …} — the merchandiser's answer
//	POST /item-queries/:id/read        the asker opened the answer (clears the blue dot)
//	POST /item-queries/:id/confirm     the asker accepts the answer, closing the query
//
// Governed by the cost sheet's own permissions, CAD buyer assignments
// included (loadFabricReviewLine): reading, raising and answering a query
// need view on the sheet, like Trims And Others.

// GetFabricReviewQueries handles GET /api/v0.1/fabric-reviews/:id/queries
// — every query raised on fabric line :id (the details page's itemId),
// oldest first, as {items: [ItemQueryDTO]}. 404 when :id is not a visible
// fabric line.
func GetFabricReviewQueries(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	item, _, _, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	writeItemQueries(c, item.ID)
}

// CreateFabricReviewQuery handles POST /api/v0.1/fabric-reviews/:id/queries
// — raises a query on fabric line :id for the cost sheet's merchandiser.
// Body {title, description}, both required; answers 201 with the query.
func CreateFabricReviewQuery(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	req, ok := bindItemQueryCreate(c)
	if !ok {
		return
	}
	item, _, _, ok := loadFabricReviewLine(c, claims, id)
	if !ok {
		return
	}
	createItemQuery(c, claims, item, req)
}
