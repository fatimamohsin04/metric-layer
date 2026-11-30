-- Source tables as loaded from the CSV files, before any cleaning.
-- The expect value is 0 unless the source project's file carries a documented defect. Those
-- defects are the rows in the source projects' quarantine logs (data/reference). A check with a
-- non-zero expect passes only when it finds exactly that many rows, so a new defect still fails it.

-- check: unique_key
-- table: raw_retail_orders
-- kind: unique_key
-- expect: 2
-- note: Counts surplus rows for a repeated order_id. O0001 appears twice with identical values and O0002 twice with different cities. Both are in the retail source project's quarantine log.
SELECT order_id, _row
FROM (SELECT order_id, _row, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY _row) AS copy_no FROM raw_retail_orders)
WHERE copy_no > 1;

-- check: unique_key
-- table: raw_retail_lines
-- kind: unique_key
-- expect: 0
-- note: Counts surplus rows for a repeated line_id. No duplicate keys are expected in this file.
SELECT line_id, _row
FROM (SELECT line_id, _row, ROW_NUMBER() OVER (PARTITION BY line_id ORDER BY _row) AS copy_no FROM raw_retail_lines)
WHERE copy_no > 1;

-- check: unique_key
-- table: raw_retail_refunds
-- kind: unique_key
-- expect: 1
-- note: Counts surplus rows for a repeated refund_id. R00001 appears twice with identical values. It is in the retail source project's quarantine log.
SELECT refund_id, _row
FROM (SELECT refund_id, _row, ROW_NUMBER() OVER (PARTITION BY refund_id ORDER BY _row) AS copy_no FROM raw_retail_refunds)
WHERE copy_no > 1;

-- check: unique_key
-- table: raw_service_tickets
-- kind: unique_key
-- expect: 1
-- note: Counts surplus rows for a repeated ticket_id. T0001 appears twice with identical values. It is in the service source project's quarantine log.
SELECT ticket_id, _row
FROM (SELECT ticket_id, _row, ROW_NUMBER() OVER (PARTITION BY ticket_id ORDER BY _row) AS copy_no FROM raw_service_tickets)
WHERE copy_no > 1;

-- check: unique_key
-- table: raw_supplier_lines
-- kind: unique_key
-- expect: 0
-- note: Counts surplus rows for a repeated line_id. No duplicate keys are expected in this file.
SELECT line_id, _row
FROM (SELECT line_id, _row, ROW_NUMBER() OVER (PARTITION BY line_id ORDER BY _row) AS copy_no FROM raw_supplier_lines)
WHERE copy_no > 1;

-- check: unique_key
-- table: raw_supplier_receipts
-- kind: unique_key
-- expect: 0
-- note: Counts surplus rows for a repeated receipt_id. No duplicate keys are expected in this file.
SELECT receipt_id, _row
FROM (SELECT receipt_id, _row, ROW_NUMBER() OVER (PARTITION BY receipt_id ORDER BY _row) AS copy_no FROM raw_supplier_receipts)
WHERE copy_no > 1;

-- check: not_null
-- table: raw_retail_orders
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank: order_id, order_date, city, channel, status.
SELECT _row FROM raw_retail_orders WHERE order_id IS NULL OR TRIM(order_id) = '' OR order_date IS NULL OR TRIM(order_date) = '' OR city IS NULL OR TRIM(city) = '' OR channel IS NULL OR TRIM(channel) = '' OR status IS NULL OR TRIM(status) = '';

-- check: not_null
-- table: raw_retail_lines
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank: line_id, order_id, category, quantity, unit_price_halala, discount_halala.
SELECT _row FROM raw_retail_lines WHERE line_id IS NULL OR TRIM(line_id) = '' OR order_id IS NULL OR TRIM(order_id) = '' OR category IS NULL OR TRIM(category) = '' OR quantity IS NULL OR TRIM(quantity) = '' OR unit_price_halala IS NULL OR TRIM(unit_price_halala) = '' OR discount_halala IS NULL OR TRIM(discount_halala) = '';

