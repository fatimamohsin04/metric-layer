-- Every raw row that staging rejected, with the rule that rejected it.
-- raw rows = accepted rows + rows listed here, for each raw table (checked in sql/tests).

CREATE VIEW stg_quarantine AS
SELECT 'raw_retail_orders' AS source_table, 'order' AS entity, order_id AS record_key, _row AS row_no, reject_reason AS reason
FROM stg_retail_orders_checked WHERE reject_reason IS NOT NULL
UNION ALL
SELECT 'raw_retail_lines', 'line', line_id, _row, reject_reason
FROM stg_retail_lines_checked WHERE reject_reason IS NOT NULL
UNION ALL
SELECT 'raw_retail_refunds', 'refund', refund_id, _row, reject_reason
FROM stg_retail_refunds_checked WHERE reject_reason IS NOT NULL
UNION ALL
SELECT 'raw_service_tickets', 'ticket', ticket_id, _row, reject_reason
FROM stg_service_tickets_checked WHERE reject_reason IS NOT NULL
UNION ALL
SELECT 'raw_supplier_lines', 'line', line_id, _row, reject_reason
FROM stg_supplier_lines_checked WHERE reject_reason IS NOT NULL
UNION ALL
SELECT 'raw_supplier_receipts', 'receipt', receipt_id, _row, reject_reason
FROM stg_supplier_receipts_checked WHERE reject_reason IS NOT NULL;
