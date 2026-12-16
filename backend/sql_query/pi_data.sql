//MARK: PI Data table space finding query
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN pi_number IS NOT NULL AND pi_number <> BTRIM(pi_number) THEN 'pi_number' END,
        CASE WHEN usn_value IS NOT NULL AND usn_value <> BTRIM(usn_value) THEN 'usn_value' END,
        CASE WHEN pi_type IS NOT NULL AND pi_type <> BTRIM(pi_type) THEN 'pi_type' END,
        CASE WHEN pi_similarity IS NOT NULL AND pi_similarity <> BTRIM(pi_similarity) THEN 'pi_similarity' END,
        CASE WHEN supplier_name IS NOT NULL AND supplier_name <> BTRIM(supplier_name) THEN 'supplier_name' END,
        CASE WHEN um IS NOT NULL AND um <> BTRIM(um) THEN 'um' END,
        CASE WHEN currency IS NOT NULL AND currency <> BTRIM(currency) THEN 'currency' END,
        CASE WHEN receive_date IS NOT NULL AND receive_date <> BTRIM(receive_date) THEN 'receive_date' END,
        CASE WHEN submit_date IS NOT NULL AND submit_date <> BTRIM(submit_date) THEN 'submit_date' END,
        CASE WHEN pi_sub_comment IS NOT NULL AND pi_sub_comment <> BTRIM(pi_sub_comment) THEN 'pi_sub_comment' END,
        CASE WHEN merchant_user_name IS NOT NULL AND merchant_user_name <> BTRIM(merchant_user_name) THEN 'merchant_user_name' END,
        CASE WHEN audit_user_name IS NOT NULL AND audit_user_name <> BTRIM(audit_user_name) THEN 'audit_user_name' END,
        CASE WHEN ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name) THEN 'ceo_user_name' END,
        CASE WHEN ceo_user_role IS NOT NULL AND ceo_user_role <> BTRIM(ceo_user_role) THEN 'ceo_user_role' END,
        CASE WHEN term IS NOT NULL AND term <> BTRIM(term) THEN 'term' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN user_name IS NOT NULL AND user_name <> BTRIM(user_name) THEN 'user_name' END,
        CASE WHEN user_role IS NOT NULL AND user_role <> BTRIM(user_role) THEN 'user_role' END,
        CASE WHEN pi_comment IS NOT NULL AND pi_comment <> BTRIM(pi_comment) THEN 'pi_comment' END,
        CASE WHEN pi_ceo_comment IS NOT NULL AND pi_ceo_comment <> BTRIM(pi_ceo_comment) THEN 'pi_ceo_comment' END,
        CASE WHEN pi_edit_date IS NOT NULL AND pi_edit_date <> BTRIM(pi_edit_date) THEN 'pi_edit_date' END,
        CASE WHEN approve_date IS NOT NULL AND approve_date <> BTRIM(approve_date) THEN 'approve_date' END,
        CASE WHEN audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date) THEN 'audit_submit_date' END
    ], NULL) AS columns_with_extra_space
FROM pi_data
WHERE deleted_at IS NULL
  AND (
        pi_number IS NOT NULL AND pi_number <> BTRIM(pi_number)
        OR usn_value IS NOT NULL AND usn_value <> BTRIM(usn_value)
        OR pi_type IS NOT NULL AND pi_type <> BTRIM(pi_type)
        OR pi_similarity IS NOT NULL AND pi_similarity <> BTRIM(pi_similarity)
        OR supplier_name IS NOT NULL AND supplier_name <> BTRIM(supplier_name)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR currency IS NOT NULL AND currency <> BTRIM(currency)
        OR receive_date IS NOT NULL AND receive_date <> BTRIM(receive_date)
        OR submit_date IS NOT NULL AND submit_date <> BTRIM(submit_date)
        OR pi_sub_comment IS NOT NULL AND pi_sub_comment <> BTRIM(pi_sub_comment)
        OR merchant_user_name IS NOT NULL AND merchant_user_name <> BTRIM(merchant_user_name)
        OR audit_user_name IS NOT NULL AND audit_user_name <> BTRIM(audit_user_name)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR ceo_user_role IS NOT NULL AND ceo_user_role <> BTRIM(ceo_user_role)
        OR term IS NOT NULL AND term <> BTRIM(term)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR user_name IS NOT NULL AND user_name <> BTRIM(user_name)
        OR user_role IS NOT NULL AND user_role <> BTRIM(user_role)
        OR pi_comment IS NOT NULL AND pi_comment <> BTRIM(pi_comment)
        OR pi_ceo_comment IS NOT NULL AND pi_ceo_comment <> BTRIM(pi_ceo_comment)
        OR pi_edit_date IS NOT NULL AND pi_edit_date <> BTRIM(pi_edit_date)
        OR approve_date IS NOT NULL AND approve_date <> BTRIM(approve_date)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
      );



