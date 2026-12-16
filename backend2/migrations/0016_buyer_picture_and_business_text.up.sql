ALTER TABLE public.buyers
    ADD COLUMN IF NOT EXISTS buyer_picture_url text NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT '11_buyer_add';

CREATE INDEX IF NOT EXISTS idx_buyers_status ON public.buyers (status);

ALTER TABLE public.buyer_business_infos
    ALTER COLUMN annual_business_turnover TYPE text
        USING annual_business_turnover::text,
    ALTER COLUMN annual_order_quantity TYPE text
        USING annual_order_quantity::text;

UPDATE public.buyer_business_infos
SET annual_business_turnover = COALESCE(annual_business_turnover, ''),
    annual_order_quantity = COALESCE(annual_order_quantity, '');

ALTER TABLE public.buyer_business_infos
    ALTER COLUMN annual_business_turnover SET DEFAULT '',
    ALTER COLUMN annual_business_turnover SET NOT NULL,
    ALTER COLUMN annual_order_quantity SET DEFAULT '',
    ALTER COLUMN annual_order_quantity SET NOT NULL;
