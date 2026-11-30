# Metric dictionary

This file lists the 11 metrics in the layer (12 entries, because one metric has two versions). It is written by `build_catalog.py` from `metrics/dictionary.csv`, so change the CSV and rerun the script instead of editing this page. `build_layer.py` loads the same CSV into the table `metric_dictionary`, and the checks in `sql/tests/08_dictionary.sql` compare it with the views.

All numbers come from synthetic data. The definitions were taken from three earlier projects (`retail-returns-analysis`, `service-operations` and `supplier-delivery`); each entry says which part of that project it came from. Where I added a metric the source project did not publish, the entry says so.

## How to read an entry

- **Grain** is what one row of the view stands for, for example one order month or one supplier.
- **Numerator** and **denominator** say exactly what is counted or summed. Every metric view has the columns `numerator`, `denominator` and `value`, in that order, after its grain columns. A count or a sum has no denominator, and `value` repeats the numerator.
- **Filters and exclusions** lists what is left out, including the rows that the staging views reject.
- **Edge cases** names the situations that could change the number and says how each one is handled.
- **Owner role** is the job that would decide on a change to the definition. It is a role, not a person.
- **Status** is `active`, `comparison-only` (kept to show a bias) or `superseded` (replaced by a newer version that stays in the database).

## Summary

| ID | Metric | Domain | Unit | Grain | Owner role | View | Version | Status |
| --- | --- | --- | --- | --- | --- | --- | ---: | --- |
| RET-01 | delivered_orders | retail | orders | order_month | Retail operations manager | `m_retail_delivered_orders` | 1 | active |
| RET-02 | net_sales | retail | halalas | order_month | Retail finance lead | `m_retail_net_sales` | 1 | active |
| RET-03 | order_return_rate | retail | percent | order_month | Retail operations manager | `m_retail_order_return_rate` | 1 | active |
| RET-04 | refund_value_rate | retail | percent | category | Retail finance lead | `m_retail_refund_value_rate` | 1 | active |
| SVC-01 | sla_breach_rate | service | percent | channel | Customer service operations manager | `m_service_sla_breach_rate` | 1 | active |
| SVC-02 | resolved_only_breach_rate | service | percent | channel | Customer service operations manager | `m_service_resolved_only_breach_rate` | 1 | comparison-only |
| SVC-03 | open_backlog | service | tickets | channel | Customer service operations manager | `m_service_open_backlog` | 1 | active |
| SVC-04 | overdue_open_tickets | service | tickets | channel | Customer service operations manager | `m_service_overdue_open_tickets` | 1 | active |
| SUP-01 | otif_rate | supplier | percent | supplier | Supply chain manager | `m_supplier_otif_rate` | 1 | superseded |
| SUP-01 | otif_rate | supplier | percent | supplier | Supply chain manager | `m_supplier_otif_rate_v2` | 2 | active |
| SUP-02 | incomplete_orders | supplier | orders | supplier | Supply chain manager | `m_supplier_incomplete_orders` | 1 | active |
| SUP-03 | outstanding_units | supplier | units | supplier | Supply chain manager | `m_supplier_outstanding_units` | 1 | active |

## RET-01 delivered_orders, version 1 (active)

The number of orders that were delivered, counted by the month the order was placed.

- **Unit:** orders
- **Grain:** One row per order month (the month of order_date).
- **Numerator:** Accepted orders with status Delivered that have at least one accepted line.
- **Denominator:** Not applicable. This is a count.
- **Filters and exclusions:** Cancelled orders are left out. Orders rejected in staging are left out: copies after the first of an exact duplicate, both versions of a conflicting duplicate, and rows with an invalid date, status, city or channel.
- **Edge cases:** An order with an exact duplicate row counts once. When two rows share an order id but disagree (the source file has one such pair, O0002), neither is trusted, the order is not counted and its lines are rejected too. A delivered order whose lines were all rejected has nothing to sum and would not be counted; the source project lists this as an open gap in its own rules, and the check orders_have_lines shows it does not happen in this data.
- **Observation cutoff:** None. The extract is complete: orders placed 2025-01-01 to 2025-06-30. The source project describes the refunds as running to 2025-07-31; the latest accepted refund is dated 2025-07-14.
- **Owner role:** Retail operations manager
- **SQL view:** `m_retail_delivered_orders`
- **Source project:** retail-returns-analysis. **Derived from:** README (Definitions); pipeline.py clean() for the exclusions; views.sql order_finance and queries/monthly.sql for the count.

