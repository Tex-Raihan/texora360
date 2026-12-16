DROP INDEX IF EXISTS public.idx_monthly_performance_deleted_at;
DROP INDEX IF EXISTS public.idx_monthly_performance_ou_id;
DROP INDEX IF EXISTS public.ux_monthly_performance_factory_year_month;
ALTER TABLE public.monthly_performance
    ADD CONSTRAINT ux_monthly_performance_factory_year_month UNIQUE (factory_id, year, month);
ALTER TABLE public.monthly_performance
    DROP COLUMN ou_id,
    DROP COLUMN ou_name,
    DROP COLUMN ou_gid,
    DROP COLUMN deleted_at,
    DROP COLUMN visibility,
    DROP COLUMN created_by_name,
    DROP COLUMN created_by_role,
    DROP COLUMN updated_by_name,
    DROP COLUMN updated_by_role,
    DROP COLUMN version,
    DROP COLUMN change_reason;

DROP INDEX IF EXISTS public.idx_monthly_capacity_deleted_at;
DROP INDEX IF EXISTS public.idx_monthly_capacity_ou_id;
DROP INDEX IF EXISTS public.ux_monthly_capacity_factory_year_month;
ALTER TABLE public.monthly_capacity
    ADD CONSTRAINT ux_monthly_capacity_factory_year_month UNIQUE (factory_id, year, month);
ALTER TABLE public.monthly_capacity
    DROP COLUMN ou_id,
    DROP COLUMN ou_name,
    DROP COLUMN ou_gid,
    DROP COLUMN deleted_at,
    DROP COLUMN visibility,
    DROP COLUMN created_by_name,
    DROP COLUMN created_by_role,
    DROP COLUMN updated_by_name,
    DROP COLUMN updated_by_role,
    DROP COLUMN version,
    DROP COLUMN change_reason;
