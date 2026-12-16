-- Reverses 0001_initial_schema.up.sql. CASCADE handles the FK-dependent
-- drop order (user_products -> products/users, etc.) without needing to
-- hand-sequence it.
DROP TABLE IF EXISTS public.user_products CASCADE;
DROP TABLE IF EXISTS public.refresh_tokens CASCADE;
DROP TABLE IF EXISTS public.review_informations CASCADE;
DROP TABLE IF EXISTS public.price_quotations CASCADE;
DROP TABLE IF EXISTS public.pi CASCADE;
DROP TABLE IF EXISTS public.order_breaks CASCADE;
DROP TABLE IF EXISTS public.items CASCADE;
DROP TABLE IF EXISTS public.item_sets CASCADE;
DROP TABLE IF EXISTS public.feasibility_sub_models CASCADE;
DROP TABLE IF EXISTS public.feasibility_models CASCADE;
DROP TABLE IF EXISTS public.products CASCADE;
DROP TABLE IF EXISTS public.users CASCADE;
