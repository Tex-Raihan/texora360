ALTER TABLE public.suppliers ALTER COLUMN status SET DEFAULT '10_supplier_draft';
UPDATE public.suppliers SET status = '10_supplier_draft'  WHERE status = '30_supplier_draft';
UPDATE public.suppliers SET status = '11_supplier_add'    WHERE status = '31_supplier_add';
UPDATE public.suppliers SET status = '12_supplier_active' WHERE status = '32_supplier_active';
