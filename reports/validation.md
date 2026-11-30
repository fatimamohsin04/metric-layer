# Validation

Checked 30 Nov 2026 on Windows 11 with Python 3.13.5, SQLite 3.49.1, pandas 2.3.3 and Microsoft Edge 158. Everything below was run from inside the project folder.

## Commands run

| Command | Result |
| --- | --- |
| `python -X utf8 build_layer.py` | Exit 0. Loaded 1,202, 2,347, 344, 1,503, 1,190 and 1,944 raw rows, 8 reference tables and 22 SQL files, which gave 30 views and 12 dictionary rows. |
| `python -X utf8 checks.py` | Exit 0. 144 checks, 144 PASS, 0 FAIL, in about 10 seconds. |
| `python -X utf8 crosscheck_pandas.py` | Exit 0. 12 metric views compared, 0 differ. |
| `python -X utf8 compare_versions.py --check` | Exit 0. The tables in `reports/change-log.md` match the database. |
| `python -X utf8 build_catalog.py --check` | Exit 0. `metrics/dictionary.md` and `outputs/metric-catalog.html` match `metrics/dictionary.csv`. |
| `python -X utf8 -m unittest -v` | Exit 0. 51 tests, all OK, in 234 seconds (23 in `test_checks.py`, 18 in `test_metrics.py`, 7 in `test_reports.py`, 3 in `test_crosscheck.py`). Most of the time goes on the planted-defect tests, which rebuild the layer and run all 144 checks once per defect. |

## Same result on every build

I built the layer three times, twice into scratch folders and once into `outputs/`. The three database files have the same SHA-256 hash (first 16 characters `46D9BFAF94C88BB0`) and so do the three `metric-values.csv` files (`4B747595D3CF8A01`). `test_two_builds_give_identical_databases_and_exports` also compares the two files byte for byte and compares a full SQL dump of each database.

## The source data is unchanged

The six CSV files and the eight published-result files were copied from the three earlier projects. I compared each copy with its original by SHA-256 and all 14 were identical. The original projects were only read. `checks.py` compares the hashes and record counts in `data/SOURCES.csv` with the files on every run.

## The definitions match the earlier projects

I compared the layer with what the earlier projects published, and I did not rerun their code. Thirteen parity checks cover the monthly and category tables and the totals for retail, the channel table for service, the supplier table for delivery, and the three quarantine logs. All pass. The 14 raw rows the layer rejects are the same rows, with the same repeat counts, that the earlier projects rejected. The pandas script is a third calculation, with its own cleaning rules, and it agrees with all 12 views.

## Edge cases from the dictionary

`test_metrics.py` builds a layer from a few lines of hand-written data for each domain and compares the views with numbers I worked out on paper from the definitions before comparing: 18 tests, all passing. They cover a partial refund added to another partial refund, a refund that would exceed its line and is rejected while a smaller later refund is still accepted, a conflicting duplicate order, an exact duplicate, a delivered order whose only line is invalid, an SLA deadline met to the second and one missed by a second, an open ticket past its deadline, a ticket resolved only after the cutoff, a ticket opened after the cutoff, split receipts that add up to a line, a receipt that would take a line over its quantity, a receipt after the cutoff, a cancelled line inside an active order, and the effect of moving a cutoff parameter. Two more tests show that version 1 of the OTIF rule does not change when the grace parameter changes, and that version 2 with zero grace days gives version 1 back.

## The checks can fail

`test_checks.py` plants one defect at a time in a copy of the data, SQL or dictionary, rebuilds the layer there and runs all 144 checks. Each test asserts which check fails, the table it names and the offending row count.

