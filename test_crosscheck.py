"""The pandas cross-check: it agrees with the layer on the project data and notices a wrong view.

Skipped when pandas is not installed, because the layer itself does not need it.
"""

import io
import unittest
from contextlib import redirect_stdout

from test_checks import Workspace

try:
    import crosscheck_pandas
except ImportError:  # pandas is optional
    crosscheck_pandas = None


@unittest.skipIf(crosscheck_pandas is None, "pandas is not installed")
class PandasCrossCheck(unittest.TestCase):
    def setUp(self):
        self.ws = Workspace()
        self.addCleanup(self.ws.close)

    def run_crosscheck(self):
        self.ws.build()
        out = io.StringIO()
        with redirect_stdout(out):
            code = crosscheck_pandas.main(["--db", str(self.ws.db), "--data", str(self.ws.root / "data")])
        return code, out.getvalue()

    def test_pandas_agrees_with_every_view_on_the_project_data(self):
        code, out = self.run_crosscheck()
        self.assertEqual(code, 0, out)
        self.assertIn("12 metric views compared, 0 differ", out)

    def test_pandas_notices_a_view_that_drops_a_filter(self):
        self.ws.edit_sql("metrics/m_service_overdue_open_tickets.sql",
                         "SUM(CASE WHEN eligible = 1 AND closed = 0 THEN 1 ELSE 0 END) AS numerator",
                         "SUM(CASE WHEN closed = 0 THEN 1 ELSE 0 END) AS numerator")
        self.ws.edit_sql("metrics/m_service_overdue_open_tickets.sql",
                         "SUM(CASE WHEN eligible = 1 AND closed = 0 THEN 1 ELSE 0 END) AS value",
                         "SUM(CASE WHEN closed = 0 THEN 1 ELSE 0 END) AS value")
        code, out = self.run_crosscheck()
        self.assertEqual(code, 1)
        self.assertIn("DIFF  m_service_overdue_open_tickets", out)
        self.assertIn("OK    m_service_open_backlog", out)

    def test_pandas_notices_a_grace_window_that_is_one_day_short(self):
        # The version 2 view is changed to allow one grace day less than its parameter says.
        self.ws.edit_sql("changes/c001_otif_grace_window.sql",
                         "<= date(l.promised_at, '+' || g.days || ' days')",
                         "<= date(l.promised_at, '+' || (g.days - 1) || ' days')")
        code, out = self.run_crosscheck()
        self.assertEqual(code, 1)
        self.assertIn("DIFF  m_supplier_otif_rate_v2", out)


if __name__ == "__main__":
    unittest.main()
