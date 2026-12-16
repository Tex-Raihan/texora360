-- load from server DB

pg_dump -h <host> -U <user> -d <db_name> -t public.products --data-only > "/home/lighthouse/Documents/product_data.sql"

-- upload loaded data in local DB
psql -h localhost -U postgres -d Loom360 --set ON_ERROR_STOP=on -f /home/lighthouse/Documents/product_data.sql