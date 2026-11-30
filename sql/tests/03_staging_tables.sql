-- Staging tables: the rows the metric views are built on. Every check expects 0 offending rows.
-- Raw rows that fail a rule are not here; they are listed in stg_quarantine, and the
-- rows_accounted_for checks make sure none disappears without a trace.

-- check: unique_key
-- table: stg_retail_orders
-- kind: unique_key
-- expect: 0
-- note: order_id is unique after cleaning.
SELECT order_id FROM (SELECT order_id, ROW_NUMBER() OVER (PARTITION BY order_id) AS copy_no FROM stg_retail_orders)
WHERE copy_no > 1;

-- check: unique_key
-- table: stg_retail_lines
-- kind: unique_key
-- expect: 0
-- note: line_id is unique after cleaning.
SELECT line_id FROM (SELECT line_id, ROW_NUMBER() OVER (PARTITION BY line_id) AS copy_no FROM stg_retail_lines)
WHERE copy_no > 1;

-- check: unique_key
-- table: stg_retail_refunds
-- kind: unique_key
-- expect: 0
-- note: refund_id is unique after cleaning.
SELECT refund_id FROM (SELECT refund_id, ROW_NUMBER() OVER (PARTITION BY refund_id) AS copy_no FROM stg_retail_refunds)
WHERE copy_no > 1;

-- check: unique_key
-- table: stg_service_tickets
-- kind: unique_key
-- expect: 0
-- note: ticket_id is unique after cleaning.
SELECT ticket_id FROM (SELECT ticket_id, ROW_NUMBER() OVER (PARTITION BY ticket_id) AS copy_no FROM stg_service_tickets)
WHERE copy_no > 1;

-- check: unique_key
-- table: stg_supplier_lines
-- kind: unique_key
-- expect: 0
-- note: line_id is unique after cleaning.
SELECT line_id FROM (SELECT line_id, ROW_NUMBER() OVER (PARTITION BY line_id) AS copy_no FROM stg_supplier_lines)
WHERE copy_no > 1;

-- check: unique_key
-- table: stg_supplier_receipts
-- kind: unique_key
-- expect: 0
-- note: receipt_id is unique after cleaning.
SELECT receipt_id FROM (SELECT receipt_id, ROW_NUMBER() OVER (PARTITION BY receipt_id) AS copy_no FROM stg_supplier_receipts)
WHERE copy_no > 1;

-- check: not_null
-- table: stg_retail_orders
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank after cleaning: order_id, order_date, city, channel, status.
SELECT order_id FROM stg_retail_orders WHERE order_id IS NULL OR TRIM(CAST(order_id AS TEXT)) = '' OR order_date IS NULL OR TRIM(CAST(order_date AS TEXT)) = '' OR city IS NULL OR TRIM(CAST(city AS TEXT)) = '' OR channel IS NULL OR TRIM(CAST(channel AS TEXT)) = '' OR status IS NULL OR TRIM(CAST(status AS TEXT)) = '';

-- check: not_null
-- table: stg_retail_lines
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank after cleaning: line_id, order_id, category, quantity, unit_price_halala, discount_halala, line_sales_halala.
SELECT line_id FROM stg_retail_lines WHERE line_id IS NULL OR TRIM(CAST(line_id AS TEXT)) = '' OR order_id IS NULL OR TRIM(CAST(order_id AS TEXT)) = '' OR category IS NULL OR TRIM(CAST(category AS TEXT)) = '' OR quantity IS NULL OR TRIM(CAST(quantity AS TEXT)) = '' OR unit_price_halala IS NULL OR TRIM(CAST(unit_price_halala AS TEXT)) = '' OR discount_halala IS NULL OR TRIM(CAST(discount_halala AS TEXT)) = '' OR line_sales_halala IS NULL OR TRIM(CAST(line_sales_halala AS TEXT)) = '';

-- check: not_null
-- table: stg_retail_refunds
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank after cleaning: refund_id, line_id, refund_halala, reason, refund_date.
SELECT refund_id FROM stg_retail_refunds WHERE refund_id IS NULL OR TRIM(CAST(refund_id AS TEXT)) = '' OR line_id IS NULL OR TRIM(CAST(line_id AS TEXT)) = '' OR refund_halala IS NULL OR TRIM(CAST(refund_halala AS TEXT)) = '' OR reason IS NULL OR TRIM(CAST(reason AS TEXT)) = '' OR refund_date IS NULL OR TRIM(CAST(refund_date AS TEXT)) = '';

