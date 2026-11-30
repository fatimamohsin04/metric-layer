-- Reconciliation. Each metric view is recomputed straight from the raw tables (through the
-- recheck tables in _recheck_tables.sql, which do not use the staging views) and compared, grain
-- by grain and in total. A mismatch in any number, or an empty view, shows up as an offending row.

-- check: reconciles_to_raw
-- table: m_retail_delivered_orders
-- kind: reconciliation
-- expect: 0
-- note: Delivered orders per month, recomputed from the raw tables, equal the view for every month and in total.
WITH layer AS (
    SELECT CAST(order_month AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_retail_delivered_orders
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), SUM(numerator), NULL, NULL FROM m_retail_delivered_orders
), raw_base AS (
SELECT SUBSTR(o.order_date, 1, 7) AS grain, COUNT(*) AS n, NULL AS d
    FROM recheck_retail_orders o
    WHERE o.status = 'Delivered' AND EXISTS (SELECT 1 FROM recheck_retail_lines l WHERE l.order_id = o.order_id)
    GROUP BY SUBSTR(o.order_date, 1, 7)
), raw AS (
    SELECT grain, n, d, n AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), SUM(n), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_retail_delivered_orders) = 0;

-- check: reconciles_to_raw
-- table: m_retail_net_sales
-- kind: reconciliation
-- expect: 0
-- note: Net sales, sales after discount and refunds per month, recomputed from the raw tables, equal the view for every month and in total.
WITH layer AS (
    SELECT CAST(order_month AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, sales_halala AS x, refund_halala AS y FROM m_retail_net_sales
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), SUM(numerator), SUM(sales_halala), SUM(refund_halala) FROM m_retail_net_sales
), raw_base AS (
SELECT SUBSTR(o.order_date, 1, 7) AS grain,
           SUM(l.sales_halala) - SUM(COALESCE((SELECT SUM(f.amount) FROM recheck_retail_refunds f WHERE f.line_id = l.line_id), 0)) AS n, NULL AS d,
           SUM(l.sales_halala) AS x, SUM(COALESCE((SELECT SUM(f.amount) FROM recheck_retail_refunds f WHERE f.line_id = l.line_id), 0)) AS y
    FROM recheck_retail_lines l JOIN recheck_retail_orders o ON o.order_id = l.order_id
    WHERE o.status = 'Delivered'
    GROUP BY SUBSTR(o.order_date, 1, 7)
), raw AS (
    SELECT grain, n, d, n AS v, x, y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), SUM(n), SUM(x), SUM(y) FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_retail_net_sales) = 0;

-- check: reconciles_to_raw
-- table: m_retail_order_return_rate
-- kind: reconciliation
-- expect: 0
-- note: Returned orders, delivered orders and the return rate per month, recomputed from the raw tables, equal the view.
WITH layer AS (
    SELECT CAST(order_month AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_retail_order_return_rate
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), ROUND(100.0 * SUM(numerator) / SUM(denominator), 2), NULL, NULL FROM m_retail_order_return_rate
), raw_base AS (
SELECT SUBSTR(o.order_date, 1, 7) AS grain,
           SUM(CASE WHEN EXISTS (SELECT 1 FROM recheck_retail_refunds f
                                 JOIN recheck_retail_lines l2 ON l2.line_id = f.line_id
                                 WHERE l2.order_id = o.order_id) THEN 1 ELSE 0 END) AS n,
           COUNT(*) AS d
    FROM recheck_retail_orders o
    WHERE o.status = 'Delivered' AND EXISTS (SELECT 1 FROM recheck_retail_lines l WHERE l.order_id = o.order_id)
    GROUP BY SUBSTR(o.order_date, 1, 7)
), raw AS (
    SELECT grain, n, d, ROUND(100.0 * n / d, 2) AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), ROUND(100.0 * SUM(n) / SUM(d), 2), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_retail_order_return_rate) = 0;

-- check: reconciles_to_raw
-- table: m_retail_refund_value_rate
-- kind: reconciliation
-- expect: 0
-- note: Refund value, sales and the refund value rate per category, recomputed from the raw tables, equal the view.
WITH layer AS (
    SELECT CAST(category AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_retail_refund_value_rate
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), ROUND(100.0 * SUM(numerator) / SUM(denominator), 2), NULL, NULL FROM m_retail_refund_value_rate
), raw_base AS (
SELECT l.category AS grain, SUM(COALESCE((SELECT SUM(f.amount) FROM recheck_retail_refunds f WHERE f.line_id = l.line_id), 0)) AS n, SUM(l.sales_halala) AS d
    FROM recheck_retail_lines l JOIN recheck_retail_orders o ON o.order_id = l.order_id
    WHERE o.status = 'Delivered'
    GROUP BY l.category
), raw AS (
    SELECT grain, n, d, ROUND(100.0 * n / d, 2) AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), ROUND(100.0 * SUM(n) / SUM(d), 2), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_retail_refund_value_rate) = 0;

