"""Keep the written reports in step with the numbers.

A fresh database is built in a temporary folder. Every figure quoted in reports/findings.md
and reports/change-log.md is recomputed from it, the generated dictionary and catalog must
match metrics/dictionary.csv, and the whole check suite must pass on the project data.
"""

import re
import sqlite3
import tempfile
import unittest
from pathlib import Path

import build_catalog
import build_layer
import checks
import compare_versions

ROOT = Path(__file__).resolve().parent


class ReportsMatchTheData(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.db = Path(cls.tmp.name) / "outputs" / "metrics.sqlite"
        build_layer.build(db_path=cls.db, quiet=True)
        cls.conn = sqlite3.connect(cls.db)
        cls.addClassCleanup(cls.conn.close)
        cls.findings = (ROOT / "reports" / "findings.md").read_text(encoding="utf-8")
        cls.change_log = (ROOT / "reports" / "change-log.md").read_text(encoding="utf-8")
        cls.validation = (ROOT / "reports" / "validation.md").read_text(encoding="utf-8")
        cls.readme = (ROOT / "README.md").read_text(encoding="utf-8")

    def value(self, sql):
        return self.conn.execute(sql).fetchone()[0]

    # ---------------------------------------------------------------- findings.md
    def test_findings_quote_the_current_numbers(self):
        v = self.value
        expected = {
            "delivered orders": f"{v('SELECT SUM(value) FROM m_retail_delivered_orders'):,} delivered orders",
            "net sales": "SAR {:,.2f} of net sales".format(v("SELECT SUM(value) FROM m_retail_net_sales") / 100),
            "refunds": "SAR {:,.2f} of SAR {:,.2f}".format(v("SELECT SUM(refund_halala) FROM m_retail_net_sales") / 100,
                                                          v("SELECT SUM(sales_halala) FROM m_retail_net_sales") / 100),
            "order return rate": "{:.2f}% of delivered orders (300 of 1,129)".format(
                100.0 * v("SELECT SUM(numerator) FROM m_retail_order_return_rate")
                / v("SELECT SUM(denominator) FROM m_retail_order_return_rate")),
            "refund value rate": "only {:.2f}% of sales".format(
                100.0 * v("SELECT SUM(numerator) FROM m_retail_refund_value_rate")
                / v("SELECT SUM(denominator) FROM m_retail_refund_value_rate")),
            "partial refunds": "{} are for less than the value of their line".format(v(
                "SELECT COUNT(*) FROM stg_retail_refunds r JOIN stg_retail_lines l ON l.line_id = r.line_id "
                "WHERE r.refund_halala < l.line_sales_halala")),
            "accepted refunds": "Of the {} accepted refunds".format(v("SELECT COUNT(*) FROM stg_retail_refunds")),
            "service breaches": "{} breached their target ({:.2f}%)".format(
                v("SELECT SUM(numerator) FROM m_service_sla_breach_rate"),
                100.0 * v("SELECT SUM(numerator) FROM m_service_sla_breach_rate")
                / v("SELECT SUM(denominator) FROM m_service_sla_breach_rate")),
            "service eligible": "Of the {:,} tickets whose deadline".format(v("SELECT SUM(denominator) FROM m_service_sla_breach_rate")),
            "resolved only": "{:.2f}% ({} of {:,})".format(
                100.0 * v("SELECT SUM(numerator) FROM m_service_resolved_only_breach_rate")
                / v("SELECT SUM(denominator) FROM m_service_resolved_only_breach_rate"),
                v("SELECT SUM(numerator) FROM m_service_resolved_only_breach_rate"),
                v("SELECT SUM(denominator) FROM m_service_resolved_only_breach_rate")),
            "overdue open": "the {} tickets that were past".format(v("SELECT SUM(value) FROM m_service_overdue_open_tickets")),
            "exact deadline": "{} resolved tickets were closed exactly at their deadline".format(
                v("SELECT COUNT(*) FROM int_service_ticket_status WHERE closed = 1 AND resolved_at = deadline")),
            "after cutoff": "{} tickets were resolved after the cutoff".format(
                v("SELECT COUNT(*) FROM stg_service_tickets WHERE resolved_at > '2026-03-31 23:59:59'")),
            "not due": "{} tickets were opened before the cutoff but are not due yet".format(
                v("SELECT COUNT(*) FROM int_service_ticket_status WHERE eligible = 0")),
            "otif v1": "{} of {} eligible orders ({:.2f}%)".format(
                v("SELECT SUM(numerator) FROM m_supplier_otif_rate"), v("SELECT SUM(denominator) FROM m_supplier_otif_rate"),
                100.0 * v("SELECT SUM(numerator) FROM m_supplier_otif_rate") / v("SELECT SUM(denominator) FROM m_supplier_otif_rate")),
            "incomplete": "{} of them were incomplete".format(v("SELECT SUM(value) FROM m_supplier_incomplete_orders")),
            "units": "{:,} units still missing".format(v("SELECT SUM(value) FROM m_supplier_outstanding_units")),
            "late receipts": "{} accepted receipts are dated after".format(
                v("SELECT COUNT(*) FROM stg_supplier_receipts WHERE received_at > '2026-03-31'")),
            "rejected rows": "Staging rejects {} raw rows".format(v("SELECT COUNT(*) FROM stg_quarantine")),
            "checks": "all {} data checks pass".format(len(checks.load_checks(ROOT / "sql" / "tests"))),
        }
        for name, phrase in expected.items():
            with self.subTest(name):
                self.assertIn(phrase, self.findings)

    def test_findings_quote_the_change_numbers(self):
        tables, suppliers = compare_versions.render(self.conn)
        total = suppliers[-1]
        self.assertIn(f"The rate goes from {total[3]:.2f}% ({total[2]} of {total[1]} orders) "
                      f"to {total[6]:.2f}% ({total[5]} of {total[4]} orders)", self.findings)
        d = compare_versions.decomposition(self.conn)
        self.assertIn(f"{len(d['gained'])} orders move from failing to passing", self.findings)
        self.assertIn(f"{d['only_v1']} orders leave the denominator", self.findings)
        sensitivity = {days: rate for days, _, _, rate in compare_versions.sensitivity(self.conn)}
        self.assertIn(f"With one day of grace the rate is {sensitivity[1]:.2f}%", self.findings)
        self.assertIn(f"with three days it is {sensitivity[3]:.2f}%", self.findings)

    # ---------------------------------------------------------------- change-log.md
    def test_change_log_tables_and_prose_are_current(self):
        self.assertEqual(compare_versions.main(["--check", "--db", str(self.db)]), 0)
        tables, suppliers = compare_versions.render(self.conn)
        total = suppliers[-1]
        d = compare_versions.decomposition(self.conn)
        prose = [
            f"{total[3]:.2f}% ({total[2]} of {total[1]} orders) to {total[6]:.2f}% ({total[5]} of {total[4]} orders), "
            f"a rise of {total[6] - total[3]:.2f} points",
            f"because {len(d['gained'])} orders had every line complete",
            f"because {d['only_v1']} orders have their latest promise",
            f"The {d['fail_both']} orders that still fail",
        ]
        # The change log says "Two of them" in words, so the number itself is pinned here.
        self.assertEqual(d["only_v1_pass"], 2)
        self.assertIn("Two of them were on time under version 1", self.change_log)
        for phrase in prose:
            with self.subTest(phrase):
                self.assertIn(phrase, self.change_log)

    # ---------------------------------------------------------------- generated files
    def test_dictionary_and_catalog_match_the_csv(self):
        rows = build_catalog.read_rows()
        self.assertEqual((ROOT / "metrics" / "dictionary.md").read_text(encoding="utf-8"), build_catalog.render_markdown(rows))
        self.assertEqual((ROOT / "outputs" / "metric-catalog.html").read_text(encoding="utf-8"), build_catalog.render_html(rows))

    def test_catalog_page_needs_no_network(self):
        page = (ROOT / "outputs" / "metric-catalog.html").read_text(encoding="utf-8")
        self.assertIsNone(re.search(r"(?i)(src|href)\s*=\s*[\"']?(https?:)?//", page))
        self.assertIsNone(re.search(r"(?i)@import|url\(\s*[\"']?https?:", page))

    def test_the_repository_outputs_are_the_current_build(self):
        # The committed database and value export are what a fresh build produces.
        self.assertEqual((ROOT / "outputs" / "metric-values.csv").read_bytes(), (self.db.parent / "metric-values.csv").read_bytes())
        self.assertEqual((ROOT / "outputs" / "metrics.sqlite").read_bytes(), self.db.read_bytes())

    # ---------------------------------------------------------------- the project data
    def test_every_check_passes_on_the_project_data(self):
        results = checks.run_checks(self.db, ROOT / "sql" / "tests", ROOT / "data")
        failing = [r["id"] for r in results if r["status"] != "PASS"]
        self.assertEqual(failing, [])
        self.assertEqual(len(results), len(checks.load_checks(ROOT / "sql" / "tests")))
        # The number written in the reports and the README is the number that ran.
        for name, text in (("validation.md", self.validation), ("README.md", self.readme)):
            with self.subTest(name):
                self.assertIn(f"{len(results)} checks", text)


if __name__ == "__main__":
    unittest.main()
