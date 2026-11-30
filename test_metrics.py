"""Edge cases from the metric dictionary, on a dataset small enough to check by hand.

The expected numbers below were worked out on paper from the written definitions, then
compared with what the views return. setUpClass builds a database from the tiny files in
FIXTURE (the reference files and SOURCES.csv are copied from the project's data folder).
"""

import filecmp
import shutil
import sqlite3
import tempfile
import unittest
from pathlib import Path

import build_layer

ROOT = Path(__file__).resolve().parent

FIXTURE = {
    "retail-returns-analysis/orders.csv": """order_id,order_date,city,channel,status
O1,2025-01-05,Riyadh,Web,Delivered
O2,2025-01-10,Jeddah,Store,Cancelled
O3,2025-02-01,Dammam,Web,Delivered
O4,2025-02-02,Riyadh,Web,Delivered
O5,2025-02-03,Riyadh,Web,Delivered
O5,2025-02-03,Jeddah,Web,Delivered
O6,2025-02-04,Jeddah,Store,Delivered
O6,2025-02-04,Jeddah,Store,Delivered
O7,2025-02-05,Dammam,Web,Delivered
""",
    "retail-returns-analysis/lines.csv": """line_id,order_id,category,quantity,unit_price_halala,discount_halala
L1,O1,Home,2,1000,200
L2,O1,Books,1,500,0
L3,O2,Fitness,1,700,0
L4,O3,Fitness,1,1000,0
L5,O4,Home,1,500,0
L6,O5,Home,1,900,0
L7,O6,Books,1,600,0
L8,O7,Home,0,500,0
""",
    "retail-returns-analysis/refunds.csv": """refund_id,line_id,refund_halala,reason,refund_date
R2,L1,500,Damaged,2025-01-07
R1,L1,500,Damaged,2025-01-06
R7,L1,800,Damaged,2025-01-09
R6,L1,2000,Changed mind,2025-01-08
R3,L3,100,Damaged,2025-01-11
R4,L4,1000,Wrong item,2025-02-03
R5,L4,1,Wrong item,2025-02-04
R8,L5,50,Damaged,2025-01-30
R4,L4,1000,Wrong item,2025-02-03
""",
    "service-operations/tickets.csv": """ticket_id,opened_at,resolved_at,priority,channel
T1,2026-03-01T00:00:00,2026-03-02T00:00:00,urgent,web
T2,2026-03-01T00:00:00,2026-03-02T00:00:01,urgent,web
T3,2026-03-01T00:00:00,,urgent,web
T4,2026-03-31T00:00:00,,standard,phone
T5,2026-03-30T12:00:00,2026-04-02T00:00:00,urgent,phone
T1,2026-03-01T00:00:00,2026-03-02T00:00:00,urgent,web
T7,2026-02-30T10:00:00,,standard,email
T8,2026-03-03T10:00:00,2026-03-02T10:00:00,urgent,web
T9,2026-04-01T00:00:00,,urgent,email
T10,2026-03-10T00:00:00,2026-03-12T00:00:00,standard,email
T11,2026-03-10T00:00:00,2026-03-12T00:01:00,standard,email
""",
    "supplier-delivery/lines.csv": """line_id,order_id,supplier,ordered_at,promised_at,quantity,cancelled
S1-1,S1,Palm,2026-03-01,2026-03-10,10,0
S2-1,S2,Palm,2026-03-01,2026-03-10,10,0
S2-2,S2,Palm,2026-03-01,2026-03-10,5,0
S3-1,S3,Palm,2026-03-01,2026-03-10,10,0
S4-1,S4,Palm,2026-03-01,2026-03-10,10,0
S5-1,S5,Dune,2026-03-01,2026-04-05,10,0
S6-1,S6,Dune,2026-03-01,2026-03-10,10,1
S7-1,S7,Dune,2026-03-01,2026-03-30,10,0
S8-1,S8,Palm,2026-03-01,2026-03-10,10,0
S10-1,S10,Palm,2026-03-01,2026-03-10,10,0
S10-2,S10,Palm,2026-03-01,2026-04-20,7,1
""",
    "supplier-delivery/receipts.csv": """receipt_id,line_id,received_at,quantity
R1,S1-1,2026-03-08,4
R2,S1-1,2026-03-10,6
R3,S2-1,2026-03-09,10
R4,S2-2,2026-03-11,5
R5,S3-1,2026-03-09,4
R6,S4-1,2026-04-02,10
R7,S7-1,2026-04-01,10
R8,S8-1,2026-03-09,6
R9,S8-1,2026-03-10,6
R10,S8-1,2026-03-11,4
R11,S10-1,2026-03-10,10
R12,S6-1,2026-03-09,10
R13,MISSING-1,2026-03-09,3
R14,S1-1,2026-03-05,-2
""",
}


def build_fixture(folder):
    data = folder / "data"
    shutil.copytree(ROOT / "data", data)
    for relative, text in FIXTURE.items():
        (data / relative).write_text(text, encoding="utf-8", newline="\n")
    db = folder / "outputs" / "metrics.sqlite"
    build_layer.build(data, ROOT / "sql", ROOT / "metrics" / "dictionary.csv", db, quiet=True)
    return db