-- check: reconciles_to_raw
-- table: m_service_sla_breach_rate
-- kind: reconciliation
-- expect: 0
-- note: Breaches, eligible tickets and the breach rate per channel, recomputed from the raw tickets in epoch seconds, equal the view.
WITH layer AS (
    SELECT CAST(channel AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_service_sla_breach_rate
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), ROUND(100.0 * SUM(numerator) / SUM(denominator), 2), NULL, NULL FROM m_service_sla_breach_rate
), raw_base AS (
SELECT t.channel AS grain,
           SUM(CASE WHEN t.opened_s + t.target_s <= c.s
                     AND (t.resolved_s IS NULL OR t.resolved_s > c.s OR t.resolved_s - t.opened_s > t.target_s)
                    THEN 1 ELSE 0 END) AS n,
           SUM(CASE WHEN t.opened_s + t.target_s <= c.s THEN 1 ELSE 0 END) AS d
    FROM recheck_service_tickets t
    CROSS JOIN (SELECT CAST(strftime('%s', value) AS INTEGER) AS s FROM layer_params WHERE name = 'service_cutoff') c
    WHERE t.opened_s <= c.s
    GROUP BY t.channel
), raw AS (
    SELECT grain, n, d, ROUND(100.0 * n / d, 2) AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), ROUND(100.0 * SUM(n) / SUM(d), 2), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_service_sla_breach_rate) = 0;

-- check: reconciles_to_raw
-- table: m_service_resolved_only_breach_rate
-- kind: reconciliation
-- expect: 0
-- note: Late resolved tickets, resolved tickets and the resolved-only rate per channel, recomputed from the raw tickets, equal the view.
WITH layer AS (
    SELECT CAST(channel AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_service_resolved_only_breach_rate
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), ROUND(100.0 * SUM(numerator) / SUM(denominator), 2), NULL, NULL FROM m_service_resolved_only_breach_rate
), raw_base AS (
SELECT t.channel AS grain,
           SUM(CASE WHEN t.resolved_s <= c.s AND t.resolved_s - t.opened_s > t.target_s THEN 1 ELSE 0 END) AS n,
           SUM(CASE WHEN t.resolved_s <= c.s THEN 1 ELSE 0 END) AS d
    FROM recheck_service_tickets t
    CROSS JOIN (SELECT CAST(strftime('%s', value) AS INTEGER) AS s FROM layer_params WHERE name = 'service_cutoff') c
    WHERE t.opened_s <= c.s
    GROUP BY t.channel
), raw AS (
    SELECT grain, n, d, ROUND(100.0 * n / d, 2) AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), ROUND(100.0 * SUM(n) / SUM(d), 2), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_service_resolved_only_breach_rate) = 0;

-- check: reconciles_to_raw
-- table: m_service_open_backlog
-- kind: reconciliation
-- expect: 0
-- note: Open tickets per channel, recomputed from the raw tickets, equal the view.
WITH layer AS (
    SELECT CAST(channel AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_service_open_backlog
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), SUM(numerator), NULL, NULL FROM m_service_open_backlog
), raw_base AS (
SELECT t.channel AS grain,
           SUM(CASE WHEN t.resolved_s IS NULL OR t.resolved_s > c.s THEN 1 ELSE 0 END) AS n, NULL AS d
    FROM recheck_service_tickets t
    CROSS JOIN (SELECT CAST(strftime('%s', value) AS INTEGER) AS s FROM layer_params WHERE name = 'service_cutoff') c
    WHERE t.opened_s <= c.s
    GROUP BY t.channel
), raw AS (
    SELECT grain, n, d, n AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), SUM(n), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_service_open_backlog) = 0;

