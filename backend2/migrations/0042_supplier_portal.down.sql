ALTER TABLE public.users DROP COLUMN IF EXISTS verification_attempts;

ALTER TABLE public.suppliers DROP CONSTRAINT IF EXISTS fk_suppliers_portal_user;
DROP INDEX IF EXISTS public.idx_suppliers_portal_user_id;
DROP INDEX IF EXISTS public.idx_suppliers_supplier_type;

ALTER TABLE public.suppliers DROP COLUMN IF EXISTS reviewed_at;
ALTER TABLE public.suppliers DROP COLUMN IF EXISTS submitted_at;
ALTER TABLE public.suppliers DROP COLUMN IF EXISTS rejection_reason;
ALTER TABLE public.suppliers DROP COLUMN IF EXISTS portal_user_id;
ALTER TABLE public.suppliers DROP COLUMN IF EXISTS supplier_type;