-- check: not_null
-- table: stg_service_tickets
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank after cleaning: ticket_id, opened_at, priority, channel, target_hours. resolved_at is NULL for an unresolved ticket.
SELECT ticket_id FROM stg_service_tickets WHERE ticket_id IS NULL OR TRIM(CAST(ticket_id AS TEXT)) = '' OR opened_at IS NULL OR TRIM(CAST(opened_at AS TEXT)) = '' OR priority IS NULL OR TRIM(CAST(priority AS TEXT)) = '' OR channel IS NULL OR TRIM(CAST(channel AS TEXT)) = '' OR target_hours IS NULL OR TRIM(CAST(target_hours AS TEXT)) = '';

-- check: not_null
-- table: stg_supplier_lines
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank after cleaning: line_id, order_id, supplier, ordered_at, promised_at, quantity, cancelled.
SELECT line_id FROM stg_supplier_lines WHERE line_id IS NULL OR TRIM(CAST(line_id AS TEXT)) = '' OR order_id IS NULL OR TRIM(CAST(order_id AS TEXT)) = '' OR supplier IS NULL OR TRIM(CAST(supplier AS TEXT)) = '' OR ordered_at IS NULL OR TRIM(CAST(ordered_at AS TEXT)) = '' OR promised_at IS NULL OR TRIM(CAST(promised_at AS TEXT)) = '' OR quantity IS NULL OR TRIM(CAST(quantity AS TEXT)) = '' OR cancelled IS NULL OR TRIM(CAST(cancelled AS TEXT)) = '';

-- check: not_null
-- table: stg_supplier_receipts
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank after cleaning: receipt_id, line_id, received_at, quantity.
SELECT receipt_id FROM stg_supplier_receipts WHERE receipt_id IS NULL OR TRIM(CAST(receipt_id AS TEXT)) = '' OR line_id IS NULL OR TRIM(CAST(line_id AS TEXT)) = '' OR received_at IS NULL OR TRIM(CAST(received_at AS TEXT)) = '' OR quantity IS NULL OR TRIM(CAST(quantity AS TEXT)) = '';

-- check: accepted_values
-- table: stg_retail_orders
-- kind: accepted_values
-- expect: 0
-- note: status is one of Delivered, Cancelled; city is one of Riyadh, Jeddah, Dammam; channel is one of Web, Store.
SELECT order_id FROM stg_retail_orders WHERE status NOT IN ('Delivered', 'Cancelled') OR city NOT IN ('Riyadh', 'Jeddah', 'Dammam') OR channel NOT IN ('Web', 'Store');

-- check: accepted_values
-- table: stg_retail_lines
-- kind: accepted_values
-- expect: 0
-- note: category is one of Home, Books, Fitness.
SELECT line_id FROM stg_retail_lines WHERE category NOT IN ('Home', 'Books', 'Fitness');

-- check: accepted_values
-- table: stg_retail_refunds
-- kind: accepted_values
-- expect: 0
-- note: reason is one of Damaged, Wrong item, Changed mind.
SELECT refund_id FROM stg_retail_refunds WHERE reason NOT IN ('Damaged', 'Wrong item', 'Changed mind');

-- check: accepted_values
-- table: stg_service_tickets
-- kind: accepted_values
-- expect: 0
-- note: priority is one of urgent, standard; channel is one of web, phone, email.
SELECT ticket_id FROM stg_service_tickets WHERE priority NOT IN ('urgent', 'standard') OR channel NOT IN ('web', 'phone', 'email');

-- check: accepted_values
-- table: stg_supplier_lines
-- kind: accepted_values
-- expect: 0
-- note: supplier is one of Cedar, Palm, Dune.
SELECT line_id FROM stg_supplier_lines WHERE supplier NOT IN ('Cedar', 'Palm', 'Dune');

-- check: accepted_values_cancelled
-- table: stg_supplier_lines
-- kind: accepted_values
-- expect: 0
-- note: cancelled is 0 or 1.
SELECT line_id FROM stg_supplier_lines WHERE cancelled NOT IN (0, 1);

-- check: lines_have_orders
-- table: stg_retail_lines
-- kind: referential_integrity
-- expect: 0
-- note: Every accepted line belongs to an accepted order.
SELECT line_id FROM stg_retail_lines WHERE order_id NOT IN (SELECT order_id FROM stg_retail_orders);

-- check: refunds_have_lines
-- table: stg_retail_refunds
-- kind: referential_integrity
-- expect: 0
-- note: Every accepted refund belongs to an accepted line.
SELECT refund_id FROM stg_retail_refunds WHERE line_id NOT IN (SELECT line_id FROM stg_retail_lines);

-- check: receipts_have_lines
-- table: stg_supplier_receipts
-- kind: referential_integrity
-- expect: 0
-- note: Every accepted receipt belongs to an accepted order line.
SELECT receipt_id FROM stg_supplier_receipts WHERE line_id NOT IN (SELECT line_id FROM stg_supplier_lines);

