-- No-op: which rows had no group before the up migration isn't recorded,
-- and a row without one is only ever hidden from group-scoped roles.
SELECT 1;
