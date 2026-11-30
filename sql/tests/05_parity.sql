-- Parity with the three source projects. The source projects published their own results
-- (data/reference). The layer was written separately in SQL, so agreement here shows that the
-- definitions in the dictionary are the ones those projects used. Every check expects 0.

-- check: quarantine_matches_published_retail_log
-- table: stg_quarantine
-- kind: parity
-- expect: 0
-- note: The rows this layer rejects from the retail-returns-analysis files are the same rows, with the same repeat counts, that the source project's own cleaning step rejected.
WITH mine AS (
    SELECT entity, record_key, COUNT(*) AS n FROM stg_quarantine
    WHERE source_table IN ('raw_retail_orders', 'raw_retail_lines', 'raw_retail_refunds') GROUP BY entity, record_key
), theirs AS (
    SELECT entity, record_key, COUNT(*) AS n FROM ref_quarantine
    WHERE project = 'retail-returns-analysis' GROUP BY entity, record_key
)
SELECT m.entity, m.record_key, m.n AS layer_count, t.n AS published_count
FROM mine m LEFT JOIN theirs t ON t.entity = m.entity AND t.record_key = m.record_key
WHERE t.n IS NOT m.n
UNION ALL
SELECT t.entity, t.record_key, m.n, t.n
FROM theirs t LEFT JOIN mine m ON m.entity = t.entity AND m.record_key = t.record_key
WHERE m.n IS NULL
UNION ALL
SELECT 'published log is empty', NULL, NULL, NULL
WHERE (SELECT COUNT(*) FROM ref_quarantine WHERE project = 'retail-returns-analysis') = 0;

-- check: quarantine_matches_published_service_log
-- table: stg_quarantine
-- kind: parity
-- expect: 0
-- note: The rows this layer rejects from the service-operations files are the same rows, with the same repeat counts, that the source project's own cleaning step rejected.
WITH mine AS (
    SELECT entity, record_key, COUNT(*) AS n FROM stg_quarantine
    WHERE source_table IN ('raw_service_tickets') GROUP BY entity, record_key
), theirs AS (
    SELECT entity, record_key, COUNT(*) AS n FROM ref_quarantine
    WHERE project = 'service-operations' GROUP BY entity, record_key
)
SELECT m.entity, m.record_key, m.n AS layer_count, t.n AS published_count
FROM mine m LEFT JOIN theirs t ON t.entity = m.entity AND t.record_key = m.record_key
WHERE t.n IS NOT m.n
UNION ALL
SELECT t.entity, t.record_key, m.n, t.n
FROM theirs t LEFT JOIN mine m ON m.entity = t.entity AND m.record_key = t.record_key
WHERE m.n IS NULL
UNION ALL
SELECT 'published log is empty', NULL, NULL, NULL
WHERE (SELECT COUNT(*) FROM ref_quarantine WHERE project = 'service-operations') = 0;

-- check: quarantine_matches_published_supplier_log
-- table: stg_quarantine
-- kind: parity
-- expect: 0
-- note: The rows this layer rejects from the supplier-delivery files are the same rows, with the same repeat counts, that the source project's own cleaning step rejected.
WITH mine AS (
    SELECT entity, record_key, COUNT(*) AS n FROM stg_quarantine
    WHERE source_table IN ('raw_supplier_lines', 'raw_supplier_receipts') GROUP BY entity, record_key
), theirs AS (
    SELECT entity, record_key, COUNT(*) AS n FROM ref_quarantine
    WHERE project = 'supplier-delivery' GROUP BY entity, record_key
)
SELECT m.entity, m.record_key, m.n AS layer_count, t.n AS published_count
FROM mine m LEFT JOIN theirs t ON t.entity = m.entity AND t.record_key = m.record_key
WHERE t.n IS NOT m.n
UNION ALL
SELECT t.entity, t.record_key, m.n, t.n
FROM theirs t LEFT JOIN mine m ON m.entity = t.entity AND m.record_key = t.record_key
WHERE m.n IS NULL
UNION ALL
SELECT 'published log is empty', NULL, NULL, NULL
WHERE (SELECT COUNT(*) FROM ref_quarantine WHERE project = 'supplier-delivery') = 0;

-- check: matches_published_monthly
-- table: m_retail_order_return_rate
-- kind: parity
-- expect: 0
-- note: Returned orders, delivered orders and the return rate equal the monthly table the retail source project published, month by month.
SELECT m.order_month, m.numerator AS layer_numerator, r.returned_orders AS published_returned_orders, m.denominator AS layer_denominator, r.delivered_orders AS published_delivered_orders, m.value AS layer_value, r.order_return_rate_pct AS published_order_return_rate_pct
FROM m_retail_order_return_rate m LEFT JOIN ref_retail_monthly r ON r.month = m.order_month
WHERE r.month IS NULL OR m.numerator IS NOT r.returned_orders OR m.denominator IS NOT r.delivered_orders OR ((m.value IS NULL) <> (r.order_return_rate_pct IS NULL) OR ABS(m.value - r.order_return_rate_pct) > 0.001)
UNION ALL
SELECT r.month, NULL, r.returned_orders, NULL, r.delivered_orders, NULL, r.order_return_rate_pct
FROM ref_retail_monthly r LEFT JOIN m_retail_order_return_rate m ON m.order_month = r.month
WHERE m.order_month IS NULL;