-- check: orders_have_lines
-- table: stg_retail_orders
-- kind: business_rule
-- expect: 0
-- note: Every accepted order has at least one accepted line, so no order drops out of the order-level metrics.
SELECT o.order_id FROM stg_retail_orders o
WHERE NOT EXISTS (SELECT 1 FROM stg_retail_lines l WHERE l.order_id = o.order_id);

-- check: positive_amounts
-- table: stg_retail_lines
-- kind: positive_values
-- expect: 0
-- note: Quantity and unit price are above zero, the discount is between 0 and quantity times price, so line sales are not negative.
SELECT line_id FROM stg_retail_lines
WHERE quantity <= 0 OR unit_price_halala <= 0 OR discount_halala < 0 OR line_sales_halala < 0
   OR discount_halala > quantity * unit_price_halala;

-- check: positive_refund
-- table: stg_retail_refunds
-- kind: positive_values
-- expect: 0
-- note: Every accepted refund is above zero.
SELECT refund_id FROM stg_retail_refunds WHERE refund_halala <= 0;

-- check: refunds_on_delivered_orders
-- table: stg_retail_refunds
-- kind: business_rule
-- expect: 0
-- note: Refunds exist only on delivered orders.
SELECT f.refund_id FROM stg_retail_refunds f
JOIN stg_retail_lines l ON l.line_id = f.line_id
JOIN stg_retail_orders o ON o.order_id = l.order_id
WHERE o.status <> 'Delivered';

-- check: refund_not_before_order
-- table: stg_retail_refunds
-- kind: business_rule
-- expect: 0
-- note: No refund is dated before its order.
SELECT f.refund_id FROM stg_retail_refunds f
JOIN stg_retail_lines l ON l.line_id = f.line_id
JOIN stg_retail_orders o ON o.order_id = l.order_id
WHERE f.refund_date < o.order_date;

-- check: refunds_within_line_value
-- table: stg_retail_refunds
-- kind: business_rule
-- expect: 0
-- note: The accepted refunds on a line never add up to more than the line's sales after discount.
SELECT l.line_id, l.line_sales_halala, SUM(f.refund_halala) AS refunded
FROM stg_retail_refunds f JOIN stg_retail_lines l ON l.line_id = f.line_id
GROUP BY l.line_id, l.line_sales_halala
HAVING SUM(f.refund_halala) > l.line_sales_halala;

-- check: resolved_not_before_opened
-- table: stg_service_tickets
-- kind: business_rule
-- expect: 0
-- note: No accepted ticket is resolved before it was opened.
SELECT ticket_id FROM stg_service_tickets WHERE resolved_at IS NOT NULL AND resolved_at < opened_at;

-- check: valid_timestamps
-- table: stg_service_tickets
-- kind: valid_format
-- expect: 0
-- note: Accepted timestamps are real dates and times in the form YYYY-MM-DD HH:MM:SS.
SELECT ticket_id FROM stg_service_tickets
WHERE datetime(opened_at) IS NOT opened_at
   OR (resolved_at IS NOT NULL AND datetime(resolved_at) IS NOT resolved_at);

-- check: target_hours_known
-- table: stg_service_tickets
-- kind: accepted_values
-- expect: 0
-- note: Every accepted ticket carries an SLA target of 24 or 48 elapsed hours.
SELECT ticket_id FROM stg_service_tickets WHERE target_hours NOT IN (24, 48);

-- check: positive_quantity
-- table: stg_supplier_lines
-- kind: positive_values
-- expect: 0
-- note: Every accepted ordered quantity is above zero.
SELECT line_id FROM stg_supplier_lines WHERE quantity <= 0;

-- check: promised_not_before_ordered
-- table: stg_supplier_lines
-- kind: business_rule
-- expect: 0
-- note: No accepted line is promised before it was ordered.
SELECT line_id FROM stg_supplier_lines WHERE promised_at < ordered_at;

-- check: positive_quantity
-- table: stg_supplier_receipts
-- kind: positive_values
-- expect: 0
-- note: Every accepted received quantity is above zero.
SELECT receipt_id FROM stg_supplier_receipts WHERE quantity <= 0;

-- check: received_not_before_ordered
-- table: stg_supplier_receipts
-- kind: business_rule
-- expect: 0
-- note: No receipt is dated before its line was ordered.
SELECT r.receipt_id FROM stg_supplier_receipts r
JOIN stg_supplier_lines l ON l.line_id = r.line_id WHERE r.received_at < l.ordered_at;

-- check: receipts_on_active_lines
-- table: stg_supplier_receipts
-- kind: business_rule
-- expect: 0
-- note: No accepted receipt belongs to a cancelled line.
SELECT r.receipt_id FROM stg_supplier_receipts r
JOIN stg_supplier_lines l ON l.line_id = r.line_id WHERE l.cancelled = 1;