class MetricEdgeCases(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.db = build_fixture(Path(cls.tmp.name))
        cls.conn = sqlite3.connect(cls.db)
        cls.addClassCleanup(cls.conn.close)

    def rows(self, sql):
        return self.conn.execute(sql).fetchall()

    def view(self, name, columns="*"):
        return self.rows(f"SELECT {columns} FROM {name} ORDER BY 1")

    # ---------------------------------------------------------------- retail
    def test_retail_rows_rejected_and_why(self):
        reasons = self.rows("SELECT source_table, record_key, reason FROM stg_quarantine "
                            "WHERE source_table LIKE 'raw_retail%' ORDER BY 1, 2, 3")
        self.assertEqual(reasons, [
            ("raw_retail_lines", "L6", "missing_parent_order"),
            ("raw_retail_lines", "L8", "invalid_amount"),
            ("raw_retail_orders", "O5", "conflicting_duplicate"),
            ("raw_retail_orders", "O5", "conflicting_duplicate"),
            ("raw_retail_orders", "O6", "exact_duplicate"),
            ("raw_retail_refunds", "R3", "order_not_delivered"),
            ("raw_retail_refunds", "R4", "exact_duplicate"),
            ("raw_retail_refunds", "R5", "exceeds_line_value"),
            ("raw_retail_refunds", "R6", "exceeds_line_value"),
            ("raw_retail_refunds", "R8", "refund_before_order"),
        ])

    def test_delivered_orders_skip_cancelled_conflicting_and_lineless_orders(self):
        # O2 cancelled, O5 conflicting, O7 has no accepted line, O6 is listed twice but counts once.
        self.assertEqual(self.view("m_retail_delivered_orders", "order_month, value"),
                         [("2025-01", 1), ("2025-02", 3)])

    def test_partial_refunds_add_up_and_a_rejected_refund_uses_nothing(self):
        # L1 is worth 1800. R1 500 and R2 500 are accepted, R6 2000 would exceed the line and is rejected,
        # and R7 800 still fits afterwards, so the line ends fully refunded.
        self.assertEqual(self.rows("SELECT refund_id FROM stg_retail_refunds WHERE line_id = 'L1'"),
                         [("R1",), ("R2",), ("R7",)])
        self.assertEqual(self.view("m_retail_net_sales",
                                   "order_month, sales_halala, refund_halala, value"),
                         [("2025-01", 2300, 1800, 500), ("2025-02", 2100, 1000, 1100)])

    def test_net_sales_month_on_month_change(self):
        self.assertEqual(self.view("m_retail_net_sales", "order_month, net_change_pct"),
                         [("2025-01", None), ("2025-02", 120.0)])

    def test_order_return_rate_counts_an_order_once(self):
        # O1 has two lines and three refunds and counts once. O3 is refunded in full; O4 and O6 have none.
        self.assertEqual(self.view("m_retail_order_return_rate", "order_month, numerator, denominator, value"),
                         [("2025-01", 1, 1, 100.0), ("2025-02", 1, 3, 33.33)])

    def test_refund_value_rate_uses_money_and_ignores_cancelled_orders(self):
        # Fitness: only L4 counts (L3 is on a cancelled order). Home: 1800 refunded of 2300 sold.
        self.assertEqual(self.view("m_retail_refund_value_rate", "category, numerator, denominator, value"),
                         [("Books", 0, 1100, 0.0), ("Fitness", 1000, 1000, 100.0), ("Home", 1800, 2300, 78.26)])

    # ---------------------------------------------------------------- service
    def test_service_rows_rejected_and_why(self):
        self.assertEqual(self.rows("SELECT record_key, reason FROM stg_quarantine "
                                   "WHERE source_table = 'raw_service_tickets'"),
                         [("T1", "duplicate_key"), ("T7", "invalid_timestamp"), ("T8", "resolved_before_opened")])

    def test_sla_deadline_is_inclusive_open_overdue_is_a_breach_and_late_resolution_is_open(self):
        # web: T1 resolved exactly at its deadline (on time), T2 one second late, T3 still open.
        # phone: T4 is not due yet, T5 is due but was only resolved after the cutoff, so it is a breach.
        # email: T10 resolved after exactly 48 hours (on time), T11 one minute later (late); T9 opened after the cutoff.
        self.assertEqual(self.view("m_service_sla_breach_rate", "channel, numerator, denominator, value"),
                         [("email", 1, 2, 50.0), ("phone", 1, 1, 100.0), ("web", 2, 3, 66.67)])

    def test_resolved_only_rate_ignores_open_work(self):
        # phone has nothing resolved by the cutoff, so there is no rate at all.
        self.assertEqual(self.view("m_service_resolved_only_breach_rate", "channel, numerator, denominator, value"),
                         [("email", 1, 2, 50.0), ("phone", 0, 0, None), ("web", 1, 2, 50.0)])

    def test_backlog_includes_tickets_that_are_not_due_yet(self):
        self.assertEqual(self.view("m_service_open_backlog", "channel, value"),
                         [("email", 0), ("phone", 2), ("web", 1)])

    def test_overdue_open_tickets_are_the_breaches_a_resolved_only_report_misses(self):
        self.assertEqual(self.view("m_service_overdue_open_tickets", "channel, value"),
                         [("email", 0), ("phone", 1), ("web", 1)])

    def test_moving_the_cutoff_parameter_moves_the_snapshot(self):
        copy = Path(self.tmp.name) / "moved.sqlite"
        shutil.copy(self.db, copy)
        conn = sqlite3.connect(copy)
        try:
            conn.execute("UPDATE layer_params SET value = '2026-04-05 23:59:59' WHERE name = 'service_cutoff'")
            phone = conn.execute("SELECT numerator, denominator FROM m_service_sla_breach_rate WHERE channel = 'phone'").fetchone()
            email = conn.execute("SELECT numerator, denominator FROM m_service_sla_breach_rate WHERE channel = 'email'").fetchone()
        finally:
            conn.close()
        # T4 is now due and open, T5 is resolved after its deadline; T9 is now in scope, due and open.
        self.assertEqual(phone, (2, 2))
        self.assertEqual(email, (2, 3))

    # ---------------------------------------------------------------- supplier
    def test_supplier_receipts_rejected_and_why(self):
        self.assertEqual(self.rows("SELECT record_key, reason FROM stg_quarantine "
                                   "WHERE source_table = 'raw_supplier_receipts'"),
                         [("R12", "cancelled_line"), ("R13", "missing_parent_line"),
                          ("R14", "non_positive_quantity"), ("R9", "exceeds_ordered_quantity")])

    def test_otif_version_1_partial_receipts_add_up_and_one_late_line_fails_the_order(self):
        # Palm eligible orders: S1, S2, S3, S4, S8, S10. S1 is complete on its promised day from two receipts.
        # S10 counts although its second line is cancelled and promised later. S2 and S8 finish one day late.
        # S4 is only completed after the cutoff, so it is incomplete in this snapshot.
        # Dune: S5 is promised after the cutoff, S6 is fully cancelled, S7 is eligible and incomplete.
        self.assertEqual(self.view("m_supplier_otif_rate", "supplier, numerator, denominator, value"),
                         [("Dune", 0, 1, 0.0), ("Palm", 2, 6, 33.33)])

    def test_incomplete_orders_and_outstanding_units_ignore_receipts_after_the_cutoff(self):
        self.assertEqual(self.view("m_supplier_incomplete_orders", "supplier, value"),
                         [("Dune", 1), ("Palm", 2)])
        self.assertEqual(self.view("m_supplier_outstanding_units", "supplier, value"),
                         [("Dune", 10), ("Palm", 16)])

    def test_otif_version_2_counts_lines_completed_within_the_grace_window(self):
        # S2 and S8 now count, and S7 (promised 30 March) is not judged yet because its grace window runs past the cutoff.
        self.assertEqual(self.view("m_supplier_otif_rate_v2", "supplier, numerator, denominator, value"),
                         [("Palm", 4, 6, 66.67)])

    def test_otif_version_1_view_is_unchanged_by_the_grace_parameter(self):
        copy = Path(self.tmp.name) / "grace.sqlite"
        shutil.copy(self.db, copy)
        conn = sqlite3.connect(copy)
        try:
            before = conn.execute("SELECT * FROM m_supplier_otif_rate ORDER BY supplier").fetchall()
            conn.execute("UPDATE layer_params SET value = '0' WHERE name = 'supplier_grace_days'")
            after = conn.execute("SELECT * FROM m_supplier_otif_rate ORDER BY supplier").fetchall()
            zero_grace = conn.execute("SELECT * FROM m_supplier_otif_rate_v2 ORDER BY supplier").fetchall()
            v1 = conn.execute("SELECT * FROM m_supplier_otif_rate ORDER BY supplier").fetchall()
        finally:
            conn.close()
        self.assertEqual(before, after)
        # With zero grace days version 2 must agree with version 1 wherever it judges the same orders.
        self.assertEqual(zero_grace, v1)


class Reproducibility(unittest.TestCase):
    def test_two_builds_give_identical_databases_and_exports(self):
        with tempfile.TemporaryDirectory() as tmp:
            first, second = Path(tmp) / "a" / "metrics.sqlite", Path(tmp) / "b" / "metrics.sqlite"
            build_layer.build(quiet=True, db_path=first)
            build_layer.build(quiet=True, db_path=second)
            self.assertTrue(filecmp.cmp(first, second, shallow=False), "database files differ")
            self.assertTrue(filecmp.cmp(first.parent / "metric-values.csv", second.parent / "metric-values.csv",
                                        shallow=False), "metric-values.csv differs")
            dumps = []
            for path in (first, second):
                conn = sqlite3.connect(path)
                dumps.append("\n".join(conn.iterdump()))
                conn.close()
            self.assertEqual(dumps[0], dumps[1])
            self.assertGreater(len(dumps[0]), 100000)


if __name__ == "__main__":
    unittest.main()
