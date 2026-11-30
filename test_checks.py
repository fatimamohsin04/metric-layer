"""Prove that the data checks can fail.

Each test copies the data, the SQL and the dictionary into a temporary folder, plants one
known defect in the copy, rebuilds the database there and runs the full check suite. It then
asserts that the right check fails, that it names the right table and that the offending
count is what the defect should produce. The project's own data is never touched.
"""

import csv
import hashlib
import io
import json
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

import build_layer
import checks

ROOT = Path(__file__).resolve().parent


class Workspace:
    """A private copy of the project inputs, with helpers to plant defects in it."""

    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        shutil.copytree(ROOT / "data", self.root / "data")
        shutil.copytree(ROOT / "sql", self.root / "sql")
        (self.root / "metrics").mkdir()
        shutil.copy(ROOT / "metrics" / "dictionary.csv", self.root / "metrics" / "dictionary.csv")
        self.db = self.root / "outputs" / "metrics.sqlite"

    def close(self):
        self.tmp.cleanup()

    # ---- planting
    def edit_csv(self, relative, change, register=True):
        """Read a source CSV, let change(header, rows) modify the rows, write it back."""
        path = self.root / "data" / relative
        with path.open(newline="", encoding="utf-8") as stream:
            rows = list(csv.reader(stream))
        header, body = rows[0], rows[1:]
        change(header, body)
        with path.open("w", newline="", encoding="utf-8") as stream:
            csv.writer(stream, lineterminator="\r\n").writerows([header] + body)
        if register:
            self.register_sources()

    def register_sources(self):
        """Record the current hash and row count of every file, as an analyst would after loading a new extract."""
        path = self.root / "data" / "SOURCES.csv"
        with path.open(newline="", encoding="utf-8") as stream:
            entries = list(csv.DictReader(stream))
        for entry in entries:
            file = self.root / "data" / entry["file"]
            entry["sha256"] = hashlib.sha256(file.read_bytes()).hexdigest()
            if entry["format"] == "csv":
                entry["rows"] = str(checks.count_rows(file, "csv"))
        with path.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=list(entries[0]), lineterminator="\n")
            writer.writeheader()
            writer.writerows(entries)

    def edit_sql(self, relative, old, new):
        path = self.root / "sql" / relative
        text = path.read_text(encoding="utf-8")
        if old not in text:
            raise AssertionError(f"planting failed: {old!r} is not in {relative}")
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def edit_dictionary(self, change):
        path = self.root / "metrics" / "dictionary.csv"
        with path.open(newline="", encoding="utf-8") as stream:
            rows = list(csv.DictReader(stream))
        fields = list(rows[0])
        rows = change(rows)
        with path.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=fields, lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)

    # ---- running
    def build(self):
        build_layer.build(self.root / "data", self.root / "sql", self.root / "metrics" / "dictionary.csv",
                          self.db, quiet=True)

    def run(self):
        """Build and run every check; return {check id: result}."""
        self.build()
        results = checks.run_checks(self.db, self.root / "sql" / "tests", self.root / "data")
        return {r["id"]: r for r in results}


def failed(results):
    return sorted(i for i, r in results.items() if r["status"] == "FAIL")


