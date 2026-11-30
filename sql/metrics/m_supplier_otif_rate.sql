-- SUP-01 otif_rate, version 1, in percent. Grain: one row per supplier.
-- An eligible order is on time and in full when every active line was complete on or
-- before its own promised date. Superseded by m_supplier_otif_rate_v2 (change C001);
-- kept so both versions can be reproduced.
CREATE VIEW m_supplier_otif_rate AS
SELECT supplier,
       SUM(otif) AS numerator,
       COUNT(*) AS denominator,
       ROUND(100.0 * SUM(otif) / COUNT(*), 2) AS value
FROM int_supplier_order_status
GROUP BY supplier
ORDER BY supplier;
