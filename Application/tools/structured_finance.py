#!/usr/bin/env python3
"""Deterministic Street Advisory CSV finance normalizer.

The controller owns arithmetic here. The local model may interpret the normalized
record, but this utility never invents missing operands or external benchmarks.
"""
from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys
import tempfile
from decimal import Decimal, InvalidOperation
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
NUMERIC_FIELDS = {
    "hours", "standard_rate", "worked_rate", "standard_value", "worked_value",
    "billed_value", "cash_collected", "direct_labor_cost", "other_direct_costs",
    "included_overhead", "accounts_receivable", "unbilled_value", "annual_revenue",
}
TEXT_FIELDS = {"matter_id", "client_id", "source", "as_of", "currency", "notes", "synthetic"}
ALLOWED_FIELDS = NUMERIC_FIELDS | TEXT_FIELDS
TRUE_VALUES = {"1", "true", "yes", "y"}
FALSE_VALUES = {"0", "false", "no", "n", ""}
SYNTHETIC_ID = re.compile(r"^SA-P\d{3,}$", re.I)


def normalize_header(value: str) -> str:
    value = value.strip().lower()
    value = re.sub(r"[^a-z0-9]+", "_", value).strip("_")
    aliases = {
        "matter": "matter_id", "matterid": "matter_id", "client": "client_id",
        "standardvalue": "standard_value", "workedvalue": "worked_value",
        "billedvalue": "billed_value", "cashcollections": "cash_collected",
        "cash_collection": "cash_collected", "cash_collections": "cash_collected",
        "direct_labor": "direct_labor_cost", "other_direct_cost": "other_direct_costs",
        "overhead": "included_overhead", "ar": "accounts_receivable", "a_r": "accounts_receivable",
        "wip": "unbilled_value", "date": "as_of",
    }
    return aliases.get(value, value)


def decimal_text(value: Decimal | None) -> str | None:
    if value is None:
        return None
    if value == 0:
        return "0"
    # Fixed notation prevents exponent strings from leaking into downstream reports.
    text = format(value, "f")
    if "." in text:
        text = text.rstrip("0").rstrip(".")
    return text or "0"


def parse_decimal(raw: str, field: str, row: int) -> Decimal | None:
    text = (raw or "").strip()
    if not text:
        return None
    text = text.replace(",", "").replace("$", "")
    if text.startswith("(") and text.endswith(")"):
        text = "-" + text[1:-1]
    try:
        value = Decimal(text)
    except InvalidOperation as exc:
        raise ValueError(f"row {row}: invalid decimal for {field}: {raw!r}") from exc
    if not value.is_finite():
        raise ValueError(f"row {row}: invalid decimal for {field}: {raw!r}")
    return value


def parse_bool(raw: str, row: int) -> bool:
    text = (raw or "").strip().lower()
    if text in TRUE_VALUES:
        return True
    if text in FALSE_VALUES:
        return False
    raise ValueError(f"row {row}: invalid boolean for synthetic: {raw!r}")


def ratio(n: Decimal | None, d: Decimal | None) -> Decimal | None:
    if n is None or d is None or d == 0:
        return None
    return n / d


