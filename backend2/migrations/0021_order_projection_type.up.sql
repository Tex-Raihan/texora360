ALTER TABLE order_projections
  ADD COLUMN IF NOT EXISTS type TEXT NOT NULL DEFAULT 'projection';

CREATE INDEX IF NOT EXISTS idx_order_projections_type
  ON order_projections (type);
