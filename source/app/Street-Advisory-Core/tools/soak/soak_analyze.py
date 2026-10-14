#!/usr/bin/env python3
"""Analyze a Street soak-sample CSV (written by SAMPLE-STREET-SOAK.ps1) and decide PASS/FAIL for a long run.

CSV columns: utc,controller_alive,working_set_mb,handles,threads,home_files,home_mb,free_disk_gb,cycles
Checks (after a warm-up period): memory / handle / thread growth per hour, files per cycle, disk burn per hour,
sampling gaps (controller or sampler stalled), controller liveness, and that cycles keep advancing.
Exit code 0 = PASS, 1 = FAIL.  Stdlib only.
"""
import argparse
import csv
import json
import sys
from datetime import datetime

DEFAULTS = {
    "warmup_hours": 1.0,
    "max_mem_growth_mb_per_hour": 50.0,
    "max_handle_growth_per_hour": 300.0,
    "max_thread_growth_per_hour": 20.0,
    "max_files_per_cycle": 150.0,
    "max_disk_burn_gb_per_hour": 2.0,
    "max_gap_minutes": 20.0,
    "min_cycles_per_hour": 0.5,
    "min_alive_fraction": 0.98,
}


def parse_time(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def slope_per_hour(points):
    """Least-squares slope of (hours, value) pairs; 0.0 if fewer than 2 points."""
    n = len(points)
    if n < 2:
        return 0.0
    mx = sum(x for x, _ in points) / n
    my = sum(y for _, y in points) / n
    den = sum((x - mx) ** 2 for x, _ in points)
    return 0.0 if den == 0 else sum((x - mx) * (y - my) for x, y in points) / den


def load(path):
    rows = []
    with open(path, newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            try:
                rows.append({
                    "t": parse_time(r["utc"]),
                    "alive": str(r["controller_alive"]).strip().lower() in ("1", "true", "yes"),
                    "mem": float(r["working_set_mb"] or 0), "handles": float(r["handles"] or 0), "threads": float(r["threads"] or 0),
                    "files": float(r["home_files"] or 0), "home_mb": float(r["home_mb"] or 0),
                    "disk": float(r["free_disk_gb"] or 0), "cycles": float(r["cycles"] or 0),
                })
            except (KeyError, ValueError):
                continue
    rows.sort(key=lambda r: r["t"])
    return rows


def analyze(rows, **overrides):
    cfg = {**DEFAULTS, **overrides}
    findings, metrics = [], {}
    if len(rows) < 3:
        return {"verdict": "FAIL", "findings": ["Too few samples (<3) to judge."], "metrics": {}}
    t0 = rows[0]["t"]
    hours = lambda r: (r["t"] - t0).total_seconds() / 3600.0
    total_hours = hours(rows[-1])
    metrics["duration_hours"] = round(total_hours, 2)
    steady = [r for r in rows if hours(r) >= cfg["warmup_hours"]] or rows

    for key, label, limit in (("mem", "working-set MB", "max_mem_growth_mb_per_hour"), ("handles", "handles", "max_handle_growth_per_hour"),
                              ("threads", "threads", "max_thread_growth_per_hour")):
        s = slope_per_hour([(hours(r), r[key]) for r in steady if r["alive"]])
        metrics[key + "_growth_per_hour"] = round(s, 2)
        if s > cfg[limit]:
            findings.append("%s grows %.1f/hour (limit %.1f) - possible leak" % (label, s, cfg[limit]))

    disk_burn = -slope_per_hour([(hours(r), r["disk"]) for r in steady])
    metrics["disk_burn_gb_per_hour"] = round(disk_burn, 3)
    if disk_burn > cfg["max_disk_burn_gb_per_hour"]:
        findings.append("free disk falls %.2f GB/hour (limit %.2f)" % (disk_burn, cfg["max_disk_burn_gb_per_hour"]))

    cycle_delta = rows[-1]["cycles"] - rows[0]["cycles"]
    file_delta = rows[-1]["files"] - rows[0]["files"]
    metrics["cycles_completed"] = cycle_delta
    if total_hours > 0:
        metrics["cycles_per_hour"] = round(cycle_delta / total_hours, 2)
        if metrics["cycles_per_hour"] < cfg["min_cycles_per_hour"]:
            findings.append("only %.2f cycles/hour (minimum %.2f) - loop stalled or starved" % (metrics["cycles_per_hour"], cfg["min_cycles_per_hour"]))
    if cycle_delta > 0:
        metrics["files_per_cycle"] = round(file_delta / cycle_delta, 1)
        if metrics["files_per_cycle"] > cfg["max_files_per_cycle"]:
            findings.append("%.0f new files per cycle (limit %.0f) - artifacts unbounded" % (metrics["files_per_cycle"], cfg["max_files_per_cycle"]))

    max_gap = max(((b["t"] - a["t"]).total_seconds() / 60.0 for a, b in zip(rows, rows[1:])), default=0.0)
    metrics["max_gap_minutes"] = round(max_gap, 1)
    if max_gap > cfg["max_gap_minutes"]:
        findings.append("sampling gap of %.1f min (limit %.1f) - sampler or machine stalled" % (max_gap, cfg["max_gap_minutes"]))

    alive = sum(1 for r in rows if r["alive"]) / len(rows)
    metrics["alive_fraction"] = round(alive, 3)
    if alive < cfg["min_alive_fraction"]:
        findings.append("controller alive in only %.1f%% of samples (minimum %.1f%%)" % (alive * 100, cfg["min_alive_fraction"] * 100))

    return {"verdict": "FAIL" if findings else "PASS", "findings": findings, "metrics": metrics}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("csv")
    p.add_argument("--json", action="store_true")
    for k, v in DEFAULTS.items():
        p.add_argument("--" + k.replace("_", "-"), type=float, default=v)
    a = p.parse_args()
    result = analyze(load(a.csv), **{k: getattr(a, k) for k in DEFAULTS})
    if a.json:
        print(json.dumps(result, indent=2))
    else:
        print("SOAK VERDICT:", result["verdict"])
        for k, v in result["metrics"].items():
            print("  %s = %s" % (k, v))
        for f in result["findings"]:
            print("  FINDING:", f)
    sys.exit(0 if result["verdict"] == "PASS" else 1)


if __name__ == "__main__":
    main()
