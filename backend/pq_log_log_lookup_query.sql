SELECT
    log_id,
    changed_at                                          AS "When",
    operation                                           AS "Operation",
    COALESCE(changed_by_name, 'system')                 AS "Changed By",
    changed_by_role                                     AS "Role",
    change_summary                                      AS "What Changed",
    change_reason                                       AS "Reason",

    -- row context
    pq_id                                               AS "PQ ID",
    pq_row_id                                           AS "Row ID",
    cs_id                                               AS "CS ID",
    category                                            AS "Category",
    item                                                AS "Item",
    supplier                                            AS "Supplier",

    -- before vs after
    old_status                                          AS "Status Before",
    new_status                                          AS "Status After",
    old_approved_price                                  AS "Price Before",
    new_approved_price                                  AS "Price After",

    -- technical trace
    client_query                                        AS "Query Executed",
    application_name                                    AS "Application",
    client_ip                                           AS "Client IP"

FROM price_quotations_audit_log
ORDER BY changed_at DESC;


-- audit history for a specific pq_id
SELECT * FROM price_quotations_audit_log
WHERE pq_id = <your_pq_id>
ORDER BY changed_at DESC;


-- all changes made by a specific user
SELECT * FROM price_quotations_audit_log
WHERE changed_by_user_id = '<your_user_uuid>'
ORDER BY changed_at DESC;


-- all status changes only
SELECT
    log_id,
    changed_at          AS "When",
    COALESCE(changed_by_name, 'system') AS "Changed By",
    category,
    supplier,
    old_status          AS "From Status",
    new_status          AS "To Status",
    change_reason       AS "Reason",
    client_query        AS "Query"
FROM price_quotations_audit_log
WHERE old_status IS DISTINCT FROM new_status
ORDER BY changed_at DESC;


-- all approved_price changes only
SELECT
    log_id,
    changed_at          AS "When",
    COALESCE(changed_by_name, 'system') AS "Changed By",
    category,
    supplier,
    old_approved_price  AS "Price Before",
    new_approved_price  AS "Price After",
    change_reason       AS "Reason",
    client_query        AS "Query"
FROM price_quotations_audit_log
WHERE old_approved_price IS DISTINCT FROM new_approved_price
ORDER BY changed_at DESC;


-- changes in a date range
SELECT * FROM price_quotations_audit_log
WHERE changed_at BETWEEN '2026-01-01' AND '2026-12-31'
ORDER BY changed_at DESC;


-- bulk change detection (queries that affected many rows at once)
SELECT
    client_query        AS "Query",
    changed_at::date    AS "Date",
    operation,
    COUNT(*)            AS "Rows Affected"
FROM price_quotations_audit_log
GROUP BY client_query, changed_at::date, operation
HAVING COUNT(*) > 1
ORDER BY "Rows Affected" DESC;





------------------ Audit Log Table creation ------------------

-- drop old audit table if exists
DROP TABLE IF EXISTS public.price_quotations_audit_log;

-- create professional audit log table
CREATE TABLE IF NOT EXISTS public.price_quotations_audit_log
(
    -- audit meta
    log_id              bigserial PRIMARY KEY,
    operation           text NOT NULL,              -- INSERT / UPDATE / DELETE
    changed_at          timestamp with time zone DEFAULT NOW(),
    changed_by_user_id  uuid,
    changed_by_name     text,
    changed_by_role     text,
    client_query        text,                       -- the SQL query that triggered the change
    application_name    text,                       -- pg_stat_activity application name
    client_ip           inet,                       -- client ip address

    -- row identity
    pq_row_id           bigint,
    pq_id               bigint,
    cs_id               bigint,
    item_id             bigint,
    category            text,
    item                text,
    description         text,
    supplier            text,
    supplier_id         bigint,

    -- before values
    old_status          text,
    old_approved_price  numeric,
    old_updated_at      timestamp with time zone,
    old_updated_by_name text,
    old_updated_by_role text,

    -- after values
    new_status          text,
    new_approved_price  numeric,
    new_updated_at      timestamp with time zone,
    new_updated_by_name text,
    new_updated_by_role text,

    -- what changed (human readable summary)
    change_summary      text,
    change_reason       text
);

-- index for fast lookups
CREATE INDEX idx_pq_audit_pq_id       ON public.price_quotations_audit_log(pq_id);
CREATE INDEX idx_pq_audit_pq_row_id   ON public.price_quotations_audit_log(pq_row_id);
CREATE INDEX idx_pq_audit_changed_at  ON public.price_quotations_audit_log(changed_at DESC);
CREATE INDEX idx_pq_audit_changed_by  ON public.price_quotations_audit_log(changed_by_user_id);
CREATE INDEX idx_pq_audit_operation   ON public.price_quotations_audit_log(operation);



