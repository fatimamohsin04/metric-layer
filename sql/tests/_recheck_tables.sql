-- Setup for the reconciliation checks (checks.py runs files starting with "_" first).
--
-- These temporary tables rebuild the clean rows straight from the raw tables, using
-- row-level rules only: no staging views, no window functions, no running totals. The
-- reconciliation checks then recompute each metric from these tables, so a mistake in
-- staging is not copied into the check. They are tables, not views, so that the
-- correlated sub-queries in the checks read each of them once instead of rebuilding it
-- for every row. Two things are left out on purpose and are
-- covered by their own checks: refunds or receipts that only exceed their line when added
-- together (checks recheck_refund_totals and recheck_receipt_totals).
-- The cutoffs and the grace days are parameters, read from layer_params. The SLA targets
-- (24 and 48 hours) are written out again here as an independent restatement.

CREATE TEMP TABLE recheck_retail_orders AS
SELECT order_id, MIN(order_date) AS order_date, MIN(status) AS status
FROM (SELECT DISTINCT order_id, order_date, city, channel, status FROM raw_retail_orders)
GROUP BY order_id
HAVING COUNT(*) = 1
   AND order_id <> ''
   AND MIN(order_date) GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
   AND date(MIN(order_date)) = MIN(order_date)
   AND MIN(status) IN ('Delivered', 'Cancelled')
   AND MIN(city) IN ('Riyadh', 'Jeddah', 'Dammam')
   AND MIN(channel) IN ('Web', 'Store');

CREATE TEMP TABLE recheck_retail_lines AS
SELECT line_id, MIN(order_id) AS order_id, MIN(category) AS category,
       CAST(MIN(quantity) AS INTEGER) * CAST(MIN(unit_price_halala) AS INTEGER)
           - CAST(MIN(discount_halala) AS INTEGER) AS sales_halala
FROM (SELECT DISTINCT line_id, order_id, category, quantity, unit_price_halala, discount_halala
      FROM raw_retail_lines)
GROUP BY line_id
HAVING COUNT(*) = 1
   AND line_id <> ''
   AND MIN(order_id) IN (SELECT order_id FROM recheck_retail_orders)
   AND CAST(MIN(quantity) AS INTEGER) || '' = MIN(quantity)
   AND CAST(MIN(unit_price_halala) AS INTEGER) || '' = MIN(unit_price_halala)
   AND CAST(MIN(discount_halala) AS INTEGER) || '' = MIN(discount_halala)
   AND CAST(MIN(quantity) AS INTEGER) > 0
   AND CAST(MIN(unit_price_halala) AS INTEGER) > 0
   AND CAST(MIN(discount_halala) AS INTEGER) >= 0
   AND CAST(MIN(discount_halala) AS INTEGER)
       <= CAST(MIN(quantity) AS INTEGER) * CAST(MIN(unit_price_halala) AS INTEGER)
   AND MIN(category) IN ('Home', 'Books', 'Fitness');

CREATE TEMP TABLE recheck_retail_refunds AS
SELECT r.refund_id, r.line_id, r.amount, r.refund_date
FROM (
    SELECT refund_id, MIN(line_id) AS line_id, CAST(MIN(refund_halala) AS INTEGER) AS amount,
           MIN(refund_date) AS refund_date
    FROM (SELECT DISTINCT refund_id, line_id, refund_halala, reason, refund_date FROM raw_retail_refunds)
    GROUP BY refund_id
    HAVING COUNT(*) = 1
       AND refund_id <> ''
       AND CAST(MIN(refund_halala) AS INTEGER) || '' = MIN(refund_halala)
       AND MIN(refund_date) GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
       AND date(MIN(refund_date)) = MIN(refund_date)
) r
JOIN recheck_retail_lines l ON l.line_id = r.line_id
JOIN recheck_retail_orders o ON o.order_id = l.order_id
WHERE o.status = 'Delivered'
  AND r.refund_date >= o.order_date
  AND r.amount > 0
  AND r.amount <= l.sales_halala;

