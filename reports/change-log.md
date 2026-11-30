# Change log

Every change to a metric definition is written down here with the numbers before and after. A definition is never edited in place. The old view stays in the database, the new version gets its own view and its own row in the dictionary, and both can be rebuilt by the scripts.

## C001: on-time-in-full rule, version 2 (30 Nov 2026)

Metric: SUP-01 `otif_rate`, share of supplier orders received on time and in full. Version 1 is the view `m_supplier_otif_rate`. Version 2 is `m_supplier_otif_rate_v2`.

This change is a practice scenario. I made it up to show how a definition change is handled. No supplier agreed to a grace period, and the two days are an example value, not a real term.

### What changed

Version 1 counts a line as on time when the running total of its receipts reaches the ordered quantity on or before the promised date of the line. Partial receipts add up, but the receipt that completes the line has to arrive by the promised date. One late line fails the whole order.

Version 2 lets the completing receipt arrive up to two days after the promised date. The number of days is the parameter `supplier_grace_days` in `layer_params`. One consequence follows from the rule: an order can only be judged once its grace window has closed. Under version 2 an order is eligible when its latest promised date plus two days is on or before the cutoff of 2026-03-31, so orders promised on 30 or 31 March are not judged yet.

Everything else is unchanged: partial receipts still add up, cancelled lines are ignored, receipts after the cutoff are ignored, and one late line still fails the order.

### Steps

1. I added `sql/changes/c001_otif_grace_window.sql`. It only creates a view. The version 1 view and its file were not touched.
2. I added a row for SUP-01 version 2 to `metrics/dictionary.csv` and changed the status of version 1 to `superseded`.
3. I wrote `m_supplier_otif_rate_v2.reconciles_to_raw` in `sql/tests/06_reconciliation.sql`. It recomputes version 2 from the raw tables with its own SQL. `m_supplier_otif_rate_v2.grain_is_unique` covers the shape of the view, and the dictionary check `views_documented` would fail for a view that has no dictionary row.
4. The parity check `m_supplier_otif_rate.matches_published_suppliers` still passes, so version 1 still gives the numbers the source project published.
5. I compared the two versions with `python compare_versions.py --write`. The tables below come from that script.

### Before and after

Cutoff 2026-03-31, grace period of 2 days. The change in rate is in percentage points.

<!-- table:otif-comparison:start -->
| Supplier | Eligible orders v1 | OTIF orders v1 | OTIF rate v1 | Eligible orders v2 | OTIF orders v2 | OTIF rate v2 | Change in rate |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Cedar | 170 | 9 | 5.29% | 165 | 19 | 11.52% | +6.23 points |
| Dune | 167 | 8 | 4.79% | 163 | 27 | 16.56% | +11.77 points |
| Palm | 172 | 8 | 4.65% | 166 | 13 | 7.83% | +3.18 points |
| **All suppliers** | 509 | 25 | 4.91% | 494 | 59 | 11.94% | +7.03 points |
<!-- table:otif-comparison:end -->

Across all suppliers the OTIF rate goes from 4.91% (25 of 509 orders) to 11.94% (59 of 494 orders), a rise of 7.03 points.

### Why the numbers differ

Two things move, and the table shows how much each one contributes.

<!-- table:otif-decomposition:start -->
| Group of orders | Orders | OTIF under v1 | OTIF under v2 |
| --- | ---: | ---: | ---: |
| Judged under both versions, on time in both | 23 | 23 | 23 |
| Judged under both, late under v1 and inside the grace window: latest line finished 1 day late | 16 | 0 | 16 |
| Judged under both, late under v1 and inside the grace window: latest line finished 2 days late | 20 | 0 | 20 |
| Judged under both, still failing under v2 (a line unfinished at the cutoff or more than 2 days late) | 435 | 0 | 0 |
| Judged under v1 only (latest promise on one of the last 2 days before the cutoff) | 15 | 2 | not judged |
| All orders eligible under v1 | 509 | 25 | 59 (on 494 orders) |
<!-- table:otif-decomposition:end -->

The numerator rises because 36 orders had every line complete, but at least one of them one or two days after its promised date. Version 1 fails them and version 2 passes them. Nothing goes the other way: no order that was on time under version 1 fails under version 2, and the script stops with an error if that ever happens.

The denominator falls from 509 to 494 because 15 orders have their latest promise on 30 or 31 March. Their grace window is still open at the cutoff, so version 2 does not judge them. Two of them were on time under version 1, which is why the version 2 numerator does not simply add the 36 to 25.

The 435 orders that still fail have a line that was missing at the cutoff or arrived more than two days late. The generator produces many late and partial deliveries on purpose, so the low rates in both versions come from the scenario and not from any real supplier.

### How much the result depends on the grace period

The number of days changes the answer a lot. With 0 days version 2 gives version 1 back, which the script checks.

<!-- table:otif-sensitivity:start -->
| Grace days | Eligible orders | OTIF orders | OTIF rate |
| ---: | ---: | ---: | ---: |
| 0 | 509 | 25 | 4.91% |
| 1 | 499 | 39 | 7.82% |
| 2 | 494 | 59 | 11.94% |
| 3 | 484 | 74 | 15.29% |
| 4 | 478 | 93 | 19.46% |
| 5 | 465 | 119 | 25.59% |
<!-- table:otif-sensitivity:end -->

This is the main reason a definition change needs an owner and a record. Two days against three days moves the rate by more than three points.

### Reproduce it

```sh
python build_layer.py
python compare_versions.py          # prints the tables
python compare_versions.py --check  # exits 1 if this file is out of date
```

Both views are in `outputs/metrics.sqlite` after a build, and `outputs/metric-values.csv` lists every row of both versions.
