-- Source files. The loader reads the CSV files; these checks read them again from disk
-- (through the temporary table source_files that checks.py builds) and compare.

-- check: files_match_register
-- table: source_files
-- kind: source_register
-- expect: 0
-- note: Every file in data/SOURCES.csv exists, has the registered SHA-256 hash and the registered number of records.
SELECT source_id, file, rows_registered, rows_in_file
FROM source_files
WHERE sha256_actual IS NOT sha256_registered OR rows_in_file IS NOT rows_registered
UNION ALL
SELECT 'registry is empty', NULL, NULL, NULL WHERE (SELECT COUNT(*) FROM source_files) = 0;

-- check: row_count_matches_csv
-- table: raw_retail_orders
-- kind: row_count
-- expect: 0
-- note: The table has as many rows as its CSV file has data records (counted by checks.py, not by the loader), and is not empty.
SELECT t.n AS rows_in_table, f.rows_in_file
FROM (SELECT COUNT(*) AS n FROM raw_retail_orders) t
LEFT JOIN source_files f ON f.table_name = 'raw_retail_orders'
WHERE f.rows_in_file IS NULL OR f.rows_in_file <> t.n OR t.n = 0;

-- check: row_count_matches_csv
-- table: raw_retail_lines
-- kind: row_count
-- expect: 0
-- note: The table has as many rows as its CSV file has data records (counted by checks.py, not by the loader), and is not empty.
SELECT t.n AS rows_in_table, f.rows_in_file
FROM (SELECT COUNT(*) AS n FROM raw_retail_lines) t
LEFT JOIN source_files f ON f.table_name = 'raw_retail_lines'
WHERE f.rows_in_file IS NULL OR f.rows_in_file <> t.n OR t.n = 0;

-- check: row_count_matches_csv
-- table: raw_retail_refunds
-- kind: row_count
-- expect: 0
-- note: The table has as many rows as its CSV file has data records (counted by checks.py, not by the loader), and is not empty.
SELECT t.n AS rows_in_table, f.rows_in_file
FROM (SELECT COUNT(*) AS n FROM raw_retail_refunds) t
LEFT JOIN source_files f ON f.table_name = 'raw_retail_refunds'
WHERE f.rows_in_file IS NULL OR f.rows_in_file <> t.n OR t.n = 0;

-- check: row_count_matches_csv
-- table: raw_service_tickets
-- kind: row_count
-- expect: 0
-- note: The table has as many rows as its CSV file has data records (counted by checks.py, not by the loader), and is not empty.
SELECT t.n AS rows_in_table, f.rows_in_file
FROM (SELECT COUNT(*) AS n FROM raw_service_tickets) t
LEFT JOIN source_files f ON f.table_name = 'raw_service_tickets'
WHERE f.rows_in_file IS NULL OR f.rows_in_file <> t.n OR t.n = 0;

-- check: row_count_matches_csv
-- table: raw_supplier_lines
-- kind: row_count
-- expect: 0
-- note: The table has as many rows as its CSV file has data records (counted by checks.py, not by the loader), and is not empty.
SELECT t.n AS rows_in_table, f.rows_in_file
FROM (SELECT COUNT(*) AS n FROM raw_supplier_lines) t
LEFT JOIN source_files f ON f.table_name = 'raw_supplier_lines'
WHERE f.rows_in_file IS NULL OR f.rows_in_file <> t.n OR t.n = 0;

-- check: row_count_matches_csv
-- table: raw_supplier_receipts
-- kind: row_count
-- expect: 0
-- note: The table has as many rows as its CSV file has data records (counted by checks.py, not by the loader), and is not empty.
SELECT t.n AS rows_in_table, f.rows_in_file
FROM (SELECT COUNT(*) AS n FROM raw_supplier_receipts) t
LEFT JOIN source_files f ON f.table_name = 'raw_supplier_receipts'
WHERE f.rows_in_file IS NULL OR f.rows_in_file <> t.n OR t.n = 0;