## RET-02 net_sales, version 1 (active)

Sales after discounts minus accepted refunds, for delivered orders, in halalas (100 halalas = SAR 1).

- **Unit:** halalas
- **Grain:** One row per order month. A refund belongs to the month of the original order, not to the month of the refund.
- **Numerator:** Quantity times unit price minus the line discount, summed over accepted lines of delivered orders, minus the accepted refunds on those lines.
- **Denominator:** Not applicable. This is a sum.
- **Filters and exclusions:** Delivered orders only. Only accepted refunds are subtracted. Tax, delivery fees, payment fees and product cost are not in the data, so net sales is not profit.
- **Edge cases:** discount_halala is the discount for the whole line, not for each unit. A partial refund subtracts only the amount refunded. Refunds are added up per line before the line is joined to its order, so a line with two refunds is not counted twice. A refund that would take the total refunded on a line above the line's sales is rejected in staging (the source file has one, R99999), and so is a refund on a cancelled order. A June order can have a July refund and stays in June. The view also shows sales_halala, refund_halala and the month-on-month change in net sales (net_change_pct, empty for the first month).
- **Observation cutoff:** None. The extract is complete: orders placed 2025-01-01 to 2025-06-30. The source project describes the refunds as running to 2025-07-31; the latest accepted refund is dated 2025-07-14.
- **Owner role:** Retail finance lead
- **SQL view:** `m_retail_net_sales`
- **Source project:** retail-returns-analysis. **Derived from:** README (Definitions); views.sql line_finance and order_finance; queries/monthly.sql for net_change_pct; pipeline.py clean() for the refund rules.

## RET-03 order_return_rate, version 1 (active)

The share of delivered orders that have at least one accepted refund.

- **Unit:** percent
- **Grain:** One row per order month.
- **Numerator:** Delivered orders with at least one accepted refund on any of their lines.
- **Denominator:** Delivered orders (RET-01).
- **Filters and exclusions:** Delivered orders only. Cancelled orders are in neither count.
- **Edge cases:** A partial refund counts: an order with one refunded line out of three is a returned order, and an order with several refunds counts once. The rate counts orders, not money or units, so a small refund weighs as much as a full one; RET-04 measures the money. Refunds are assigned to the order month, so in live data the latest months would keep changing until their refund window closed. The source project describes the sample extract as complete to 2025-07-31.
- **Observation cutoff:** None. The extract is complete: orders placed 2025-01-01 to 2025-06-30. The source project describes the refunds as running to 2025-07-31; the latest accepted refund is dated 2025-07-14.
- **Owner role:** Retail operations manager
- **SQL view:** `m_retail_order_return_rate`
- **Source project:** retail-returns-analysis. **Derived from:** README (Definitions, order return rate); queries/monthly.sql order_return_rate_pct; views.sql has_return.

## RET-04 refund_value_rate, version 1 (active)

Accepted refund value as a share of sales after discounts, by product category.

- **Unit:** percent
- **Grain:** One row per product category.
- **Numerator:** Accepted refunds on lines of the category, in halalas.
- **Denominator:** Sales after discounts of the category's accepted lines in delivered orders, in halalas.
- **Filters and exclusions:** Delivered orders only. Only accepted refunds count.
- **Edge cases:** A partial refund adds only the amount refunded. The category rates cannot be averaged to get an overall rate; the overall rate is total refunds divided by total sales. It differs from the order return rate (RET-03), which counts orders. The generator makes Fitness refunds more likely, so a higher Fitness rate shows that setting and says nothing about real customers.
- **Observation cutoff:** None. The extract is complete: orders placed 2025-01-01 to 2025-06-30. The source project describes the refunds as running to 2025-07-31; the latest accepted refund is dated 2025-07-14.
- **Owner role:** Retail finance lead
- **SQL view:** `m_retail_refund_value_rate`
- **Source project:** retail-returns-analysis. **Derived from:** queries/categories.sql refund_value_rate_pct; README (Definitions).

## SVC-01 sla_breach_rate, version 1 (active)

Of the tickets whose deadline had passed at the cutoff, the share that were resolved late or are still unresolved.

