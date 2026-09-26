#!/usr/bin/env python3
"""Analyze Street Advisory accelerated-endurance samples.

The probe deliberately analyzes trends rather than only final values. A run can
finish without exceptions and still fail certification if hot state or append
latency keeps trending upward.
"""
from __future__ import annotations
import argparse, json, math, statistics
from pathlib import Path


def slope(values: list[float]) -> float:
    if len(values) < 2:
        return 0.0
    n = len(values)
    xbar = (n - 1) / 2.0
    ybar = sum(values) / n
    denom = sum((i - xbar) ** 2 for i in range(n))
    return 0.0 if denom == 0 else sum((i - xbar) * (v - ybar) for i, v in enumerate(values)) / denom


def plateau(values: list[float], relative_band: float = 0.15) -> bool:
    if len(values) < 4:
        return True
    tail = values[len(values) // 2 :]
    mean = statistics.fmean(tail)
    if mean == 0:
        return max(map(abs, tail), default=0.0) == 0
    return (max(tail) - min(tail)) <= abs(mean) * relative_band


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True)
    ap.add_argument("--output", required=True)
    ns = ap.parse_args()
    payload = json.loads(Path(ns.input).read_text(encoding="utf-8"))
    samples = payload.get("samples", [])
    if len(samples) < 4:
        raise SystemExit("ENDURANCE_INPUT_INSUFFICIENT: at least four samples required")

    hot_state_bytes = [float(s.get("hot_state_bytes", 0)) for s in samples]
    ledger_append_ms = [float(s.get("ledger_append_ms", 0)) for s in samples if float(s.get("ledger_append_ms", 0)) > 0]
    file_count = [float(s.get("runtime_file_count", s.get("file_count", 0))) for s in samples]
    handle_or_fd = [float(s.get("handle_or_fd_count", -1)) for s in samples if float(s.get("handle_or_fd_count", -1)) >= 0]

    tail_hot = hot_state_bytes[len(hot_state_bytes) // 2 :]
    hot_slope = slope(tail_hot)
    if len(ledger_append_ms) < 4:
        raise SystemExit("ENDURANCE_INPUT_INSUFFICIENT: at least four positive ledger latency samples required")
    latency_tail = ledger_append_ms[len(ledger_append_ms) // 4 :]
    latency_slope = slope(latency_tail)
    first_q = ledger_append_ms[: max(1, len(ledger_append_ms) // 4)]
    last_q = ledger_append_ms[-max(1, len(ledger_append_ms) // 4) :]
    latency_ratio = statistics.fmean(last_q) / max(0.1, statistics.fmean(first_q))
    handle_growth = (handle_or_fd[-1] - handle_or_fd[0]) if len(handle_or_fd) >= 2 else 0.0

    checks = {
        "hot_state_plateau": plateau(hot_state_bytes, 0.20) and hot_slope <= max(128.0, statistics.fmean(tail_hot) * 0.01),
        "ledger_latency_bounded": latency_ratio <= 4.0 and latency_slope <= max(2.0, statistics.fmean(latency_tail) * 0.10),
        "runtime_file_count_plateau": plateau(file_count, 0.20),
        "handle_or_fd_plateau": handle_growth <= 12.0,
    }
    report = {
        "schemaVersion": 1,
        "sampleCount": len(samples),
        "hot_state_bytes": {"slope": hot_slope, "plateau": checks["hot_state_plateau"], "final": hot_state_bytes[-1]},
        "ledger_append_ms": {"slope": latency_slope, "ratio_last_to_first_quarter": latency_ratio, "plateau": checks["ledger_latency_bounded"]},
        "file_count": {"slope": slope(file_count), "plateau": checks["runtime_file_count_plateau"], "final": file_count[-1]},
        "handle_or_fd_count": {"growth": handle_growth, "plateau": checks["handle_or_fd_plateau"]},
        "checks": checks,
        "success": all(checks.values()),
    }
    Path(ns.output).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return 0 if report["success"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
