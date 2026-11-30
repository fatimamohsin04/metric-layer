-- Shape of the metric views: one row per grain value, and rates that make sense.

-- check: grain_is_unique
-- table: m_retail_delivered_orders
-- kind: grain
-- expect: 0
-- note: The view has one row per order_month and is not empty.
SELECT order_month, COUNT(*) AS rows_for_grain FROM m_retail_delivered_orders GROUP BY order_month HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_retail_delivered_orders) = 0;

-- check: grain_is_unique
-- table: m_retail_net_sales
-- kind: grain
-- expect: 0
-- note: The view has one row per order_month and is not empty.
SELECT order_month, COUNT(*) AS rows_for_grain FROM m_retail_net_sales GROUP BY order_month HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_retail_net_sales) = 0;

-- check: grain_is_unique
-- table: m_retail_order_return_rate
-- kind: grain
-- expect: 0
-- note: The view has one row per order_month and is not empty.
SELECT order_month, COUNT(*) AS rows_for_grain FROM m_retail_order_return_rate GROUP BY order_month HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_retail_order_return_rate) = 0;

-- check: grain_is_unique
-- table: m_retail_refund_value_rate
-- kind: grain
-- expect: 0
-- note: The view has one row per category and is not empty.
SELECT category, COUNT(*) AS rows_for_grain FROM m_retail_refund_value_rate GROUP BY category HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_retail_refund_value_rate) = 0;

-- check: grain_is_unique
-- table: m_service_sla_breach_rate
-- kind: grain
-- expect: 0
-- note: The view has one row per channel and is not empty.
SELECT channel, COUNT(*) AS rows_for_grain FROM m_service_sla_breach_rate GROUP BY channel HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_service_sla_breach_rate) = 0;

-- check: grain_is_unique
-- table: m_service_resolved_only_breach_rate
-- kind: grain
-- expect: 0
-- note: The view has one row per channel and is not empty.
SELECT channel, COUNT(*) AS rows_for_grain FROM m_service_resolved_only_breach_rate GROUP BY channel HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_service_resolved_only_breach_rate) = 0;

-- check: grain_is_unique
-- table: m_service_open_backlog
-- kind: grain
-- expect: 0
-- note: The view has one row per channel and is not empty.
SELECT channel, COUNT(*) AS rows_for_grain FROM m_service_open_backlog GROUP BY channel HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_service_open_backlog) = 0;

-- check: grain_is_unique
-- table: m_service_overdue_open_tickets
-- kind: grain
-- expect: 0
-- note: The view has one row per channel and is not empty.
SELECT channel, COUNT(*) AS rows_for_grain FROM m_service_overdue_open_tickets GROUP BY channel HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_service_overdue_open_tickets) = 0;

-- check: grain_is_unique
-- table: m_supplier_otif_rate
-- kind: grain
-- expect: 0
-- note: The view has one row per supplier and is not empty.
SELECT supplier, COUNT(*) AS rows_for_grain FROM m_supplier_otif_rate GROUP BY supplier HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_supplier_otif_rate) = 0;

-- check: grain_is_unique
-- table: m_supplier_otif_rate_v2
-- kind: grain
-- expect: 0
-- note: The view has one row per supplier and is not empty.
SELECT supplier, COUNT(*) AS rows_for_grain FROM m_supplier_otif_rate_v2 GROUP BY supplier HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_supplier_otif_rate_v2) = 0;

-- check: grain_is_unique
-- table: m_supplier_incomplete_orders
-- kind: grain
-- expect: 0
-- note: The view has one row per supplier and is not empty.
SELECT supplier, COUNT(*) AS rows_for_grain FROM m_supplier_incomplete_orders GROUP BY supplier HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_supplier_incomplete_orders) = 0;

-- check: grain_is_unique
-- table: m_supplier_outstanding_units
-- kind: grain
-- expect: 0
-- note: The view has one row per supplier and is not empty.
SELECT supplier, COUNT(*) AS rows_for_grain FROM m_supplier_outstanding_units GROUP BY supplier HAVING COUNT(*) > 1
UNION ALL
SELECT 'EMPTY VIEW', 0 WHERE (SELECT COUNT(*) FROM m_supplier_outstanding_units) = 0;

-- check: rates_are_between_0_and_100
-- table: metric_views
-- kind: range
-- expect: 0
-- note: In every rate view the numerator is not above the denominator, the denominator is above zero and the value lies between 0 and 100.
SELECT 'm_retail_order_return_rate' AS view_name, CAST(order_month AS TEXT) AS grain, numerator, denominator, value FROM m_retail_order_return_rate
WHERE value < 0 OR value > 100 OR numerator > denominator OR denominator <= 0 OR numerator < 0
UNION ALL
SELECT 'm_retail_refund_value_rate' AS view_name, CAST(category AS TEXT) AS grain, numerator, denominator, value FROM m_retail_refund_value_rate
WHERE value < 0 OR value > 100 OR numerator > denominator OR denominator <= 0 OR numerator < 0
UNION ALL
SELECT 'm_service_sla_breach_rate' AS view_name, CAST(channel AS TEXT) AS grain, numerator, denominator, value FROM m_service_sla_breach_rate
WHERE value < 0 OR value > 100 OR numerator > denominator OR denominator <= 0 OR numerator < 0
UNION ALL
SELECT 'm_service_resolved_only_breach_rate' AS view_name, CAST(channel AS TEXT) AS grain, numerator, denominator, value FROM m_service_resolved_only_breach_rate
WHERE value < 0 OR value > 100 OR numerator > denominator OR denominator <= 0 OR numerator < 0
UNION ALL
SELECT 'm_supplier_otif_rate' AS view_name, CAST(supplier AS TEXT) AS grain, numerator, denominator, value FROM m_supplier_otif_rate
WHERE value < 0 OR value > 100 OR numerator > denominator OR denominator <= 0 OR numerator < 0
UNION ALL
SELECT 'm_supplier_otif_rate_v2' AS view_name, CAST(supplier AS TEXT) AS grain, numerator, denominator, value FROM m_supplier_otif_rate_v2
WHERE value < 0 OR value > 100 OR numerator > denominator OR denominator <= 0 OR numerator < 0;
