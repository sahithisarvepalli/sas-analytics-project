"""Draw the committed SAS results as web pages and Excel workbooks, in site/.

Every number comes from a file in results/data/ as it is. Nothing is added up or recalculated.
"""

from __future__ import annotations

import csv
import re
import shutil
import sys
from datetime import date
from html import escape
from pathlib import Path
from string import Template

from openpyxl import Workbook
from openpyxl.styles import Font

ROOT = Path(__file__).resolve().parents[2]
RESULTS = ROOT / "results/data"
PAGE = Template((Path(__file__).parent / "page.html").read_text(encoding="utf-8"))
LOG = ROOT / "results/logs/src/pipeline/run_pipeline.log"

Row = dict[str, str]
MAX_BARS = 20

# The common column in config/column_map.csv that each result column is made from. When a client's
# file has no such column, the result holds only the default value and is not a finding.
MADE_FROM = {
    "month": "service_date",
    "in_network": "in_network",
    "utilization_pct": "in_network",
    "diagnosis_code": "diagnosis_code",
    "provider_id": "provider_id",
    "place_of_service": "place_of_service",
    "billed_total": "billed_amount",
    "paid_to_billed_pct": "billed_amount",
    "allowed_total": "allowed_amount",
    "allowed_ratio_pct": "allowed_amount",
}
# What a table is about. Without that column in the client's file, there is nothing to show.
SUBJECT = {
    "monthly": "month",
    "dash_monthly": "month",
    "paid_to_billed": "paid_to_billed_pct",
    "dash_paid_to_billed_region": "paid_to_billed_pct",
    "network_summary": "in_network",
    "diagnosis_summary": "diagnosis_code",
    "provider_summary": "provider_id",
    "setting_summary": "place_of_service",
}


