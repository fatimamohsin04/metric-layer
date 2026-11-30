"""Compare version 1 and version 2 of the on-time-in-full rule (change C001).

Both versions are views in outputs/metrics.sqlite (m_supplier_otif_rate and
m_supplier_otif_rate_v2). This script reads them, splits the difference into its causes and
shows how the result moves with the number of grace days. It rebuilds the three tables in
reports/change-log.md between their marker comments:

    python compare_versions.py            print the tables
    python compare_versions.py --write    update reports/change-log.md
    python compare_versions.py --check    exit 1 if reports/change-log.md is out of date

Standard library only.
"""

import argparse
import csv
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATABASE = ROOT / "outputs" / "metrics.sqlite"
REPORT = ROOT / "reports" / "change-log.md"
CSV_OUT = ROOT / "outputs" / "otif-v1-vs-v2.csv"

ORDER_SQL = """
WITH g AS (SELECT CAST(value AS INTEGER) AS days FROM layer_params WHERE name = 'supplier_grace_days'),
c AS (SELECT value AS cutoff FROM layer_params WHERE name = 'supplier_cutoff'),
orders AS (
    SELECT order_id, supplier, MAX(promised_at) AS last_promise,
           MIN(CASE WHEN completed_at IS NOT NULL AND completed_at <= promised_at THEN 1 ELSE 0 END) AS ok1,
           MIN(CASE WHEN completed_at IS NOT NULL
                         AND completed_at <= date(promised_at, '+' || (SELECT days FROM g) || ' days')
                    THEN 1 ELSE 0 END) AS ok2,
           MAX(CASE WHEN completed_at IS NOT NULL
                    THEN CAST(julianday(completed_at) - julianday(promised_at) AS INTEGER) END) AS max_lag
    FROM int_supplier_line_status
    GROUP BY order_id, supplier
)
SELECT order_id, supplier, ok1, ok2, max_lag,
       CASE WHEN date(last_promise, '+' || (SELECT days FROM g) || ' days') <= (SELECT cutoff FROM c)
            THEN 1 ELSE 0 END AS judged_v2
FROM orders
"""


def connect(path):
    conn = sqlite3.connect(Path(path).resolve().as_uri() + "?mode=ro", uri=True)
    return conn


def pct(numerator, denominator):
    return round(100.0 * numerator / denominator, 2) if denominator else None


def by_supplier(conn):
    v1 = {r[0]: r[1:] for r in conn.execute("SELECT supplier, denominator, numerator, value FROM m_supplier_otif_rate")}
    v2 = {r[0]: r[1:] for r in conn.execute("SELECT supplier, denominator, numerator, value FROM m_supplier_otif_rate_v2")}
    rows = []
    for supplier in sorted(v1):
        e1, n1, p1 = v1[supplier]
        e2, n2, p2 = v2.get(supplier, (0, 0, None))
        rows.append((supplier, e1, n1, p1, e2, n2, p2))
    e1 = sum(r[1] for r in rows)
    n1 = sum(r[2] for r in rows)
    e2 = sum(r[4] for r in rows)
    n2 = sum(r[5] for r in rows)
    rows.append(("All suppliers", e1, n1, pct(n1, e1), e2, n2, pct(n2, e2)))
    return rows


def decomposition(conn):
    orders = conn.execute(ORDER_SQL).fetchall()
    both = [o for o in orders if o[5] == 1]
    only_v1 = [o for o in orders if o[5] == 0]
    result = {
        "judged_v1": len(orders),
        "judged_both": len(both),
        "both_pass_v1": sum(1 for o in both if o[2] == 1),
        "gained": [o for o in both if o[2] == 0 and o[3] == 1],
        "lost": [o for o in both if o[2] == 1 and o[3] == 0],
        "fail_both": sum(1 for o in both if o[3] == 0 and o[2] == 0),
        "only_v1": len(only_v1),
        "only_v1_pass": sum(1 for o in only_v1 if o[2] == 1),
    }
    result["gained_lag"] = {}
    for order in result["gained"]:
        result["gained_lag"][order[4]] = result["gained_lag"].get(order[4], 0) + 1
    return result


def sensitivity(conn):
    memory = sqlite3.connect(":memory:")
    conn.backup(memory)
    rows = []
    for days in range(0, 6):
        memory.execute("UPDATE layer_params SET value = ? WHERE name = 'supplier_grace_days'", (str(days),))
        eligible, otif = memory.execute("SELECT SUM(denominator), SUM(numerator) FROM m_supplier_otif_rate_v2").fetchone()
        rows.append((days, eligible, otif, pct(otif, eligible)))
    memory.close()
    return rows


