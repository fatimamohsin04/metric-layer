-- Intermediate retail views. Refunds are added up per line first and lines per order
-- second, so an order with several lines or several refunds is never counted twice.

CREATE VIEW int_retail_line_finance AS
WITH refunded AS (
    SELECT line_id, SUM(refund_halala) AS refund_halala
    FROM stg_retail_refunds
    GROUP BY line_id
)
SELECT l.line_id, l.order_id, l.category,
       l.line_sales_halala AS sales_halala,
       COALESCE(r.refund_halala, 0) AS refund_halala
FROM stg_retail_lines l
LEFT JOIN refunded r ON r.line_id = l.line_id;

-- One row per accepted order that has at least one accepted line.
CREATE VIEW int_retail_order_finance AS
SELECT o.order_id, o.order_date, SUBSTR(o.order_date, 1, 7) AS order_month,
       o.city, o.channel, o.status,
       SUM(l.sales_halala) AS sales_halala,
       SUM(l.refund_halala) AS refund_halala,
       SUM(l.sales_halala - l.refund_halala) AS net_halala,
       MAX(CASE WHEN l.refund_halala > 0 THEN 1 ELSE 0 END) AS has_return
FROM stg_retail_orders o
JOIN int_retail_line_finance l ON l.order_id = o.order_id
GROUP BY o.order_id, o.order_date, o.city, o.channel, o.status;
