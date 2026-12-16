ALTER TABLE public.item_group_offers
    ALTER COLUMN offer_price TYPE numeric(18,4),
    ALTER COLUMN negotiated_price TYPE numeric(18,4);

ALTER TABLE public.bidding_offer_prices
    ALTER COLUMN offer_price TYPE numeric(18,4),
    ALTER COLUMN negotiated_price TYPE numeric(18,4);

ALTER TABLE public.bidding_offers
    ALTER COLUMN offer_price TYPE numeric(18,4),
    ALTER COLUMN negotiated_price TYPE numeric(18,4);
