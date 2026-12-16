DROP INDEX IF EXISTS idx_order_projections_type;

ALTER TABLE order_projections
  DROP COLUMN IF EXISTS type;
