-- Staging for raw_supplier_lines (purchase order lines). The first valid row for a
-- line_id is kept. cancelled is 0 for an active line and 1 for a cancelled one.

CREATE VIEW stg_supplier_lines_checked AS
WITH screened AS (
    SELECT l._row, l.line_id, l.order_id, l.supplier, l.ordered_at, l.promised_at, l.quantity, l.cancelled,
           CASE
               WHEN TRIM(l.line_id) = '' THEN 'missing_key'
               WHEN NOT (l.ordered_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                         AND date(l.ordered_at) = l.ordered_at
                         AND l.promised_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                         AND date(l.promised_at) = l.promised_at) THEN 'invalid_date'
               WHEN NOT (CAST(l.quantity AS INTEGER) || '' = l.quantity
                         AND CAST(l.quantity AS INTEGER) > 0) THEN 'non_positive_quantity'
               WHEN l.promised_at < l.ordered_at THEN 'promised_before_ordered'
               WHEN l.cancelled NOT IN ('0', '1') THEN 'invalid_cancelled_flag'
           END AS screen_reason
    FROM raw_supplier_lines l
)
SELECT s._row, s.line_id, s.order_id, s.supplier, s.ordered_at, s.promised_at, s.quantity, s.cancelled,
       CASE
           WHEN s.screen_reason IS NULL
                AND ROW_NUMBER() OVER (PARTITION BY s.line_id, s.screen_reason IS NULL ORDER BY s._row) > 1
               THEN 'duplicate_key'
           ELSE s.screen_reason
       END AS reject_reason
FROM screened s;

CREATE VIEW stg_supplier_lines AS
SELECT line_id, order_id, supplier, ordered_at, promised_at,
       CAST(quantity AS INTEGER) AS quantity,
       CAST(cancelled AS INTEGER) AS cancelled
FROM stg_supplier_lines_checked
WHERE reject_reason IS NULL;
