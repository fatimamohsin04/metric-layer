"""Write metrics/dictionary.md and outputs/metric-catalog.html from metrics/dictionary.csv.

    python build_catalog.py           write both files
    python build_catalog.py --check   exit 1 if either file is out of date

The HTML page is one file with its own style and script. It loads nothing from the network,
so it opens straight from disk. Standard library only.
"""

import argparse
import csv
import html
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DICTIONARY = ROOT / "metrics" / "dictionary.csv"
MARKDOWN = ROOT / "metrics" / "dictionary.md"
CATALOG = ROOT / "outputs" / "metric-catalog.html"

LONG_FIELDS = [
    ("grain", "Grain"), ("numerator", "Numerator"), ("denominator", "Denominator"),
    ("filters_exclusions", "Filters and exclusions"), ("edge_cases", "Edge cases"),
    ("observation_cutoff", "Observation cutoff"),
]


def read_rows(path=DICTIONARY):
    with Path(path).open(newline="", encoding="utf-8") as stream:
        return list(csv.DictReader(stream))


def title(row):
    return f"{row['metric_id']} {row['metric_name']}, version {row['version']}"


def render_markdown(rows):
    metrics = len({r["metric_id"] for r in rows})
    out = [
        "# Metric dictionary",
        "",
        f"This file lists the {metrics} metrics in the layer ({len(rows)} entries, because one metric has two "
        "versions). It is written by `build_catalog.py` from `metrics/dictionary.csv`, so change the CSV and "
        "rerun the script instead of editing this page. `build_layer.py` loads the same CSV into the table "
        "`metric_dictionary`, and the checks in `sql/tests/08_dictionary.sql` compare it with the views.",
        "",
        "All numbers come from synthetic data. The definitions were taken from three earlier projects "
        "(`retail-returns-analysis`, `service-operations` and `supplier-delivery`); each entry says which part "
        "of that project it came from. Where I added a metric the source project did not publish, the entry "
        "says so.",
        "",
        "## How to read an entry",
        "",
        "- **Grain** is what one row of the view stands for, for example one order month or one supplier.",
        "- **Numerator** and **denominator** say exactly what is counted or summed. Every metric view has the "
        "columns `numerator`, `denominator` and `value`, in that order, after its grain columns. A count or a "
        "sum has no denominator, and `value` repeats the numerator.",
        "- **Filters and exclusions** lists what is left out, including the rows that the staging views reject.",
        "- **Edge cases** names the situations that could change the number and says how each one is handled.",
        "- **Owner role** is the job that would decide on a change to the definition. It is a role, not a person.",
        "- **Status** is `active`, `comparison-only` (kept to show a bias) or `superseded` (replaced by a "
        "newer version that stays in the database).",
        "",
        "## Summary",
        "",
        "| ID | Metric | Domain | Unit | Grain | Owner role | View | Version | Status |",
        "| --- | --- | --- | --- | --- | --- | --- | ---: | --- |",
    ]
    for r in rows:
        out.append(f"| {r['metric_id']} | {r['metric_name']} | {r['domain']} | {r['unit']} | {r['grain_columns']} | "
                   f"{r['owner_role']} | `{r['view_name']}` | {r['version']} | {r['status']} |")
    for r in rows:
        out += ["", f"## {title(r)} ({r['status']})", "", r["definition"], ""]
        out.append(f"- **Unit:** {r['unit']}")
        for key, label in LONG_FIELDS:
            out.append(f"- **{label}:** {r[key]}")
        out.append(f"- **Owner role:** {r['owner_role']}")
        out.append(f"- **SQL view:** `{r['view_name']}`")
        out.append(f"- **Source project:** {r['source_project']}. **Derived from:** {r['derived_from']}")
    return "\n".join(out) + "\n"


