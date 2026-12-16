-- 0059_offer_price_precision: a supplier's offer and negotiated price are kept
-- to 6 digits after the decimal point (they were 4), so a unit price such as
-- 0.056789 is saved and shown as typed.

ALTER TABLE public.bidding_offers
    ALTER COLUMN offer_price TYPE numeric(18,6),
    ALTER COLUMN negotiated_price TYPE numeric(18,6);

ALTER TABLE public.bidding_offer_prices
    ALTER COLUMN offer_price TYPE numeric(18,6),
    ALTER COLUMN negotiated_price TYPE numeric(18,6);

ALTER TABLE public.item_group_offers
    ALTER COLUMN offer_price TYPE numeric(18,6),
    ALTER COLUMN negotiated_price TYPE numeric(18,6);
