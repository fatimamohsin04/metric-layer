-- SUP-02 incomplete_orders, in orders. Grain: one row per supplier.
-- Eligible orders with at least one active line not fully received by the cutoff.
CREATE VIEW m_supplier_incomplete_orders AS
SELECT supplier,
       SUM(incomplete) AS numerator,
       NULL AS denominator,
       SUM(incomplete) AS value
FROM int_supplier_order_status
GROUP BY supplier
ORDER BY supplier;