CREATE OR REPLACE FUNCTION fn_price_quotations_audit()
RETURNS TRIGGER AS $$
DECLARE
    v_change_summary    text := '';
    v_client_query      text;
    v_application_name  text;
    v_client_ip         inet;
BEGIN
    -- capture session info
    SELECT
        query,
        application_name,
        client_addr
    INTO
        v_client_query,
        v_application_name,
        v_client_ip
    FROM pg_stat_activity
    WHERE pid = pg_backend_pid();

    IF (TG_OP = 'UPDATE') THEN

        -- build human readable change summary
        IF OLD.status IS DISTINCT FROM NEW.status THEN
            v_change_summary := v_change_summary ||
                format('STATUS: [%s] → [%s]  ', 
                    COALESCE(OLD.status, 'NULL'), 
                    COALESCE(NEW.status, 'NULL'));
        END IF;

        IF OLD.approved_price IS DISTINCT FROM NEW.approved_price THEN
            v_change_summary := v_change_summary ||
                format('APPROVED_PRICE: [%s] → [%s]  ', 
                    COALESCE(OLD.approved_price::text, 'NULL'), 
                    COALESCE(NEW.approved_price::text, 'NULL'));
        END IF;

        -- only log if something actually changed
        IF v_change_summary = '' THEN
            RETURN NEW;
        END IF;

        INSERT INTO price_quotations_audit_log (
            -- audit meta
            operation,
            changed_at,
            changed_by_user_id,
            changed_by_name,
            changed_by_role,
            client_query,
            application_name,
            client_ip,

            -- row identity
            pq_row_id,
            pq_id,
            cs_id,
            item_id,
            category,
            item,
            description,
            supplier,
            supplier_id,

            -- before
            old_status,
            old_approved_price,
            old_updated_at,
            old_updated_by_name,
            old_updated_by_role,

            -- after
            new_status,
            new_approved_price,
            new_updated_at,
            new_updated_by_name,
            new_updated_by_role,

            -- summary
            change_summary,
            change_reason
        ) VALUES (
            TG_OP,
            NOW(),
            NEW.user_id,
            NEW.updated_by_name,
            NEW.updated_by_role,
            v_client_query,
            v_application_name,
            v_client_ip,

            NEW.id,
            NEW.pq_id,
            NEW.cs_id,
            NEW.item_id,
            NEW.category,
            NEW.item,
            NEW.description,
            NEW.supplier,
            NEW.supplier_id,

            OLD.status,
            OLD.approved_price,
            OLD.updated_at,
            OLD.updated_by_name,
            OLD.updated_by_role,

            NEW.status,
            NEW.approved_price,
            NEW.updated_at,
            NEW.updated_by_name,
            NEW.updated_by_role,

            TRIM(v_change_summary),
            NEW.change_reason
        );

    ELSIF (TG_OP = 'DELETE') THEN

        v_change_summary := format(
            'ROW DELETED — last status: [%s], last approved_price: [%s]',
            COALESCE(OLD.status, 'NULL'),
            COALESCE(OLD.approved_price::text, 'NULL')
        );

        INSERT INTO price_quotations_audit_log (
            operation,
            changed_at,
            changed_by_user_id,
            changed_by_name,
            changed_by_role,
            client_query,
            application_name,
            client_ip,

            pq_row_id,
            pq_id,
            cs_id,
            item_id,
            category,
            item,
            description,
            supplier,
            supplier_id,

            old_status,
            old_approved_price,
            old_updated_at,
            old_updated_by_name,
            old_updated_by_role,

            new_status,
            new_approved_price,

            change_summary,
            change_reason
        ) VALUES (
            TG_OP,
            NOW(),
            OLD.user_id,
            OLD.updated_by_name,
            OLD.updated_by_role,
            v_client_query,
            v_application_name,
            v_client_ip,

            OLD.id,
            OLD.pq_id,
            OLD.cs_id,
            OLD.item_id,
            OLD.category,
            OLD.item,
            OLD.description,
            OLD.supplier,
            OLD.supplier_id,

            OLD.status,
            OLD.approved_price,
            OLD.updated_at,
            OLD.updated_by_name,
            OLD.updated_by_role,

            NULL,
            NULL,

            v_change_summary,
            OLD.change_reason
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;



DROP TRIGGER IF EXISTS trg_price_quotations_audit ON public.price_quotations;

CREATE TRIGGER trg_price_quotations_audit
AFTER UPDATE OR DELETE ON public.price_quotations
FOR EACH ROW
EXECUTE FUNCTION fn_price_quotations_audit();