| Defect planted in the copy | Check that fails | Table named | Offending rows (expected) |
| --- | --- | --- | --- |
| Ticket `T0002` repeated | `unique_key` | `raw_service_tickets` | 2 (1) |
| A ticket with a blank priority | `not_null` and `accepted_values_priority` | `raw_service_tickets` | 1 and 1 (0) |
| An order with the status "Shipped" | `accepted_values_status` | `raw_retail_orders` | 1 (0) |
| A receipt for a line that does not exist | `receipts_have_lines` | `raw_supplier_receipts` | 2 (1) |
| A refund for a line that does not exist | `refunds_have_lines` | `raw_retail_refunds` | 2 (1) |
| The status filter removed from the net sales view | `reconciles_to_raw`, `matches_published_monthly` | `m_retail_net_sales` | at least 7 (0) |
| `>` changed to `>=` in the SLA breach rule | `reconciles_to_raw`, `matches_published_channels` | `m_service_sla_breach_rate` | not asserted (0) |
| Duplicate removal switched off in ticket staging | `unique_key` | `stg_service_tickets` | 1 (0) |
| Three rows deleted from a loaded table | `row_count_matches_csv` | `raw_supplier_receipts` | 1 (0) |
| A CSV file edited without updating `SOURCES.csv` | `files_match_register` | `source_files` | 1 (0) |
| A person as owner, an undocumented view, a blank definition, a wrong grain | `owner_is_a_role`, `views_documented`, `required_fields_filled`, `grain_columns_match_view` | `metric_dictionary` | 1 each (0) |
| The service cutoff parameter moved without the dictionary | `cutoff_text_matches_parameters` | `metric_dictionary` | not asserted (0) |

Other tests in the same file check that an unchanged copy passes all 144 checks, that blanking `resolved_at` is not reported as a null defect, that the script exits with code 1 when a check fails (in the same process and as a separate process), that a missing database gives exit code 2, that a suite with no checks, a duplicate check name or a malformed header is refused, that a SQL error in a check counts as a failure, and that running the checks does not change the database file.

I also tested my own tests by breaking the code they are meant to protect, one change at a time, and restoring each file from a byte copy afterwards (I confirmed the hashes matched). All seven changes made a test fail.

| Change to the real files | Test that failed |
| --- | --- |
| Raw unique-key checks made unable to find anything | The duplicate-key test (offending 0 instead of 2) |
| Reconciliation checks made unable to find anything | The two reconciliation tests |
| `checks.py` made to exit 0 whatever happened | Both exit-code tests |
| Receipt staging changed so a rejected receipt uses up quantity | 3 tests in `test_metrics.py` |
| Row-count check made unable to find anything | The lost-rows test |
| Exact-duplicate refunds no longer recognised as duplicates (they are then rejected for another reason) | 1 test in `test_metrics.py` |
| Return-rate numerator changed to count all orders | 1 test in `test_metrics.py` |

`test_crosscheck.py` does the same for the pandas script. It agrees on the project data, and it reports a difference when a service view drops a filter or when the version 2 grace window is one day short.

## The catalog page

I opened `outputs/metric-catalog.html` in Microsoft Edge 158 from disk, driven by a Playwright script that is not part of the project. It showed 12 of 12 entries. Searching "refund" showed 4 entries and "partial receipts cutoff" showed 2. Searching "restarts the clock", text that appears only under Details, showed 1. The domain filter and the Details button worked. The page had no console errors and made no request other than loading itself. It had no horizontal overflow at 1280 and 390 pixels wide, and with JavaScript turned off all 12 entries were visible. Screenshots are in `reports/images/`. My first screenshots showed a clipped button, a search box too narrow for its hint and a very tall table on a phone, and I fixed all three.

## Problems I found while building

- My first version of the reconciliation setup used temporary views, and the check suite ran for minutes because each correlated query rebuilt a view for every row. I changed them to temporary tables with indexes, and the suite now takes about 10 seconds.
- The first version of my check parser did not start a new check when a `-- check:` line followed SQL. I found this by rereading the code before running it. Tests now cover a header placed after SQL.
- Three expectations in my first draft of the tests were wrong: a dictionary row picked for a defect already had the value I was going to plant, a duplicate that staging no longer removes still counts as accounted for, and my test helper put `ORDER BY` before `FROM`. In each case the test was wrong and the layer was right.
- I wrote one assertion in `compare_versions.py` that could not fail (it ended in `or True`). I replaced it with a real one.
- A failed `setUpClass` left a database connection open and made Windows refuse to delete the temporary folder. The test classes now register their cleanup straight after creating each resource.

## What I did not verify

- I ran everything on one machine with Python 3.13.5 and SQLite 3.49.1. I did not try Python 3.10 to 3.12, older SQLite versions, macOS or Linux, although the code uses only the standard library.
- I viewed the catalog page in Edge only. I did not test it in another browser or with a screen reader.
- All the data is generated. I did not test the cleaning rules or the checks on real data, and I made no comparison with any real system.
- The owner roles are assumed, and no one in such a role has reviewed the definitions.
- The wording of the README and the reports has not been read by anyone other than me.
- dbt, Power BI and Tableau were not used, and nothing was run in production.