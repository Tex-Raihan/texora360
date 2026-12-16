-- 0051_bidding_offers: supplier offers on a bidding event, recorded from
-- Launch Bidding's Add Supplier popup (models/bidding_offer.go). An offer is
-- for one USN of the event (item_id) or for all of them (item_id NULL); a
-- supplier has at most one live offer per USN, or per event.

CREATE TABLE IF NOT EXISTS public.bidding_offers (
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
    bidding_event_id bigint NOT NULL,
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

CREATE INDEX IF NOT EXISTS idx_bidding_offers_ou_id ON public.bidding_offers (ou_id);
CREATE INDEX IF NOT EXISTS idx_bidding_offers_ou_gid ON public.bidding_offers (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bidding_offers_deleted_at ON public.bidding_offers (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bidding_offers_bidding_event_id ON public.bidding_offers (bidding_event_id);
CREATE INDEX IF NOT EXISTS idx_bidding_offers_item_id ON public.bidding_offers (item_id);
CREATE INDEX IF NOT EXISTS idx_bidding_offers_supplier_id ON public.bidding_offers (supplier_id);
CREATE UNIQUE INDEX IF NOT EXISTS ux_bidding_offers_supplier
    ON public.bidding_offers (bidding_event_id, supplier_id, COALESCE(item_id, 0)) WHERE deleted_at IS NULL;
