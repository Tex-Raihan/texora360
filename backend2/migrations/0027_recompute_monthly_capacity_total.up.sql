-- 0027_recompute_monthly_capacity_total: monthly_capacity.total_monthly_capacity
-- is now computed by the backend (models.MonthlyCapacity.BeforeSave) with
-- the manpower-based formula from "Capacity Calculation.xlsx"
-- (CapacitySummary!D8-D9) instead of the frontend's machines-based one.
-- Recompute every existing row with the same formula so stored values
-- match what a re-save would produce:
--
--   manpower_per_line × sewing_lines × working_hours_day × 60 × working_days
--     × line_efficiency_pct ÷ 100
--
-- Keep in sync with models/capacity_formulas.go (MonthlyCapacityMinutes,
-- AvailableMinutes).

UPDATE public.monthly_capacity
SET total_monthly_capacity =
    manpower_per_line * sewing_lines * working_hours_day * 60 * working_days
    * line_efficiency_pct / 100;
