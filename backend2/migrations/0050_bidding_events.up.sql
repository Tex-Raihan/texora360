-- 0050_bidding_events: Launch Bidding (models/bidding_event.go). An item
-- group now has a status: it is "open" while USNs are added to it and
-- "bidding" once its lines are in a bidding event — a draft too, since a
-- draft reserves its lines. Only open groups take new USNs, so the
-- one-group-per-match index covers open groups only, and a USN matching a
-- group that went out to bid starts a fresh one.

ALTER TABLE public.item_groups ADD COLUMN IF NOT EXISTS status varchar(20) DEFAULT 'open' NOT NULL;
CREATE INDEX IF NOT EXISTS idx_item_groups_status ON public.item_groups (status);

DROP INDEX IF EXISTS public.ux_item_groups_match_supplier;
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_open_match
    ON public.item_groups (category, item_name_key, supplier_key) WHERE deleted_at IS NULL AND status = 'open';

CREATE TABLE IF NOT EXISTS public.bidding_events (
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
    code varchar(40),
    source varchar(20) NOT NULL,
    status varchar(20) NOT NULL,
    target_price numeric(18,4) DEFAULT 0 NOT NULL,
    currency varchar(3) NOT NULL,
    bidding_days integer NOT NULL,
    start_at timestamp with time zone,
    end_at timestamp with time zone,
    launched_at timestamp with time zone
);

CREATE INDEX IF NOT EXISTS idx_bidding_events_ou_id ON public.bidding_events (ou_id);
CREATE INDEX IF NOT EXISTS idx_bidding_events_ou_gid ON public.bidding_events (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bidding_events_deleted_at ON public.bidding_events (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bidding_events_code ON public.bidding_events (code);
CREATE INDEX IF NOT EXISTS idx_bidding_events_status ON public.bidding_events (status);
CREATE INDEX IF NOT EXISTS idx_bidding_events_start_at ON public.bidding_events (start_at);
CREATE INDEX IF NOT EXISTS idx_bidding_events_end_at ON public.bidding_events (end_at);

CREATE TABLE IF NOT EXISTS public.bidding_event_items (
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
    item_id bigint NOT NULL,
    item_group_id bigint
);

CREATE INDEX IF NOT EXISTS idx_bidding_event_items_ou_id ON public.bidding_event_items (ou_id);
CREATE INDEX IF NOT EXISTS idx_bidding_event_items_ou_gid ON public.bidding_event_items (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bidding_event_items_deleted_at ON public.bidding_event_items (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bidding_event_items_bidding_event_id ON public.bidding_event_items (bidding_event_id);
CREATE INDEX IF NOT EXISTS idx_bidding_event_items_item_group_id ON public.bidding_event_items (item_group_id);
CREATE UNIQUE INDEX IF NOT EXISTS ux_bidding_event_items_item
    ON public.bidding_event_items (item_id) WHERE deleted_at IS NULL;
