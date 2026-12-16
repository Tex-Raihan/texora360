-- 0060_numbered_statuses: every status starts with a number, a range of
-- its own per feature, and is listed in texora360's statusMap
-- (lib/model/status/statusmap.dart).
--
--   sourcing / price quotation (6xxx)
--     item group      open / bidding                    -> 6100_group_open / 6110_group_bidding
--     bidding event   draft / scheduled / live /        -> 6200_bid_draft / 6210_bid_scheduled /
--                     closed / cancelled                   6220_bid_live / 6230_bid_closed / 6240_bid_cancelled
--     bid quotation   00/10/15/20/30/40_bq_*            -> 6300/6310/6315/6320/6330/6340_bq_*
--                     (10/20/30/40 were buyer's, order's, supplier's and
--                     material request's numbers too)
--     USN verify      verified / merchant_verified      -> 6410_uns_verify_requested / 6420_uns_merchant_verified
--   order projection  dropped / in_discussion /         -> 2710_projection_dropped / 2720_projection_in_discussion /
--                     awaiting_po                          2730_projection_awaiting_po
--   duplicates        540_cs_revision_ceo (540 is also the Update Order CEO step) -> 502_cs_revision_ceo
--                     125_dn_submitted / 125_dn_approved (shared 125 with 125_dn_draft) -> 126 / 127
--
-- Some of these columns are added by AutoMigrate, which runs after the
-- migrations, so each update is skipped when its column is not there yet
-- (a fresh database has no rows to renumber anyway).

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

-- Item groups: the one-open-group-per-key index names the open status, so
-- it is rebuilt around the new code.
DROP INDEX IF EXISTS public.ux_item_groups_open_match;
SELECT pg_temp.renumber_status('item_groups', 'status', ARRAY[
    ['open', '6100_group_open'],
    ['bidding', '6110_group_bidding']]);
ALTER TABLE public.item_groups ALTER COLUMN status SET DEFAULT '6100_group_open';
CREATE UNIQUE INDEX IF NOT EXISTS ux_item_groups_open_match
    ON public.item_groups (category, item_name_key, supplier_key)
    WHERE deleted_at IS NULL AND status = '6100_group_open';

SELECT pg_temp.renumber_status('bidding_events', 'status', ARRAY[
    ['draft', '6200_bid_draft'],
    ['scheduled', '6210_bid_scheduled'],
    ['live', '6220_bid_live'],
    ['closed', '6230_bid_closed'],
    ['cancelled', '6240_bid_cancelled']]);

SELECT pg_temp.renumber_status(t, c, ARRAY[
    ['00_bq_bid_completed', '6300_bq_bid_completed'],
    ['10_bq_draft', '6310_bq_draft'],
    ['15_bq_sent_back', '6315_bq_sent_back'],
    ['20_bq_audit_review', '6320_bq_audit_review'],
    ['30_bq_ceo_review', '6330_bq_ceo_review'],
    ['40_bq_approved', '6340_bq_approved']])
FROM (VALUES ('bid_quotations', 'status'),
             ('bid_quotation_steps', 'from_status'),
             ('bid_quotation_steps', 'to_status')) AS cols(t, c);

SELECT pg_temp.renumber_status('items', 'verify_status', ARRAY[
    ['verified', '6410_uns_verify_requested'],
    ['merchant_verified', '6420_uns_merchant_verified']]);

SELECT pg_temp.renumber_status('order_projections', 'order_status', ARRAY[
    ['dropped', '2710_projection_dropped'],
    ['in_discussion', '2720_projection_in_discussion'],
    ['awaiting_po', '2730_projection_awaiting_po']]);

SELECT pg_temp.renumber_status(t, 'revision_status', ARRAY[
    ['540_cs_revision_ceo', '502_cs_revision_ceo']])
FROM (VALUES ('items'), ('item_sets')) AS cols(t);

-- order_breaks.status freezes the cost sheet status it was made under.
SELECT pg_temp.renumber_status(t, 'status', ARRAY[
    ['125_dn_submitted', '126_dn_submitted'],
    ['125_dn_approved', '127_dn_approved']])
FROM (VALUES ('cost_sheets'), ('order_breaks')) AS cols(t);
