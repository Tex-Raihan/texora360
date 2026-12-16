-- 0030_item_sets_usn: Operational Breakdown rows (item_sets) get a USN
-- like every cost sheet line — O<cost sheet id>-<8 characters>, issued in
-- models.ItemSets.BeforeCreate. Existing rows are backfilled here.
ALTER TABLE public.item_sets
    ADD COLUMN usn text;

UPDATE public.item_sets
SET usn = 'O' || cost_sheet_id || '-' || upper(substr(md5(random()::text || id::text), 1, 8))
WHERE usn IS NULL;

CREATE UNIQUE INDEX idx_item_sets_usn ON public.item_sets USING btree (usn);
