package dto

import "backend2/models"

// OrderProjectionSummaryDTO is the list-row shape for OrderProjection —
// every column shown on the frontend's Order Projection grid (projection
// number, buyer/brand/style/product/item description, allocated factory,
// order type, order status, quantity, PCD/delivery dates, and the
// costing/productivity figures), plus id/buyerId/buyerName.
type OrderProjectionSummaryDTO struct {
	ID               uint    `json:"id"`
	Version          int     `json:"version"`
	Type             string  `json:"type"`
	ProjectionNumber string  `json:"projectionNumber"`
	BuyerID          uint    `json:"buyerId"`
	BuyerName        string  `json:"buyerName"`
	Brand            string  `json:"brand"`
	BrandID          *uint   `json:"brandId"`
	Style            string  `json:"style"`
	Product          string  `json:"product"`
	ItemDescription  string  `json:"itemDescription"`
	Factory          string  `json:"factory"`
	OrderType        string  `json:"orderType"`
	OrderStatus      string  `json:"orderStatus"`
	IsCancelled      bool    `json:"isCancelled"`
	ActionStatus     string  `json:"actionStatus"`
	OrderQty         int     `json:"orderQty"`
	PcdDate          string  `json:"pcdDate"`
	DeliveryDate     string  `json:"deliveryDate"`
	Fob              float64 `json:"fob"`
	Cm               float64 `json:"cm"`
	Smv              float64 `json:"smv"`
	Epm              float64 `json:"epm"`
	Productivity     int     `json:"productivity"`
	MachineEarning   float64 `json:"machineEarning"`
}

func ToOrderProjectionSummaryDTO(o *models.OrderProjection) OrderProjectionSummaryDTO {
	return OrderProjectionSummaryDTO{
		ID:               o.ID,
		Version:          o.Version,
		Type:             string(o.Type),
		ProjectionNumber: o.ProjectionNumber,
		BuyerID:          o.BuyerID,
		BuyerName:        o.BuyerName,
		Brand:            o.Brand,
		BrandID:          o.BrandID,
		Style:            o.Style,
		Product:          o.Product,
		ItemDescription:  o.ItemDescription,
		Factory:          o.Factory,
		OrderType:        string(o.OrderType),
		OrderStatus:      string(o.OrderStatus),
		IsCancelled:      o.IsCancelled,
		ActionStatus:     o.ActionStatus,
		OrderQty:         o.OrderQty,
		PcdDate:          o.PcdDate,
		DeliveryDate:     o.DeliveryDate,
		Fob:              o.Fob,
		Cm:               o.Cm,
		Smv:              o.Smv,
		Epm:              o.Epm,
		Productivity:     o.Productivity,
		MachineEarning:   o.MachineEarning,
	}
}
