"""v24.2 audit hardening guards for diagnostics, cleanup and GPU inspection."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8-sig")

def func(rel, name):
    text = read(rel)
    start = text.index("function " + name + " {")
    end = text.find("\nfunction ", start + 1)
    return text[start:] if end < 0 else text[start:end]

class AuditHardening(unittest.TestCase):
    def test_release_identity_and_operator_gate_are_v24_1(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read("lib/ReleaseProfile.ps1"))
        focused = read("tools/TEST-STREET-FOCUSED.ps1")
        self.assertIn("test_v24_1_audit_hardening.py", focused)
        self.assertIn('Assert-StreetExactCertificationResultSet', focused)
        self.assertIn('test_v24_9_reliability_kernel.py', focused)

    def test_python_regression_runner_propagates_no_bytecode_to_child_processes(self):
        text = read("tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1")
        self.assertIn("$env:PYTHONDONTWRITEBYTECODE='1'", text)
        self.assertIn("@('-B',$testPath)", text)

    def test_secret_redaction_handles_quoted_keys_and_values(self):
        helper = func("lib/DiagnosticReports.ps1", "Redact-StreetDiagnosticText")
        self.assertIn("quoted JSON/assignment values", helper)
        self.assertIn("[REDACTED]", helper)
        self.assertRegex(helper, r"api\[_-\]\?key")
        self.assertIn("\\\\.", helper)
        self.assertIn("singleQuotedPattern", helper)

    def test_diagnostic_process_snapshot_failure_is_visible_and_not_recaptured(self):
        text = read("COLLECT-STREET-DIAGNOSTICS.ps1")
        self.assertIn("$diagnosticProcessTableAvailable=$false", text)
        self.assertIn("Process snapshot: UNAVAILABLE", text)
        self.assertIn("if($diagnosticProcessTableAvailable)", text)
        self.assertNotIn("try{$diagnosticProcessTable=Get-StreetProcessTable}catch{}", text)

    def test_live_diagnostic_reads_use_shared_utf8_reader(self):
        helper = func("lib/AtomicFiles.ps1", "Read-StreetUtf8SharedTail")
        self.assertIn("[System.IO.FileShare]::ReadWrite", helper)
        self.assertIn("[System.IO.FileShare]::Delete", helper)
        text = read("COLLECT-STREET-DIAGNOSTICS.ps1")
        self.assertIn("Read-StreetUtf8SharedTail -Path $primaryLog", text)
        self.assertIn("Read-StreetUtf8SharedTail -Path $latestDiag", text)

    def test_gpu_process_query_uses_server_side_cim_filter(self):
        body = func("GPU-FIX/TEST-OLLAMA-Q5-GPU-50K.ps1", "Get-OllamaWindowsProcessState")
        self.assertIn("-Filter", body)
        self.assertIn("Name='ollama.exe' OR Name='ollama app.exe'", body)
        self.assertNotIn("Get-CimInstance Win32_Process -ErrorAction Stop | Where-Object", body)

    def test_cleanup_uses_list_and_hashset_for_scaling(self):
        text = read("CLEAN-STREET-OLD-JUNK.ps1")
        self.assertIn("System.Collections.Generic.List[object]", text)
        self.assertIn("System.Collections.Generic.HashSet[string]", text)
        self.assertIn("$script:CandidatePathSet.Add", text)
        self.assertIn("$script:deleteFailures.Add", text)
        self.assertNotIn("$script:deleteFailures+=", text)
        self.assertNotIn("Group-Object { $_.Path.ToLowerInvariant() }", text)

    def test_native_audit_executes_quoted_secret_redaction_case(self):
        text = read("tools/TEST-STREET-AUDIT.ps1")
        self.assertIn("Diagnostic redaction removes complete quoted JSON secrets", text)
        self.assertIn("Redact-StreetDiagnosticText -Text $sample", text)

    def test_dashboard_process_snapshot_is_single_attempt_and_visible_on_failure(self):
        text = read("Street-Advisory-Dashboard.ps1")
        self.assertIn("$dashboardProcessTableAvailable=$false", text)
        self.assertIn("Process snapshot: UNAVAILABLE", text)
        self.assertIn("if($dashboardProcessTableAvailable)", text)
        self.assertNotIn("try{$dashboardProcessTable=Get-StreetProcessTable}catch{}", text)

    def test_runtime_check_reports_unavailable_process_snapshot_instead_of_terminating(self):
        text = read("CHECK-STREET-RUNTIME.ps1")
        self.assertIn("$runtimeProcessTableAvailable=$false", text)
        self.assertIn("Process view : UNAVAILABLE", text)
        self.assertIn("if($runtimeProcessTableAvailable)", text)
        self.assertNotIn("$runtimeProcessTable=Get-StreetProcessTable\n$topology=", text)

    def test_web_discovery_stops_after_two_queries_when_preferred_target_is_met(self):
        text = read("RUN-STREET-WEB-RESEARCH.ps1")
        self.assertIn("$completedSearchQueries -ge 2", text)
        self.assertIn("$freshHostCount -ge $targetEvidenceSources", text)
        self.assertIn("Search early stop", text)

    def test_archive_hash_verification_remains_sequential_and_fail_closed(self):
        body = func("CLEAN-STREET-OLD-JUNK.ps1", "Test-LegacyKnowledgeArchiveReady")
        self.assertIn("Get-FileHash -Algorithm SHA256", body)
        self.assertNotIn("ForEach-Object -Parallel", body)
        self.assertIn("return $false", body)

if __name__ == "__main__":
    unittest.main(verbosity=2)
