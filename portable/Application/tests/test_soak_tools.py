"""Unit tests for the soak tooling (fake Ollama server + CSV analyzer); both are stdlib-only and run anywhere."""
import http.client
import json
import sys
import threading
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "soak"))
import fake_ollama  # noqa: E402
import soak_analyze  # noqa: E402


def _server(**kw):
    args = type("A", (), dict(host="127.0.0.1", port=0, seed=3, fault_rate=0.0, model="deepseek:latest", stall_seconds=0.05, slow_seconds=0.0, **kw))
    server, state = fake_ollama.serve(args)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, state


def _post(port, path="/api/chat"):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    c.request("POST", path, body=json.dumps({"model": "x", "messages": []}), headers={"Content-Type": "application/json"})
    return c, c.getresponse()


def test_fake_ollama_serves_tags_and_streams_cleanly():
    server, state = _server()
    try:
        port = server.server_address[1]
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        c.request("GET", "/api/tags")
        assert json.loads(c.getresponse().read())["models"][0]["name"] == "deepseek:latest"
        _, r = _post(port)
        lines = [json.loads(x) for x in r.read().decode().splitlines() if x]
        assert lines[-1]["done"] is True and "".join(l["message"]["content"] for l in lines).startswith("Fake streamed")
    finally:
        server.shutdown()


def test_fake_ollama_injects_reproducible_faults():
    def run():
        server, state = _server()
        state.args.fault_rate = 1.0
        try:
            port = server.server_address[1]
            for _ in range(12):
                try:
                    _, r = _post(port)
                    r.read()
                except Exception:
                    pass
            return {k: v for k, v in state.counts.items() if k != "requests"}
        finally:
            server.shutdown()
    a, b = run(), run()
    assert a == b and sum(a.values()) == 12


def _rows(hours, mem0=500.0, mem_slope=0.0, files_per_cycle=20, alive=True, gap_at=None):
    t0 = datetime(2026, 1, 1, tzinfo=timezone.utc)
    out = ["utc,controller_alive,working_set_mb,handles,threads,home_files,home_mb,free_disk_gb,cycles"]
    for i in range(int(hours * 6) + 1):
        h = i / 6.0
        if gap_at is not None and abs(h - gap_at) < 0.01:
            continue
        cycles = int(h * 20)
        out.append("%s,%d,%.1f,1000,40,%d,100,200,%d" % ((t0 + timedelta(hours=h)).isoformat(), 1 if alive else 0, mem0 + mem_slope * h, 1000 + cycles * files_per_cycle, cycles))
    return out


def _analyze(tmp_path, lines, **kw):
    p = tmp_path / "s.csv"
    p.write_text("\n".join(lines), encoding="utf-8")
    return soak_analyze.analyze(soak_analyze.load(str(p)), **kw)


def test_analyzer_passes_a_healthy_run(tmp_path):
    assert _analyze(tmp_path, _rows(24))["verdict"] == "PASS"


def test_analyzer_flags_memory_leak_artifact_growth_and_gaps(tmp_path):
    assert any("working-set" in f for f in _analyze(tmp_path, _rows(24, mem_slope=200))["findings"])
    assert any("new files per cycle" in f for f in _analyze(tmp_path, _rows(24, files_per_cycle=900))["findings"])
    assert any("gap" in f for f in _analyze(tmp_path, _rows(24, gap_at=12.0), max_gap_minutes=5)["findings"])
    assert _analyze(tmp_path, _rows(24, alive=False))["verdict"] == "FAIL"


def test_supervisor_shortcuts_and_dashboard_wiring():
    root = Path(__file__).resolve().parents[1]
    sup = (root / "RUN-STREET-SUPERVISED.ps1").read_text(encoding="utf-8")
    assert "Crash loop" in sup and "fail-closed and will not be retried" in sup and "exit $exitCode" in sup
    dash = (root / "Street-Advisory-Dashboard.ps1").read_text(encoding="utf-8")
    assert "'SV'{" in dash and "RUN-STREET-SUPERVISED.ps1" in dash and "[SV]" in dash
    cs = (root.parent / "Maintenance" / "CREATE-STREET-SHORTCUTS.ps1").read_text(encoding="utf-8")
    assert "WScript.Shell" in cs and "OpenClawManual" in cs and "custom-shortcuts.json" in cs and "18790" in cs
    for rel in ("RUN-STREET-SUPERVISED.ps1", "tools/SAMPLE-STREET-SOAK.ps1", "../Maintenance/CREATE-STREET-SHORTCUTS.ps1"):
        t = (root / rel).read_text(encoding="utf-8")
        assert t.count("{") == t.count("}") and t.count("(") == t.count(")"), rel
    seal = (root.parent / "Maintenance" / "SEAL-STREET-DRIVE.ps1").read_text(encoding="utf-8")
    assert '"Shortcuts","OpenClawManual"' in seal