- **Unit:** percent
- **Grain:** One row per ticket channel (web, phone, email).
- **Numerator:** Eligible tickets that breached: not resolved by the cutoff, or resolved after the deadline.
- **Denominator:** Eligible tickets: opened by the cutoff, with a deadline at or before the cutoff.
- **Filters and exclusions:** The deadline is the opening time plus a target in elapsed hours: 24 for urgent and 48 for standard. These are scenario targets, not a company policy, and they ignore business hours and weekends. Tickets rejected in staging are left out: duplicate id, impossible timestamp, resolved before opened, unknown channel or priority.
- **Edge cases:** A ticket resolved exactly at its deadline is on time. A ticket whose deadline is after the cutoff is in neither count because it cannot be judged yet. A resolution after the cutoff is treated as unresolved, so a later fix cannot change the snapshot. An unresolved ticket past its deadline is a breach. The data has one resolved_at per ticket, so a reopened ticket cannot appear. If reopen events were added, someone would have to decide whether a reopening restarts the clock, and that decision would become a new version of this definition.
- **Observation cutoff:** 2026-03-31 23:59:59 (layer_params.service_cutoff)
- **Owner role:** Customer service operations manager
- **SQL view:** `m_service_sla_breach_rate`
- **Source project:** service-operations. **Derived from:** README (SLA paragraph); metrics.sql eligible and breach; analysis.py clean() and TARGETS.

## SVC-02 resolved_only_breach_rate, version 1 (comparison-only)

Late resolved tickets as a share of resolved tickets. It is kept to show what a report that looks only at resolved work leaves out.

- **Unit:** percent
- **Grain:** One row per ticket channel.
- **Numerator:** Tickets resolved by the cutoff after their deadline.
- **Denominator:** Tickets resolved by the cutoff.
- **Filters and exclusions:** Targets and rejected rows are the same as for SVC-01.
- **Edge cases:** Open tickets are not in this rate at all, so overdue open work cannot raise it. A ticket resolved before the cutoff but with a deadline after it is in the denominator and cannot be late. Not for reporting service performance; use SVC-01.
- **Observation cutoff:** 2026-03-31 23:59:59 (layer_params.service_cutoff)
- **Owner role:** Customer service operations manager
- **SQL view:** `m_service_resolved_only_breach_rate`
- **Source project:** service-operations. **Derived from:** metrics.sql late_closed and closed; README (resolved-only rate and its selection bias).

## SVC-03 open_backlog, version 1 (active)

The number of tickets opened by the cutoff that were not resolved by the cutoff.

- **Unit:** tickets
- **Grain:** One row per ticket channel.
- **Numerator:** Tickets opened by the cutoff with no resolution on or before the cutoff.
- **Denominator:** Not applicable. This is a count.
- **Filters and exclusions:** Due or not: tickets whose deadline is still in the future are included.
- **Edge cases:** A ticket resolved after the cutoff is in the backlog. Overdue tickets (SVC-04) are a subset of the backlog.
- **Observation cutoff:** 2026-03-31 23:59:59 (layer_params.service_cutoff)
- **Owner role:** Customer service operations manager
- **SQL view:** `m_service_open_backlog`
- **Source project:** service-operations. **Derived from:** metrics.sql backlog column.

## SVC-04 overdue_open_tickets, version 1 (active)

The number of unresolved tickets whose deadline had already passed at the cutoff.

- **Unit:** tickets
- **Grain:** One row per ticket channel.
- **Numerator:** Eligible tickets (deadline at or before the cutoff) not resolved by the cutoff.
- **Denominator:** Not applicable. This is a count.
- **Filters and exclusions:** The deadline is the opening time plus a target in elapsed hours: 24 for urgent and 48 for standard. These are scenario targets, not a company policy, and they ignore business hours and weekends. Tickets rejected in staging are left out: duplicate id, impossible timestamp, resolved before opened, unknown channel or priority.
- **Edge cases:** These tickets are breaches in SVC-01 and are missing from SVC-02. They are part of the backlog (SVC-03), but a backlog ticket with a deadline in the future is not overdue. The source project does not publish this number as a column. In its SQL it equals breaches minus late closed tickets, and the layer exposes it so the hidden work can be read directly.
- **Observation cutoff:** 2026-03-31 23:59:59 (layer_params.service_cutoff)
- **Owner role:** Customer service operations manager
- **SQL view:** `m_service_overdue_open_tickets`
- **Source project:** service-operations. **Derived from:** Derived from metrics.sql: breach minus late_closed. Not a published column of the source project.

## SUP-01 otif_rate, version 1 (superseded)

The share of eligible orders in which every active line was received in full on or before its own promised date.

