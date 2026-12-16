-- 0028_cost_sheet_order_book_link: links a cost sheet to the order-book
-- row it was started from (the Order Book's OAN link opens that order's
-- cost sheet — see controllers/cost_sheet_order_controller.go), and gives
-- item_sets the Operational Breakdown columns the Cost Details page
-- collects that it had no place for yet.

ALTER TABLE public.cost_sheets
    ADD COLUMN order_book_id bigint;

-- One live cost sheet per order: a soft-deleted sheet frees the order up
-- for a new one.
CREATE UNIQUE INDEX ux_cost_sheets_order_book_id
    ON public.cost_sheets USING btree (order_book_id)
    WHERE order_book_id IS NOT NULL AND deleted_at IS NULL;

ALTER TABLE public.item_sets
    ADD COLUMN department text,
    ADD COLUMN product_type text,
    ADD COLUMN helper_per_line numeric;