-- check: matches_published_monthly
-- table: m_retail_net_sales
-- kind: parity
-- expect: 0
-- note: Sales, refunds, net sales and the month-on-month change equal the retail source project's published monthly table.
SELECT m.order_month, m.sales_halala AS layer_sales_halala, r.sales_halala AS published_sales_halala, m.refund_halala AS layer_refund_halala, r.refund_halala AS published_refund_halala, m.numerator AS layer_numerator, r.net_halala AS published_net_halala, m.net_change_pct AS layer_net_change_pct, r.net_change_pct AS published_net_change_pct
FROM m_retail_net_sales m LEFT JOIN ref_retail_monthly r ON r.month = m.order_month
WHERE r.month IS NULL OR m.sales_halala IS NOT r.sales_halala OR m.refund_halala IS NOT r.refund_halala OR m.numerator IS NOT r.net_halala OR ((m.net_change_pct IS NULL) <> (r.net_change_pct IS NULL) OR ABS(m.net_change_pct - r.net_change_pct) > 0.001)
UNION ALL
SELECT r.month, NULL, r.sales_halala, NULL, r.refund_halala, NULL, r.net_halala, NULL, r.net_change_pct
FROM ref_retail_monthly r LEFT JOIN m_retail_net_sales m ON m.order_month = r.month
WHERE m.order_month IS NULL;

-- check: matches_published_categories
-- table: m_retail_refund_value_rate
-- kind: parity
-- expect: 0
-- note: Refund value, sales and the refund value rate equal the category table the retail source project published.
SELECT m.category, m.numerator AS layer_numerator, r.refund_halala AS published_refund_halala, m.denominator AS layer_denominator, r.sales_halala AS published_sales_halala, m.value AS layer_value, r.refund_value_rate_pct AS published_refund_value_rate_pct
FROM m_retail_refund_value_rate m LEFT JOIN ref_retail_categories r ON r.category = m.category
WHERE r.category IS NULL OR m.numerator IS NOT r.refund_halala OR m.denominator IS NOT r.sales_halala OR ((m.value IS NULL) <> (r.refund_value_rate_pct IS NULL) OR ABS(m.value - r.refund_value_rate_pct) > 0.001)
UNION ALL
SELECT r.category, NULL, r.refund_halala, NULL, r.sales_halala, NULL, r.refund_value_rate_pct
FROM ref_retail_categories r LEFT JOIN m_retail_refund_value_rate m ON m.category = r.category
WHERE m.category IS NULL;

-- check: matches_published_totals
-- table: ref_retail_totals
-- kind: parity
-- expect: 0
-- note: The layer's totals for delivered orders, sales, refunds, net sales and returned orders equal the totals the retail source project published.
SELECT 'delivered_orders' AS item, (SELECT SUM(value) FROM m_retail_delivered_orders) AS layer, delivered_orders AS published FROM ref_retail_totals
WHERE (SELECT SUM(value) FROM m_retail_delivered_orders) IS NOT delivered_orders
UNION ALL SELECT 'sales_halala', (SELECT SUM(sales_halala) FROM m_retail_net_sales), sales_halala FROM ref_retail_totals
WHERE (SELECT SUM(sales_halala) FROM m_retail_net_sales) IS NOT sales_halala
UNION ALL SELECT 'refund_halala', (SELECT SUM(refund_halala) FROM m_retail_net_sales), refund_halala FROM ref_retail_totals
WHERE (SELECT SUM(refund_halala) FROM m_retail_net_sales) IS NOT refund_halala
UNION ALL SELECT 'net_halala', (SELECT SUM(value) FROM m_retail_net_sales), net_halala FROM ref_retail_totals
WHERE (SELECT SUM(value) FROM m_retail_net_sales) IS NOT net_halala
UNION ALL SELECT 'returned_orders', (SELECT SUM(numerator) FROM m_retail_order_return_rate), returned_orders FROM ref_retail_totals
WHERE (SELECT SUM(numerator) FROM m_retail_order_return_rate) IS NOT returned_orders
UNION ALL SELECT 'published totals missing', NULL, NULL WHERE (SELECT COUNT(*) FROM ref_retail_totals) <> 1;