def read_csv(path: Path) -> list[Row]:
    if not path.is_file():
        return []
    with path.open(newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def show(column: str, value: str) -> str:
    """A value as a reader expects it; the column name says what it is."""
    if column == "diagnosis_code" and value == "":
        return "No code"
    if value == "":
        return "n/a"
    if column == "month":
        return f"{date.fromisoformat(value):%b %Y}"
    if column == "in_network":
        return "In network" if value == "True" else "Out of network"
    if column == "claims" or column.endswith("_members"):
        return f"{int(value):,}"
    if column.endswith(("_total", "_avg")):
        return f"${float(value):,.2f}"
    return f"{float(value):.2f}%" if column.endswith("_pct") else value


def short(value: float, money: bool) -> str:
    """A rounded amount for a chart, such as $5.36M."""
    for size, unit in ((1e9, "B"), (1e6, "M"), (1e3, "K")):
        if abs(value) >= size:
            digits = 2 if abs(value) < 10 * size else 1
            text = f"{value / size:.{digits}f}".rstrip("0").rstrip(".") + unit
            break
    else:
        text = f"{value:,.0f}"
    return f"${text}" if money else text


class Client:
    """The committed results of one client."""

    def __init__(self, row: Row, source: Row) -> None:
        self.id = row["client_id"]
        self.name = row["client_name"]
        self.source = source  # common column: the name of the column in the client's file
        # The file's own words, such as Hospital and billing amount.
        self.region = source.get("region", "region").capitalize()
        self.amount = row["amount_name"] or source["paid_amount"].replace("_", " ").lower()
        self.note = row["data_note"]

    def has(self, column: str) -> bool:
        """False when a result column holds only a default value."""
        return column not in MADE_FROM or MADE_FROM[column] in self.source

    def rows(self, table: str) -> list[Row]:
        """The rows of a result file, without the columns that hold only a default value."""
        if table in SUBJECT and not self.has(SUBJECT[table]):
            return []
        rows = read_csv(RESULTS / self.id / f"{table}.csv")
        return [{c: v for c, v in row.items() if self.has(c)} for row in rows]

    def heading(self, column: str) -> str:
        if column == "member_region":
            return self.region
        if column == "paid_total":
            return f"Total {self.amount}"
        if column == "paid_avg":
            return f"Average {self.amount}"
        if column == "member_avg":
            return f"Average {self.amount} per member"
        if column in ("claims_pct", "paid_pct"):
            return f"Share of {'claims' if column == 'claims_pct' else self.amount}"
        name = column.removesuffix("_pct").replace("_", " ").capitalize()
        return {
            "In network": "Network",
            "Provider id": "Provider",
            "Auc": "AUC",
            "Paid to billed": "Paid-to-billed",
        }.get(name, name)


def tiles(client: Client, row: Row, columns: list[str]) -> str:
    cells = "".join(
        f'<div class="tile"><span>{escape(client.heading(c))}</span>'
        f"<strong>{escape(show(c, row[c]))}</strong></div>"
        for c in columns
    )
    return f'<div class="tiles">{cells}</div>'


def table(client: Client, rows: list[Row], title: str = "Show the numbers") -> str:
    if not rows:
        return ""
    head = "".join(f'<th scope="col">{escape(client.heading(c))}</th>' for c in rows[0])
    body = "".join(
        "<tr>" + "".join(f"<td>{escape(show(c, v))}</td>" for c, v in row.items()) + "</tr>"
        for row in rows
    )
    return (
        f"<details><summary>{escape(title)}</summary>"
        f'<div class="scroll"><table><thead><tr>{head}</tr></thead>'
        f"<tbody>{body}</tbody></table></div></details>"
    )


def tip(client: Client, row: Row, columns: list[str]) -> str:
    """Attributes that show *columns* in the tooltip, on hover and on keyboard focus."""
    text = "\n".join(f"{client.heading(c)}: {show(c, row[c])}" for c in columns)
    return f'tabindex="0" data-tip="{escape(text)}" aria-label="{escape(text)}"'


def bars(client: Client, rows: list[Row], group: list[str], value: str, title: str) -> str:
    """One bar per row, longest first."""
    ranked = sorted(rows, key=lambda r: -float(r[value]))
    top = max(float(ranked[0][value]), 0.01)
    drawn = ""
    for row in ranked:
        label = ", ".join(show(c, row[c]) for c in group)
        width = max(float(row[value]) / top * 100, 0)
        amount = show(value, row[value])
        if value.endswith("_total"):
            amount = short(float(row[value]), money=True)
        drawn += (
            f'<div class="bar" {tip(client, row, [*group, "claims", value])}>'
            f'<span class="name">{escape(label)}</span>'
            f'<span class="track"><i style="width:{width:.2f}%"></i><b>{escape(amount)}</b></span>'
            "</div>"
        )
    return f"<h3>{escape(title)}</h3>{drawn}"


def line(client: Client, rows: list[Row], value: str, title: str) -> str:
    """A line over months, with a hover area per month."""
    width, height, left, right, bottom = 800, 240, 60, 20, 28
    money = value.endswith("_total")
    values = [float(r[value]) for r in rows]
    scale = 10 ** (len(str(int(max(values)))) - 1)
    step = (
        next(s for s in (0.25, 0.3, 0.5, 0.75, 1, 1.5, 2, 2.5) if s * scale * 4 >= max(values))
        * scale
    )
    # Months are placed by date, so a month without claims leaves a gap.
    months = [int(r["month"][:4]) * 12 + int(r["month"][5:7]) for r in rows]
    gap = (width - left - right) / (months[-1] - months[0])

    def y(amount: float) -> float:
        return height - bottom - amount / (step * 4) * (height - bottom - 12)

    grid = "".join(
        f'<line class="grid" x1="{left}" x2="{width - right}" y1="{y(step * i):.1f}" '
        f'y2="{y(step * i):.1f}"/><text x="{left - 8}" y="{y(step * i) + 4:.1f}" '
        f'text-anchor="end">{short(step * i, money)}</text>'
        for i in range(5)
    )
    points, hover = [], ""
    for i, (row, amount) in enumerate(zip(rows, values, strict=True)):
        x = left + (months[i] - months[0]) * gap
        points.append(f"{x:.1f},{y(amount):.1f}")
        label = row["month"][:4] if row["month"][5:7] == "01" else ""
        if months[-1] - months[0] < 24:  # one label a year would be too few
            label = show("month", row["month"]) if i % 3 == 0 else ""
        if label:
            grid += f'<text x="{x:.1f}" y="{height - 8}" text-anchor="middle">{label}</text>'
        hover += (
            f'<g class="point" {tip(client, row, ["month", value])}>'
            f'<rect x="{x - gap / 2:.1f}" y="0" width="{gap:.1f}" height="{height - bottom}"/>'
            f'<line x1="{x:.1f}" x2="{x:.1f}" y1="12" y2="{height - bottom}"/>'
            f'<circle cx="{x:.1f}" cy="{y(amount):.1f}" r="4"/></g>'
        )
    return (
        f'<h3>{escape(title)}</h3><div class="scroll"><svg viewBox="0 0 {width} {height}" '
        f'role="group" aria-label="{escape(title)}">{grid}'
        f'<polyline points="{" ".join(points)}"/>{hover}</svg></div>'
    )


def note(text: str) -> str:
    return f'<p class="note">{escape(text)}</p>'


def kpis_tab(client: Client) -> str:
    regions = client.rows("dash_region_network")
    group = ["member_region"]
    title = f"{client.heading('paid_total')} by {client.region.lower()}"
    if len({r.get("in_network") for r in regions}) > 1:
        group.append("in_network")
        title += " and network"
    if len({r["member_region"] for r in regions}) == 10:  # the file holds at most 10
        title += ", 10 highest"
    return (
        tiles(client, client.rows("dash_headline")[0], ["paid_total", "claims", "paid_avg"])
        + bars(client, regions, group, "paid_total", title)
        + table(client, regions)
        + table(client, client.rows("kpis"), "Show every age band")
    )


def monthly_tab(client: Client) -> str:
    rows = client.rows("dash_monthly")
    if len(rows) < 2:
        month = show("month", rows[0]["month"])
        return note(f"Every claim is dated {month}, so there is no trend.") + table(client, rows)
    return (
        note("The first and last month can be incomplete.")
        + line(client, rows, "paid_total", f"{client.heading('paid_total')} by month")
        + line(client, rows, "claims", "Claims by month")
        + table(client, rows)
    )


def paid_to_billed_tab(client: Client) -> str:
    rows = client.rows("dash_paid_to_billed_region")
    known = [r for r in rows if r["paid_to_billed_pct"]]
    if not known:
        text = "No claim has a billed amount, so there is no paid-to-billed figure."
        return note(text) + table(client, rows)
    title = f"Paid as a share of billed, by {client.region.lower()}"
    return bars(client, known, ["member_region"], "paid_to_billed_pct", title) + table(client, rows)


def split_tab(client: Client, name: str, column: str, single: str) -> str:
    """A summary with one row per value of *column*. One row is a number, not a chart.

    The file is sorted by amount. The page shows the top of a long one, the workbook all of it.
    """
    rows = client.rows(name)
    if len(rows) == 1:
        return (
            note(single)
            + tiles(client, rows[0], [column, "paid_total", "claims"])
            + table(client, rows)
        )
    title = f"{client.heading('paid_total')} by {client.heading(column).lower()}"
    if len(rows) > MAX_BARS:
        title += f", {MAX_BARS} highest"
        rows = rows[:MAX_BARS]
    return bars(client, rows, [column], "paid_total", title) + table(client, rows)


def network_tab(client: Client) -> str:
    return split_tab(
        client, "network_summary", "in_network", "Every claim has the same network status."
    )


def diagnosis_tab(client: Client) -> str:
    return split_tab(
        client, "diagnosis_summary", "diagnosis_code", "Every claim has the same diagnosis code."
    )


def provider_tab(client: Client) -> str:
    return split_tab(
        client, "provider_summary", "provider_id", "Every claim has the same provider."
    )


def setting_tab(client: Client) -> str:
    return split_tab(
        client, "setting_summary", "place_of_service", "Every claim has the same place of service."
    )


def condition_tab(client: Client) -> str:
    rows = client.rows("condition_summary")
    title = f"{client.heading('member_avg')}, by chronic condition"
    text = "A member with two conditions counts in both, so the rows do not add up to the total."
    return note(text) + bars(client, rows, ["condition"], "member_avg", title) + table(client, rows)


def model_tab(client: Client) -> str:
    row = client.rows("model_evaluation")[0]
    about = note(
        "A SAS logistic regression predicts which members are in the top 10% by "
        f"{client.heading('paid_total').lower()}. "
        "These scores come from members it was not trained on. An AUC of 0.5 is guessing and 1 is "
        "perfect. Sensitivity is the share of high-cost members it finds."
    )
    if client.rows("condition_summary"):
        about += note(
            "It uses chronic conditions recorded in the same year as the claims, so it explains "
            "high cost and does not forecast it."
        )
    if not row["auc"]:
        return about + note("This client has too few high-cost members for a model.")
    if row.get("verdict"):
        about += note(
            f"{row['verdict']}: an AUC under 0.6 is too close to guessing to pick members with."
        )
    columns = ["auc", "sensitivity_pct", "specificity_pct"]
    scores = {column: value for column, value in row.items() if column != "verdict"}
    return about + tiles(client, row, columns) + table(client, [scores])


# Each report and the table it needs.
TABS = {
    "KPIs": (kpis_tab, "dash_headline"),
    "Monthly trends": (monthly_tab, "dash_monthly"),
    "Paid-to-billed": (paid_to_billed_tab, "dash_paid_to_billed_region"),
    "Network": (network_tab, "network_summary"),
    "Diagnosis": (diagnosis_tab, "diagnosis_summary"),
    "Providers": (provider_tab, "provider_summary"),
    "Place of service": (setting_tab, "setting_summary"),
    "Conditions": (condition_tab, "condition_summary"),
    "Model": (model_tab, "model_evaluation"),
}


def dashboard(client: Client) -> str:
    buttons = sections = ""
    missing = []
    for label, (draw, source) in TABS.items():
        if not client.rows(source):
            missing.append(label.lower())
            continue
        key = label.lower().replace(" ", "-")
        buttons += f'<a href="#{key}">{label}</a>'
        sections += f'<section id="{key}"><h2>{label}</h2>{draw(client)}</section>'
    download = f'<a href="{client.id}.xlsx">Excel workbook</a>'
    left_out = f"Not shown, because the source file lacks the data: {', '.join(missing)}."
    return (
        f'<p><a href="../index.html">All clients</a> · {download}</p>'
        + (note(client.note) if client.note else "")
        + (note(left_out) if missing else "")
        + f'<nav aria-label="Reports">{buttons}</nav>{sections}'
    )


def write_workbook(client: Client, path: Path) -> None:
    """One sheet per result file that has something to show."""
    book = Workbook()
    book.remove(book.active)
    for source in sorted((RESULTS / client.id).glob("*.csv")):
        rows = client.rows(source.stem)
        if not rows:
            continue
        sheet = book.create_sheet(source.stem[:31])
        sheet.append([client.heading(c) if c.startswith("paid_") else c for c in rows[0]])
        for row in rows:
            sheet.append([cell_value(c, value) for c, value in row.items()])
        for cell in sheet[1]:
            cell.font = Font(bold=True)
            sheet.column_dimensions[cell.column_letter].width = 20
        sheet.freeze_panes = "A2"
    book.save(path)


def cell_value(column: str, value: str) -> float | str | None:
    if column != "diagnosis_code" and re.fullmatch(r"-?\d+(\.\d+)?", value):
        return float(value)
    return value or None


def sas_run() -> str:
    """When and with which SAS release the results were made, from the saved log."""
    log = LOG.read_text(encoding="utf-8", errors="replace")
    day = re.search(r"All steps passed for RUN_DATE=(\S+)\.", log)
    release = re.search(r"START src/pipeline/run_pipeline commit=\w+ sas=(\S+)", log)
    if not day or not release:
        sys.exit(f"{LOG.relative_to(ROOT)}: no finished SAS run")
    return f"SAS run on {day.group(1)}, SAS {release.group(1)}"


def main() -> int:
    site = ROOT / "site"
    shutil.rmtree(site, ignore_errors=True)
    site.mkdir()
    column_map = read_csv(ROOT / "config/column_map.csv")
    # Files split by setting give the place of service without a column.
    split = {
        r["client_id"] for r in read_csv(ROOT / "config/source_files.csv") if r["place_of_service"]
    }
    run = escape(sas_run())
    cards = ""
    for row in read_csv(ROOT / "config/datasets.csv"):
        source = {
            r["target_column"]: r["source_column"]
            for r in column_map
            if r["client_id"] == row["client_id"] and r["source_column"]
        }
        if row["client_id"] in split:
            source["place_of_service"] = "place of service"
        client = Client(row, source)
        folder = site / client.id
        folder.mkdir()
        page = PAGE.substitute(title=escape(client.name), run=run, body=dashboard(client))
        (folder / "index.html").write_text(page, encoding="utf-8")
        write_workbook(client, folder / f"{client.id}.xlsx")
        headline = tiles(client, client.rows("dash_headline")[0], ["paid_total", "claims"])
        cards += (
            f'<section><h2><a href="{client.id}/index.html">{escape(client.name)}</a></h2>'
            f"{headline}</section>"
        )
    page = PAGE.substitute(title="Insurance claims analytics", run=run, body=cards)
    (site / "index.html").write_text(page, encoding="utf-8")
    print(f"Site written to {site.relative_to(ROOT)}/. Open index.html in a browser.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