CREATE TEMP TABLE recheck_service_tickets AS
WITH valid AS (
    SELECT _row, ticket_id, opened_at, resolved_at, priority, channel
    FROM raw_service_tickets
    WHERE ticket_id <> ''
      AND opened_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]'
      AND datetime(opened_at) = REPLACE(opened_at, 'T', ' ')
      AND (resolved_at = ''
           OR (resolved_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]'
               AND datetime(resolved_at) = REPLACE(resolved_at, 'T', ' ')
               AND resolved_at >= opened_at))
      AND channel IN ('web', 'phone', 'email')
      AND priority IN ('urgent', 'standard')
)
SELECT v.ticket_id, v.channel, v.priority,
       CAST(strftime('%s', v.opened_at) AS INTEGER) AS opened_s,
       CASE WHEN v.resolved_at = '' THEN NULL ELSE CAST(strftime('%s', v.resolved_at) AS INTEGER) END AS resolved_s,
       (CASE v.priority WHEN 'urgent' THEN 24 ELSE 48 END) * 3600 AS target_s
FROM valid v
WHERE v._row = (SELECT MIN(w._row) FROM valid w WHERE w.ticket_id = v.ticket_id);

CREATE TEMP TABLE recheck_supplier_lines AS
WITH valid AS (
    SELECT _row, line_id, order_id, supplier, ordered_at, promised_at,
           CAST(quantity AS INTEGER) AS quantity, CAST(cancelled AS INTEGER) AS cancelled
    FROM raw_supplier_lines
    WHERE line_id <> ''
      AND ordered_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(ordered_at) = ordered_at
      AND promised_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(promised_at) = promised_at
      AND promised_at >= ordered_at
      AND CAST(quantity AS INTEGER) || '' = quantity AND CAST(quantity AS INTEGER) > 0
      AND cancelled IN ('0', '1')
)
SELECT line_id, order_id, supplier, ordered_at, promised_at, quantity, cancelled
FROM valid v
WHERE v._row = (SELECT MIN(w._row) FROM valid w WHERE w.line_id = v.line_id);

CREATE TEMP TABLE recheck_supplier_receipts AS
WITH valid AS (
    SELECT r._row, r.receipt_id, r.line_id, r.received_at, CAST(r.quantity AS INTEGER) AS quantity
    FROM raw_supplier_receipts r
    JOIN recheck_supplier_lines l ON l.line_id = r.line_id
    WHERE r.receipt_id <> ''
      AND r.received_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(r.received_at) = r.received_at
      AND CAST(r.quantity AS INTEGER) || '' = r.quantity AND CAST(r.quantity AS INTEGER) > 0
      AND r.received_at >= l.ordered_at
      AND l.cancelled = 0
      AND CAST(r.quantity AS INTEGER) <= l.quantity
)
SELECT v.receipt_id, v.line_id, v.received_at, v.quantity
FROM valid v
WHERE v._row = (SELECT MIN(w._row) FROM valid w WHERE w.receipt_id = v.receipt_id);

-- Indexes for the correlated sub-queries below and in the checks.
CREATE INDEX recheck_lines_order ON recheck_retail_lines (order_id);
CREATE INDEX recheck_refunds_line ON recheck_retail_refunds (line_id);
CREATE INDEX recheck_receipts_line ON recheck_supplier_receipts (line_id, received_at);
CREATE INDEX recheck_supplier_lines_key ON recheck_supplier_lines (line_id);

-- Active supplier lines of orders whose latest promise is on or before the cutoff, with
-- the quantity received by the cutoff and the first date the received total reached the
-- ordered quantity (found by summing receipts dated on or before each receipt date).
CREATE TEMP TABLE recheck_supplier_lines_eligible AS
WITH cutoff AS (SELECT value AS day FROM layer_params WHERE name = 'supplier_cutoff'),
active AS (
    SELECT l.line_id, l.order_id, l.supplier, l.promised_at, l.quantity,
           (SELECT COALESCE(SUM(r.quantity), 0) FROM recheck_supplier_receipts r
             WHERE r.line_id = l.line_id AND r.received_at <= (SELECT day FROM cutoff)) AS received,
           (SELECT MIN(r.received_at) FROM recheck_supplier_receipts r
             WHERE r.line_id = l.line_id AND r.received_at <= (SELECT day FROM cutoff)
               AND (SELECT SUM(x.quantity) FROM recheck_supplier_receipts x
                     WHERE x.line_id = l.line_id AND x.received_at <= r.received_at) >= l.quantity) AS done_at
    FROM recheck_supplier_lines l
    WHERE l.cancelled = 0
)
SELECT a.*
FROM active a
WHERE a.order_id IN (
    SELECT order_id FROM recheck_supplier_lines WHERE cancelled = 0
    GROUP BY order_id HAVING MAX(promised_at) <= (SELECT day FROM cutoff)
);
