"""Recompute every metric with pandas straight from the CSV files and compare with the SQL views.

This is a second, independent implementation: the cleaning rules are applied again in pandas,
refunds and receipts are walked in plain Python instead of recursive SQL, and the deadlines
use pandas timestamps instead of SQLite date strings. Needs pandas (see requirements.txt);
the layer itself does not.

    python crosscheck_pandas.py [--db outputs/metrics.sqlite] [--data data]

Exit code 0 when every metric view matches, 1 when any differs.
"""

import argparse
import sqlite3
import sys
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parent
DATABASE = ROOT / "outputs" / "metrics.sqlite"
DATA = ROOT / "data"


def read(data, relative):
    return pd.read_csv(Path(data) / relative, dtype=str, keep_default_na=False)


def is_int(series):
    return series.str.fullmatch(r"-?[1-9][0-9]*|0")


def valid_date(series):
    return pd.to_datetime(series, format="%Y-%m-%d", errors="coerce").notna()


def one_version(frame, key):
    """Keep ids that appear with exactly one distinct version of the row (exact copies collapse to one)."""
    distinct = frame.drop_duplicates(subset=[c for c in frame.columns if c != "_row"])
    sizes = distinct.groupby(key).size()
    return distinct[distinct[key].isin(sizes[sizes == 1].index) & (distinct[key] != "")]


def walk(frame, group, amount, cap, order):
    """Accept rows in order while the running total stays within cap; a rejected row uses up nothing."""
    keep = []
    for _, part in frame.sort_values(order).groupby(group, sort=False):
        total = 0
        for index, row in part.iterrows():
            if total + row[amount] <= row[cap]:
                total += row[amount]
                keep.append(index)
    return frame.loc[keep]


def retail(data):
    orders = read(data, "retail-returns-analysis/orders.csv")
    orders = one_version(orders, "order_id")
    orders = orders[valid_date(orders.order_date) & orders.status.isin(["Delivered", "Cancelled"])
                    & orders.city.isin(["Riyadh", "Jeddah", "Dammam"]) & orders.channel.isin(["Web", "Store"])]
    lines = one_version(read(data, "retail-returns-analysis/lines.csv"), "line_id")
    lines = lines[is_int(lines.quantity) & is_int(lines.unit_price_halala) & is_int(lines.discount_halala)].copy()
    for column in ["quantity", "unit_price_halala", "discount_halala"]:
        lines[column] = lines[column].astype(int)
    lines = lines[lines.order_id.isin(orders.order_id) & (lines.quantity > 0) & (lines.unit_price_halala > 0)
                  & (lines.discount_halala >= 0)
                  & (lines.discount_halala <= lines.quantity * lines.unit_price_halala)
                  & lines.category.isin(["Home", "Books", "Fitness"])].copy()
    lines["sales"] = lines.quantity * lines.unit_price_halala - lines.discount_halala
    refunds = one_version(read(data, "retail-returns-analysis/refunds.csv"), "refund_id")
    refunds = refunds[is_int(refunds.refund_halala) & valid_date(refunds.refund_date)].copy()
    refunds["amount"] = refunds.refund_halala.astype(int)
    refunds = refunds.merge(lines[["line_id", "order_id", "sales"]], on="line_id", how="inner") \
                     .merge(orders[["order_id", "order_date", "status"]], on="order_id", how="inner")
    refunds = refunds[(refunds.status == "Delivered") & (refunds.refund_date >= refunds.order_date) & (refunds.amount > 0)]
    refunds = walk(refunds, "line_id", "amount", "sales", ["refund_date", "refund_id"])
    per_line = refunds.groupby("line_id").amount.sum()
    lines["refunded"] = lines.line_id.map(per_line).fillna(0).astype(int)
    lines = lines.merge(orders[["order_id", "order_date", "status"]], on="order_id")
    lines["month"] = lines.order_date.str[:7]
    delivered = lines[lines.status == "Delivered"]
    by_order = delivered.groupby(["month", "order_id"]).agg(sales=("sales", "sum"), refunded=("refunded", "sum")).reset_index()
    by_order["returned"] = (by_order.refunded > 0).astype(int)
    month = by_order.groupby("month").agg(orders=("order_id", "size"), returned=("returned", "sum"),
                                          sales=("sales", "sum"), refunded=("refunded", "sum")).reset_index()
    category = delivered.groupby("category").agg(sales=("sales", "sum"), refunded=("refunded", "sum")).reset_index()
    return {
        "m_retail_delivered_orders": frame_of(month.month, month.orders, None),
        "m_retail_net_sales": frame_of(month.month, month.sales - month.refunded, None),
        "m_retail_order_return_rate": frame_of(month.month, month.returned, month.orders, rate=True),
        "m_retail_refund_value_rate": frame_of(category.category, category.refunded, category.sales, rate=True),
    }


