"""Build outputs/metrics.sqlite from the CSV files, the SQL folders and the dictionary.

Order of work: raw tables from data/SOURCES.csv, reference tables (published results of
the three source projects), sql/00_params.sql, sql/staging, sql/metrics, sql/changes, then
the metric dictionary. Standard library only. The same inputs always give the same
database, so nothing time-dependent is written into it.
"""

import argparse
import csv
import json
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "data"
SQL = ROOT / "sql"
DICTIONARY = ROOT / "metrics" / "dictionary.csv"
DATABASE = ROOT / "outputs" / "metrics.sqlite"

# Folders under sql/ that hold views, in the order they are executed.
VIEW_FOLDERS = ["staging", "metrics", "changes"]

# Key column of each kind of record in the source projects' quarantine logs, tried in order.
QUARANTINE_KEYS = [("refund_id", "refund"), ("receipt_id", "receipt"), ("ticket_id", "ticket"),
                   ("line_id", "line"), ("order_id", "order")]


def quote(name):
    return '"' + name.replace('"', '""') + '"'


def read_registry(data_dir):
    with (data_dir / "SOURCES.csv").open(newline="", encoding="utf-8-sig") as stream:
        return list(csv.DictReader(stream))


def read_csv_rows(path):
    with path.open(newline="", encoding="utf-8-sig") as stream:
        reader = csv.reader(stream)
        header = next(reader)
        rows = list(reader)
    for number, row in enumerate(rows, start=1):
        if len(row) != len(header):
            raise ValueError(f"{path.name}: data row {number} has {len(row)} fields, expected {len(header)}")
    return header, rows


def typed(value):
    """Reference files are typed so published numbers compare with metric values."""
    if value is None or value == "":
        return None
    if re.fullmatch(r"-?\d+", value):
        return int(value)
    if re.fullmatch(r"-?\d+\.\d+", value):
        return float(value)
    return value


def create_table(conn, table, columns, with_row=False):
    parts = ["_row INTEGER PRIMARY KEY"] if with_row else []
    parts += [quote(column) for column in columns]
    conn.execute(f"CREATE TABLE {quote(table)} ({', '.join(parts)})")


def load_raw_table(conn, entry, data_dir):
    path = data_dir / entry["file"]
    expected = entry["columns"].split(";")
    header, rows = read_csv_rows(path)
    if header != expected:
        raise ValueError(f"{entry['file']}: header {header} does not match the registered columns {expected}")
    create_table(conn, entry["table_name"], expected, with_row=True)
    marks = ",".join("?" for _ in range(len(expected) + 1))
    conn.executemany(
        f"INSERT INTO {quote(entry['table_name'])} VALUES ({marks})",
        [[number] + row for number, row in enumerate(rows, start=1)],
    )
    return len(rows)


def load_reference(conn, entry, data_dir):
    path = data_dir / entry["file"]
    fmt, table = entry["format"], entry["table_name"]
    if fmt == "csv":
        header, rows = read_csv_rows(path)
        create_table(conn, table, header)
        conn.executemany(
            f"INSERT INTO {quote(table)} VALUES ({','.join('?' for _ in header)})",
            [[typed(value) for value in row] for row in rows],
        )
        return len(rows)
    payload = json.loads(path.read_text(encoding="utf-8"))
    if fmt in ("json_list", "json_object"):
        records = payload if fmt == "json_list" else [payload]
        columns = list(records[0])
        if any(list(record) != columns for record in records):
            raise ValueError(f"{entry['file']}: records do not share the same keys")
        create_table(conn, table, columns)
        conn.executemany(
            f"INSERT INTO {quote(table)} VALUES ({','.join('?' for _ in columns)})",
            [[record[column] for column in columns] for record in records],
        )
        return len(records)
    if fmt == "quarantine":
        exists = conn.execute("SELECT 1 FROM sqlite_master WHERE name = ?", (table,)).fetchone()
        if not exists:
            conn.execute(f"CREATE TABLE {quote(table)} (project TEXT, entity TEXT, record_key TEXT, reason TEXT)")
        rows = []
        for item in payload:
            record = item.get("record") or item.get("row")
            for key, entity in QUARANTINE_KEYS:
                if key in record:
                    rows.append([entry["project"], entity, record[key], item["reason"]])
                    break
            else:
                raise ValueError(f"{entry['file']}: quarantined record without a known key: {record}")
        conn.executemany(f"INSERT INTO {quote(table)} VALUES (?,?,?,?)", rows)
        return len(rows)
    raise ValueError(f"unknown format {fmt!r} for {entry['source_id']}")


