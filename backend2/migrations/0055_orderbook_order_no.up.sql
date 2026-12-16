-- 0055_orderbook_order_no: the order's own Texora number (OAN / cost sheet
-- / projection number, e.g. "G26-144") is now stored on the order.
--
-- Until now it was always derived as G<yy>-<order id>, so it couldn't keep
-- the number an order had before it was imported from an Order Book Excel
-- sheet. New orders still get G<yy>-<id> (models.OrderBook.AfterCreate),
-- or the next free number when an imported order already holds that one.
--
-- Backfill: the live cost sheet's number where one exists, otherwise the
-- derived G<yy>-<id> (UTC year, same as models.OrderBookNoFor).

ALTER TABLE public.orderbook ADD COLUMN IF NOT EXISTS order_no varchar(50) DEFAULT '' NOT NULL;

UPDATE public.orderbook o
SET order_no = COALESCE(
    (SELECT cs.order_no FROM public.cost_sheets cs
     WHERE cs.order_book_id = o.id AND cs.deleted_at IS NULL AND cs.order_no <> ''
     ORDER BY cs.id LIMIT 1),
    'G' || to_char(o.created_at AT TIME ZONE 'UTC', 'YY') || '-' || o.id)
WHERE o.order_no = '';

CREATE UNIQUE INDEX IF NOT EXISTS ux_orderbook_order_no
    ON public.orderbook (order_no) WHERE deleted_at IS NULL AND order_no <> '';