STYLE = """
:root{--ink:#173b36;--paper:#f5f4ed;--rule:#ccd8d3;--accent:#1c6257;--soft:#e8efec}
*{box-sizing:border-box}
body{margin:0;padding:24px 16px 48px;font:16px/1.5 system-ui,"Segoe UI",sans-serif;color:var(--ink);background:var(--paper)}
main{max-width:1280px;margin:0 auto}
h1{font-size:2rem;margin:0 0 8px}
p{max-width:75ch;margin:0 0 16px}
.tools{display:flex;flex-wrap:wrap;gap:16px;align-items:end;margin:20px 0 8px}
label{display:block;font-weight:600;margin-bottom:4px}
input,select{font:inherit;padding:9px 10px;border:1px solid #8aa59d;border-radius:4px;background:#fff;color:var(--ink)}
input{width:min(24rem,calc(100vw - 32px))}
input:focus-visible,select:focus-visible,button:focus-visible{outline:3px solid #d9822b;outline-offset:2px}
#count{margin:0 0 12px;min-height:1.5em}
.wrap{overflow-x:auto;border:1px solid var(--rule);background:#fff}
table{border-collapse:collapse;width:100%;min-width:900px}
caption{text-align:left;padding:12px 14px;font-weight:600}
th,td{text-align:left;vertical-align:top;padding:10px 14px;border-top:1px solid var(--rule)}
thead th{background:var(--ink);color:#fff;border-top:0;white-space:nowrap}
tr.metric:nth-child(4n+1){background:#fbfbf8}
code{font:0.9em ui-monospace,Consolas,monospace}
td:first-child{white-space:nowrap}
button{font:inherit;padding:4px 10px;border:1px solid var(--accent);border-radius:4px;background:#fff;color:var(--accent);cursor:pointer}
button[aria-expanded="true"]{background:var(--accent);color:#fff}
.status{white-space:nowrap}
tr.detail td{background:var(--soft);padding:14px 18px}
dl{margin:0;display:grid;grid-template-columns:minmax(9rem,14rem) 1fr;gap:6px 18px;max-width:110ch}
dt{font-weight:600}
dd{margin:0}
.js tr.detail{display:none}
.js tr.detail.open{display:table-row}
tr[hidden]{display:none!important}
.note{font-size:0.9rem}
@media (max-width:700px){
table{min-width:0}
caption{display:block;width:100%}
thead{position:absolute;left:-9999px}
table,tbody,tr,td{display:block}
tr.metric{padding:12px 14px;border-top:1px solid var(--rule)}
tr.metric td{display:grid;grid-template-columns:6.5rem 1fr;gap:8px;border:0;padding:3px 0;white-space:normal}
tr.metric td::before{content:attr(data-label);font-weight:600}
tr.detail td{padding:12px 14px}
.js tr.detail.open{display:block}
dl{grid-template-columns:1fr}
dt{margin-top:6px}
}
"""

SCRIPT = """
(function () {
  document.documentElement.classList.add('js');
  var rows = Array.prototype.slice.call(document.querySelectorAll('tr.metric'));
  var box = document.getElementById('q');
  var domain = document.getElementById('domain');
  var count = document.getElementById('count');
  function apply() {
    var words = box.value.toLowerCase().split(/\\s+/).filter(Boolean);
    var shown = 0;
    rows.forEach(function (row) {
      var ok = words.every(function (w) { return row.dataset.search.indexOf(w) > -1; }) &&
               (domain.value === 'all' || row.dataset.domain === domain.value);
      var detail = row.nextElementSibling;
      row.hidden = !ok;
      detail.hidden = !ok;
      if (ok) { shown += 1; }
    });
    count.textContent = 'Showing ' + shown + ' of ' + rows.length + ' entries.';
  }
  rows.forEach(function (row) {
    var button = row.querySelector('button');
    var detail = row.nextElementSibling;
    button.addEventListener('click', function () {
      var open = button.getAttribute('aria-expanded') !== 'true';
      button.setAttribute('aria-expanded', open ? 'true' : 'false');
      detail.classList.toggle('open', open);
    });
  });
  box.addEventListener('input', apply);
  domain.addEventListener('change', apply);
  var start = /[#&]q=([^&]*)/.exec(location.hash);
  if (start) { box.value = decodeURIComponent(start[1]); }
  apply();
})();
"""


