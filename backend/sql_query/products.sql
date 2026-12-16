//MARK: Products table space finding query with specific columns
SELECT
    id,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN order_no IS NOT NULL AND order_no <> BTRIM(order_no) THEN 'order_no' END,
        CASE WHEN approved_date IS NOT NULL AND approved_date <> BTRIM(approved_date) THEN 'approved_date' END,
        CASE WHEN image_path1 IS NOT NULL AND image_path1 <> BTRIM(image_path1) THEN 'image_path1' END,
        CASE WHEN sales_contract IS NOT NULL AND sales_contract <> BTRIM(sales_contract) THEN 'sales_contract' END,
        CASE WHEN image_tach IS NOT NULL AND image_tach <> BTRIM(image_tach) THEN 'image_tach' END,
        CASE WHEN buyer IS NOT NULL AND buyer <> BTRIM(buyer) THEN 'buyer' END,
        CASE WHEN style IS NOT NULL AND style <> BTRIM(style) THEN 'style' END,
        CASE WHEN season IS NOT NULL AND season <> BTRIM(season) THEN 'season' END,
        CASE WHEN item IS NOT NULL AND item <> BTRIM(item) THEN 'item' END,
        CASE WHEN plan_line_qty IS NOT NULL AND plan_line_qty <> BTRIM(plan_line_qty) THEN 'plan_line_qty' END,
        CASE WHEN shipment IS NOT NULL AND shipment <> BTRIM(shipment) THEN 'shipment' END,
        CASE WHEN pcddate IS NOT NULL AND pcddate <> BTRIM(pcddate) THEN 'pcddate' END,
        CASE WHEN podate IS NOT NULL AND podate <> BTRIM(podate) THEN 'podate' END,
        CASE WHEN assign IS NOT NULL AND assign <> BTRIM(assign) THEN 'assign' END,
        CASE WHEN status IS NOT NULL AND status <> BTRIM(status) THEN 'status' END,
        CASE WHEN qr_code_url IS NOT NULL AND qr_code_url <> BTRIM(qr_code_url) THEN 'qr_code_url' END,
        CASE WHEN comment IS NOT NULL AND comment <> BTRIM(comment) THEN 'comment' END,
        CASE WHEN ie_comment IS NOT NULL AND ie_comment <> BTRIM(ie_comment) THEN 'ie_comment' END,
        CASE WHEN audit_comment IS NOT NULL AND audit_comment <> BTRIM(audit_comment) THEN 'audit_comment' END,
        CASE WHEN ie_user_comment_name IS NOT NULL AND ie_user_comment_name <> BTRIM(ie_user_comment_name) THEN 'ie_user_comment_name' END,
        CASE WHEN audit_user_comment_name IS NOT NULL AND audit_user_comment_name <> BTRIM(audit_user_comment_name) THEN 'audit_user_comment_name' END,
        CASE WHEN ceo_user_comment_name IS NOT NULL AND ceo_user_comment_name <> BTRIM(ceo_user_comment_name) THEN 'ceo_user_comment_name' END,
        CASE WHEN ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name) THEN 'ceo_user_name' END,
        CASE WHEN submitdate IS NOT NULL AND submitdate <> BTRIM(submitdate) THEN 'submitdate' END,
        CASE WHEN image_path2 IS NOT NULL AND image_path2 <> BTRIM(image_path2) THEN 'image_path2' END,
        CASE WHEN total_color IS NOT NULL AND total_color <> BTRIM(total_color) THEN 'total_color' END,
        CASE WHEN pay_team IS NOT NULL AND pay_team <> BTRIM(pay_team) THEN 'pay_team' END,
        CASE WHEN type IS NOT NULL AND type <> BTRIM(type) THEN 'type' END
    ], NULL) AS columns_with_extra_space
FROM products
WHERE deleted_at IS NULL
  AND (
        order_no IS NOT NULL AND order_no <> BTRIM(order_no)
        OR approved_date IS NOT NULL AND approved_date <> BTRIM(approved_date)
        OR image_path1 IS NOT NULL AND image_path1 <> BTRIM(image_path1)
        OR sales_contract IS NOT NULL AND sales_contract <> BTRIM(sales_contract)
        OR image_tach IS NOT NULL AND image_tach <> BTRIM(image_tach)
        OR buyer IS NOT NULL AND buyer <> BTRIM(buyer)
        OR style IS NOT NULL AND style <> BTRIM(style)
        OR season IS NOT NULL AND season <> BTRIM(season)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR plan_line_qty IS NOT NULL AND plan_line_qty <> BTRIM(plan_line_qty)
        OR shipment IS NOT NULL AND shipment <> BTRIM(shipment)
        OR pcddate IS NOT NULL AND pcddate <> BTRIM(pcddate)
        OR podate IS NOT NULL AND podate <> BTRIM(podate)
        OR assign IS NOT NULL AND assign <> BTRIM(assign)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR qr_code_url IS NOT NULL AND qr_code_url <> BTRIM(qr_code_url)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR ie_comment IS NOT NULL AND ie_comment <> BTRIM(ie_comment)
        OR audit_comment IS NOT NULL AND audit_comment <> BTRIM(audit_comment)
        OR ie_user_comment_name IS NOT NULL AND ie_user_comment_name <> BTRIM(ie_user_comment_name)
        OR audit_user_comment_name IS NOT NULL AND audit_user_comment_name <> BTRIM(audit_user_comment_name)
        OR ceo_user_comment_name IS NOT NULL AND ceo_user_comment_name <> BTRIM(ceo_user_comment_name)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR submitdate IS NOT NULL AND submitdate <> BTRIM(submitdate)
        OR image_path2 IS NOT NULL AND image_path2 <> BTRIM(image_path2)
        OR total_color IS NOT NULL AND total_color <> BTRIM(total_color)
        OR pay_team IS NOT NULL AND pay_team <> BTRIM(pay_team)
        OR type IS NOT NULL AND type <> BTRIM(type)
      );

