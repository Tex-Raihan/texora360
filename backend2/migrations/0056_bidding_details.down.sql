DROP TABLE IF EXISTS public.comment_reads;
DROP TABLE IF EXISTS public.bidding_invites;
DROP TABLE IF EXISTS public.bidding_offer_prices;
ALTER TABLE public.bidding_events DROP COLUMN IF EXISTS paused_at;