//MARK: PI Data table space finding query with specific columns
UPDATE pi_data
SET
    pi_number = BTRIM(pi_number),
    usn_value = BTRIM(usn_value),
    pi_type = BTRIM(pi_type),
    pi_similarity = BTRIM(pi_similarity),
    supplier_name = BTRIM(supplier_name),
    um = BTRIM(um),
    currency = BTRIM(currency),
    receive_date = BTRIM(receive_date),
    submit_date = BTRIM(submit_date),
    pi_sub_comment = BTRIM(pi_sub_comment),
    merchant_user_name = BTRIM(merchant_user_name),
    audit_user_name = BTRIM(audit_user_name),
    ceo_user_name = BTRIM(ceo_user_name),
    ceo_user_role = BTRIM(ceo_user_role),
    term = BTRIM(term),
    status = BTRIM(status),
    user_name = BTRIM(user_name),
    user_role = BTRIM(user_role),
    pi_comment = BTRIM(pi_comment),
    pi_ceo_comment = BTRIM(pi_ceo_comment),
    pi_edit_date = BTRIM(pi_edit_date),
    approve_date = BTRIM(approve_date),
    audit_submit_date = BTRIM(audit_submit_date)
WHERE deleted_at IS NULL
  AND (
        pi_number IS NOT NULL AND pi_number <> BTRIM(pi_number)
        OR usn_value IS NOT NULL AND usn_value <> BTRIM(usn_value)
        OR pi_type IS NOT NULL AND pi_type <> BTRIM(pi_type)
        OR pi_similarity IS NOT NULL AND pi_similarity <> BTRIM(pi_similarity)
        OR supplier_name IS NOT NULL AND supplier_name <> BTRIM(supplier_name)
        OR um IS NOT NULL AND um <> BTRIM(um)
        OR currency IS NOT NULL AND currency <> BTRIM(currency)
        OR receive_date IS NOT NULL AND receive_date <> BTRIM(receive_date)
        OR submit_date IS NOT NULL AND submit_date <> BTRIM(submit_date)
        OR pi_sub_comment IS NOT NULL AND pi_sub_comment <> BTRIM(pi_sub_comment)
        OR merchant_user_name IS NOT NULL AND merchant_user_name <> BTRIM(merchant_user_name)
        OR audit_user_name IS NOT NULL AND audit_user_name <> BTRIM(audit_user_name)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR ceo_user_role IS NOT NULL AND ceo_user_role <> BTRIM(ceo_user_role)
        OR term IS NOT NULL AND term <> BTRIM(term)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR user_name IS NOT NULL AND user_name <> BTRIM(user_name)
        OR user_role IS NOT NULL AND user_role <> BTRIM(user_role)
        OR pi_comment IS NOT NULL AND pi_comment <> BTRIM(pi_comment)
        OR pi_ceo_comment IS NOT NULL AND pi_ceo_comment <> BTRIM(pi_ceo_comment)
        OR pi_edit_date IS NOT NULL AND pi_edit_date <> BTRIM(pi_edit_date)
        OR approve_date IS NOT NULL AND approve_date <> BTRIM(approve_date)
        OR audit_submit_date IS NOT NULL AND audit_submit_date <> BTRIM(audit_submit_date)
      );