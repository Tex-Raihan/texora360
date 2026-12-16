ALTER TABLE public.item_sets
    DROP COLUMN IF EXISTS helper_per_line,
    DROP COLUMN IF EXISTS product_type,
    DROP COLUMN IF EXISTS department;

DROP INDEX IF EXISTS public.ux_cost_sheets_order_book_id;

ALTER TABLE public.cost_sheets
    DROP COLUMN IF EXISTS order_book_id;
