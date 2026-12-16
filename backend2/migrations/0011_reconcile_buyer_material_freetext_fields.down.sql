-- Intentionally a no-op. These columns are owned by migration 0007 on fresh
-- databases; migration 0011 only repairs databases affected by the former
-- duplicate migration-version history.
SELECT 1;
