ALTER TABLE public.orderbook
    ALTER COLUMN size TYPE text USING (
        CASE WHEN size IS NULL THEN NULL ELSE size ->> 0 END
    ),
    ALTER COLUMN colour TYPE text USING (
        CASE WHEN colour IS NULL THEN NULL ELSE colour ->> 0 END
    );
