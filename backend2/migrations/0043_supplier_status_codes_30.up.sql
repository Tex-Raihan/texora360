-- Supplier statuses move from 10/11/12 (which overlapped the buyer codes) to 30/31/32.
ALTER TABLE public.suppliers ALTER COLUMN status SET DEFAULT '30_supplier_draft';
UPDATE public.suppliers SET status = '30_supplier_draft'  WHERE status = '10_supplier_draft';
UPDATE public.suppliers SET status = '31_supplier_add'    WHERE status = '11_supplier_add';
UPDATE public.suppliers SET status = '32_supplier_active' WHERE status = '12_supplier_active';
