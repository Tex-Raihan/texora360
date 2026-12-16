package models

import "github.com/google/uuid"

type GroupItemCategory string

const (
	GroupItemCategoryFabric         GroupItemCategory = "fabric"
	GroupItemCategoryStitchingTrim  GroupItemCategory = "stitching trim"
	GroupItemCategoryPacking        GroupItemCategory = "packing"
	GroupItemCategorySubcontracting GroupItemCategory = "subcontracting"
	GroupItemCategoryOtherCharge    GroupItemCategory = "other charge"
)

type GroupItem struct {
	
	CSId         int               `json:"csId"         gorm:"uniqueIndex:uq_group_item"`
	ItemId       int               `json:"itemId"`      // soft reference to source table, NOT part of unique key
	Category     GroupItemCategory `json:"category"     gorm:"type:text;uniqueIndex:uq_group_item"`
	Item         string            `json:"item"         gorm:"uniqueIndex:uq_group_item"`
	Description  string            `json:"description"  gorm:"uniqueIndex:uq_group_item"`
	OrderNo      string            `json:"orderNo"`
	Usn          string            `json:"usn"`
	Quantity     float32           `json:"quantity"`
	QuantityUnit string            `json:"quantityUnit"`
	Consumption  float32           `json:"consumption"`
	Price        float32           `json:"price"`
	Amount       float32           `json:"amount"`
	Buyer        string            `json:"buyer"`
	Source       string            `json:"source"`
	Style        string            `json:"style"`
	Submitdate   string            `json:"submitdate"`
	Pcddate      string            `json:"pcddate"`
	Shipdate     string            `json:"shipdate"`
	Status       string            `json:"status"       gorm:"default:working_on"`
	ItemStatus   string            `json:"itemStatus"`
	BaseModel
}

func (p GroupItem) SetUserId(id uuid.UUID) {
	p.UserId = id
}


// query needed before migration -->
// – Fix order and unorder no for pending item

// SELECT *
// FROM public.fabrics
// WHERE status = 'pending'
//   AND deleted_at IS NULL
//   AND order_no IS NOT NULL
//   AND order_no != 'null'::jsonb
//   AND order_no != '[]'::jsonb
//   AND order_no != '[[]]'::jsonb
//   AND jsonb_array_length(order_no) > 0
//   AND unorder_no IS NOT NULL
//   AND unorder_no != 'null'::jsonb
//   AND unorder_no != '[]'::jsonb
//   AND unorder_no != '[[]]'::jsonb
//   AND jsonb_array_length(unorder_no) > 0;


//   UPDATE public.fabrics
// SET 
//     order_no   = '[]'::jsonb,
//     unorder_no = '[]'::jsonb
// WHERE status = 'pending' AND order_no != '[[]]'::jsonb
//   AND deleted_at IS NULL;


// – Fetch id for pending item

// SELECT *
// FROM public.fabrics
// WHERE status = 'pending'
//   AND deleted_at IS NULL
//   AND (
//     order_no = '[]'::jsonb
//     OR order_no = '[[]]'::jsonb
//   );

// – Delete wrong supplier data

// SELECT * FROM public.supplier_data_models as s 
// join packings as p on s.packing_id = p.id
// where p.status = 'pending'
