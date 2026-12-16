-- Reverts 0068_buyer_remove_approval: back to 0067's codes and columns.
-- The approval columns come back empty, and a buyer that was Pending
-- Approval before 0068 stays Draft (that state wasn't kept). The
-- buyer:approve permission isn't restored here: the 0067-era seed
-- (internal/rbac/seed.go) re-creates it on the next start.

BEGIN;

UPDATE public.buyers SET status = '14_buyer_inactive' WHERE status = '12_buyer_inactive';
UPDATE public.buyers SET status = '13_buyer_active' WHERE status = '11_buyer_add';
ALTER TABLE public.buyers ALTER COLUMN status SET DEFAULT '10_buyer_draft';

ALTER TABLE public.buyers
    ADD COLUMN IF NOT EXISTS submitted_by_id bigint,
    ADD COLUMN IF NOT EXISTS submitted_by_name text,
    ADD COLUMN IF NOT EXISTS submitted_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS approved_by_id bigint,
    ADD COLUMN IF NOT EXISTS approved_by_name text,
    ADD COLUMN IF NOT EXISTS approved_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS pending_owner_id bigint,
    ADD COLUMN IF NOT EXISTS pending_owner_name text,
    ADD COLUMN IF NOT EXISTS pending_owner_role text,
    ADD COLUMN IF NOT EXISTS return_reason text,
    ADD COLUMN IF NOT EXISTS returned_by_name text,
    ADD COLUMN IF NOT EXISTS returned_at timestamp with time zone;

COMMIT;
