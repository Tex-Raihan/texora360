-- 0018_create_monthly_capacity_and_performance: creates monthly_capacity
-- and monthly_performance, backing models.MonthlyCapacity/
-- models.MonthlyPerformance (models/monthly_capacity.go,
-- models/monthly_performance.go) — the Block Capacity / Order Projection
-- page's per-factory, per-(year, month) 12-month data-entry grids.
--
-- Both reference the EXISTING public.factories table (migration 0015 —
-- models.Factory, id/full_name/short_name) rather than a new one: the
-- spec that motivated this migration asked for a minimal
-- "factories(id, name unique)" table, but backend2 already has a
-- factories table wired into GET/POST/PATCH /factories
-- (controllers/factory_controller.go) with a richer shape (BaseModel
-- audit fields, FullName/ShortName). Standing up a second, conflicting
-- factories table would fork "which factory list is canonical" for no
-- benefit, so this reuses the existing one and treats FullName as the
-- display name. No UNIQUE constraint is added to factories.full_name
-- here — the existing table doesn't have one and altering that is a
-- separate, riskier change outside this migration's scope; say the word
-- if you want a follow-up migration to add it.
--
-- Only RAW input fields are stored — no total_capacity_min or pnl_musd
-- column; both are computed on the frontend from these rows.

CREATE TABLE public.monthly_capacity (
    id bigserial PRIMARY KEY,
    factory_id bigint NOT NULL REFERENCES public.factories(id),
    year int NOT NULL,
    month smallint NOT NULL CHECK (month BETWEEN 1 AND 12),
    working_days int NOT NULL DEFAULT 0,
    sewing_lines int NOT NULL DEFAULT 0,
    machines_per_line int NOT NULL DEFAULT 0,
    manpower_per_line int NOT NULL DEFAULT 0,
    working_hours_day numeric(5,2) NOT NULL DEFAULT 0,
    line_efficiency_pct numeric(5,2) NOT NULL DEFAULT 0,
    updated_by bigint REFERENCES public.users(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT ux_monthly_capacity_factory_year_month UNIQUE (factory_id, year, month)
);

CREATE INDEX idx_monthly_capacity_factory_year ON public.monthly_capacity (factory_id, year);

CREATE TABLE public.monthly_performance (
    id bigserial PRIMARY KEY,
    factory_id bigint NOT NULL REFERENCES public.factories(id),
    year int NOT NULL,
    month smallint NOT NULL CHECK (month BETWEEN 1 AND 12),
    utilization_pct numeric(5,2) NOT NULL DEFAULT 0,
    working_hours numeric(6,2) NOT NULL DEFAULT 0,
    epm_usd numeric(12,2) NOT NULL DEFAULT 0,
    smv numeric(8,2) NOT NULL DEFAULT 0,
    machine_earning_usd numeric(14,2) NOT NULL DEFAULT 0,
    sales_musd numeric(14,2) NOT NULL DEFAULT 0,
    cogs_musd numeric(14,2) NOT NULL DEFAULT 0,
    expense_musd numeric(14,2) NOT NULL DEFAULT 0,
    others_musd numeric(14,2) NOT NULL DEFAULT 0,
    updated_by bigint REFERENCES public.users(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT ux_monthly_performance_factory_year_month UNIQUE (factory_id, year, month)
);

CREATE INDEX idx_monthly_performance_factory_year ON public.monthly_performance (factory_id, year);
