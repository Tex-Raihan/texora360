-- 0021_add_total_monthly_capacity_to_monthly_capacity: adds
-- total_monthly_capacity to monthly_capacity (models.MonthlyCapacity,
-- models/monthly_capacity.go) as a plain stored column — the frontend
-- computes it (workingDays * sewingLines * machinesPerLine *
-- workingHoursDay * 60 * lineEfficiencyPct/100) and sends it in the PUT
-- body same as every other field on this table; the backend does no
-- math, just stores and returns whatever value it's given.

ALTER TABLE public.monthly_capacity
    ADD COLUMN total_monthly_capacity numeric(14,2) NOT NULL DEFAULT 0;
