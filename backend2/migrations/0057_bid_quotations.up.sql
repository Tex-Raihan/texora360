-- 0057_bid_quotations: the Complete Bid List's quotations and the Approved
-- Quotation List (models/bid_quotation.go).
--   * bid_quotations — one per closed bidding event, with its approval
--     status (Sourcing → Audit → CEO).
--   * bid_quotation_awards — each USN line split between suppliers: a
--     quantity and an approved price per supplier.
--   * bid_quotation_steps — the approval timeline.
--   * bidding_events.relaunched_event_id — a closed event whose lines
--     "Re-Launch Bidding" moved into a new draft event.

ALTER TABLE public.bidding_events ADD COLUMN IF NOT EXISTS relaunched_event_id bigint;
CREATE INDEX IF NOT EXISTS idx_bidding_events_relaunched_event_id ON public.bidding_events (relaunched_event_id);

CREATE TABLE IF NOT EXISTS public.bid_quotations (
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
    code varchar(20),
    status varchar(40) NOT NULL,
    currency varchar(3),
    target_price numeric(18,4) DEFAULT 0 NOT NULL,
    sent_back_by_stage varchar(10),
    sent_back_reason text,
    submitted_at timestamp with time zone,
    submitted_by_name text,
    audit_at timestamp with time zone,
    audit_by_name text,
    ceo_at timestamp with time zone,
    ceo_by_name text,
    approved_at timestamp with time zone
);

CREATE INDEX IF NOT EXISTS idx_bid_quotations_ou_id ON public.bid_quotations (ou_id);
CREATE INDEX IF NOT EXISTS idx_bid_quotations_ou_gid ON public.bid_quotations (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bid_quotations_deleted_at ON public.bid_quotations (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bid_quotations_code ON public.bid_quotations (code);
CREATE INDEX IF NOT EXISTS idx_bid_quotations_status ON public.bid_quotations (status);
CREATE INDEX IF NOT EXISTS idx_bid_quotations_approved_at ON public.bid_quotations (approved_at);
CREATE UNIQUE INDEX IF NOT EXISTS ux_bid_quotations_event
    ON public.bid_quotations (bidding_event_id) WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS public.bid_quotation_awards (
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
    bid_quotation_id bigint NOT NULL,
    item_id bigint NOT NULL,
    supplier_id bigint NOT NULL,
    supplier_name varchar(150),
    offer_id bigint,
    qty numeric(18,4) NOT NULL,
    approved_price numeric(18,4) NOT NULL,
    value numeric(18,4) NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_bid_quotation_awards_ou_id ON public.bid_quotation_awards (ou_id);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_awards_ou_gid ON public.bid_quotation_awards (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_awards_deleted_at ON public.bid_quotation_awards (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_awards_bid_quotation_id ON public.bid_quotation_awards (bid_quotation_id);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_awards_item_id ON public.bid_quotation_awards (item_id);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_awards_supplier_id ON public.bid_quotation_awards (supplier_id);

CREATE TABLE IF NOT EXISTS public.bid_quotation_steps (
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
    bid_quotation_id bigint NOT NULL,
    action varchar(30) NOT NULL,
    from_status varchar(40),
    to_status varchar(40),
    comment text,
    target_price numeric(18,4) DEFAULT 0 NOT NULL,
    by_name text,
    by_role text,
    at timestamp with time zone NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_bid_quotation_steps_ou_id ON public.bid_quotation_steps (ou_id);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_steps_ou_gid ON public.bid_quotation_steps (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_steps_deleted_at ON public.bid_quotation_steps (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bid_quotation_steps_bid_quotation_id ON public.bid_quotation_steps (bid_quotation_id);
