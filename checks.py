"""Run the SQL assertion files in sql/tests against outputs/metrics.sqlite.

Each file holds one or more checks. A check is a header followed by one SELECT that
returns the offending rows, so zero rows means the data is as expected:

    -- check: unique_key
    -- table: raw_service_tickets
    -- kind: unique_key
    -- expect: 1
    SELECT ...

expect is the number of offending rows the check should find. It is 0 everywhere except
where a source file carries a documented defect (see data/DICTIONARY.md); there the check
passes only when it finds exactly the documented number, so a new defect still fails it.

Files whose names start with an underscore are setup scripts; they run
first (they build temporary tables). Before the checks run, the script reads data/SOURCES.csv and the files themselves
into a temporary table, source_files, which the row-count checks use.

Exit code: 0 when every check passes, 1 when any check fails, 2 when the suite cannot run.
"""

import argparse
import csv
import hashlib
import json
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATABASE = ROOT / "outputs" / "metrics.sqlite"
TESTS = ROOT / "sql" / "tests"
DATA = ROOT / "data"
REPORT = ROOT / "outputs" / "check-results.csv"

KINDS = {
    "source_register", "row_count", "unique_key", "not_null", "accepted_values",
    "valid_format", "positive_values", "referential_integrity", "business_rule",
    "row_accounting", "parity", "reconciliation", "grain", "range", "catalog",
}
HEADER = re.compile(r"^--\s*(check|table|kind|expect|note):\s*(.*)$")


def parse_file(path):
    """Return the checks in one assertion file."""
    checks, current, started = [], None, False
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        match = HEADER.match(line)
        if match:
            key, value = match.group(1), match.group(2).strip()
            if key == "check":
                current = {"check": value, "file": path.name, "line": number, "sql": []}
                started = False
                checks.append(current)
            elif current is None:
                raise ValueError(f"{path.name}:{number}: '{key}:' before the first '-- check:'")
            elif started:
                raise ValueError(f"{path.name}:{number}: '{key}:' header after the SQL of check '{current['check']}'")
            else:
                current[key] = value
        elif current is None:
            if line.strip() and not line.lstrip().startswith("--"):
                raise ValueError(f"{path.name}:{number}: SQL before the first '-- check:' header")
        else:
            if line.strip() and not line.lstrip().startswith("--"):
                started = True
            current["sql"].append(line)
    for check in checks:
        where = f"{path.name}:{check['line']}"
        for field in ("table", "kind", "expect"):
            if field not in check:
                raise ValueError(f"{where}: check '{check['check']}' has no '{field}:' header")
        if check["kind"] not in KINDS:
            raise ValueError(f"{where}: unknown kind '{check['kind']}'")
        if not re.fullmatch(r"\d+", check["expect"]):
            raise ValueError(f"{where}: expect must be a whole number, got '{check['expect']}'")
        check["expect"] = int(check["expect"])
        check["sql"] = "\n".join(check["sql"]).strip().rstrip(";")
        if not any(line.strip() and not line.lstrip().startswith("--") for line in check["sql"].splitlines()):
            raise ValueError(f"{where}: check '{check['check']}' has no SQL")
        check["id"] = f"{check['table']}.{check['check']}"
    return checks


def load_checks(tests_dir):
    checks = []
    for path in sorted(p for p in tests_dir.glob("*.sql") if not p.name.startswith("_")):
        found = parse_file(path)
        if not found:
            raise ValueError(f"{path.name}: no checks found")
        checks.extend(found)
    seen = set()
    for check in checks:
        if check["id"] in seen:
            raise ValueError(f"duplicate check id {check['id']}")
        seen.add(check["id"])
    return checks


def count_rows(path, fmt):
    """Count the records in a source file without using the loader."""
    if fmt == "csv":
        with path.open(newline="", encoding="utf-8-sig") as stream:
            return sum(1 for _ in csv.reader(stream)) - 1
    payload = json.loads(path.read_text(encoding="utf-8"))
    return len(payload) if isinstance(payload, list) else 1