def render(conn):
    suppliers = by_supplier(conn)
    parts = by_supplier_text(suppliers)
    d = decomposition(conn)
    sens = sensitivity(conn)
    grace = conn.execute("SELECT value FROM layer_params WHERE name = 'supplier_grace_days'").fetchone()[0]
    # Consistency of the pieces with the two views and with each other.
    total = suppliers[-1]
    assert d["judged_v1"] == total[1], "orders judged under version 1 do not match the view"
    assert d["judged_both"] == total[4], "orders judged under version 2 do not match the view"
    assert d["both_pass_v1"] + len(d["gained"]) == total[5], "version 2 numerator does not add up"
    assert d["both_pass_v1"] + d["only_v1_pass"] == total[2], "version 1 numerator does not add up"
    assert not d["lost"], "an order passes version 1 but fails version 2"
    zero = sens[0]
    assert zero[0] == 0 and (zero[1], zero[2]) == (total[1], total[2]), \
        "with zero grace days version 2 should give the same counts as version 1"
    comparison = "\n".join([
        "| Supplier | Eligible orders v1 | OTIF orders v1 | OTIF rate v1 | Eligible orders v2 | OTIF orders v2 | OTIF rate v2 | Change in rate |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ] + parts)
    assert set(d["gained_lag"]) <= set(range(1, int(grace) + 1)), "a gained order finished outside the grace window"
    lag_rows = [
        f"| Judged under both, late under v1 and inside the grace window: latest line finished {lag} "
        f"day{'s' if lag > 1 else ''} late | {d['gained_lag'].get(lag, 0)} | 0 | {d['gained_lag'].get(lag, 0)} |"
        for lag in range(1, int(grace) + 1)
    ]
    decomposed = "\n".join([
        "| Group of orders | Orders | OTIF under v1 | OTIF under v2 |",
        "| --- | ---: | ---: | ---: |",
        f"| Judged under both versions, on time in both | {d['both_pass_v1']} | {d['both_pass_v1']} | {d['both_pass_v1']} |",
    ] + lag_rows + [
        f"| Judged under both, still failing under v2 (a line unfinished at the cutoff or more than {grace} days late) | {d['fail_both']} | 0 | 0 |",
        f"| Judged under v1 only (latest promise on one of the last {grace} days before the cutoff) | {d['only_v1']} | {d['only_v1_pass']} | not judged |",
        f"| All orders eligible under v1 | {d['judged_v1']} | {total[2]} | {total[5]} (on {total[4]} orders) |",
    ])
    sens_table = "\n".join([
        "| Grace days | Eligible orders | OTIF orders | OTIF rate |",
        "| ---: | ---: | ---: | ---: |",
    ] + [f"| {days} | {e} | {n} | {rate:.2f}% |" for days, e, n, rate in sens])
    return {"otif-comparison": comparison, "otif-decomposition": decomposed, "otif-sensitivity": sens_table}, suppliers


def by_supplier_text(rows):
    lines = []
    for supplier, e1, n1, p1, e2, n2, p2 in rows:
        change = "" if p2 is None else f"{p2 - p1:+.2f} points"
        bold = "**" if supplier == "All suppliers" else ""
        lines.append(f"| {bold}{supplier}{bold} | {e1} | {n1} | {p1:.2f}% | {e2} | {n2} | {p2:.2f}% | {change} |")
    return lines


def replace_sections(text, tables):
    for name, body in tables.items():
        pattern = re.compile(rf"(<!-- table:{name}:start -->\n).*?(<!-- table:{name}:end -->)", re.S)
        if not pattern.search(text):
            raise ValueError(f"marker table:{name} not found in the report")
        text = pattern.sub(lambda m: m.group(1) + body + "\n" + m.group(2), text)
    return text


def write_csv(rows, path):
    with Path(path).open("w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["supplier", "eligible_v1", "otif_v1", "rate_v1", "eligible_v2", "otif_v2", "rate_v2"])
        writer.writerows(rows)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--db", default=DATABASE)
    parser.add_argument("--report", default=REPORT)
    parser.add_argument("--csv", default=CSV_OUT)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--write", action="store_true", help="update the tables in the report")
    group.add_argument("--check", action="store_true", help="exit 1 when the report tables are out of date")
    args = parser.parse_args(argv)
    conn = connect(args.db)
    try:
        tables, suppliers = render(conn)
    finally:
        conn.close()
    if args.check:
        current = Path(args.report).read_text(encoding="utf-8")
        if replace_sections(current, tables) != current:
            print(f"{args.report} is out of date; run compare_versions.py --write", file=sys.stderr)
            return 1
        print("change-log tables are up to date")
        return 0
    for name, body in tables.items():
        print(f"[{name}]\n{body}\n")
    write_csv(suppliers, args.csv)
    if args.write:
        path = Path(args.report)
        path.write_text(replace_sections(path.read_text(encoding="utf-8"), tables), encoding="utf-8", newline="\n")
        print(f"updated {path.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
