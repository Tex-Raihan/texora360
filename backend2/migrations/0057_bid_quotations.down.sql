DROP TABLE IF EXISTS public.bid_quotation_steps;
DROP TABLE IF EXISTS public.bid_quotation_awards;
DROP TABLE IF EXISTS public.bid_quotations;
DROP INDEX IF EXISTS public.idx_bidding_events_relaunched_event_id;
ALTER TABLE public.bidding_events DROP COLUMN IF EXISTS relaunched_event_id;
