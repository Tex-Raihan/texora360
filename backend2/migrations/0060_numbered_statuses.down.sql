-- 0060_numbered_statuses (down): the statuses back to how they were spelled.

CREATE OR REPLACE FUNCTION pg_temp.renumber_status(tbl text, col text, pairs text[]) RETURNS void AS $$
DECLARE
    i int;
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = tbl AND column_name = col
    ) THEN
        RETURN;
    END IF;
    FOR i IN 1 .. array_length(pairs, 1) LOOP
        EXECUTE format('UPDATE public.%I SET %I = $1 WHERE %I = $2', tbl, col, col)
            USING pairs[i][2], pairs[i][1];
    END LOOP;
END
$$ LANGUAGE plpgsql;

DROP INDEX IF EXISTS public.ux_item_groups_open_match;
SELECT pg_temp.renumber_status('item_groups', 'status', ARRAY[
    ['6100_group_open', 'open'],
    ['6110_group_bidding', 'bidding']]);
ALTER TABLE public.item_groups ALTER COLUMN status SET DEFAULT 'open';
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_open_match
    ON public.item_groups (category, item_name_key, supplier_key)
    WHERE deleted_at IS NULL AND status = 'open';

SELECT pg_temp.renumber_status('bidding_events', 'status', ARRAY[
    ['6200_bid_draft', 'draft'],
    ['6210_bid_scheduled', 'scheduled'],
    ['6220_bid_live', 'live'],
    ['6230_bid_closed', 'closed'],
    ['6240_bid_cancelled', 'cancelled']]);

SELECT pg_temp.renumber_status(t, c, ARRAY[
    ['6300_bq_bid_completed', '00_bq_bid_completed'],
    ['6310_bq_draft', '10_bq_draft'],
    ['6315_bq_sent_back', '15_bq_sent_back'],
    ['6320_bq_audit_review', '20_bq_audit_review'],
    ['6330_bq_ceo_review', '30_bq_ceo_review'],
    ['6340_bq_approved', '40_bq_approved']])
FROM (VALUES ('bid_quotations', 'status'),
             ('bid_quotation_steps', 'from_status'),
             ('bid_quotation_steps', 'to_status')) AS cols(t, c);

SELECT pg_temp.renumber_status('items', 'verify_status', ARRAY[
    ['6410_uns_verify_requested', 'verified'],
    ['6420_uns_merchant_verified', 'merchant_verified']]);

SELECT pg_temp.renumber_status('order_projections', 'order_status', ARRAY[
    ['2710_projection_dropped', 'dropped'],
    ['2720_projection_in_discussion', 'in_discussion'],
    ['2730_projection_awaiting_po', 'awaiting_po']]);

SELECT pg_temp.renumber_status(t, 'revision_status', ARRAY[
    ['502_cs_revision_ceo', '540_cs_revision_ceo']])
FROM (VALUES ('items'), ('item_sets')) AS cols(t);

SELECT pg_temp.renumber_status(t, 'status', ARRAY[
    ['126_dn_submitted', '125_dn_submitted'],
    ['127_dn_approved', '125_dn_approved']])
FROM (VALUES ('cost_sheets'), ('order_breaks')) AS cols(t);