-- check: reconciles_to_raw
-- table: m_service_overdue_open_tickets
-- kind: reconciliation
-- expect: 0
-- note: Overdue open tickets per channel, recomputed from the raw tickets, equal the view.
WITH layer AS (
    SELECT CAST(channel AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_service_overdue_open_tickets
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), SUM(numerator), NULL, NULL FROM m_service_overdue_open_tickets
), raw_base AS (
SELECT t.channel AS grain,
           SUM(CASE WHEN t.opened_s + t.target_s <= c.s AND (t.resolved_s IS NULL OR t.resolved_s > c.s)
                    THEN 1 ELSE 0 END) AS n, NULL AS d
    FROM recheck_service_tickets t
    CROSS JOIN (SELECT CAST(strftime('%s', value) AS INTEGER) AS s FROM layer_params WHERE name = 'service_cutoff') c
    WHERE t.opened_s <= c.s
    GROUP BY t.channel
), raw AS (
    SELECT grain, n, d, n AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), SUM(n), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_service_overdue_open_tickets) = 0;

-- check: reconciles_to_raw
-- table: m_supplier_otif_rate
-- kind: reconciliation
-- expect: 0
-- note: OTIF orders, eligible orders and the OTIF rate (version 1) per supplier, recomputed from the raw tables, equal the view.
WITH layer AS (
    SELECT CAST(supplier AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_supplier_otif_rate
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), ROUND(100.0 * SUM(numerator) / SUM(denominator), 2), NULL, NULL FROM m_supplier_otif_rate
), raw_base AS (
WITH x AS (
    SELECT order_id, supplier, MAX(promised_at) AS last_promise,
           MIN(CASE WHEN done_at IS NOT NULL AND done_at <= promised_at THEN 1 ELSE 0 END) AS otif1,
           MIN(CASE WHEN done_at IS NOT NULL
                         AND done_at <= date(promised_at, '+' || (SELECT value FROM layer_params WHERE name = 'supplier_grace_days') || ' days')
                    THEN 1 ELSE 0 END) AS otif2,
           MAX(CASE WHEN done_at IS NULL THEN 1 ELSE 0 END) AS incomplete,
           SUM(quantity - received) AS outstanding
    FROM recheck_supplier_lines_eligible
    GROUP BY order_id, supplier
)
    SELECT supplier AS grain, SUM(otif1) AS n, COUNT(*) AS d FROM x GROUP BY supplier
), raw AS (
    SELECT grain, n, d, ROUND(100.0 * n / d, 2) AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), ROUND(100.0 * SUM(n) / SUM(d), 2), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_supplier_otif_rate) = 0;

-- check: reconciles_to_raw
-- table: m_supplier_otif_rate_v2
-- kind: reconciliation
-- expect: 0
-- note: OTIF orders, eligible orders and the OTIF rate (version 2, grace window) per supplier, recomputed from the raw tables, equal the view.
WITH layer AS (
    SELECT CAST(supplier AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_supplier_otif_rate_v2
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), ROUND(100.0 * SUM(numerator) / SUM(denominator), 2), NULL, NULL FROM m_supplier_otif_rate_v2
), raw_base AS (
WITH x AS (
    SELECT order_id, supplier, MAX(promised_at) AS last_promise,
           MIN(CASE WHEN done_at IS NOT NULL AND done_at <= promised_at THEN 1 ELSE 0 END) AS otif1,
           MIN(CASE WHEN done_at IS NOT NULL
                         AND done_at <= date(promised_at, '+' || (SELECT value FROM layer_params WHERE name = 'supplier_grace_days') || ' days')
                    THEN 1 ELSE 0 END) AS otif2,
           MAX(CASE WHEN done_at IS NULL THEN 1 ELSE 0 END) AS incomplete,
           SUM(quantity - received) AS outstanding
    FROM recheck_supplier_lines_eligible
    GROUP BY order_id, supplier
)
    SELECT supplier AS grain, SUM(otif2) AS n, COUNT(*) AS d FROM x
    WHERE date(last_promise, '+' || (SELECT value FROM layer_params WHERE name = 'supplier_grace_days') || ' days')
          <= (SELECT value FROM layer_params WHERE name = 'supplier_cutoff')
    GROUP BY supplier
), raw AS (
    SELECT grain, n, d, ROUND(100.0 * n / d, 2) AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), ROUND(100.0 * SUM(n) / SUM(d), 2), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_supplier_otif_rate_v2) = 0;