-- check: not_null
-- table: raw_retail_refunds
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank: refund_id, line_id, refund_halala, reason, refund_date.
SELECT _row FROM raw_retail_refunds WHERE refund_id IS NULL OR TRIM(refund_id) = '' OR line_id IS NULL OR TRIM(line_id) = '' OR refund_halala IS NULL OR TRIM(refund_halala) = '' OR reason IS NULL OR TRIM(reason) = '' OR refund_date IS NULL OR TRIM(refund_date) = '';

-- check: not_null
-- table: raw_service_tickets
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank: ticket_id, opened_at, priority, channel. resolved_at may be blank (an unresolved ticket).
SELECT _row FROM raw_service_tickets WHERE ticket_id IS NULL OR TRIM(ticket_id) = '' OR opened_at IS NULL OR TRIM(opened_at) = '' OR priority IS NULL OR TRIM(priority) = '' OR channel IS NULL OR TRIM(channel) = '';

-- check: not_null
-- table: raw_supplier_lines
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank: line_id, order_id, supplier, ordered_at, promised_at, quantity, cancelled.
SELECT _row FROM raw_supplier_lines WHERE line_id IS NULL OR TRIM(line_id) = '' OR order_id IS NULL OR TRIM(order_id) = '' OR supplier IS NULL OR TRIM(supplier) = '' OR ordered_at IS NULL OR TRIM(ordered_at) = '' OR promised_at IS NULL OR TRIM(promised_at) = '' OR quantity IS NULL OR TRIM(quantity) = '' OR cancelled IS NULL OR TRIM(cancelled) = '';

-- check: not_null
-- table: raw_supplier_receipts
-- kind: not_null
-- expect: 0
-- note: Required columns are never blank: receipt_id, line_id, received_at, quantity.
SELECT _row FROM raw_supplier_receipts WHERE receipt_id IS NULL OR TRIM(receipt_id) = '' OR line_id IS NULL OR TRIM(line_id) = '' OR received_at IS NULL OR TRIM(received_at) = '' OR quantity IS NULL OR TRIM(quantity) = '';

-- check: accepted_values_status
-- table: raw_retail_orders
-- kind: accepted_values
-- expect: 0
-- note: status is one of: Delivered, Cancelled.
SELECT _row, status FROM raw_retail_orders WHERE status IS NULL OR status NOT IN ('Delivered', 'Cancelled');

-- check: accepted_values_city
-- table: raw_retail_orders
-- kind: accepted_values
-- expect: 0
-- note: city is one of: Riyadh, Jeddah, Dammam.
SELECT _row, city FROM raw_retail_orders WHERE city IS NULL OR city NOT IN ('Riyadh', 'Jeddah', 'Dammam');

-- check: accepted_values_channel
-- table: raw_retail_orders
-- kind: accepted_values
-- expect: 0
-- note: channel is one of: Web, Store.
SELECT _row, channel FROM raw_retail_orders WHERE channel IS NULL OR channel NOT IN ('Web', 'Store');

-- check: accepted_values_category
-- table: raw_retail_lines
-- kind: accepted_values
-- expect: 0
-- note: category is one of: Home, Books, Fitness.
SELECT _row, category FROM raw_retail_lines WHERE category IS NULL OR category NOT IN ('Home', 'Books', 'Fitness');

-- check: accepted_values_reason
-- table: raw_retail_refunds
-- kind: accepted_values
-- expect: 0
-- note: reason is one of: Damaged, Wrong item, Changed mind.
SELECT _row, reason FROM raw_retail_refunds WHERE reason IS NULL OR reason NOT IN ('Damaged', 'Wrong item', 'Changed mind');

-- check: accepted_values_priority
-- table: raw_service_tickets
-- kind: accepted_values
-- expect: 0
-- note: priority is one of: urgent, standard.
SELECT _row, priority FROM raw_service_tickets WHERE priority IS NULL OR priority NOT IN ('urgent', 'standard');

-- check: accepted_values_channel
-- table: raw_service_tickets
-- kind: accepted_values
-- expect: 0
-- note: channel is one of: web, phone, email.
SELECT _row, channel FROM raw_service_tickets WHERE channel IS NULL OR channel NOT IN ('web', 'phone', 'email');