-- check: receipts_within_ordered_quantity
-- table: stg_supplier_receipts
-- kind: business_rule
-- expect: 0
-- note: The accepted receipts for a line never add up to more than the ordered quantity.
SELECT l.line_id, l.quantity, SUM(r.quantity) AS received
FROM stg_supplier_receipts r JOIN stg_supplier_lines l ON l.line_id = r.line_id
GROUP BY l.line_id, l.quantity HAVING SUM(r.quantity) > l.quantity;

-- check: rows_accounted_for
-- table: raw_retail_orders
-- kind: row_accounting
-- expect: 0
-- note: Every raw row is either accepted into stg_retail_orders or listed in stg_quarantine, and some rows are accepted.
SELECT r.n AS raw_rows, s.n AS accepted_rows, q.n AS quarantined_rows
FROM (SELECT COUNT(*) AS n FROM raw_retail_orders) r,
     (SELECT COUNT(*) AS n FROM stg_retail_orders) s,
     (SELECT COUNT(*) AS n FROM stg_quarantine WHERE source_table = 'raw_retail_orders') q
WHERE r.n <> s.n + q.n OR s.n = 0;

-- check: rows_accounted_for
-- table: raw_retail_lines
-- kind: row_accounting
-- expect: 0
-- note: Every raw row is either accepted into stg_retail_lines or listed in stg_quarantine, and some rows are accepted.
SELECT r.n AS raw_rows, s.n AS accepted_rows, q.n AS quarantined_rows
FROM (SELECT COUNT(*) AS n FROM raw_retail_lines) r,
     (SELECT COUNT(*) AS n FROM stg_retail_lines) s,
     (SELECT COUNT(*) AS n FROM stg_quarantine WHERE source_table = 'raw_retail_lines') q
WHERE r.n <> s.n + q.n OR s.n = 0;

-- check: rows_accounted_for
-- table: raw_retail_refunds
-- kind: row_accounting
-- expect: 0
-- note: Every raw row is either accepted into stg_retail_refunds or listed in stg_quarantine, and some rows are accepted.
SELECT r.n AS raw_rows, s.n AS accepted_rows, q.n AS quarantined_rows
FROM (SELECT COUNT(*) AS n FROM raw_retail_refunds) r,
     (SELECT COUNT(*) AS n FROM stg_retail_refunds) s,
     (SELECT COUNT(*) AS n FROM stg_quarantine WHERE source_table = 'raw_retail_refunds') q
WHERE r.n <> s.n + q.n OR s.n = 0;

-- check: rows_accounted_for
-- table: raw_service_tickets
-- kind: row_accounting
-- expect: 0
-- note: Every raw row is either accepted into stg_service_tickets or listed in stg_quarantine, and some rows are accepted.
SELECT r.n AS raw_rows, s.n AS accepted_rows, q.n AS quarantined_rows
FROM (SELECT COUNT(*) AS n FROM raw_service_tickets) r,
     (SELECT COUNT(*) AS n FROM stg_service_tickets) s,
     (SELECT COUNT(*) AS n FROM stg_quarantine WHERE source_table = 'raw_service_tickets') q
WHERE r.n <> s.n + q.n OR s.n = 0;

-- check: rows_accounted_for
-- table: raw_supplier_lines
-- kind: row_accounting
-- expect: 0
-- note: Every raw row is either accepted into stg_supplier_lines or listed in stg_quarantine, and some rows are accepted.
SELECT r.n AS raw_rows, s.n AS accepted_rows, q.n AS quarantined_rows
FROM (SELECT COUNT(*) AS n FROM raw_supplier_lines) r,
     (SELECT COUNT(*) AS n FROM stg_supplier_lines) s,
     (SELECT COUNT(*) AS n FROM stg_quarantine WHERE source_table = 'raw_supplier_lines') q
WHERE r.n <> s.n + q.n OR s.n = 0;

-- check: rows_accounted_for
-- table: raw_supplier_receipts
-- kind: row_accounting
-- expect: 0
-- note: Every raw row is either accepted into stg_supplier_receipts or listed in stg_quarantine, and some rows are accepted.
SELECT r.n AS raw_rows, s.n AS accepted_rows, q.n AS quarantined_rows
FROM (SELECT COUNT(*) AS n FROM raw_supplier_receipts) r,
     (SELECT COUNT(*) AS n FROM stg_supplier_receipts) s,
     (SELECT COUNT(*) AS n FROM stg_quarantine WHERE source_table = 'raw_supplier_receipts') q
WHERE r.n <> s.n + q.n OR s.n = 0;
