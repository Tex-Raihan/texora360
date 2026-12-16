-- IF NOT EXISTS: models.PI carries SupplierID with a gorm index tag, so a
-- database that booted with that model before this file existed already
-- has the column and idx_pi_supplier_id from AutoMigrate.
ALTER TABLE public.pi ADD COLUMN IF NOT EXISTS supplier_id bigint;
CREATE INDEX IF NOT EXISTS idx_pi_supplier_id ON public.pi (supplier_id);
