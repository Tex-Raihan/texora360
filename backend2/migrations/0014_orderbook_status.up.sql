-- 0014_orderbook_status: adds the status column backing
-- models.OrderBook.Status (models/orderbook.go) — a string status code,
-- e.g. "20_order_draft"/"21_order_create" (see
-- texora360/lib/model/status/statusmap.dart).

ALTER TABLE public.orderbook ADD COLUMN IF NOT EXISTS status text;
