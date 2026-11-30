-- Staging for raw_retail_refunds.
-- Refunds are checked in refund_date, refund_id order against the value left on their
-- line, the same way the retail-returns-analysis project does it. A rejected refund does
-- not use up any of the line value, so the walk below adds up accepted refunds only.

CREATE VIEW stg_retail_refunds_checked AS
WITH RECURSIVE conflicting AS (
    SELECT refund_id
    FROM raw_retail_refunds
    GROUP BY refund_id
    HAVING COUNT(DISTINCT line_id || char(31) || refund_halala || char(31) || reason
                          || char(31) || refund_date) > 1
), numbered AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY refund_id ORDER BY _row) AS copy_no
    FROM raw_retail_refunds
), screened AS (
    SELECT n._row, n.refund_id, n.line_id, n.refund_halala, n.reason, n.refund_date,
           l.line_sales_halala AS line_value,
           CASE
               WHEN TRIM(n.refund_id) = '' THEN 'missing_key'
               WHEN n.refund_id IN (SELECT refund_id FROM conflicting) THEN 'conflicting_duplicate'
               WHEN n.copy_no > 1 THEN 'exact_duplicate'
               WHEN CAST(n.refund_halala AS INTEGER) || '' <> n.refund_halala THEN 'not_integer'
               WHEN NOT (n.refund_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                         AND date(n.refund_date) = n.refund_date) THEN 'invalid_date'
               WHEN l.line_id IS NULL THEN 'missing_parent_line'
               WHEN o.status <> 'Delivered' THEN 'order_not_delivered'
               WHEN n.refund_date < o.order_date THEN 'refund_before_order'
               WHEN CAST(n.refund_halala AS INTEGER) <= 0 THEN 'non_positive_amount'
           END AS screen_reason
    FROM numbered n
    LEFT JOIN stg_retail_lines l ON l.line_id = n.line_id
    LEFT JOIN stg_retail_orders o ON o.order_id = l.order_id
), candidates AS (
    SELECT _row, line_id, CAST(refund_halala AS INTEGER) AS amount, line_value,
           ROW_NUMBER() OVER (PARTITION BY line_id ORDER BY refund_date, refund_id, _row) AS seq
    FROM screened
    WHERE screen_reason IS NULL
), walk(_row, line_id, seq, accepted, running) AS (
    SELECT _row, line_id, seq,
           amount <= line_value,
           CASE WHEN amount <= line_value THEN amount ELSE 0 END
    FROM candidates
    WHERE seq = 1
    UNION ALL
    SELECT c._row, c.line_id, c.seq,
           w.running + c.amount <= c.line_value,
           CASE WHEN w.running + c.amount <= c.line_value THEN w.running + c.amount ELSE w.running END
    FROM walk w
    JOIN candidates c ON c.line_id = w.line_id AND c.seq = w.seq + 1
)
SELECT s._row, s.refund_id, s.line_id, s.refund_halala, s.reason, s.refund_date,
       COALESCE(s.screen_reason,
                CASE WHEN w.accepted = 0 THEN 'exceeds_line_value' END) AS reject_reason
FROM screened s
LEFT JOIN walk w ON w._row = s._row;

CREATE VIEW stg_retail_refunds AS
SELECT refund_id, line_id, CAST(refund_halala AS INTEGER) AS refund_halala, reason, refund_date
FROM stg_retail_refunds_checked
WHERE reject_reason IS NULL;