def render_html(rows):
    domains = sorted({r["domain"] for r in rows})
    options = "".join(f'<option value="{html.escape(d)}">{html.escape(d.capitalize())}</option>' for d in domains)
    body = []
    for index, r in enumerate(rows):
        search = " ".join(r.values()).lower()
        detail_id = f"detail-{index}"
        body.append(
            f'<tr class="metric" data-domain="{html.escape(r["domain"])}" data-search="{html.escape(search, quote=True)}">'
            f'<td data-label="ID">{html.escape(r["metric_id"])}</td>'
            f'<td data-label="Metric"><span><strong>{html.escape(r["metric_name"])}</strong><br><span class="note">version {html.escape(r["version"])}</span></span></td>'
            f'<td data-label="Domain">{html.escape(r["domain"])}</td>'
            f'<td data-label="Definition">{html.escape(r["definition"])}</td>'
            f'<td data-label="Unit">{html.escape(r["unit"])}</td>'
            f'<td data-label="Owner role">{html.escape(r["owner_role"])}</td>'
            f'<td data-label="SQL view"><code>{html.escape(r["view_name"]).replace("_", "_<wbr>")}</code></td>'
            f'<td data-label="Status" class="status">{html.escape(r["status"])}</td>'
            f'<td data-label="More"><span><button type="button" aria-expanded="false" aria-controls="{detail_id}">Details</button></span></td></tr>'
        )
        items = "".join(f"<dt>{html.escape(label)}</dt><dd>{html.escape(r[key])}</dd>" for key, label in LONG_FIELDS)
        items += f"<dt>Source project</dt><dd>{html.escape(r['source_project'])}</dd>"
        items += f"<dt>Derived from</dt><dd>{html.escape(r['derived_from'])}</dd>"
        body.append(f'<tr class="detail" id="{detail_id}"><td colspan="9"><dl>{items}</dl></td></tr>')
    metrics = len({r["metric_id"] for r in rows})
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Metric catalog</title>
<style>{STYLE}</style>
</head>
<body>
<main>
<h1>Metric catalog</h1>
<p>{metrics} metrics ({len(rows)} entries) with their definitions, grain, numerator, denominator, exclusions and edge cases. The data behind them is synthetic, and the metrics belong to a small demonstration of a tested SQL metric layer. Search matches every field, including the ones under Details.</p>
<div class="tools">
<div><label for="q">Search the catalog</label><input id="q" type="search" autocomplete="off" placeholder="for example refund, cutoff or supplier"></div>
<div><label for="domain">Domain</label><select id="domain"><option value="all">All domains</option>{options}</select></div>
</div>
<p id="count" role="status" aria-live="polite"></p>
<div class="wrap">
<table>
<caption>Metric dictionary</caption>
<thead><tr><th scope="col">ID</th><th scope="col">Metric</th><th scope="col">Domain</th><th scope="col">Definition</th><th scope="col">Unit</th><th scope="col">Owner role</th><th scope="col">SQL view</th><th scope="col">Status</th><th scope="col">More</th></tr></thead>
<tbody>
{chr(10).join(body)}
</tbody>
</table>
</div>
</main>
<script>{SCRIPT}</script>
</body>
</html>
"""


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="exit 1 when the generated files are out of date")
    args = parser.parse_args(argv)
    rows = read_rows()
    outputs = {MARKDOWN: render_markdown(rows), CATALOG: render_html(rows)}
    if args.check:
        stale = [p.name for p, text in outputs.items() if not p.exists() or p.read_text(encoding="utf-8") != text]
        if stale:
            print("out of date: " + ", ".join(stale) + "; run build_catalog.py", file=sys.stderr)
            return 1
        print("dictionary.md and metric-catalog.html are up to date")
        return 0
    for path, text in outputs.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {path.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