def derive_row(raw: dict[str, str], row_number: int, input_name: str) -> dict[str, Any]:
    supplied = sorted(k for k, v in raw.items() if (v or "").strip())
    nums = {k: parse_decimal(raw.get(k, ""), k, row_number) for k in NUMERIC_FIELDS}
    derived: list[str] = []

    if nums["standard_value"] is None and nums["hours"] is not None and nums["standard_rate"] is not None:
        nums["standard_value"] = nums["hours"] * nums["standard_rate"]
        derived.append("standard_value")
    if nums["worked_value"] is None and nums["hours"] is not None and nums["worked_rate"] is not None:
        nums["worked_value"] = nums["hours"] * nums["worked_rate"]
        derived.append("worked_value")

    billing_realization = ratio(nums["billed_value"], nums["worked_value"])
    collection_rate = ratio(nums["cash_collected"], nums["billed_value"])
    worked_to_cash = ratio(nums["cash_collected"], nums["worked_value"])
    effective_collected_rate = ratio(nums["cash_collected"], nums["hours"])
    write_down = None if nums["worked_value"] is None or nums["billed_value"] is None else nums["worked_value"] - nums["billed_value"]
    collection_shortfall = None if nums["billed_value"] is None or nums["cash_collected"] is None else nums["billed_value"] - nums["cash_collected"]

    contribution = None
    contribution_margin = None
    if nums["cash_collected"] is not None and nums["direct_labor_cost"] is not None and nums["other_direct_costs"] is not None:
        contribution = nums["cash_collected"] - nums["direct_labor_cost"] - nums["other_direct_costs"]
        contribution_margin = ratio(contribution, nums["cash_collected"])

    matter_id = (raw.get("matter_id") or "").strip() or f"ROW-{row_number}"
    explicit_synthetic = parse_bool(raw.get("synthetic", ""), row_number)
    synthetic = explicit_synthetic or bool(SYNTHETIC_ID.match(matter_id))
    unknowns = []
    for field in ("standard_value", "worked_value", "billed_value", "cash_collected", "direct_labor_cost", "other_direct_costs"):
        if nums[field] is None:
            unknowns.append(field)

    values = {k: decimal_text(nums[k]) for k in sorted(NUMERIC_FIELDS)}
    metrics = {
        "billing_realization": decimal_text(billing_realization),
        "collection_rate": decimal_text(collection_rate),
        "worked_to_cash": decimal_text(worked_to_cash),
        "effective_collected_rate": decimal_text(effective_collected_rate),
        "write_down": decimal_text(write_down),
        "collection_shortfall": decimal_text(collection_shortfall),
        "contribution": decimal_text(contribution),
        "contribution_margin": decimal_text(contribution_margin),
    }
    return {
        "matterId": matter_id,
        "clientId": (raw.get("client_id") or "").strip() or None,
        "source": (raw.get("source") or "").strip() or input_name,
        "asOf": (raw.get("as_of") or "").strip() or None,
        "currency": (raw.get("currency") or "").strip() or None,
        "values": values,
        "metrics": metrics,
        "unknowns": unknowns,
        "notes": (raw.get("notes") or "").strip() or None,
        "provenance": {
            "inputFile": input_name,
            "csvRow": row_number,
            "suppliedFields": supplied,
            "derivedFields": sorted(derived),
            "synthetic": synthetic,
            "benchmarkStatus": "synthetic-practice-only" if synthetic else "not-an-external-benchmark",
        },
    }


def d(value: str | None) -> Decimal | None:
    return None if value is None else Decimal(value)


def sum_complete(rows: list[dict[str, Any]], field: str) -> tuple[Decimal | None, dict[str, Any]]:
    """Return a portfolio total only when every included row supplies the field."""
    vals = [d(r["values"].get(field)) for r in rows]
    known = [v for v in vals if v is not None]
    required = len(rows)
    complete = required > 0 and len(known) == required
    total = sum(known, Decimal(0)) if complete else None
    return total, {"knownRows": len(known), "requiredRows": required, "complete": complete}


def build_aggregate(rows: list[dict[str, Any]]) -> dict[str, Any]:
    eligible = [r for r in rows if not r["provenance"]["synthetic"]]
    fields = (
        "standard_value", "worked_value", "billed_value", "cash_collected",
        "hours", "direct_labor_cost", "other_direct_costs",
    )
    totals: dict[str, Decimal | None] = {}
    completeness: dict[str, dict[str, Any]] = {}
    for field in fields:
        totals[field], completeness[field] = sum_complete(eligible, field)

    agg_metrics = {
        "billing_realization": ratio(totals["billed_value"], totals["worked_value"]),
        "collection_rate": ratio(totals["cash_collected"], totals["billed_value"]),
        "worked_to_cash": ratio(totals["cash_collected"], totals["worked_value"]),
        "effective_collected_rate": ratio(totals["cash_collected"], totals["hours"]),
    }
    contribution = None
    if totals["cash_collected"] is not None and totals["direct_labor_cost"] is not None and totals["other_direct_costs"] is not None:
        contribution = totals["cash_collected"] - totals["direct_labor_cost"] - totals["other_direct_costs"]
        agg_metrics["contribution"] = contribution
        agg_metrics["contribution_margin"] = ratio(contribution, totals["cash_collected"])
    else:
        agg_metrics["contribution"] = None
        agg_metrics["contribution_margin"] = None
    return {
        "includedRows": len(eligible),
        "excludedSyntheticRows": len(rows) - len(eligible),
        "waterfall": {k: decimal_text(totals[k]) for k in ("standard_value", "worked_value", "billed_value", "cash_collected")},
        "metrics": {k: decimal_text(v) for k, v in agg_metrics.items()},
        "completeness": completeness,
    }


def plain_text(value: Any) -> str:
    return " ".join(str(value if value is not None else "").split())


def md_cell(value: Any) -> str:
    return plain_text(value).replace("|", "\\|")


def display_id(row: dict[str, Any]) -> str:
    return "synthetic practice case" if row["provenance"]["synthetic"] else row["matterId"]


