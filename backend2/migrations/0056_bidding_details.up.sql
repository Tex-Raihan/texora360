-- 0056_bidding_details: what the Active Bidding details page needs beyond
-- the event and its offers.
--   * bidding_events.paused_at — a live event paused by "Bid Off".
--   * bidding_offer_prices — each offer's price history (the price trend).
--   * bidding_invites — suppliers invited to an event ("System Invited
--     Supplier"); also each supplier's comment thread on the event.
--   * comment_reads — how far each user has read a record's comments.
-- Every supplier that already has an offer is invited (source 'offer'), and
-- every existing offer gets one price point at its creation time.

ALTER TABLE public.bidding_events ADD COLUMN IF NOT EXISTS paused_at timestamp with time zone;

CREATE TABLE IF NOT EXISTS public.bidding_offer_prices (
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
    offer_id bigint NOT NULL,
    supplier_id bigint NOT NULL,
    supplier_name varchar(150),
    item_id bigint,
    offer_price numeric(18,4) NOT NULL,
    negotiated_price numeric(18,4) DEFAULT 0 NOT NULL,
    recorded_at timestamp with time zone NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_bidding_offer_prices_ou_id ON public.bidding_offer_prices (ou_id);
CREATE INDEX IF NOT EXISTS idx_bidding_offer_prices_ou_gid ON public.bidding_offer_prices (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bidding_offer_prices_deleted_at ON public.bidding_offer_prices (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bidding_offer_prices_bidding_event_id ON public.bidding_offer_prices (bidding_event_id);
CREATE INDEX IF NOT EXISTS idx_bidding_offer_prices_offer_id ON public.bidding_offer_prices (offer_id);
CREATE INDEX IF NOT EXISTS idx_bidding_offer_prices_recorded_at ON public.bidding_offer_prices (recorded_at);

CREATE TABLE IF NOT EXISTS public.bidding_invites (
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
    supplier_id bigint NOT NULL,
    supplier_name varchar(150),
    source varchar(20) NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_bidding_invites_ou_id ON public.bidding_invites (ou_id);
CREATE INDEX IF NOT EXISTS idx_bidding_invites_ou_gid ON public.bidding_invites (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bidding_invites_deleted_at ON public.bidding_invites (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bidding_invites_bidding_event_id ON public.bidding_invites (bidding_event_id);
CREATE INDEX IF NOT EXISTS idx_bidding_invites_supplier_id ON public.bidding_invites (supplier_id);
CREATE UNIQUE INDEX IF NOT EXISTS ux_bidding_invites_supplier
    ON public.bidding_invites (bidding_event_id, supplier_id) WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS public.comment_reads (
    id bigserial PRIMARY KEY,
    user_id bigint NOT NULL,
    entity_type varchar(60) NOT NULL,
    entity_id bigint NOT NULL,
    last_read_at timestamp with time zone NOT NULL,
    created_at timestamp with time zone,
    updated_at timestamp with time zone
);

CREATE UNIQUE INDEX IF NOT EXISTS ux_comment_reads_user_entity
    ON public.comment_reads (user_id, entity_type, entity_id);

-- Suppliers with an offer already are invited, stamped with the event's owner.
INSERT INTO public.bidding_invites
    (ou_id, ou_name, ou_gid, created_at, updated_at, visibility, created_by_name,
     version, bidding_event_id, supplier_id, supplier_name, source)
SELECT e.ou_id, e.ou_name, e.ou_gid, MIN(o.created_at), MIN(o.created_at), true, 'System',
       1, o.bidding_event_id, o.supplier_id, MAX(o.supplier_name), 'offer'
FROM public.bidding_offers o
JOIN public.bidding_events e ON e.id = o.bidding_event_id
WHERE o.deleted_at IS NULL
  AND NOT EXISTS (
      SELECT 1 FROM public.bidding_invites i
      WHERE i.bidding_event_id = o.bidding_event_id AND i.supplier_id = o.supplier_id
        AND i.deleted_at IS NULL)
GROUP BY e.ou_id, e.ou_name, e.ou_gid, o.bidding_event_id, o.supplier_id;

-- One price point per existing offer, at its creation time.
INSERT INTO public.bidding_offer_prices
    (ou_id, ou_name, ou_gid, created_at, updated_at, visibility, created_by_name,
     version, bidding_event_id, offer_id, supplier_id, supplier_name, item_id,
     offer_price, negotiated_price, recorded_at)
SELECT o.ou_id, o.ou_name, o.ou_gid, o.created_at, o.created_at, true, 'System',
       1, o.bidding_event_id, o.id, o.supplier_id, o.supplier_name, o.item_id,
       o.offer_price, o.negotiated_price, COALESCE(o.created_at, now())
FROM public.bidding_offers o
WHERE o.deleted_at IS NULL
  AND NOT EXISTS (SELECT 1 FROM public.bidding_offer_prices p WHERE p.offer_id = o.id);
