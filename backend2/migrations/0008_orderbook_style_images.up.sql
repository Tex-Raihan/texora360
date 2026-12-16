-- 0008_orderbook_style_images: adds the style-image upload columns backing
-- models.OrderBook.StyleImages/StyleImageThumbnails (models/orderbook.go).
-- Both are jsonb arrays of hosted WebP URLs, capped at 2 entries by
-- OrderBook.Validate() — not enforced at the DB level, same convention as
-- Buyer.RequiredCertificates (jsonb, app-validated, not a CHECK constraint).

ALTER TABLE public.orderbook ADD COLUMN IF NOT EXISTS style_images jsonb;
ALTER TABLE public.orderbook ADD COLUMN IF NOT EXISTS style_image_thumbnails jsonb;