def service(data, cutoff):
    tickets = read(data, "service-operations/tickets.csv")
    pattern = "%Y-%m-%dT%H:%M:%S"
    tickets["opened"] = pd.to_datetime(tickets.opened_at, format=pattern, errors="coerce")
    tickets["resolved"] = pd.to_datetime(tickets.resolved_at.replace("", pd.NA), format=pattern, errors="coerce")
    ok = (tickets.ticket_id != "") & tickets.opened.notna() & (tickets.resolved_at.eq("") | tickets.resolved.notna())
    ok &= ~(tickets.resolved.notna() & (tickets.resolved < tickets.opened))
    ok &= tickets.channel.isin(["web", "phone", "email"]) & tickets.priority.isin(["urgent", "standard"])
    tickets = tickets[ok].drop_duplicates(subset="ticket_id", keep="first").copy()
    cut = pd.Timestamp(cutoff)
    tickets["deadline"] = tickets.opened + pd.to_timedelta(tickets.priority.map({"urgent": 24, "standard": 48}), unit="h")
    seen = tickets[tickets.opened <= cut].copy()
    seen["closed"] = seen.resolved.notna() & (seen.resolved <= cut)
    seen["eligible"] = seen.deadline <= cut
    seen["late_closed"] = seen.closed & (seen.resolved > seen.deadline)
    seen["breach"] = seen.eligible & (~seen.closed | (seen.resolved > seen.deadline))
    seen["overdue_open"] = seen.eligible & ~seen.closed
    seen["open"] = ~seen.closed
    g = seen.groupby("channel")[["breach", "eligible", "late_closed", "closed", "open", "overdue_open"]].sum().reset_index()
    return {
        "m_service_sla_breach_rate": frame_of(g.channel, g.breach, g.eligible, rate=True),
        "m_service_resolved_only_breach_rate": frame_of(g.channel, g.late_closed, g.closed, rate=True),
        "m_service_open_backlog": frame_of(g.channel, g.open, None),
        "m_service_overdue_open_tickets": frame_of(g.channel, g.overdue_open, None),
    }


