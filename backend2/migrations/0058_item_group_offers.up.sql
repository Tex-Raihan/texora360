-- 0058_item_group_offers: supplier offers added to an Item's Groups group
-- before it goes out to bid (models/group_offer.go). They sit on the group, so
-- adding a supplier makes no bidding event and takes no bid number; they move
-- onto the event when the group is saved as a draft, scheduled or launched.

CREATE TABLE IF NOT EXISTS public.item_group_offers (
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
    version bigint DEFAULT 1 NOT NULL,
    change_reason text,
    item_group_id bigint NOT NULL,
    item_id bigint,
    supplier_id bigint NOT NULL,
    supplier_name varchar(150),
    offer_date timestamp with time zone,
    offer_price numeric(18,4) NOT NULL,
    negotiated_price numeric(18,4) DEFAULT 0 NOT NULL,
    capacity varchar(60),
    delivery_date timestamp with time zone,
    material_file_url text,
    data_sheet_url text,
    quotation_proof_url text,
    comment text
);

CREATE INDEX IF NOT EXISTS idx_item_group_offers_ou_id ON public.item_group_offers (ou_id);
CREATE INDEX IF NOT EXISTS idx_item_group_offers_ou_gid ON public.item_group_offers (ou_gid);
CREATE INDEX IF NOT EXISTS idx_item_group_offers_deleted_at ON public.item_group_offers (deleted_at);
CREATE INDEX IF NOT EXISTS idx_item_group_offers_item_group_id ON public.item_group_offers (item_group_id);
CREATE INDEX IF NOT EXISTS idx_item_group_offers_item_id ON public.item_group_offers (item_id);
CREATE INDEX IF NOT EXISTS idx_item_group_offers_supplier_id ON public.item_group_offers (supplier_id);
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_group_offers_supplier
    ON public.item_group_offers (item_group_id, supplier_id, COALESCE(item_id, 0)) WHERE deleted_at IS NULL;
