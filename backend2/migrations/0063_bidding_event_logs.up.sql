-- 0063_bidding_event_logs: each bidding event's on/off log — when it
-- started, every Bid Off and Bid On, and when it closed or was cancelled,
-- with who did each ("System" for a scheduled start or a deadline). The
-- Active Bids page shows it behind the (i) button by the countdown.
-- Events from before this table have no rows; the details response fills
-- in their start from bidding_events.launched_at.

CREATE TABLE IF NOT EXISTS public.bidding_event_logs (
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
    action varchar(20) NOT NULL,
    at timestamp with time zone NOT NULL,
    by_name varchar(150),
    by_role varchar(60)
);

CREATE INDEX IF NOT EXISTS idx_bidding_event_logs_ou_id ON public.bidding_event_logs (ou_id);
CREATE INDEX IF NOT EXISTS idx_bidding_event_logs_ou_gid ON public.bidding_event_logs (ou_gid);
CREATE INDEX IF NOT EXISTS idx_bidding_event_logs_deleted_at ON public.bidding_event_logs (deleted_at);
CREATE INDEX IF NOT EXISTS idx_bidding_event_logs_bidding_event_id ON public.bidding_event_logs (bidding_event_id);
