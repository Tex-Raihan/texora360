-- 0012_orderbook_size_colour_arrays: a style can be booked in multiple
-- sizes and colours, so orderbook.size/colour become jsonb arrays of
-- strings (models.OrderBook.Size/Colour), same convention as
-- style_images (jsonb, app-validated, not a CHECK constraint). Existing
-- single-value rows are wrapped into a one-element array so no data is
-- lost.
ALTER TABLE public.orderbook
    ALTER COLUMN size TYPE jsonb USING (
        CASE WHEN size IS NULL OR size = '' THEN NULL ELSE to_jsonb(ARRAY[size]) END
    ),
    ALTER COLUMN colour TYPE jsonb USING (
        CASE WHEN colour IS NULL OR colour = '' THEN NULL ELSE to_jsonb(ARRAY[colour]) END
    );