-- check: accepted_values_supplier
-- table: raw_supplier_lines
-- kind: accepted_values
-- expect: 0
-- note: supplier is one of: Cedar, Palm, Dune.
SELECT _row, supplier FROM raw_supplier_lines WHERE supplier IS NULL OR supplier NOT IN ('Cedar', 'Palm', 'Dune');

-- check: accepted_values_cancelled
-- table: raw_supplier_lines
-- kind: accepted_values
-- expect: 0
-- note: cancelled is one of: 0, 1.
SELECT _row, cancelled FROM raw_supplier_lines WHERE cancelled IS NULL OR cancelled NOT IN ('0', '1');

-- check: valid_date_order_date
-- table: raw_retail_orders
-- kind: valid_format
-- expect: 0
-- note: order_date is a real calendar date written as YYYY-MM-DD. A date such as 2026-02-30 fails.
SELECT _row, order_date FROM raw_retail_orders
WHERE order_date IS NULL OR NOT (order_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(order_date) = order_date);

-- check: valid_date_refund_date
-- table: raw_retail_refunds
-- kind: valid_format
-- expect: 0
-- note: refund_date is a real calendar date written as YYYY-MM-DD. A date such as 2026-02-30 fails.
SELECT _row, refund_date FROM raw_retail_refunds
WHERE refund_date IS NULL OR NOT (refund_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(refund_date) = refund_date);

-- check: valid_date_ordered_at
-- table: raw_supplier_lines
-- kind: valid_format
-- expect: 0
-- note: ordered_at is a real calendar date written as YYYY-MM-DD. A date such as 2026-02-30 fails.
SELECT _row, ordered_at FROM raw_supplier_lines
WHERE ordered_at IS NULL OR NOT (ordered_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(ordered_at) = ordered_at);

-- check: valid_date_promised_at
-- table: raw_supplier_lines
-- kind: valid_format
-- expect: 0
-- note: promised_at is a real calendar date written as YYYY-MM-DD. A date such as 2026-02-30 fails.
SELECT _row, promised_at FROM raw_supplier_lines
WHERE promised_at IS NULL OR NOT (promised_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(promised_at) = promised_at);

-- check: valid_date_received_at
-- table: raw_supplier_receipts
-- kind: valid_format
-- expect: 0
-- note: received_at is a real calendar date written as YYYY-MM-DD. A date such as 2026-02-30 fails.
SELECT _row, received_at FROM raw_supplier_receipts
WHERE received_at IS NULL OR NOT (received_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(received_at) = received_at);

-- check: valid_timestamp_opened_at
-- table: raw_service_tickets
-- kind: valid_format
-- expect: 1
-- note: opened_at is a real timestamp written as YYYY-MM-DDTHH:MM:SS. The source project's file has one impossible date (2026-02-30, ticket BAD2), listed in its quarantine log.
SELECT _row, opened_at FROM raw_service_tickets
WHERE opened_at IS NULL OR NOT (opened_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]' AND datetime(opened_at) = REPLACE(opened_at, 'T', ' '));

