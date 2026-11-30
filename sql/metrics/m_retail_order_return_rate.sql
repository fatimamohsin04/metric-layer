-- RET-03 order_return_rate, in percent. Grain: one row per order month.
-- An order counts once when at least one accepted refund exists, however small.
CREATE VIEW m_retail_order_return_rate AS
SELECT order_month,
       SUM(has_return) AS numerator,
       COUNT(*) AS denominator,
       ROUND(100.0 * SUM(has_return) / COUNT(*), 2) AS value
FROM int_retail_order_finance
WHERE status = 'Delivered'
GROUP BY order_month
ORDER BY order_month;
