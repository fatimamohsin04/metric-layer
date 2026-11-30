-- Intermediate supplier views.
-- An order is eligible when its latest promised date among active (not cancelled) lines is
-- on or before the cutoff. A line is complete on the first receipt date at which the
-- running total of receipts (up to the cutoff) reaches the ordered quantity. Receipts after
-- the cutoff are ignored, so they cannot close the historical snapshot.

CREATE VIEW int_supplier_line_status AS
WITH eligible_orders AS (
    SELECT order_id
    FROM stg_supplier_lines
    WHERE cancelled = 0
    GROUP BY order_id
    HAVING MAX(promised_at) <= (SELECT value FROM layer_params WHERE name = 'supplier_cutoff')
), running AS (
    SELECT r.line_id, r.received_at,
           SUM(r.quantity) OVER (PARTITION BY r.line_id ORDER BY r.received_at, r.receipt_id) AS received
    FROM stg_supplier_receipts r
    WHERE r.received_at <= (SELECT value FROM layer_params WHERE name = 'supplier_cutoff')
)
SELECT l.line_id, l.order_id, l.supplier, l.quantity, l.promised_at,
       MIN(CASE WHEN r.received >= l.quantity THEN r.received_at END) AS completed_at,
       COALESCE(MAX(r.received), 0) AS received
FROM stg_supplier_lines l
LEFT JOIN running r ON r.line_id = l.line_id
WHERE l.cancelled = 0
  AND l.order_id IN (SELECT order_id FROM eligible_orders)
GROUP BY l.line_id, l.order_id, l.supplier, l.quantity, l.promised_at;

-- Rule version 1: every line must be complete on or before its own promised date.
CREATE VIEW int_supplier_order_status AS
SELECT order_id, supplier,
       MIN(CASE WHEN completed_at IS NOT NULL AND completed_at <= promised_at THEN 1 ELSE 0 END) AS otif,
       MAX(CASE WHEN completed_at IS NULL THEN 1 ELSE 0 END) AS incomplete,
       SUM(quantity - received) AS outstanding_units
FROM int_supplier_line_status
GROUP BY order_id, supplier;
