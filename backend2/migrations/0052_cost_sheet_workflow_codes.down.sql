-- No-op: the up migration switched codes on without recording what they
-- were before, so there is nothing to restore. Turn a code off on the Role
-- Permission page instead.
SELECT 1;
