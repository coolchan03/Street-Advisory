"""v24.2 stability/certification guards for managed WebOnly and overnight evidence."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8-sig")

class StabilityCertification(unittest.TestCase):
    def test_release_identity_is_v24_2(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read("lib/ReleaseProfile.ps1"))

    def test_unattended_has_explicit_isolated_certification_home(self):
        text = read("RUN-STREET-UNATTENDED.ps1")
        self.assertIn("[string]$CertificationHome=''", text)
        self.assertIn("STREET_ADVISORY_HOME", text)
        self.assertIn("CertificationHome requires -Mode WebOnly and -Once", text)
        self.assertIn("CERTIFICATION ISOLATION", text)

    def test_unattended_classifies_failures_before_retrying(self):
        text = read("RUN-STREET-UNATTENDED.ps1")
        self.assertIn("function Get-StreetLearningFailureClassification", text)
        for label in ("DETERMINISTIC_CONFIGURATION", "TRANSIENT_INFRASTRUCTURE", "TERMINAL_SEMANTIC", "UNKNOWN_BOUNDED"):
            self.assertIn(label, text)
        self.assertIn("failureClass=", text)
        self.assertIn("preservedState=YES", text)

    def test_managed_web_certifier_invokes_exact_webonly_controller(self):
        text = read("tools/TEST-STREET-MANAGED-WEB.ps1")
        self.assertIn("RUN-STREET-UNATTENDED.ps1", text)
        self.assertIn("'-Mode','WebOnly'", text)
        self.assertIn("'-Once'", text)
        self.assertIn("'-CertificationHome'", text)
        self.assertIn("'-CaineEvery','1'", text)
        self.assertIn("scope='MANAGED_WEBONLY_CERTIFICATION'", text)
        self.assertIn("source-limited", text.lower())

    def test_overnight_stage_processing_is_fail_contained(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("function Invoke-OvernightChildStageCore", text)
        self.assertIn("function Invoke-OvernightChildStage {", text)
        self.assertIn("CONTROLLER_STAGE_EXCEPTION", text)
        self.assertIn("CERTIFICATION_STATE_UNWRITABLE", text)

    def test_overnight_runs_exact_managed_webonly_stage(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("05B-MANAGED-WEBONLY-END-TO-END", text)
        self.assertIn("tools/TEST-STREET-MANAGED-WEB.ps1", text)
        self.assertIn("managed-web-certification", text)

    def test_coverage_ledger_is_required_for_pass(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("function Get-OvernightCoverageRequirements", text)
        self.assertIn("function Get-OvernightCoverageLedger", text)
        for capability in (
            "managed-webonly", "source-governance", "review-routing", "pdf-learning",
            "regular-learning", "question-governance", "structured-finance", "feedback-reporting",
            "diagnostics-privacy", "cleanup-safety", "portable-sync", "model-qualification",
            "runtime-controls", "long-context", "live-chat"
        ):
            self.assertIn("id='" + capability + "'", text)
        self.assertIn("missingRequiredCoverage", text)

    def test_support_bundle_is_written_for_morning_debugging(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("function Write-OvernightSupportBundle", text)
        self.assertIn("SUPPORT-BUNDLE", text)
        self.assertIn("failures-and-warnings.json", text)
        self.assertIn("coverage.json", text)
        self.assertIn("ONE-FILE CHATGPT HANDOFF", text)

    def test_soak_diversifies_managed_web_evidence(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("SOAK-", text)
        self.assertIn("MANAGED-WEBONLY", text)
        self.assertRegex(text, r"\$cycle % 3")

    def test_resume_still_requires_exact_payload_fingerprint(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("Test-StreetReusableCertificationResult", text)
        self.assertIn("Get-StreetCertificationFingerprint", text)

    def test_managed_web_certifier_streams_child_without_full_output_capture(self):
        text = read("tools/TEST-STREET-MANAGED-WEB.ps1")
        self.assertIn("Invoke-StreetPowerShellFile -ScriptPath $controller", text)
        self.assertNotIn("-Capture", text)
        self.assertNotIn("Start-StreetPowerShellFile -ScriptPath $controller", text)
        self.assertIn("$normalHome=Get-StreetAdvisoryHome", text)

    def test_exact_managed_web_stage_is_fresh_on_resume(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertRegex(text, r"\$freshSafety\s*=.*05B-MANAGED-WEBONLY-END-TO-END")

    def test_aborted_exam_still_writes_coverage_and_support_bundle(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        start = text.index("function Complete-OvernightAbortedRun")
        end = text.index("if($HarnessLibraryMode){return}", start)
        body = text[start:end]
        self.assertIn("Get-OvernightCoverageLedger", body)
        self.assertIn("missingRequiredCoverage", body)
        self.assertIn("Write-OvernightSupportBundle", body)

    def test_support_bundle_has_best_effort_zip_for_upload(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        start = text.index("function Write-OvernightSupportBundle")
        end = text.index("function Write-OvernightFinalSummary", start)
        body = text[start:end]
        self.assertIn("Compress-Archive", body)
        self.assertIn("SUPPORT-BUNDLE.zip", body)

    def test_optional_soak_deadline_omissions_are_not_certification_skips(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("optional soak repetition is omitted rather than recorded as a certification SKIP", text)
        self.assertNotIn("Add-OvernightSkippedStage -StageName $chatStage", text)
        self.assertNotIn("Add-OvernightSkippedStage -StageName $longStage", text)

    def test_support_bundle_includes_controller_crash_report_when_present(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        start = text.index("function Write-OvernightSupportBundle")
        end = text.index("function Write-OvernightFinalSummary", start)
        body = text[start:end]
        self.assertIn("'CRASH.txt'", body)
        self.assertIn("Copy-Item -LiteralPath $crashPath", body)

    def test_support_bundle_is_not_rebuilt_or_recompressed_repeatedly(self):
        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")
        self.assertIn("$script:SupportBundleCurrent=$false", text)
        self.assertIn("Support bundle already represents the final stage evidence", text)
        self.assertIn("Remove-Item -LiteralPath $bundle -Recurse -Force", text)
        self.assertIn("Remove-Item -LiteralPath $zipPath -Force", text)

    def test_focused_operator_includes_v24_2_guard(self):
        text = read("tools/TEST-STREET-FOCUSED.ps1")
        self.assertIn("test_v24_2_stability.py", text)
        self.assertIn('Assert-StreetExactCertificationResultSet', text)
        self.assertIn('test_v24_9_reliability_kernel.py', text)

if __name__ == "__main__":
    unittest.main(verbosity=2)
