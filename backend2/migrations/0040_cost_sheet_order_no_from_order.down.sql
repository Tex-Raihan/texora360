-- Puts order-linked sheets back on the old scheme: G<yy of the SHEET's
-- created_at>-<cost sheet id>, which is what AfterCreateCostSheet produced
-- before 0040.

UPDATE public.cost_sheets
SET order_no = 'G' || to_char(created_at AT TIME ZONE 'UTC', 'YY') || '-' || id
WHERE order_book_id IS NOT NULL
  AND deleted_at IS NULL;
