DROP INDEX IF EXISTS public.ux_orderbook_order_no;
ALTER TABLE public.orderbook DROP COLUMN IF EXISTS order_no;