def markdown(report: dict[str, Any]) -> str:
    agg = report["aggregate"]
    wf = agg["waterfall"]
    lines = [
        "# Street Advisory Structured Financial Data",
        "",
        "Controller-computed from supplied tabular inputs. No external benchmark is inferred from these rows.",
        "Synthetic practice cases are internal training data and are excluded from aggregate financial results.",
        "",
        "## Revenue Waterfall",
        "",
        "| Stage | Amount |",
        "| --- | ---: |",
    ]
    labels = {"standard_value": "Standard Value", "worked_value": "Worked Value", "billed_value": "Billed Value", "cash_collected": "Cash Collections"}
    for key in ("standard_value", "worked_value", "billed_value", "cash_collected"):
        lines.append(f"| {labels[key]} | {wf.get(key) if wf.get(key) is not None else 'UNKNOWN'} |")
    lines += ["", "## Evidence Matrix", "", "| Record | Source | As of | Type | Limitation |", "| --- | --- | --- | --- | --- |"]
    for row in report["rows"]:
        rtype = "Synthetic practice" if row["provenance"]["synthetic"] else "Supplied structured row"
        limitation = "Not external evidence" if row["provenance"]["synthetic"] else "Supplied data; no external benchmark inferred"
        lines.append(f"| {md_cell(display_id(row))} | {md_cell(row['source'])} | {md_cell(row['asOf'] or 'not supplied')} | {md_cell(rtype)} | {md_cell(limitation)} |")
    lines += ["", "## Record Metrics", ""]
    for row in report["rows"]:
        lines.append(f"### {plain_text(display_id(row))}")
        lines.append("")
        lines.append(f"- Billing realization: {row['metrics']['billing_realization'] or 'UNKNOWN'}")
        lines.append(f"- Collection rate: {row['metrics']['collection_rate'] or 'UNKNOWN'}")
        lines.append(f"- Worked-to-cash: {row['metrics']['worked_to_cash'] or 'UNKNOWN'}")
        lines.append(f"- Effective collected rate: {row['metrics']['effective_collected_rate'] or 'UNKNOWN'}")
        lines.append(f"- Contribution: {row['metrics']['contribution'] or 'UNKNOWN'}")
        if row["unknowns"]:
            lines.append("- Unknown inputs: " + ", ".join(row["unknowns"]))
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp = tempfile.mkstemp(prefix=".street-", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(temp, path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)


def load_csv(path: Path) -> list[dict[str, str]]:
    if not path.is_file():
        raise ValueError(f"input CSV does not exist: {path}")
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.reader(f)
        try:
            raw_headers = next(reader)
        except StopIteration as exc:
            raise ValueError("input CSV is empty") from exc
        headers = [normalize_header(h) for h in raw_headers]
        if any(not h for h in headers):
            raise ValueError("blank normalized header is not allowed")
        seen: set[str] = set()
        for h in headers:
            if h in seen:
                raise ValueError(f"duplicate normalized header: {h}")
            seen.add(h)
        unknown = sorted(set(headers) - ALLOWED_FIELDS)
        if unknown:
            raise ValueError("unsupported CSV field(s): " + ", ".join(unknown))
        rows: list[dict[str, str]] = []
        for csv_row, values in enumerate(reader, start=2):
            if len(values) > len(headers):
                raise ValueError(f"row {csv_row}: more values than headers")
            values += [""] * (len(headers) - len(values))
            if not any(v.strip() for v in values):
                continue
            rows.append(dict(zip(headers, values)))
        if not rows:
            raise ValueError("input CSV contains no data rows")
        return rows


def run(input_path: Path, output_dir: Path) -> dict[str, Any]:
    raw_rows = load_csv(input_path)
    rows = [derive_row(row, i, input_path.name) for i, row in enumerate(raw_rows, start=2)]
    report = {
        "schemaVersion": SCHEMA_VERSION,
        "kind": "street-advisory-structured-finance",
        "inputFile": input_path.name,
        "rowCount": len(rows),
        "rows": rows,
        "aggregate": build_aggregate(rows),
        "truthBoundary": "Controller arithmetic only; missing operands remain unknown; no row establishes an external benchmark by itself.",
    }
    atomic_write(output_dir / "structured-finance.json", json.dumps(report, indent=2, ensure_ascii=False) + "\n")
    atomic_write(output_dir / "structured-finance.md", markdown(report))
    return report


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True)
    ap.add_argument("--output-dir", required=True)
    ns = ap.parse_args()
    try:
        report = run(Path(ns.input).expanduser().resolve(), Path(ns.output_dir).expanduser().resolve())
        print(json.dumps({"ok": True, "rowCount": report["rowCount"], "outputDirectory": str(Path(ns.output_dir).resolve())}))
        return 0
    except Exception as exc:
        print(f"Structured finance failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
