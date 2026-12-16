-- 0013_create_po_orderbook_table: creates the po_orderbook table backing
-- models.PoOrderBook (models/po_orderbook.go) — a purchase-order row tied
-- to one orderbook row (order_book_id), carrying its own buyer reference,
-- PO number/destination/dates, PO sheet + sales contract file URLs, and a
-- colour x size x qty booking matrix stored as jsonb (same convention as
-- orderbook.size/colour, see 0012_orderbook_size_colour_arrays).

CREATE TABLE public.po_orderbook (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL,
    ou_name text,
    ou_gid bigint,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1,
    change_reason text,
    order_book_id bigint NOT NULL,
    buyer_id bigint,
    buyer_name text,
    po_number text,
    destination text,
    pcd text,
    ship_date text,
    po_sheet text,
    sales_contract_number text,
    sales_contract text,
    matrix jsonb
);

CREATE INDEX idx_po_orderbook_ou_id ON public.po_orderbook (ou_id);
CREATE INDEX idx_po_orderbook_deleted_at ON public.po_orderbook (deleted_at);
CREATE INDEX idx_po_orderbook_order_book_id ON public.po_orderbook (order_book_id);
CREATE INDEX idx_po_orderbook_buyer_id ON public.po_orderbook (buyer_id);
CREATE INDEX idx_po_orderbook_buyer_name ON public.po_orderbook (buyer_name);
CREATE INDEX idx_po_orderbook_po_number ON public.po_orderbook (po_number);
