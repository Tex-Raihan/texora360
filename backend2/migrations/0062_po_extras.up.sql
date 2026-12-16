-- 0062_po_extras: the rest of the Order Book PO work on top of 0061's
-- status (models/po_orderbook.go, models/po_change_request.go):
--
--   * po_orderbook gets PO FOB / qty / value, the superseded-by links of a
--     PO number change, the AI Extract source file + uploader, and an
--     append-only history of replaced attachments.
--   * po_change_requests holds the edit requests on approved POs (qty, FOB,
--     PO number, cancellation) awaiting Audit.
--   * A partial unique index stops two live POs of one buyer sharing a PO
--     number (case- and space-insensitive). The application checks this
--     first and names the clashing PO (models.FindDuplicatePo); the index is
--     the backstop against two saves racing. If live data already holds
--     duplicates the index is skipped with a warning, so the migration never
--     fails a deploy — resolve them (cancel / delete one) and create it by
--     re-running the CREATE UNIQUE INDEX below.

ALTER TABLE public.po_orderbook
    ADD COLUMN IF NOT EXISTS po_fob numeric DEFAULT 0,
    ADD COLUMN IF NOT EXISTS po_qty bigint DEFAULT 0,
    ADD COLUMN IF NOT EXISTS po_value numeric DEFAULT 0,
    ADD COLUMN IF NOT EXISTS supersedes_po_id bigint,
    ADD COLUMN IF NOT EXISTS superseded_by_po_id bigint,
    ADD COLUMN IF NOT EXISTS source_file_name text,
    ADD COLUMN IF NOT EXISTS source_file_url text,
    ADD COLUMN IF NOT EXISTS ai_fields jsonb,
    ADD COLUMN IF NOT EXISTS uploaded_by_id bigint,
    ADD COLUMN IF NOT EXISTS uploaded_by_name text,
    ADD COLUMN IF NOT EXISTS uploaded_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS attachment_history jsonb;

CREATE INDEX IF NOT EXISTS idx_po_orderbook_supersedes_po_id ON public.po_orderbook (supersedes_po_id);

-- PO qty from the matrix: each colour row's orderQty counted once (a row is
-- colour + item; see models.PoMatrixOrderQty). po_fob starts at 0, so
-- po_value does too until a FOB is entered.
UPDATE public.po_orderbook po
SET po_qty = COALESCE((
        SELECT SUM(r.order_qty) FROM (
            SELECT DISTINCT ON (e->>'colour', COALESCE(e->>'item', ''))
                   COALESCE(NULLIF(e->>'orderQty', '')::numeric, 0)::bigint AS order_qty
            FROM jsonb_array_elements(
                CASE WHEN jsonb_typeof(po.matrix) = 'array' THEN po.matrix ELSE '[]'::jsonb END
            ) AS e
            ORDER BY e->>'colour', COALESCE(e->>'item', '')
        ) r
    ), 0),
    po_value = 0
WHERE po.matrix IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.po_change_requests (
    id bigserial PRIMARY KEY,
    ou_id bigint DEFAULT 0 NOT NULL,
    ou_name text,
    ou_gid bigint,
    created_at timestamp with time zone,
    updated_at timestamp with time zone,
    deleted_at timestamp with time zone,
    visibility boolean,
    created_by_name text,
    created_by_role text,
    updated_by_name text,
    updated_by_role text,
    version bigint DEFAULT 1 NOT NULL,
    change_reason text,
    po_id bigint NOT NULL,
    order_book_id bigint,
    buyer_id bigint,
    change_types jsonb,
    new_po_number text,
    new_po_fob numeric,
    new_matrix jsonb,
    new_po_qty bigint,
    new_po_value numeric,
    cancel boolean,
    field_diffs jsonb,
    reason text,
    warnings jsonb,
    status varchar(50) DEFAULT '2980_po_cr_pending',
    requested_by_id bigint,
    requested_by_name text,
    requested_at timestamp with time zone,
    decided_by_id bigint,
    decided_by_name text,
    decided_at timestamp with time zone,
    decision_comment text,
    result_po_id bigint
);

CREATE INDEX IF NOT EXISTS idx_po_change_requests_po_id ON public.po_change_requests (po_id);
CREATE INDEX IF NOT EXISTS idx_po_change_requests_order_book_id ON public.po_change_requests (order_book_id);
CREATE INDEX IF NOT EXISTS idx_po_change_requests_buyer_id ON public.po_change_requests (buyer_id);
CREATE INDEX IF NOT EXISTS idx_po_change_requests_status ON public.po_change_requests (status);
CREATE INDEX IF NOT EXISTS idx_po_change_requests_ou_id ON public.po_change_requests (ou_id);
CREATE INDEX IF NOT EXISTS idx_po_change_requests_deleted_at ON public.po_change_requests (deleted_at);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM public.po_orderbook
        WHERE deleted_at IS NULL
          AND status NOT IN ('2940_po_rejected', '2970_po_cancelled', '2960_po_superseded')
          AND COALESCE(TRIM(po_number), '') <> ''
        GROUP BY buyer_id, LOWER(TRIM(po_number))
        HAVING COUNT(*) > 1
    ) THEN
        RAISE WARNING 'po_orderbook already holds duplicate (buyer, PO number) pairs: ux_po_orderbook_buyer_po_number not created';
    ELSE
        CREATE UNIQUE INDEX IF NOT EXISTS ux_po_orderbook_buyer_po_number
            ON public.po_orderbook (buyer_id, LOWER(TRIM(po_number)))
            WHERE deleted_at IS NULL
              AND status NOT IN ('2940_po_rejected', '2970_po_cancelled', '2960_po_superseded')
              AND COALESCE(TRIM(po_number), '') <> '';
    END IF;
END $$;
