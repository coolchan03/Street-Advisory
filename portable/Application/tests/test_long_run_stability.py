"""Static guards for 24h+ learning-loop survivability (PowerShell cannot run in CI; these pin the contracts)."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def test_profile_defines_long_run_settings():
    t = text("lib/ReleaseProfile.ps1")
    for key in ("LearningFailureCooldownBaseSeconds", "LearningFailureCooldownMaxSeconds", "LearningMaxFailureCooldownRounds",
                "LearningNativeToolTimeoutSeconds", "LearningWebChildTimeoutSeconds", "InferenceSlotMaxWaitSeconds"):
        assert key in t


def test_controllers_cool_down_instead_of_exiting_on_failure_streak():
    for rel in ("RUN-STREET-UNATTENDED.ps1", "RUN-STREET-SOLO-LOOP.ps1", "RUN-STREET-REGULAR-CYCLE.ps1"):
        assert "FAILURE_COOLDOWN" in text(rel), rel
    u = text("RUN-STREET-UNATTENDED.ps1")
    assert u.index("FAILURE_COOLDOWN") < u.index("Maximum consecutive cycle failures reached")
    assert "DETERMINISTIC_CONFIGURATION'){throw" in u  # deterministic failures still stop at once


def test_disk_admission_wait_always_times_out_after_pressure():
    assert "$diskClass -eq 'LOW' -or $sawPressure" in text("lib/ReliabilityGuard.ps1")


def test_heartbeat_write_is_best_effort():
    assert "try{Write-StreetJsonAtomic -Path $paths.Heartbeat" in text("lib/ReliabilityGuard.ps1")


def test_atomic_replace_retries_access_denied():
    t = text("lib/AtomicFiles.ps1")
    assert "catch [System.UnauthorizedAccessException]" in t and "$Attempts=8" in t


def test_native_children_and_slot_waits_are_bounded():
    assert "TIMEOUT: native learning child timed out" in text("lib/LearningLoop.ps1")
    assert text("lib/RuntimeTelemetry.ps1").count("$slotWaitWatch=[System.Diagnostics.Stopwatch]::StartNew()") == 2


def test_calibration_scan_is_skipped_when_nothing_is_due():
    t = text("lib/ReviewCalibration.ps1")
    assert t.index("$earlyLouisDue") < t.index("Get-StreetReviewAuditCandidates -MaximumCandidates")


def test_controller_lock_ignores_unreadable_metadata_under_mutex():
    assert "Ignoring unreadable controller lock metadata" in text("lib/ControllerLock.ps1")


def test_edited_powershell_braces_balance():
    for rel in ("RUN-STREET-UNATTENDED.ps1", "RUN-STREET-SOLO-LOOP.ps1", "RUN-STREET-REGULAR-CYCLE.ps1", "lib/LearningLoop.ps1",
                "lib/RuntimeTelemetry.ps1", "lib/KnowledgeLifecycle.ps1", "lib/AtomicFiles.ps1", "lib/ReliabilityGuard.ps1"):
        t = text(rel)
        assert t.count("{") == t.count("}"), rel


def test_run_health_and_retention_are_wired_and_best_effort():
    h = text("lib/RunHealth.ps1")
    for name in ("function Get-StreetRunHealthSnapshot", "function Write-StreetRunHealthReport", "function Invoke-StreetArtifactRetention",
                 "NO_PROGRESS_6H", "LOW_TOPIC_DIVERSITY", "SOURCE_LIMITED_STREAK"):
        assert name in h
    assert h.count("{") == h.count("}")
    u = text("RUN-STREET-UNATTENDED.ps1")
    assert "lib\\RunHealth.ps1" in u and "Write-StreetRunHealthReport" in u and "Invoke-StreetArtifactRetention" in u
    # retention may only ever delete raw per-run folders
    assert "Web-Research-*" in h and "Remove-Item" in h and h.count("Remove-Item") == 1


def test_every_dot_sourced_library_exists():
    import re
    for rel in ("RUN-STREET-UNATTENDED.ps1", "RUN-STREET-SOLO-LOOP.ps1", "RUN-STREET-REGULAR-CYCLE.ps1", "RUN-STREET-SUPERVISED.ps1"):
        for lib in re.findall(r"'(lib\\[A-Za-z0-9_.-]+\.ps1)'", text(rel)):
            assert (ROOT / lib.replace("\\", "/")).is_file(), (rel, lib)


def test_open_question_ledger_open_rows_are_capped():
    assert "-gt 400" in text("lib/LearningLoop.ps1") and "'abandoned'" in text("lib/LearningLoop.ps1")


def test_supervisor_fail_closed_pattern_matches_timestamped_fatal_text():
    import re
    sup = text("RUN-STREET-SUPERVISED.ps1")
    pattern = re.search(r"\$nonRestartable='([^']+)'", sup).group(1)
    py = pattern.replace("(?im)", "", 1)
    sample = "2026-10-14T01:02:03.0000000+00:00 [FAIL] STATE_CORRUPTION: ledger\nScriptStackTrace: x\n"
    assert re.search(py, sample, re.I | re.M)
    assert not re.search(py, "2026-10-14T01:02:03 [FAIL] Street web report failed with exit code 1.\n", re.I | re.M)
    assert "-Wait" not in sup.split("Start-Process", 1)[1].split("\n", 1)[0] and "$proc.WaitForExit()" in sup
