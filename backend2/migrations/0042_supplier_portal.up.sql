-- 0042_supplier_portal: backs the external supplier self-signup flow
-- (controllers/supplier_portal_controller.go). suppliers gains the
-- internal/external type (every existing row was added by staff, so it
-- backfills as internal), the link to the supplier's own login, and the
-- review fields behind POST /suppliers/:id/approve|reject. users gains the
-- counter that limits wrong OTP guesses.

ALTER TABLE public.suppliers ADD COLUMN IF NOT EXISTS supplier_type varchar(20) NOT NULL DEFAULT 'internal';
ALTER TABLE public.suppliers ADD COLUMN IF NOT EXISTS portal_user_id bigint;
ALTER TABLE public.suppliers ADD COLUMN IF NOT EXISTS rejection_reason text;
ALTER TABLE public.suppliers ADD COLUMN IF NOT EXISTS submitted_at timestamp with time zone;
ALTER TABLE public.suppliers ADD COLUMN IF NOT EXISTS reviewed_at timestamp with time zone;

CREATE INDEX IF NOT EXISTS idx_suppliers_supplier_type ON public.suppliers (supplier_type);
CREATE UNIQUE INDEX IF NOT EXISTS idx_suppliers_portal_user_id ON public.suppliers (portal_user_id);

ALTER TABLE public.suppliers DROP CONSTRAINT IF EXISTS fk_suppliers_portal_user;
ALTER TABLE public.suppliers ADD CONSTRAINT fk_suppliers_portal_user
    FOREIGN KEY (portal_user_id) REFERENCES public.users (id) ON DELETE SET NULL;

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS verification_attempts bigint NOT NULL DEFAULT 0;
