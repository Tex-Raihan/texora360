ALTER TABLE public.buyer_business_infos
    ALTER COLUMN annual_business_turnover DROP NOT NULL,
    ALTER COLUMN annual_business_turnover DROP DEFAULT,
    ALTER COLUMN annual_order_quantity DROP NOT NULL,
    ALTER COLUMN annual_order_quantity DROP DEFAULT,
    ALTER COLUMN annual_business_turnover TYPE numeric
        USING CASE
            WHEN annual_business_turnover ~ '^[-+]?[0-9]+([.][0-9]+)?$'
            THEN annual_business_turnover::numeric
            ELSE NULL
        END,
    ALTER COLUMN annual_order_quantity TYPE bigint
        USING CASE
            WHEN annual_order_quantity ~ '^[-+]?[0-9]+$'
            THEN annual_order_quantity::bigint
            ELSE NULL
        END;

DROP INDEX IF EXISTS public.idx_buyers_status;

ALTER TABLE public.buyers
    DROP COLUMN IF EXISTS status,
    DROP COLUMN IF EXISTS buyer_picture_url;