def run_folder(conn, folder):
    files = sorted(folder.glob("*.sql"))
    for path in files:
        try:
            conn.executescript(path.read_text(encoding="utf-8"))
        except sqlite3.Error as error:
            raise RuntimeError(f"{path.relative_to(folder.parent)}: {error}") from error
    return len(files)


def load_dictionary(conn, path):
    header, rows = read_csv_rows(path)
    create_table(conn, "metric_dictionary", header)
    conn.executemany(
        f"INSERT INTO metric_dictionary VALUES ({','.join('?' for _ in header)})", rows
    )
    return len(rows)


def export_values(conn, path):
    """Write every metric view to one long CSV: metric, version, grain, numerator, denominator, value."""
    entries = conn.execute(
        "SELECT metric_id, version, view_name FROM metric_dictionary ORDER BY metric_id, CAST(version AS INTEGER)"
    ).fetchall()
    lines = []
    for metric_id, version, view in entries:
        cursor = conn.execute(f"SELECT * FROM {quote(view)}")
        names = [column[0] for column in cursor.description]
        split = names.index("numerator")
        for row in cursor.fetchall():
            grain = ";".join(f"{names[i]}={row[i]}" for i in range(split))
            lines.append([metric_id, version, view, grain, row[split], row[split + 1], row[split + 2]])
    lines.sort(key=lambda item: (item[0], int(item[1]), item[3]))
    with path.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["metric_id", "version", "view_name", "grain", "numerator", "denominator", "value"])
        for item in lines:
            writer.writerow(["" if cell is None else cell for cell in item])
    return len(lines)


def build(data_dir=DATA, sql_dir=SQL, dictionary=DICTIONARY, db_path=DATABASE, quiet=False):
    """Create the database at db_path (replacing any old one) and return a summary dict."""
    data_dir, sql_dir, dictionary, db_path = Path(data_dir), Path(sql_dir), Path(dictionary), Path(db_path)
    db_path.parent.mkdir(parents=True, exist_ok=True)
    if db_path.exists():
        db_path.unlink()
    summary = {"raw_tables": {}, "reference_tables": 0, "view_files": 0}
    conn = sqlite3.connect(db_path)
    try:
        registry = read_registry(data_dir)
        for entry in registry:
            if entry["kind"] == "source":
                summary["raw_tables"][entry["table_name"]] = load_raw_table(conn, entry, data_dir)
        for entry in registry:
            if entry["kind"] == "reference":
                load_reference(conn, entry, data_dir)
                summary["reference_tables"] += 1
        conn.commit()
        conn.executescript((sql_dir / "00_params.sql").read_text(encoding="utf-8"))
        for folder in VIEW_FOLDERS:
            summary["view_files"] += run_folder(conn, sql_dir / folder)
        summary["dictionary_rows"] = load_dictionary(conn, dictionary)
        conn.commit()
        summary["metric_value_rows"] = export_values(conn, db_path.parent / "metric-values.csv")
        summary["views"] = conn.execute("SELECT COUNT(*) FROM sqlite_master WHERE type = 'view'").fetchone()[0]
    except Exception:
        conn.close()
        db_path.unlink(missing_ok=True)
        raise
    conn.close()
    if not quiet:
        print(f"raw rows loaded: {summary['raw_tables']}")
        print(f"reference tables: {summary['reference_tables']}, view files run: {summary['view_files']}, "
              f"views in database: {summary['views']}")
        print(f"dictionary rows: {summary['dictionary_rows']}, metric value rows exported: {summary['metric_value_rows']}")
        print(f"built {db_path.name}")
    return summary


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--data", default=DATA, help="folder with SOURCES.csv and the CSV files")
    parser.add_argument("--sql", default=SQL, help="folder with 00_params.sql and the view folders")
    parser.add_argument("--dictionary", default=DICTIONARY, help="metric dictionary CSV")
    parser.add_argument("--out", default=DATABASE, help="database file to create")
    args = parser.parse_args(argv)
    build(args.data, args.sql, args.dictionary, args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