- **Unit:** percent
- **Grain:** One row per supplier.
- **Numerator:** Eligible orders where every active line was complete on or before its promised date.
- **Denominator:** Eligible orders: orders with at least one active line whose latest promised date is on or before the cutoff.
- **Filters and exclusions:** Cancelled lines are ignored. An order with only cancelled lines is not counted. Receipts rejected in staging are ignored: no matching line, quantity not above zero, dated before the order, on a cancelled line, or taking a line above its ordered quantity.
- **Edge cases:** A line is complete on the first date the running total of its receipts reaches the ordered quantity, so a partial receipt does not complete it and split receipts add up. One late or incomplete line fails the whole order. An order with a line promised after the cutoff is not eligible yet. Receipts after the cutoff are ignored, so an order completed after the cutoff stays incomplete in this snapshot. An overdue incomplete order stays in the denominator.
- **Observation cutoff:** 2026-03-31 (layer_params.supplier_cutoff)
- **Owner role:** Supply chain manager
- **SQL view:** `m_supplier_otif_rate`
- **Source project:** supplier-delivery. **Derived from:** README (OTIF paragraph); metrics.sql eligible_orders, running, line_status and orders.

## SUP-01 otif_rate, version 2 (active)

As version 1, except that a line may be completed up to supplier_grace_days (2) days after its promised date and still count as on time.

- **Unit:** percent
- **Grain:** One row per supplier.
- **Numerator:** Eligible orders where every active line was complete within the grace window after its promised date.
- **Denominator:** Eligible orders under version 2: orders with at least one active line whose latest promised date plus the grace days is on or before the cutoff.
- **Filters and exclusions:** Cancelled lines are ignored. An order with only cancelled lines is not counted. Receipts rejected in staging are ignored: no matching line, quantity not above zero, dated before the order, on a cancelled line, or taking a line above its ordered quantity.
- **Edge cases:** Partial receipts still add up; the grace window applies to the date on which they reach the ordered quantity. A line completed on the last grace day is on time. An order is judged only when its grace window has closed, so orders promised in the last grace days before the cutoff leave the denominator and version 2 judges slightly fewer orders than version 1 (see reports/change-log.md). The grace days are a parameter. The value 2 is an example chosen for the change-control demonstration, not a real supplier term.
- **Observation cutoff:** 2026-03-31 (layer_params.supplier_cutoff)
- **Owner role:** Supply chain manager
- **SQL view:** `m_supplier_otif_rate_v2`
- **Source project:** supplier-delivery. **Derived from:** Change C001 (30 Nov 2026) to SUP-01 version 1; see reports/change-log.md.

## SUP-02 incomplete_orders, version 1 (active)

The number of eligible orders with at least one active line not fully received by the cutoff.

- **Unit:** orders
- **Grain:** One row per supplier.
- **Numerator:** Eligible orders where the running receipts of at least one active line do not reach the ordered quantity by the cutoff.
- **Denominator:** Not applicable. This is a count.
- **Filters and exclusions:** Cancelled lines are ignored. An order with only cancelled lines is not counted. Receipts rejected in staging are ignored: no matching line, quantity not above zero, dated before the order, on a cancelled line, or taking a line above its ordered quantity.
- **Edge cases:** A receipt after the cutoff does not change it. An incomplete order always fails OTIF (SUP-01) as well.
- **Observation cutoff:** 2026-03-31 (layer_params.supplier_cutoff)
- **Owner role:** Supply chain manager
- **SQL view:** `m_supplier_incomplete_orders`
- **Source project:** supplier-delivery. **Derived from:** metrics.sql incomplete_orders.

## SUP-03 outstanding_units, version 1 (active)

Units still missing at the cutoff: ordered quantity minus quantity received, on active lines of eligible orders.

- **Unit:** units
- **Grain:** One row per supplier.
- **Numerator:** Sum of ordered quantity minus quantity received up to the cutoff, over active lines of eligible orders.
- **Denominator:** Not applicable. This is a sum.
- **Filters and exclusions:** Cancelled lines are ignored. An order with only cancelled lines is not counted. Receipts rejected in staging are ignored: no matching line, quantity not above zero, dated before the order, on a cancelled line, or taking a line above its ordered quantity.
- **Edge cases:** Units on cancelled lines are not counted. A completed line contributes 0. Receipts after the cutoff are not counted. Orders that are not yet eligible are not counted either, so this is not the full open purchase order quantity.
- **Observation cutoff:** 2026-03-31 (layer_params.supplier_cutoff)
- **Owner role:** Supply chain manager
- **SQL view:** `m_supplier_outstanding_units`
- **Source project:** supplier-delivery. **Derived from:** metrics.sql outstanding_units.
