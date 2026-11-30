-- SUP-03 outstanding_units, in units. Grain: one row per supplier.
-- Ordered quantity minus quantity received up to the cutoff, active lines of eligible orders.
CREATE VIEW m_supplier_outstanding_units AS
SELECT supplier,
       SUM(outstanding_units) AS numerator,
       NULL AS denominator,
       SUM(outstanding_units) AS value
FROM int_supplier_order_status
GROUP BY supplier
ORDER BY supplier;
