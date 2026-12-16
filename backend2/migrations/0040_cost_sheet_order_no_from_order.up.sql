-- 0040_cost_sheet_order_no_from_order: an order-linked cost sheet's number
-- is the ORDER's number, not one derived from the sheet's own id.
--
-- The order-book row exists first; its cost sheet row isn't created until
-- someone saves one (adds an item, etc.). Numbering the sheet by its own
-- id therefore left an order with no number of its own until that save,
-- and then with a different number from the id it was booked under — while
-- the Order Book shows that very number as the order's OAN (see
-- controllers.CostSheetOrderNo / OrderBookOAN).
--
-- This renumbers every live order-linked sheet onto its order:
-- G<yy of the ORDER's created_at>-<order id>. Development sheets (no
-- order_book_id) are untouched — they keep being numbered by their own id.
--
-- The year is taken in UTC to match costSheetOrderNoFor's createdAt.UTC().

UPDATE public.cost_sheets cs
SET order_no = 'G' || to_char(o.created_at AT TIME ZONE 'UTC', 'YY') || '-' || o.id
FROM public.orderbook o
WHERE cs.order_book_id = o.id
  AND cs.deleted_at IS NULL
  AND cs.order_no IS DISTINCT FROM
      'G' || to_char(o.created_at AT TIME ZONE 'UTC', 'YY') || '-' || o.id;
