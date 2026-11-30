-- Change C001, 30 Nov 2026: on-time-in-full rule version 2 (SUP-01, version 2).
-- Version 1 stays in place as m_supplier_otif_rate. This file only adds a view.
--
-- Rule 2: a line is on time when it is complete (running receipts reach the ordered
-- quantity) within supplier_grace_days days after its promised date. The grace days
-- come from layer_params. An order can only be judged once its grace window has closed,
-- so it is eligible when its latest promised date plus the grace days is on or before the
-- cutoff. Every order eligible under version 2 is also eligible under version 1.
CREATE VIEW m_supplier_otif_rate_v2 AS
WITH grace AS (
    SELECT CAST(value AS INTEGER) AS days FROM layer_params WHERE name = 'supplier_grace_days'
), judged AS (
    SELECT l.order_id, l.supplier,
           MIN(CASE WHEN l.completed_at IS NOT NULL
                         AND l.completed_at <= date(l.promised_at, '+' || g.days || ' days')
                    THEN 1 ELSE 0 END) AS otif,
           MAX(l.promised_at) AS last_promise
    FROM int_supplier_line_status l
    CROSS JOIN grace g
    GROUP BY l.order_id, l.supplier
), eligible AS (
    SELECT j.*
    FROM judged j
    CROSS JOIN grace g
    WHERE date(j.last_promise, '+' || g.days || ' days')
          <= (SELECT value FROM layer_params WHERE name = 'supplier_cutoff')
)
SELECT supplier,
       SUM(otif) AS numerator,
       COUNT(*) AS denominator,
       ROUND(100.0 * SUM(otif) / COUNT(*), 2) AS value
FROM eligible
GROUP BY supplier
ORDER BY supplier;
