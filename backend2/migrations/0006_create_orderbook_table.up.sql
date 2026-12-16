-- 0006_create_orderbook_table: creates the orderbook table backing
-- models.OrderBook (models/orderbook.go), plus adds Buyer.Brand
-- (a plain string column on the buyer master record, separate from the
-- existing buyer_brands child grid table).

ALTER TABLE public.buyers ADD COLUMN IF NOT EXISTS brand text;

CREATE TABLE public.orderbook (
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
    buyer_id bigint,
    buyer_name text,
    brand text,
    style_num text,
    factory text,
    planed_line bigint,
    fob numeric,
    smv numeric,
    cm numeric,
    department text,
    size text,
    colour text
);

CREATE INDEX idx_orderbook_ou_id ON public.orderbook (ou_id);
CREATE INDEX idx_orderbook_deleted_at ON public.orderbook (deleted_at);
CREATE INDEX idx_orderbook_buyer_id ON public.orderbook (buyer_id);
CREATE INDEX idx_orderbook_style_num ON public.orderbook (style_num);
