-- 0029_cost_sheet_label: the buyer brand label a cost sheet's style ships
-- under (models.CostSheet.Label), chosen on the Cost Details page.
ALTER TABLE public.cost_sheets
    ADD COLUMN label text;
