# Metric dictionary and tested SQL metric layer

I built a small SQLite metric layer with a written metric dictionary, automated data checks and one recorded change to a definition. All the data is synthetic. It comes from three of my earlier projects (retail returns, service requests and supplier delivery), and nothing here is real company data or was used in production. The layer is a small demonstration of the practice, not a warehouse.

## Why I built it

My earlier projects calculate useful numbers such as refund rates, SLA breach rates and on-time-in-full. None of them wrote down what each number means: its grain, its numerator and denominator, and what happens in the awkward cases. None of them had automated tests on the data either. A review of 38 Saudi analyst job postings (November 2026) found that 20 asked for SQL, 17 for data quality or validation practice and 9 for defining, tracking or reporting KPIs. The more senior postings asked for metric definitions in one governed layer, with validation rules and reconciliation checks. This project is my attempt at the two parts that were missing.

## What is in it

- **Raw tables.** `build_layer.py` loads the six CSV files from `data/` into SQLite as text, with the row number of each record. The files are byte-for-byte copies of the earlier projects' data.
- **Staging views.** The cleaning rules of the earlier projects, rewritten in SQL. Each raw row is either accepted or listed in `stg_quarantine` with the rule that rejected it. 14 rows are rejected.
- **Metric views.** One SQL view per metric in `sql/metrics/`. There are 11 metrics and 12 views, because on-time-in-full has two versions.
- **The dictionary.** `metrics/dictionary.csv` (and `metrics/dictionary.md`, written from it) gives each metric a definition, unit, grain, numerator, denominator, filters and exclusions, edge cases, an owner role, the SQL view, and the part of the earlier project the definition came from.
- **Data checks.** 144 checks in `sql/tests/`, run by `checks.py`: row counts against the CSV files, unique keys, required fields, accepted values, formats, references between tables, rows accounted for in staging, parity with the numbers the earlier projects published, and reconciliation of every metric to a recomputation from the raw tables.
- **A recorded change.** Change C001 gives the on-time-in-full rule a two-day grace period. `reports/change-log.md` has the numbers before and after. The old view is still there and both versions rebuild from the scripts.
- **A catalog page.** `outputs/metric-catalog.html` is a searchable table of the dictionary that opens from disk.

## Run it

Python 3.10 or later and SQLite 3.25 or later (for window functions). The layer, the checks and the tests use only the standard library. `crosscheck_pandas.py` needs pandas.

```sh
python build_layer.py                 # builds outputs/metrics.sqlite
python checks.py                      # runs the 144 checks, exits 1 if any fails
python -m unittest -v                 # edge cases, planted defects, report numbers (about 4 minutes)
python compare_versions.py --check    # the change-log tables match the database
python build_catalog.py --check       # dictionary.md and the catalog match the CSV

python -m pip install -r requirements.txt
python crosscheck_pandas.py           # second implementation of every metric in pandas
```

On Windows I run Python with `-X utf8`. Open `outputs/metric-catalog.html` in a browser. It needs no server and loads nothing from the network.

I tested this on Python 3.13.5 with SQLite 3.49.1. I did not run it on older versions.

## How a check looks

A check is a header and one query that returns the offending rows. Zero rows means the data is as expected.

```sql
-- check: unique_key
-- table: raw_service_tickets
-- kind: unique_key
-- expect: 1
-- note: Counts surplus rows for a repeated ticket_id. T0001 appears twice with identical values.
SELECT ticket_id, _row
FROM (SELECT ticket_id, _row, ROW_NUMBER() OVER (PARTITION BY ticket_id ORDER BY _row) AS copy_no
      FROM raw_service_tickets)
WHERE copy_no > 1;
```

`checks.py` prints one line per check with PASS or FAIL, the table, the offending row count and the expected count. It exits with 1 when any check fails.

The source files contain a few defects on purpose, which the earlier projects planted to test their own cleaning. Ten checks therefore expect a number above zero, and they pass only when they find exactly that many rows, so a new defect still fails them. `data/DICTIONARY.md` lists the documented defects.

`test_checks.py` shows that the checks can fail. It copies the data, SQL and dictionary into a temporary folder, plants one defect, rebuilds the layer there and asserts that the right check fails and names the right table. The defects include a duplicate key, a blank required field, an unknown status, an orphan reference, a total that stops reconciling, a boundary slip in the SLA rule, rows lost during loading and a dictionary entry with a person as owner.

## Folders

| Path | Contents |
| --- | --- |
| `data/` | Source CSV files in one folder per earlier project, the published results of those projects in `reference/`, `SOURCES.csv` (hashes and record counts) and `DICTIONARY.md` |
| `sql/staging/` | Cleaning rules as SQL views |
| `sql/metrics/` | Intermediate views and one view per metric |
| `sql/changes/` | Change C001, the version 2 view |
| `sql/tests/` | The 144 checks and the setup script for the reconciliation checks |
| `metrics/` | `dictionary.csv` and `dictionary.md` |
| `outputs/` | `metrics.sqlite`, `metric-values.csv`, `check-results.csv`, `otif-v1-vs-v2.csv` and `metric-catalog.html` |
| `reports/` | `findings.md`, `validation.md`, `change-log.md` and screenshots of the catalog page |

## Limits

The cutoffs, SLA targets and cleaning rules are the scenario rules of my earlier projects, not anyone's policy, and the generator makes late and partial deliveries on purpose. The owner roles are assumed and nobody in such a role has reviewed the definitions. I did not use dbt, Power BI or any real company data, and the layer has not run in production. `reports/validation.md` says what I ran and what I did not.
