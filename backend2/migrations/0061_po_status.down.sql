DROP INDEX IF EXISTS public.idx_po_orderbook_status;
ALTER TABLE public.po_orderbook
    DROP COLUMN IF EXISTS status,
    DROP COLUMN IF EXISTS submitted_by_id,
    DROP COLUMN IF EXISTS submitted_by_name,
    DROP COLUMN IF EXISTS submitted_at,
    DROP COLUMN IF EXISTS approved_by_id,
    DROP COLUMN IF EXISTS approved_by_name,
    DROP COLUMN IF EXISTS approved_at,
    DROP COLUMN IF EXISTS rejected_by_name,
    DROP COLUMN IF EXISTS rejected_at,
    DROP COLUMN IF EXISTS decision_comment;
