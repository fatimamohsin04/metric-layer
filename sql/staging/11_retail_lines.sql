-- Staging for raw_retail_lines. A line is accepted only when its parent order is accepted.
-- Money is stored in integer halalas (100 halalas = SAR 1). discount_halala is the
-- discount for the whole line, not for each unit.

CREATE VIEW stg_retail_lines_checked AS
WITH conflicting AS (
    SELECT line_id
    FROM raw_retail_lines
    GROUP BY line_id
    HAVING COUNT(DISTINCT order_id || char(31) || category || char(31) || quantity || char(31)
                          || unit_price_halala || char(31) || discount_halala) > 1
), numbered AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY line_id ORDER BY _row) AS copy_no
    FROM raw_retail_lines
)
SELECT n._row, n.line_id, n.order_id, n.category, n.quantity, n.unit_price_halala, n.discount_halala,
       CASE
           WHEN TRIM(n.line_id) = '' THEN 'missing_key'
           WHEN n.line_id IN (SELECT line_id FROM conflicting) THEN 'conflicting_duplicate'
           WHEN n.copy_no > 1 THEN 'exact_duplicate'
           WHEN NOT (CAST(n.quantity AS INTEGER) || '' = n.quantity
                     AND CAST(n.unit_price_halala AS INTEGER) || '' = n.unit_price_halala
                     AND CAST(n.discount_halala AS INTEGER) || '' = n.discount_halala) THEN 'not_integer'
           WHEN n.order_id NOT IN (SELECT order_id FROM stg_retail_orders) THEN 'missing_parent_order'
           WHEN CAST(n.quantity AS INTEGER) <= 0
                OR CAST(n.unit_price_halala AS INTEGER) <= 0
                OR CAST(n.discount_halala AS INTEGER) < 0
                OR CAST(n.discount_halala AS INTEGER)
                   > CAST(n.unit_price_halala AS INTEGER) * CAST(n.quantity AS INTEGER) THEN 'invalid_amount'
           WHEN n.category NOT IN ('Home', 'Books', 'Fitness') THEN 'unknown_category'
       END AS reject_reason
FROM numbered n;

CREATE VIEW stg_retail_lines AS
SELECT line_id, order_id, category,
       CAST(quantity AS INTEGER) AS quantity,
       CAST(unit_price_halala AS INTEGER) AS unit_price_halala,
       CAST(discount_halala AS INTEGER) AS discount_halala,
       CAST(quantity AS INTEGER) * CAST(unit_price_halala AS INTEGER)
           - CAST(discount_halala AS INTEGER) AS line_sales_halala
FROM stg_retail_lines_checked
WHERE reject_reason IS NULL;