class CheckSuiteTests(unittest.TestCase):
    def setUp(self):
        self.ws = Workspace()
        self.addCleanup(self.ws.close)

    def assertOnlyFails(self, results, *expected):
        self.assertEqual(failed(results), sorted(expected))

    def assertFailsWith(self, results, check_id, offending):
        result = results[check_id]
        self.assertEqual(result["status"], "FAIL", f"{check_id} should fail")
        self.assertEqual(result["offending"], offending, f"{check_id} offending rows")
        # The printed line names the table, the check and the counts.
        line = checks.format_result(result, len(check_id))
        table = check_id.split(".")[0]
        self.assertTrue(line.startswith("FAIL"), line)
        self.assertIn(table, line)
        self.assertIn(f"offending={offending}", line)

    # ---- the control: nothing planted
    def test_unchanged_copy_passes_every_check(self):
        results = self.ws.run()
        self.assertGreater(len(results), 100)
        self.assertEqual(failed(results), [])
        self.assertTrue(all(r["status"] == "PASS" for r in results.values()))

    # ---- the five defects from the brief
    def test_duplicate_key_is_caught_in_the_right_table(self):
        self.ws.edit_csv("service-operations/tickets.csv", lambda h, rows: rows.append(list(rows[1])))
        results = self.ws.run()
        self.assertFailsWith(results, "raw_service_tickets.unique_key", 2)  # one documented duplicate plus the planted one
        self.assertEqual(results["raw_service_tickets.unique_key"]["expect"], 1)
        # Staging removes the extra copy, so the cleaned table stays unique and the metrics are unaffected.
        self.assertEqual(results["stg_service_tickets.unique_key"]["status"], "PASS")
        self.assertEqual(results["m_service_sla_breach_rate.reconciles_to_raw"]["status"], "PASS")
        # The extra rejection is also noticed against the source project's own quarantine log.
        self.assertEqual(results["stg_quarantine.quarantine_matches_published_service_log"]["status"], "FAIL")

    def test_null_in_a_required_field_is_caught(self):
        def blank_priority(header, rows):
            rows[4][header.index("priority")] = ""

        self.ws.edit_csv("service-operations/tickets.csv", blank_priority)
        results = self.ws.run()
        self.assertFailsWith(results, "raw_service_tickets.not_null", 1)
        self.assertFailsWith(results, "raw_service_tickets.accepted_values_priority", 1)
        self.assertEqual(results["raw_service_tickets.unique_key"]["status"], "PASS")

    def test_blank_resolved_at_is_not_a_null_defect(self):
        # An unresolved ticket legitimately has no resolved_at, so blanking it must not fail not_null.
        def blank_resolved(header, rows):
            for row in rows[:20]:
                row[header.index("resolved_at")] = ""

        self.ws.edit_csv("service-operations/tickets.csv", blank_resolved)
        results = self.ws.run()
        self.assertEqual(results["raw_service_tickets.not_null"]["status"], "PASS")

    def test_unknown_status_is_caught(self):
        def new_status(header, rows):
            rows[9][header.index("status")] = "Shipped"

        self.ws.edit_csv("retail-returns-analysis/orders.csv", new_status)
        results = self.ws.run()
        self.assertFailsWith(results, "raw_retail_orders.accepted_values_status", 1)
        # Staging rejects the row, so every raw row is still accounted for.
        self.assertEqual(results["raw_retail_orders.rows_accounted_for"]["status"], "PASS")

    def test_orphan_foreign_key_is_caught(self):
        self.ws.edit_csv("supplier-delivery/receipts.csv",
                         lambda h, rows: rows.append(["R99001", "P9999-9", "2026-03-01", "5"]))
        results = self.ws.run()
        self.assertFailsWith(results, "raw_supplier_receipts.receipts_have_lines", 2)  # BAD1 is documented
        self.assertEqual(results["raw_supplier_receipts.receipts_have_lines"]["expect"], 1)
        self.assertEqual(results["stg_supplier_receipts.receipts_have_lines"]["status"], "PASS")

    def test_orphan_refund_is_caught(self):
        self.ws.edit_csv("retail-returns-analysis/refunds.csv",
                         lambda h, rows: rows.append(["R88001", "L77777", "100", "Damaged", "2025-03-01"]))
        results = self.ws.run()
        self.assertFailsWith(results, "raw_retail_refunds.refunds_have_lines", 2)

    def test_total_that_no_longer_reconciles_is_caught(self):
        # Someone drops the status filter from net sales: cancelled orders now add to the total.
        self.ws.edit_sql("metrics/m_retail_net_sales.sql", "    WHERE status = 'Delivered'\n", "")
        results = self.ws.run()
        self.assertEqual(results["m_retail_net_sales.reconciles_to_raw"]["status"], "FAIL")
        self.assertGreaterEqual(results["m_retail_net_sales.reconciles_to_raw"]["offending"], 7)  # six months plus the total
        self.assertEqual(results["m_retail_net_sales.matches_published_monthly"]["status"], "FAIL")
        self.assertEqual(results["m_retail_net_sales.reconciles_to_raw"]["table"], "m_retail_net_sales")
        self.assertEqual(results["m_retail_order_return_rate.reconciles_to_raw"]["status"], "PASS")

    def test_boundary_slip_in_the_sla_rule_is_caught(self):
        # A ticket resolved exactly at its deadline must be on time. Changing > to >= turns those into breaches.
        self.ws.edit_sql("metrics/00_int_service.sql",
                         "(closed = 0 OR resolved_at > deadline) THEN 1 ELSE 0 END AS breach",
                         "(closed = 0 OR resolved_at >= deadline) THEN 1 ELSE 0 END AS breach")
        results = self.ws.run()
        self.assertEqual(results["m_service_sla_breach_rate.reconciles_to_raw"]["status"], "FAIL")
        self.assertEqual(results["m_service_sla_breach_rate.matches_published_channels"]["status"], "FAIL")
        self.assertEqual(results["m_service_open_backlog.reconciles_to_raw"]["status"], "PASS")

    def test_staging_that_stops_removing_duplicates_is_caught(self):
        self.ws.edit_sql("staging/20_service_tickets.sql", "THEN 'duplicate_key'", "THEN NULL")
        results = self.ws.run()
        self.assertFailsWith(results, "stg_service_tickets.unique_key", 1)
        # The duplicate is now counted twice, which the raw recompute and the source project's log both notice.
        self.assertEqual(results["m_service_sla_breach_rate.reconciles_to_raw"]["status"], "FAIL")
        self.assertEqual(results["stg_quarantine.quarantine_matches_published_service_log"]["status"], "FAIL")

    # ---- other ways a load can go wrong
    def test_rows_lost_during_load_are_caught(self):
        self.ws.build()
        conn = sqlite3.connect(self.ws.db)
        conn.execute("DELETE FROM raw_supplier_receipts WHERE _row <= 3")
        conn.commit()
        conn.close()
        results = {r["id"]: r for r in checks.run_checks(self.ws.db, self.ws.root / "sql" / "tests", self.ws.root / "data")}
        self.assertFailsWith(results, "raw_supplier_receipts.row_count_matches_csv", 1)

    def test_edited_source_file_that_was_not_registered_is_caught(self):
        self.ws.edit_csv("supplier-delivery/lines.csv", lambda h, rows: rows[0].__setitem__(5, "999"), register=False)
        results = self.ws.run()
        self.assertFailsWith(results, "source_files.files_match_register", 1)

    def test_dictionary_defects_are_caught(self):
        def spoil(rows):
            rows = [r for r in rows if r["view_name"] != "m_retail_delivered_orders"]  # a view without a definition
            rows[0]["owner_role"] = "Sara Ahmed"  # a person, not a role
            rows[1]["definition"] = ""  # a blank field
            rows[3]["grain_columns"] = "category"  # SVC-01 is by channel, so this does not match its view
            return rows

        self.ws.edit_dictionary(spoil)
        results = self.ws.run()
        self.assertFailsWith(results, "metric_dictionary.views_documented", 1)
        self.assertFailsWith(results, "metric_dictionary.owner_is_a_role", 1)
        self.assertFailsWith(results, "metric_dictionary.required_fields_filled", 1)
        self.assertFailsWith(results, "metric_dictionary.grain_columns_match_view", 1)

    def test_cutoff_text_that_drifts_from_the_parameter_is_caught(self):
        self.ws.edit_sql("00_params.sql", "'2026-03-31 23:59:59',\n     'Observation cutoff for service",
                         "'2026-03-30 23:59:59',\n     'Observation cutoff for service")
        results = self.ws.run()
        self.assertEqual(results["metric_dictionary.cutoff_text_matches_parameters"]["status"], "FAIL")
        self.assertEqual(results["m_service_sla_breach_rate.reconciles_to_raw"]["status"], "PASS")  # raw recompute reads the same parameter
        self.assertEqual(results["m_service_sla_breach_rate.matches_published_channels"]["status"], "FAIL")


