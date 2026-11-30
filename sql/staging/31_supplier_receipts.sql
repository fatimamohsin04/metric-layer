-- Staging for raw_supplier_receipts.
-- Receipts are walked per line in received_at, receipt_id order. A receipt that would push
-- the accepted total above the ordered quantity is rejected and uses up nothing, so a
-- smaller receipt after it can still be accepted (the supplier-delivery project behaves
-- the same way).

CREATE VIEW stg_supplier_receipts_checked AS
WITH RECURSIVE screened AS (
    SELECT r._row, r.receipt_id, r.line_id, r.received_at, r.quantity,
           l.quantity AS line_quantity,
           CASE
               WHEN TRIM(r.receipt_id) = '' THEN 'missing_key'
               WHEN NOT (r.received_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                         AND date(r.received_at) = r.received_at) THEN 'invalid_date'
               WHEN NOT (CAST(r.quantity AS INTEGER) || '' = r.quantity
                         AND CAST(r.quantity AS INTEGER) > 0) THEN 'non_positive_quantity'
               WHEN l.line_id IS NULL THEN 'missing_parent_line'
               WHEN r.received_at < l.ordered_at THEN 'received_before_ordered'
               WHEN l.cancelled = 1 THEN 'cancelled_line'
           END AS screen_reason
    FROM raw_supplier_receipts r
    LEFT JOIN stg_supplier_lines l ON l.line_id = r.line_id
), deduped AS (
    SELECT s.*,
           CASE
               WHEN s.screen_reason IS NULL
                    AND ROW_NUMBER() OVER (PARTITION BY s.receipt_id, s.screen_reason IS NULL
                                           ORDER BY s.received_at, s._row) > 1
                   THEN 'duplicate_key'
               ELSE s.screen_reason
           END AS dedupe_reason
    FROM screened s
), candidates AS (
    SELECT _row, line_id, CAST(quantity AS INTEGER) AS qty, line_quantity,
           ROW_NUMBER() OVER (PARTITION BY line_id ORDER BY received_at, receipt_id, _row) AS seq
    FROM deduped
    WHERE dedupe_reason IS NULL
), walk(_row, line_id, seq, accepted, running) AS (
    SELECT _row, line_id, seq,
           qty <= line_quantity,
           CASE WHEN qty <= line_quantity THEN qty ELSE 0 END
    FROM candidates
    WHERE seq = 1
    UNION ALL
    SELECT c._row, c.line_id, c.seq,
           w.running + c.qty <= c.line_quantity,
           CASE WHEN w.running + c.qty <= c.line_quantity THEN w.running + c.qty ELSE w.running END
    FROM walk w
    JOIN candidates c ON c.line_id = w.line_id AND c.seq = w.seq + 1
)
SELECT d._row, d.receipt_id, d.line_id, d.received_at, d.quantity,
       COALESCE(d.dedupe_reason,
                CASE WHEN w.accepted = 0 THEN 'exceeds_ordered_quantity' END) AS reject_reason
FROM deduped d
LEFT JOIN walk w ON w._row = d._row;

CREATE VIEW stg_supplier_receipts AS
SELECT receipt_id, line_id, received_at, CAST(quantity AS INTEGER) AS quantity
FROM stg_supplier_receipts_checked
WHERE reject_reason IS NULL;
