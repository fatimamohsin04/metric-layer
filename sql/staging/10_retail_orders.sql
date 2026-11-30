-- Staging for raw_retail_orders.
-- The "checked" view keeps every raw row and names the rule that rejected it
-- (NULL when the row is accepted). The plain view keeps accepted rows only.
-- The rules follow the cleaning step of the retail-returns-analysis project.
-- Raw columns are text and are never NULL (the loader keeps blanks as '').

CREATE VIEW stg_retail_orders_checked AS
WITH conflicting AS (
    SELECT order_id
    FROM raw_retail_orders
    GROUP BY order_id
    HAVING COUNT(DISTINCT order_date || char(31) || city || char(31) || channel || char(31) || status) > 1
), numbered AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY _row) AS copy_no
    FROM raw_retail_orders
)
SELECT n._row, n.order_id, n.order_date, n.city, n.channel, n.status,
       CASE
           WHEN TRIM(n.order_id) = '' THEN 'missing_key'
           WHEN n.order_id IN (SELECT order_id FROM conflicting) THEN 'conflicting_duplicate'
           WHEN n.copy_no > 1 THEN 'exact_duplicate'
           WHEN NOT (n.order_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                     AND date(n.order_date) = n.order_date) THEN 'invalid_date'
           WHEN n.status NOT IN ('Delivered', 'Cancelled') THEN 'unknown_status'
           WHEN n.city NOT IN ('Riyadh', 'Jeddah', 'Dammam') THEN 'unknown_city'
           WHEN n.channel NOT IN ('Web', 'Store') THEN 'unknown_channel'
       END AS reject_reason
FROM numbered n;

CREATE VIEW stg_retail_orders AS
SELECT order_id, order_date, city, channel, status
FROM stg_retail_orders_checked
WHERE reject_reason IS NULL;