class RunnerTests(unittest.TestCase):
    """The runner itself: exit codes, and what it does with a suite it cannot trust."""

    def setUp(self):
        self.ws = Workspace()
        self.addCleanup(self.ws.close)

    def run_main(self, *extra):
        argv = ["--db", str(self.ws.db), "--tests", str(self.ws.root / "sql" / "tests"),
                "--data", str(self.ws.root / "data")] + list(extra)
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = checks.main(argv)
        return code, out.getvalue(), err.getvalue()

    def test_exit_code_is_zero_when_all_pass_and_one_when_any_fails(self):
        self.ws.build()
        code, out, _ = self.run_main()
        self.assertEqual(code, 0)
        self.assertRegex(out, r"\d+ checks, \d+ PASS, 0 FAIL")
        self.ws.edit_csv("supplier-delivery/receipts.csv", lambda h, rows: rows.append(["R99001", "P9999-9", "2026-03-01", "5"]))
        self.ws.build()
        code, out, _ = self.run_main()
        self.assertEqual(code, 1)
        self.assertRegex(out, r"FAIL  raw_supplier_receipts\.receipts_have_lines .*offending=2 expected=1")
        self.assertIn("sample:", out)

    def test_script_exits_non_zero_as_a_process(self):
        self.ws.edit_csv("service-operations/tickets.csv", lambda h, rows: rows.append(list(rows[1])))
        self.ws.build()
        done = subprocess.run(
            [sys.executable, "-X", "utf8", str(ROOT / "checks.py"), "--db", str(self.ws.db),
             "--tests", str(self.ws.root / "sql" / "tests"), "--data", str(self.ws.root / "data")],
            capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(done.returncode, 1)
        self.assertIn("FAIL  raw_service_tickets.unique_key", done.stdout)

    def test_results_report_is_written_next_to_the_checks_when_asked(self):
        self.ws.build()
        report = self.ws.root / "results.csv"
        code, _, _ = self.run_main("--report", str(report))
        self.assertEqual(code, 0)
        with report.open(newline="", encoding="utf-8") as stream:
            rows = list(csv.DictReader(stream))
        self.assertGreater(len(rows), 100)
        self.assertEqual({r["status"] for r in rows}, {"PASS"})

    def test_missing_database_is_a_usage_error_not_a_pass(self):
        code, _, err = self.run_main()
        self.assertEqual(code, 2)
        self.assertIn("does not exist", err)

    def test_suite_without_checks_cannot_pass(self):
        self.ws.build()
        empty = self.ws.root / "empty-tests"
        empty.mkdir()
        with self.assertRaises(ValueError):
            checks.run_checks(self.ws.db, empty, self.ws.root / "data")

    def test_broken_assertion_files_are_refused(self):
        self.ws.build()
        folder = self.ws.root / "bad"
        cases = {
            "missing_expect": "-- check: a\n-- table: t\n-- kind: unique_key\nSELECT 1;\n",
            "unknown_kind": "-- check: a\n-- table: t\n-- kind: vibes\n-- expect: 0\nSELECT 1;\n",
            "no_sql": "-- check: a\n-- table: t\n-- kind: unique_key\n-- expect: 0\n",
            "sql_first": "SELECT 1;\n-- check: a\n-- table: t\n-- kind: unique_key\n-- expect: 0\nSELECT 1;\n",
            "header_after_sql": "-- check: a\n-- table: t\n-- kind: unique_key\n-- expect: 0\nSELECT 1\n-- note: late\n",
            "text_expect": "-- check: a\n-- table: t\n-- kind: unique_key\n-- expect: none\nSELECT 1;\n",
            "no_checks": "-- just a comment\n",
        }
        for name, text in cases.items():
            with self.subTest(name):
                shutil.rmtree(folder, ignore_errors=True)
                folder.mkdir()
                (folder / "01_x.sql").write_text(text, encoding="utf-8")
                with self.assertRaises(ValueError):
                    checks.run_checks(self.ws.db, folder, self.ws.root / "data")

    def test_duplicate_check_ids_are_refused(self):
        self.ws.build()
        folder = self.ws.root / "dup"
        folder.mkdir()
        block = "-- check: a\n-- table: t\n-- kind: unique_key\n-- expect: 0\nSELECT 1 WHERE 0;\n"
        (folder / "01_x.sql").write_text(block + block, encoding="utf-8")
        with self.assertRaises(ValueError):
            checks.run_checks(self.ws.db, folder, self.ws.root / "data")

    def test_sql_error_in_a_check_is_a_failure_not_a_crash(self):
        self.ws.build()
        folder = self.ws.root / "err"
        folder.mkdir()
        (folder / "01_x.sql").write_text(
            "-- check: broken\n-- table: nowhere\n-- kind: unique_key\n-- expect: 0\nSELECT * FROM table_that_does_not_exist;\n",
            encoding="utf-8")
        results = checks.run_checks(self.ws.db, folder, self.ws.root / "data")
        self.assertEqual(results[0]["status"], "FAIL")
        self.assertIn("sql error", results[0]["error"])

    def test_checks_do_not_change_the_database(self):
        self.ws.build()
        before = hashlib.sha256(self.ws.db.read_bytes()).hexdigest()
        checks.run_checks(self.ws.db, self.ws.root / "sql" / "tests", self.ws.root / "data")
        self.assertEqual(hashlib.sha256(self.ws.db.read_bytes()).hexdigest(), before)


if __name__ == "__main__":
    unittest.main()
