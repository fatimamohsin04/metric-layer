-- RET-01 delivered_orders. Grain: one row per order month. See metrics/dictionary.csv.
CREATE VIEW m_retail_delivered_orders AS
SELECT order_month,
       COUNT(*) AS numerator,
       NULL AS denominator,
       COUNT(*) AS value
FROM int_retail_order_finance
WHERE status = 'Delivered'
GROUP BY order_month
ORDER BY order_month;
