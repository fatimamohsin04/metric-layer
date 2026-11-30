# Findings

The layer has 11 metrics, which come to 12 views because on-time-in-full has two versions. They sit on the six synthetic tables from my retail, service and supplier projects. Staging rejects 14 raw rows, and all 144 data checks pass on the unchanged data. The figures below come from `outputs/metrics.sqlite` after `python build_layer.py`. They describe generated scenarios, so they say nothing about real retailers, service teams or suppliers.

## The layer reproduces the earlier projects

Before looking at anything new I checked that the SQL layer gives the numbers the earlier projects published, and it does. Retail has 1,129 delivered orders and SAR 285,157.00 of net sales. Service has 747 breaches among 1,474 eligible tickets. Supplier delivery has 25 on-time-in-full orders among 509 eligible orders. The 14 rows the layer rejects are the same 14 rows those projects put in their quarantine logs. The parity checks in `sql/tests/05_parity.sql` compare every published figure with the files in `data/reference/`. A separate pandas script (`crosscheck_pandas.py`) recomputes all 12 views from the CSV files and agrees with them.

## Same data, different questions

**Retail.** Two reasonable measures of returns give very different numbers. 26.57% of delivered orders (300 of 1,129) have at least one accepted refund, but refunds are only 7.46% of sales (SAR 22,993.00 of SAR 308,150.00). The gap comes from partial refunds. Of the 341 accepted refunds, 240 are for less than the value of their line, and 215 orders have a refund on some of their lines and not on others. The dictionary entry for the order return rate says that any accepted refund counts the order once, and the refund value rate is a separate metric. That is what stops the two figures being quoted as the same thing. By category the refund value rate is 11.97% for Fitness, 5.47% for Home and 5.30% for Books. The generator makes Fitness refunds more likely, so this is a setting of the scenario and not a result.

**Service.** Of the 1,474 tickets whose deadline had passed by the cutoff, 747 breached their target (50.68%). A report that only looks at resolved tickets gives 42.08% (537 of 1,276), about 8.6 points lower. The difference is the 210 tickets that were past their deadline and still unresolved at the cutoff. A resolved-only rate cannot see them, so I gave them their own metric (`overdue_open_tickets`). Three boundary cases move the numbers and are written into the definition. 28 resolved tickets were closed exactly at their deadline and count as on time. 17 tickets were resolved after the cutoff and count as unresolved. 26 tickets were opened before the cutoff but are not due yet, so they are in neither count of the breach rate.

**Supplier delivery.** Under the first version of the rule, 25 of 509 eligible orders (4.91%) were received on time and in full. 207 of them were incomplete at the cutoff, with 6,262 units still missing. The generator makes late and partial deliveries on purpose, so a rate this low is a feature of the scenario. The cutoff matters here too: 255 accepted receipts are dated after 31 March 2026 and are ignored. The 600 orders split into 509 eligible orders, 61 that are not due yet and 30 that were cancelled in full.

## One definition changed, with real numbers

Change C001 lets a line finish up to two days after its promised date and still count as on time. The rate goes from 4.91% (25 of 509 orders) to 11.94% (59 of 494 orders). 36 orders move from failing to passing, and 15 orders leave the denominator because their grace window had not closed by the cutoff. With one day of grace the rate is 7.82% and with three days it is 15.29%, so the answer depends strongly on a number that someone has to own. `reports/change-log.md` has the tables and the explanation. The two days are an example I chose for the exercise and not a real supplier term.

## What the checks say about the data

There are 144 checks: 12 on keys, 12 on required fields, 16 on accepted values, 12 on formats, 8 on positive amounts, 6 on references, 11 on business rules, 6 on row counts, 6 on row accounting, 12 on the grain of each view, 13 parity checks, 14 reconciliations, 14 on the dictionary, one on the range of the rates and one on the source files. Ten of them expect a number above zero because the source files hold documented defects, for example the repeated ticket `T0001` or the receipt with quantity -2. Each of those passes by finding exactly the documented number of rows. No check found a defect that the earlier projects had not already documented. That is not surprising, because the generator planted those defects itself. What shows that the checks can fail is `test_checks.py`, which plants defects in copies of the data and the SQL and is described in `reports/validation.md`.

## Limits

- All of the data is generated. The cleaning rules, the cutoffs and the SLA targets are the scenario rules of the earlier projects. They are not tested against real dirty data and are not anyone's policy.
- The dictionary describes owners as roles (retail operations manager, supply chain manager and so on). No person in such a role has reviewed the definitions, so "owner" shows who would decide a change and not who has agreed to these definitions.
- The service data has one resolution per ticket, so the dictionary can say what a reopened ticket would need but the layer cannot test it.
- Everything runs in SQLite on a single machine. It is a small demonstration of the practice of writing definitions, testing data and recording changes. It is not a deployed warehouse, and it does not use dbt or a dashboard tool.