def register_source_files(conn, data_dir):
    conn.execute(
        "CREATE TEMP TABLE source_files (source_id TEXT, kind TEXT, table_name TEXT, file TEXT, "
        "rows_registered INTEGER, rows_in_file INTEGER, sha256_registered TEXT, sha256_actual TEXT)"
    )
    with (data_dir / "SOURCES.csv").open(newline="", encoding="utf-8-sig") as stream:
        entries = list(csv.DictReader(stream))
    for entry in entries:
        path = data_dir / entry["file"]
        rows = digest = None
        if path.exists():
            rows = count_rows(path, entry["format"])
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
        conn.execute(
            "INSERT INTO source_files VALUES (?,?,?,?,?,?,?,?)",
            (entry["source_id"], entry["kind"], entry["table_name"], entry["file"],
             int(entry["rows"]), rows, entry["sha256"], digest),
        )
    return len(entries)


def connect_readonly(db_path):
    uri = Path(db_path).resolve().as_uri() + "?mode=ro"
    return sqlite3.connect(uri, uri=True)


def run_checks(db_path=DATABASE, tests_dir=TESTS, data_dir=DATA):
    """Run every check and return a list of result dicts. Raises ValueError if the suite is unusable."""
    tests_dir, data_dir = Path(tests_dir), Path(data_dir)
    checks = load_checks(tests_dir)
    if not checks:
        raise ValueError(f"no checks found in {tests_dir}")
    conn = connect_readonly(db_path)
    try:
        register_source_files(conn, data_dir)
        for setup in sorted(tests_dir.glob("_*.sql")):
            conn.executescript(setup.read_text(encoding="utf-8"))
        results = []
        for check in checks:
            result = {"id": check["id"], "table": check["table"], "check": check["check"],
                      "kind": check["kind"], "expect": check["expect"], "sample": [], "error": ""}
            try:
                rows = conn.execute(check["sql"]).fetchall()
                result["offending"] = len(rows)
                result["sample"] = rows[:3]
                result["status"] = "PASS" if len(rows) == check["expect"] else "FAIL"
            except sqlite3.Error as error:
                result.update(offending=-1, status="FAIL", error=f"sql error: {error}")
            results.append(result)
    finally:
        conn.close()
    return results


def format_result(result, width):
    line = (f"{result['status']}  {result['id']:<{width}}  [{result['kind']}]  "
            f"offending={result['offending']} expected={result['expect']}")
    extra = []
    if result["error"]:
        extra.append(f"      {result['error']}")
    elif result["status"] == "FAIL":
        extra.extend(f"      sample: {row}" for row in result["sample"])
    return "\n".join([line] + extra)


def write_report(results, path):
    with Path(path).open("w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["check_id", "table", "check", "kind", "expected", "offending", "status"])
        for r in results:
            writer.writerow([r["id"], r["table"], r["check"], r["kind"], r["expect"], r["offending"], r["status"]])


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--db", default=None, help="database to check (default outputs/metrics.sqlite)")
    parser.add_argument("--tests", default=TESTS, help="folder with the assertion files")
    parser.add_argument("--data", default=DATA, help="folder with SOURCES.csv and the source files")
    parser.add_argument("--report", default=None, help="write a results CSV here (default outputs/check-results.csv when --db is not given)")
    args = parser.parse_args(argv)
    db = Path(args.db) if args.db else DATABASE
    report = Path(args.report) if args.report else (None if args.db else REPORT)
    if not db.exists():
        print(f"error: {db} does not exist; run build_layer.py first", file=sys.stderr)
        return 2
    try:
        results = run_checks(db, args.tests, args.data)
    except (ValueError, sqlite3.Error, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    width = max(len(r["id"]) for r in results)
    for result in results:
        print(format_result(result, width))
    failed = sum(1 for r in results if r["status"] == "FAIL")
    passed = len(results) - failed
    print(f"\n{len(results)} checks, {passed} PASS, {failed} FAIL")
    if report:
        write_report(results, report)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