-- check: reconciles_to_raw
-- table: m_supplier_incomplete_orders
-- kind: reconciliation
-- expect: 0
-- note: Incomplete eligible orders per supplier, recomputed from the raw tables, equal the view.
WITH layer AS (
    SELECT CAST(supplier AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_supplier_incomplete_orders
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), SUM(numerator), NULL, NULL FROM m_supplier_incomplete_orders
), raw_base AS (
WITH x AS (
    SELECT order_id, supplier, MAX(promised_at) AS last_promise,
           MIN(CASE WHEN done_at IS NOT NULL AND done_at <= promised_at THEN 1 ELSE 0 END) AS otif1,
           MIN(CASE WHEN done_at IS NOT NULL
                         AND done_at <= date(promised_at, '+' || (SELECT value FROM layer_params WHERE name = 'supplier_grace_days') || ' days')
                    THEN 1 ELSE 0 END) AS otif2,
           MAX(CASE WHEN done_at IS NULL THEN 1 ELSE 0 END) AS incomplete,
           SUM(quantity - received) AS outstanding
    FROM recheck_supplier_lines_eligible
    GROUP BY order_id, supplier
)
    SELECT supplier AS grain, SUM(incomplete) AS n, NULL AS d FROM x GROUP BY supplier
), raw AS (
    SELECT grain, n, d, n AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), SUM(n), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_supplier_incomplete_orders) = 0;

-- check: reconciles_to_raw
-- table: m_supplier_outstanding_units
-- kind: reconciliation
-- expect: 0
-- note: Outstanding units per supplier, recomputed from the raw tables, equal the view.
WITH layer AS (
    SELECT CAST(supplier AS TEXT) AS grain, numerator AS n, denominator AS d, value AS v, NULL AS x, NULL AS y FROM m_supplier_outstanding_units
    UNION ALL
    SELECT 'TOTAL', SUM(numerator), SUM(denominator), SUM(numerator), NULL, NULL FROM m_supplier_outstanding_units
), raw_base AS (
WITH x AS (
    SELECT order_id, supplier, MAX(promised_at) AS last_promise,
           MIN(CASE WHEN done_at IS NOT NULL AND done_at <= promised_at THEN 1 ELSE 0 END) AS otif1,
           MIN(CASE WHEN done_at IS NOT NULL
                         AND done_at <= date(promised_at, '+' || (SELECT value FROM layer_params WHERE name = 'supplier_grace_days') || ' days')
                    THEN 1 ELSE 0 END) AS otif2,
           MAX(CASE WHEN done_at IS NULL THEN 1 ELSE 0 END) AS incomplete,
           SUM(quantity - received) AS outstanding
    FROM recheck_supplier_lines_eligible
    GROUP BY order_id, supplier
)
    SELECT supplier AS grain, SUM(outstanding) AS n, NULL AS d FROM x GROUP BY supplier
), raw AS (
    SELECT grain, n, d, n AS v, NULL AS x, NULL AS y FROM raw_base
    UNION ALL
    SELECT 'TOTAL', SUM(n), SUM(d), SUM(n), NULL, NULL FROM raw_base
)
SELECT l.grain, l.n AS layer_n, r.n AS raw_n, l.d AS layer_d, r.d AS raw_d, l.v AS layer_v, r.v AS raw_v
FROM layer l LEFT JOIN raw r ON r.grain = l.grain
WHERE r.grain IS NULL OR l.n IS NOT r.n OR l.d IS NOT r.d OR l.v IS NOT r.v OR l.x IS NOT r.x OR l.y IS NOT r.y
UNION ALL
SELECT r.grain, NULL, r.n, NULL, r.d, NULL, r.v FROM raw r LEFT JOIN layer l ON l.grain = r.grain WHERE l.grain IS NULL
UNION ALL
SELECT 'EMPTY VIEW', NULL, NULL, NULL, NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM m_supplier_outstanding_units) = 0;

-- check: recheck_refund_totals
-- table: raw_retail_refunds
-- kind: reconciliation
-- expect: 0
-- note: The recheck tables accept refunds one by one. This makes sure no line has single refunds that fit but add up to more than the line is worth; if one did, staging would have to pick which refund to keep and the recheck could not follow.
SELECT l.line_id, l.sales_halala, SUM(f.amount) AS refunded
FROM recheck_retail_refunds f JOIN recheck_retail_lines l ON l.line_id = f.line_id
GROUP BY l.line_id, l.sales_halala HAVING SUM(f.amount) > l.sales_halala;

-- check: recheck_receipt_totals
-- table: raw_supplier_receipts
-- kind: reconciliation
-- expect: 0
-- note: Same idea for receipts: no line has single receipts that fit but add up to more than the ordered quantity.
SELECT l.line_id, l.quantity, SUM(r.quantity) AS received
FROM recheck_supplier_receipts r JOIN recheck_supplier_lines l ON l.line_id = r.line_id
GROUP BY l.line_id, l.quantity HAVING SUM(r.quantity) > l.quantity;
