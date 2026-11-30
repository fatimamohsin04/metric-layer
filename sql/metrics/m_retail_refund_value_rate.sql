-- RET-04 refund_value_rate, in percent. Grain: one row per product category.
-- Refunded money divided by sales after discounts, delivered orders only.
CREATE VIEW m_retail_refund_value_rate AS
SELECT l.category,
       SUM(l.refund_halala) AS numerator,
       SUM(l.sales_halala) AS denominator,
       ROUND(100.0 * SUM(l.refund_halala) / NULLIF(SUM(l.sales_halala), 0), 2) AS value
FROM int_retail_line_finance l
JOIN stg_retail_orders o ON o.order_id = l.order_id
WHERE o.status = 'Delivered'
GROUP BY l.category
ORDER BY l.category;
