-- 0017_create_order_projections_table: creates the order_projections table
-- backing models.OrderProjection (models/order_projection.go) — the
-- frontend's Order Projection list (texora360/lib/pages/dev/
-- order_projection/order_projection_page.dart): a forecast/pipeline row
-- (projection number, buyer/brand/style/product/item description,
-- allocated factory, order type, order status, quantity, PCD/delivery
-- dates, plus the costing/productivity figures shown on the grid) that
-- precedes a firm PO.

CREATE TABLE public.order_projections (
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
    projection_number text,
    buyer_id bigint,
    buyer_name text,
    brand text,
    style text,
    product text,
    item_description text,
    factory text,
    order_type text,
    order_status text,
    order_qty bigint,
    pcd_date text,
    delivery_date text,
    fob numeric,
    cm numeric,
    smv numeric,
    epm numeric,
    productivity bigint,
    machine_earning numeric
);

CREATE UNIQUE INDEX ux_order_projection_number ON public.order_projections (projection_number) WHERE deleted_at IS NULL;
CREATE INDEX idx_order_projections_ou_id ON public.order_projections (ou_id);
CREATE INDEX idx_order_projections_deleted_at ON public.order_projections (deleted_at);
CREATE INDEX idx_order_projections_buyer_id ON public.order_projections (buyer_id);
CREATE INDEX idx_order_projections_buyer_name ON public.order_projections (buyer_name);
CREATE INDEX idx_order_projections_style ON public.order_projections (style);
CREATE INDEX idx_order_projections_factory ON public.order_projections (factory);
CREATE INDEX idx_order_projections_order_type ON public.order_projections (order_type);
CREATE INDEX idx_order_projections_order_status ON public.order_projections (order_status);
