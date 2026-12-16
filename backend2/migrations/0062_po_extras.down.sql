DROP INDEX IF EXISTS public.ux_po_orderbook_buyer_po_number;
DROP TABLE IF EXISTS public.po_change_requests;
DROP INDEX IF EXISTS public.idx_po_orderbook_supersedes_po_id;
ALTER TABLE public.po_orderbook
    DROP COLUMN IF EXISTS po_fob,
    DROP COLUMN IF EXISTS po_qty,
    DROP COLUMN IF EXISTS po_value,
    DROP COLUMN IF EXISTS supersedes_po_id,
    DROP COLUMN IF EXISTS superseded_by_po_id,
    DROP COLUMN IF EXISTS source_file_name,
    DROP COLUMN IF EXISTS source_file_url,
    DROP COLUMN IF EXISTS ai_fields,
    DROP COLUMN IF EXISTS uploaded_by_id,
    DROP COLUMN IF EXISTS uploaded_by_name,
    DROP COLUMN IF EXISTS uploaded_at,
    DROP COLUMN IF EXISTS attachment_history;
