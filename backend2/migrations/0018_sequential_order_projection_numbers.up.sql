-- Replace the old timestamp-based projection numbers with the short,
-- human-readable PN-1, PN-2, ... format. The temporary prefix prevents
-- unique-index collisions while existing rows are being renumbered.
UPDATE public.order_projections
SET projection_number = 'PN-migrate-' || id::text;

UPDATE public.order_projections
SET projection_number = 'PN-' || id::text;