-- check: valid_timestamp_resolved_at
-- table: raw_service_tickets
-- kind: valid_format
-- expect: 0
-- note: resolved_at is blank or a real timestamp written as YYYY-MM-DDTHH:MM:SS.
SELECT _row, resolved_at FROM raw_service_tickets
WHERE resolved_at IS NULL OR (resolved_at <> '' AND NOT (resolved_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]' AND datetime(resolved_at) = REPLACE(resolved_at, 'T', ' ')));

-- check: integer_format
-- table: raw_retail_lines
-- kind: valid_format
-- expect: 0
-- note: quantity, unit_price_halala, discount_halala hold whole numbers written without spaces, decimals or leading zeros.
SELECT _row FROM raw_retail_lines WHERE quantity IS NULL OR CAST(quantity AS INTEGER) || '' <> quantity OR unit_price_halala IS NULL OR CAST(unit_price_halala AS INTEGER) || '' <> unit_price_halala OR discount_halala IS NULL OR CAST(discount_halala AS INTEGER) || '' <> discount_halala;

-- check: integer_format
-- table: raw_retail_refunds
-- kind: valid_format
-- expect: 0
-- note: refund_halala hold whole numbers written without spaces, decimals or leading zeros.
SELECT _row FROM raw_retail_refunds WHERE refund_halala IS NULL OR CAST(refund_halala AS INTEGER) || '' <> refund_halala;

-- check: integer_format
-- table: raw_supplier_lines
-- kind: valid_format
-- expect: 0
-- note: quantity hold whole numbers written without spaces, decimals or leading zeros.
SELECT _row FROM raw_supplier_lines WHERE quantity IS NULL OR CAST(quantity AS INTEGER) || '' <> quantity;

-- check: integer_format
-- table: raw_supplier_receipts
-- kind: valid_format
-- expect: 0
-- note: quantity hold whole numbers written without spaces, decimals or leading zeros.
SELECT _row FROM raw_supplier_receipts WHERE quantity IS NULL OR CAST(quantity AS INTEGER) || '' <> quantity;

-- check: positive_amounts
-- table: raw_retail_lines
-- kind: positive_values
-- expect: 1
-- note: Quantity and unit price are above zero, the discount is not negative and not above quantity times price. The retail source file has one line with quantity -1 (L99999), listed in its quarantine log.
SELECT _row, line_id FROM raw_retail_lines
WHERE CAST(quantity AS INTEGER) <= 0 OR CAST(unit_price_halala AS INTEGER) <= 0
   OR CAST(discount_halala AS INTEGER) < 0
   OR CAST(discount_halala AS INTEGER) > CAST(quantity AS INTEGER) * CAST(unit_price_halala AS INTEGER);

-- check: positive_refund
-- table: raw_retail_refunds
-- kind: positive_values
-- expect: 0
-- note: Every refund amount is above zero.
SELECT _row, refund_id FROM raw_retail_refunds WHERE CAST(refund_halala AS INTEGER) <= 0;

-- check: positive_quantity
-- table: raw_supplier_lines
-- kind: positive_values
-- expect: 0
-- note: Every ordered quantity is above zero.
SELECT _row, line_id FROM raw_supplier_lines WHERE CAST(quantity AS INTEGER) <= 0;

-- check: positive_quantity
-- table: raw_supplier_receipts
-- kind: positive_values
-- expect: 1
-- note: Every received quantity is above zero. The supplier source file has one receipt of -2 units (BAD2), listed in its quarantine log.
SELECT _row, receipt_id FROM raw_supplier_receipts WHERE CAST(quantity AS INTEGER) <= 0;

-- check: lines_have_orders
-- table: raw_retail_lines
-- kind: referential_integrity
-- expect: 1
-- note: Every line points to an order in raw_retail_orders. One line (L99998) points to the order MISSING, listed in the source project's quarantine log.
SELECT _row, line_id, order_id FROM raw_retail_lines WHERE order_id NOT IN (SELECT order_id FROM raw_retail_orders);

-- check: refunds_have_lines
-- table: raw_retail_refunds
-- kind: referential_integrity
-- expect: 1
-- note: Every refund points to a line in raw_retail_lines. One refund (R99998) points to the line MISSING, listed in the source project's quarantine log.
SELECT _row, refund_id, line_id FROM raw_retail_refunds WHERE line_id NOT IN (SELECT line_id FROM raw_retail_lines);

-- check: receipts_have_lines
-- table: raw_supplier_receipts
-- kind: referential_integrity
-- expect: 1
-- note: Every receipt points to an order line in raw_supplier_lines. One receipt (BAD1) points to the line missing, listed in the source project's quarantine log.
SELECT _row, receipt_id, line_id FROM raw_supplier_receipts WHERE line_id NOT IN (SELECT line_id FROM raw_supplier_lines);

-- check: resolved_not_before_opened
-- table: raw_service_tickets
-- kind: business_rule
-- expect: 1
-- note: No ticket is resolved before it was opened. The ticket source file has one (BAD1), listed in its quarantine log.
SELECT _row, ticket_id FROM raw_service_tickets WHERE resolved_at <> '' AND resolved_at < opened_at;

-- check: promised_not_before_ordered
-- table: raw_supplier_lines
-- kind: business_rule
-- expect: 0
-- note: No line is promised before the day it was ordered.
SELECT _row, line_id FROM raw_supplier_lines WHERE promised_at < ordered_at;