//MARK: Products table space deleting query with specific columns
UPDATE products
SET
    order_no = BTRIM(order_no),
    approved_date = BTRIM(approved_date),
    image_path1 = BTRIM(image_path1),
    sales_contract = BTRIM(sales_contract),
    image_tach = BTRIM(image_tach),
    buyer = BTRIM(buyer),
    style = BTRIM(style),
    season = BTRIM(season),
    item = BTRIM(item),
    plan_line_qty = BTRIM(plan_line_qty),
    shipment = BTRIM(shipment),
    pcddate = BTRIM(pcddate),
    podate = BTRIM(podate),
    assign = BTRIM(assign),
    status = BTRIM(status),
    qr_code_url = BTRIM(qr_code_url),
    comment = BTRIM(comment),
    ie_comment = BTRIM(ie_comment),
    audit_comment = BTRIM(audit_comment),
    ie_user_comment_name = BTRIM(ie_user_comment_name),
    audit_user_comment_name = BTRIM(audit_user_comment_name),
    ceo_user_comment_name = BTRIM(ceo_user_comment_name),
    ceo_user_name = BTRIM(ceo_user_name),
    submitdate = BTRIM(submitdate),
    image_path2 = BTRIM(image_path2),
    total_color = BTRIM(total_color),
    pay_team = BTRIM(pay_team),
    type = BTRIM(type)
WHERE deleted_at IS NULL
  AND (
        order_no IS NOT NULL AND order_no <> BTRIM(order_no)
        OR approved_date IS NOT NULL AND approved_date <> BTRIM(approved_date)
        OR image_path1 IS NOT NULL AND image_path1 <> BTRIM(image_path1)
        OR sales_contract IS NOT NULL AND sales_contract <> BTRIM(sales_contract)
        OR image_tach IS NOT NULL AND image_tach <> BTRIM(image_tach)
        OR buyer IS NOT NULL AND buyer <> BTRIM(buyer)
        OR style IS NOT NULL AND style <> BTRIM(style)
        OR season IS NOT NULL AND season <> BTRIM(season)
        OR item IS NOT NULL AND item <> BTRIM(item)
        OR plan_line_qty IS NOT NULL AND plan_line_qty <> BTRIM(plan_line_qty)
        OR shipment IS NOT NULL AND shipment <> BTRIM(shipment)
        OR pcddate IS NOT NULL AND pcddate <> BTRIM(pcddate)
        OR podate IS NOT NULL AND podate <> BTRIM(podate)
        OR assign IS NOT NULL AND assign <> BTRIM(assign)
        OR status IS NOT NULL AND status <> BTRIM(status)
        OR qr_code_url IS NOT NULL AND qr_code_url <> BTRIM(qr_code_url)
        OR comment IS NOT NULL AND comment <> BTRIM(comment)
        OR ie_comment IS NOT NULL AND ie_comment <> BTRIM(ie_comment)
        OR audit_comment IS NOT NULL AND audit_comment <> BTRIM(audit_comment)
        OR ie_user_comment_name IS NOT NULL AND ie_user_comment_name <> BTRIM(ie_user_comment_name)
        OR audit_user_comment_name IS NOT NULL AND audit_user_comment_name <> BTRIM(audit_user_comment_name)
        OR ceo_user_comment_name IS NOT NULL AND ceo_user_comment_name <> BTRIM(ceo_user_comment_name)
        OR ceo_user_name IS NOT NULL AND ceo_user_name <> BTRIM(ceo_user_name)
        OR submitdate IS NOT NULL AND submitdate <> BTRIM(submitdate)
        OR image_path2 IS NOT NULL AND image_path2 <> BTRIM(image_path2)
        OR total_color IS NOT NULL AND total_color <> BTRIM(total_color)
        OR pay_team IS NOT NULL AND pay_team <> BTRIM(pay_team)
        OR type IS NOT NULL AND type <> BTRIM(type)
      );