def supplier(data, cutoff, grace):
    lines = read(data, "supplier-delivery/lines.csv")
    ok = (lines.line_id != "") & valid_date(lines.ordered_at) & valid_date(lines.promised_at) & is_int(lines.quantity)
    lines = lines[ok].copy()
    lines["quantity"] = lines.quantity.astype(int)
    lines = lines[(lines.quantity > 0) & (lines.promised_at >= lines.ordered_at) & lines.cancelled.isin(["0", "1"])]
    lines = lines.drop_duplicates(subset="line_id", keep="first").copy()
    receipts = read(data, "supplier-delivery/receipts.csv")
    receipts = receipts[(receipts.receipt_id != "") & valid_date(receipts.received_at) & is_int(receipts.quantity)].copy()
    receipts["quantity"] = receipts.quantity.astype(int)
    receipts = receipts.merge(lines[["line_id", "ordered_at", "cancelled", "quantity"]].rename(columns={"quantity": "ordered"}),
                              on="line_id", how="inner")
    receipts = receipts[(receipts.quantity > 0) & (receipts.received_at >= receipts.ordered_at) & (receipts.cancelled == "0")]
    receipts = receipts.sort_values(["received_at", "receipt_id"]).drop_duplicates(subset="receipt_id", keep="first")
    receipts = walk(receipts, "line_id", "quantity", "ordered", ["received_at", "receipt_id"])
    active = lines[lines.cancelled == "0"]
    last = active.groupby("order_id").promised_at.max()
    eligible_ids = last[last <= cutoff].index
    active = active[active.order_id.isin(eligible_ids)].copy()
    seen = receipts[receipts.received_at <= cutoff].sort_values(["line_id", "received_at", "receipt_id"]).copy()
    seen["running"] = seen.groupby("line_id").quantity.cumsum()
    done = seen.merge(active[["line_id", "quantity"]].rename(columns={"quantity": "need"}), on="line_id")
    done = done[done.running >= done.need].groupby("line_id").received_at.min()
    active["completed"] = active.line_id.map(done)
    active["received"] = active.line_id.map(seen.groupby("line_id").quantity.sum()).fillna(0).astype(int)
    active["limit_v1"] = active.promised_at
    active["limit_v2"] = (pd.to_datetime(active.promised_at) + pd.Timedelta(days=grace)).dt.strftime("%Y-%m-%d")
    finished = active.completed.fillna("9999-12-31")
    active["ok1"] = active.completed.notna() & (finished <= active.limit_v1)
    active["ok2"] = active.completed.notna() & (finished <= active.limit_v2)
    active["short"] = active.quantity - active.received
    active["open"] = active.completed.isna()
    orders = active.groupby(["order_id", "supplier"]).agg(ok1=("ok1", "min"), ok2=("ok2", "min"), open=("open", "max"),
                                                           short=("short", "sum"), last=("promised_at", "max")).reset_index()
    orders["last_plus"] = (pd.to_datetime(orders["last"]) + pd.Timedelta(days=grace)).dt.strftime("%Y-%m-%d")
    v2 = orders[orders.last_plus <= cutoff]
    a = orders.groupby("supplier").agg(n=("ok1", "sum"), d=("ok1", "size"), inc=("open", "sum"), short=("short", "sum")).reset_index()
    b = v2.groupby("supplier").agg(n=("ok2", "sum"), d=("ok2", "size")).reset_index()
    return {
        "m_supplier_otif_rate": frame_of(a.supplier, a.n, a.d, rate=True),
        "m_supplier_otif_rate_v2": frame_of(b.supplier, b.n, b.d, rate=True),
        "m_supplier_incomplete_orders": frame_of(a.supplier, a.inc, None),
        "m_supplier_outstanding_units": frame_of(a.supplier, a.short, None),
    }


def frame_of(grain, numerator, denominator, rate=False):
    frame = pd.DataFrame({"grain": grain.astype(str).values, "numerator": numerator.astype(int).values})
    if denominator is None:
        frame["denominator"] = pd.NA
        frame["value"] = frame.numerator.astype(float)
    else:
        frame["denominator"] = denominator.astype(int).values
        frame["value"] = (100.0 * frame.numerator / frame.denominator).round(2)
    return frame.sort_values("grain").reset_index(drop=True)


def from_database(conn, view):
    frame = pd.read_sql_query(f"SELECT * FROM {view}", conn)
    return pd.DataFrame({"grain": frame.iloc[:, 0].astype(str), "numerator": frame.numerator.astype(int),
                         "denominator": frame.denominator.astype("Int64"),
                         "value": frame.value.astype(float)}).sort_values("grain").reset_index(drop=True)


def same(left, right):
    if list(left.grain) != list(right.grain) or len(left) != len(right):
        return False
    if list(left.numerator) != list(right.numerator):
        return False
    if not left.denominator.astype("Int64").equals(right.denominator.astype("Int64")):
        return False
    return bool(((left.value - right.value).abs() <= 0.0051).all())


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--db", default=DATABASE)
    parser.add_argument("--data", default=DATA)
    args = parser.parse_args(argv)
    conn = sqlite3.connect(Path(args.db).resolve().as_uri() + "?mode=ro", uri=True)
    try:
        params = dict(conn.execute("SELECT name, value FROM layer_params").fetchall())
        expected = {}
        expected.update(retail(args.data))
        expected.update(service(args.data, params["service_cutoff"]))
        expected.update(supplier(args.data, params["supplier_cutoff"], int(params["supplier_grace_days"])))
        failures = 0
        for view, frame in sorted(expected.items()):
            actual = from_database(conn, view)
            if same(frame, actual):
                print(f"OK    {view} ({len(frame)} rows)")
            else:
                failures += 1
                print(f"DIFF  {view}")
                print("  pandas:\n" + frame.to_string(index=False))
                print("  sql:\n" + actual.to_string(index=False))
        known = {r[0] for r in conn.execute("SELECT view_name FROM metric_dictionary")}
    finally:
        conn.close()
    if known != set(expected):
        failures += 1
        print(f"DIFF  the dictionary lists {sorted(known ^ set(expected))} that this script does not cover")
    print(f"\n{len(expected)} metric views compared, {failures} differ")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
