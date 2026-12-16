-- 0061_po_status: every Order Book PO gets its own approval status
-- (models/po_status.go, models/po_orderbook.go), separate from its
-- order's status: Draft → Pending Approval → Approved / Rejected, plus
-- Cancelled (and Edit Requested / Superseded for later changes).
--
--   * po_orderbook.status (29xx codes) and the decision stamps: submitted
--     / approved / rejected by + at, and Audit's comment.
--   * Existing POs are backfilled: a PO on an order still saved as a draft
--     (20/24/25/26 order codes) becomes a Draft PO; every other PO was
--     already live data and becomes Approved, so cost sheet material qty and
--     the Capacity Board keep counting it.

ALTER TABLE public.po_orderbook
    ADD COLUMN IF NOT EXISTS status varchar(50),
    ADD COLUMN IF NOT EXISTS submitted_by_id bigint,
    ADD COLUMN IF NOT EXISTS submitted_by_name text,
    ADD COLUMN IF NOT EXISTS submitted_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS approved_by_id bigint,
    ADD COLUMN IF NOT EXISTS approved_by_name text,
    ADD COLUMN IF NOT EXISTS approved_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS rejected_by_name text,
    ADD COLUMN IF NOT EXISTS rejected_at timestamp with time zone,
    ADD COLUMN IF NOT EXISTS decision_comment text;

CREATE INDEX IF NOT EXISTS idx_po_orderbook_status ON public.po_orderbook (status);

-- Backfill status for rows stored before the flow existed.
UPDATE public.po_orderbook po
SET status = CASE
        WHEN ob.status IN ('20_order_draft', '24_new_order', '25_repeat_order', '26_convert_order')
            THEN '2910_po_draft'
        ELSE '2930_po_approved'
    END
FROM public.orderbook ob
WHERE ob.id = po.order_book_id
  AND (po.status IS NULL OR po.status = '');

UPDATE public.po_orderbook
SET status = '2930_po_approved'
WHERE status IS NULL OR status = '';

-- Added without a default so the backfill above could tell old rows apart;
-- new rows start as Draft (models.PoOrderBook.Status).
ALTER TABLE public.po_orderbook ALTER COLUMN status SET DEFAULT '2910_po_draft';

UPDATE public.po_orderbook
SET approved_by_name = 'System (existing PO)',
    approved_at = COALESCE(updated_at, created_at, now())
WHERE status = '2930_po_approved' AND approved_at IS NULL;