-- check: matches_published_channels
-- table: m_service_sla_breach_rate
-- kind: parity
-- expect: 0
-- note: Breaches, eligible tickets and the breach rate equal the channel table the service source project published.
SELECT m.channel, m.numerator AS layer_numerator, r.breaches AS published_breaches, m.denominator AS layer_denominator, r.eligible AS published_eligible, m.value AS layer_value, r.eligible_breach_pct AS published_eligible_breach_pct
FROM m_service_sla_breach_rate m LEFT JOIN ref_service_channels r ON r.channel = m.channel
WHERE r.channel IS NULL OR m.numerator IS NOT r.breaches OR m.denominator IS NOT r.eligible OR ((m.value IS NULL) <> (r.eligible_breach_pct IS NULL) OR ABS(m.value - r.eligible_breach_pct) > 0.001)
UNION ALL
SELECT r.channel, NULL, r.breaches, NULL, r.eligible, NULL, r.eligible_breach_pct
FROM ref_service_channels r LEFT JOIN m_service_sla_breach_rate m ON m.channel = r.channel
WHERE m.channel IS NULL;

-- check: matches_published_channels
-- table: m_service_resolved_only_breach_rate
-- kind: parity
-- expect: 0
-- note: Late resolved tickets, resolved tickets and the resolved-only rate equal the service source project's published table.
SELECT m.channel, m.numerator AS layer_numerator, r.late_closed AS published_late_closed, m.denominator AS layer_denominator, r.closed AS published_closed, m.value AS layer_value, r.resolved_only_breach_pct AS published_resolved_only_breach_pct
FROM m_service_resolved_only_breach_rate m LEFT JOIN ref_service_channels r ON r.channel = m.channel
WHERE r.channel IS NULL OR m.numerator IS NOT r.late_closed OR m.denominator IS NOT r.closed OR ((m.value IS NULL) <> (r.resolved_only_breach_pct IS NULL) OR ABS(m.value - r.resolved_only_breach_pct) > 0.001)
UNION ALL
SELECT r.channel, NULL, r.late_closed, NULL, r.closed, NULL, r.resolved_only_breach_pct
FROM ref_service_channels r LEFT JOIN m_service_resolved_only_breach_rate m ON m.channel = r.channel
WHERE m.channel IS NULL;

-- check: matches_published_channels
-- table: m_service_open_backlog
-- kind: parity
-- expect: 0
-- note: The open backlog equals the backlog column the service source project published.
SELECT m.channel, m.value AS layer_value, r.backlog AS published_backlog
FROM m_service_open_backlog m LEFT JOIN ref_service_channels r ON r.channel = m.channel
WHERE r.channel IS NULL OR m.value IS NOT r.backlog
UNION ALL
SELECT r.channel, NULL, r.backlog
FROM ref_service_channels r LEFT JOIN m_service_open_backlog m ON m.channel = r.channel
WHERE m.channel IS NULL;

-- check: matches_published_suppliers
-- table: m_supplier_otif_rate
-- kind: parity
-- expect: 0
-- note: OTIF orders, eligible orders and the OTIF rate (version 1) equal the supplier table the supplier source project published.
SELECT m.supplier, m.numerator AS layer_numerator, r.otif_orders AS published_otif_orders, m.denominator AS layer_denominator, r.eligible_orders AS published_eligible_orders, m.value AS layer_value, r.otif_pct AS published_otif_pct
FROM m_supplier_otif_rate m LEFT JOIN ref_supplier_otif r ON r.supplier = m.supplier
WHERE r.supplier IS NULL OR m.numerator IS NOT r.otif_orders OR m.denominator IS NOT r.eligible_orders OR ((m.value IS NULL) <> (r.otif_pct IS NULL) OR ABS(m.value - r.otif_pct) > 0.001)
UNION ALL
SELECT r.supplier, NULL, r.otif_orders, NULL, r.eligible_orders, NULL, r.otif_pct
FROM ref_supplier_otif r LEFT JOIN m_supplier_otif_rate m ON m.supplier = r.supplier
WHERE m.supplier IS NULL;

-- check: matches_published_suppliers
-- table: m_supplier_incomplete_orders
-- kind: parity
-- expect: 0
-- note: Incomplete orders equal the supplier source project's published column.
SELECT m.supplier, m.value AS layer_value, r.incomplete_orders AS published_incomplete_orders
FROM m_supplier_incomplete_orders m LEFT JOIN ref_supplier_otif r ON r.supplier = m.supplier
WHERE r.supplier IS NULL OR m.value IS NOT r.incomplete_orders
UNION ALL
SELECT r.supplier, NULL, r.incomplete_orders
FROM ref_supplier_otif r LEFT JOIN m_supplier_incomplete_orders m ON m.supplier = r.supplier
WHERE m.supplier IS NULL;

-- check: matches_published_suppliers
-- table: m_supplier_outstanding_units
-- kind: parity
-- expect: 0
-- note: Outstanding units equal the supplier source project's published column.
SELECT m.supplier, m.value AS layer_value, r.outstanding_units AS published_outstanding_units
FROM m_supplier_outstanding_units m LEFT JOIN ref_supplier_otif r ON r.supplier = m.supplier
WHERE r.supplier IS NULL OR m.value IS NOT r.outstanding_units
UNION ALL
SELECT r.supplier, NULL, r.outstanding_units
FROM ref_supplier_otif r LEFT JOIN m_supplier_outstanding_units m ON m.supplier = r.supplier
WHERE m.supplier IS NULL;
