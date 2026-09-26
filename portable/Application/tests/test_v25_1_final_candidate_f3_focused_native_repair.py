from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

class FinalCandidateF3FocusedNativeRepairTests(unittest.TestCase):
    def text(self, rel):
        return (ROOT / rel).read_text(encoding='utf-8-sig', errors='replace')

    def test_release_identity_preserves_f3_or_newer(self):
        import json
        manifest=json.loads(self.text('PACKAGE-MANIFEST.json'))
        match=re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', manifest['revision'])
        self.assertIsNotNone(match)
        self.assertGreaterEqual(int(match.group(1)),3)
        self.assertTrue(manifest['package'].startswith('Street-Advisory-Windows-v25.1-FINAL-CANDIDATE-F'))

    def test_operator_native_harness_never_assigns_automatic_host_variable(self):
        src = self.text('tools/TEST-STREET-OPERATOR.ps1')
        self.assertIsNone(re.search(r'(?i)\$host\s*=', src))
        self.assertIn("Get-StreetOpenClawDashboardConnection", src)

    def test_manager_transport_fixture_expects_transport_deferred(self):
        src = self.text('tools/TEST-STREET-EVOLUTION.ps1')
        m = re.search(r"Test-Evolution 'Manager completion transport failure blocks promotion without synthetic FAIL' \{([\s\S]*?)\n\s*\}", src)
        self.assertIsNotNone(m)
        self.assertIn("routing-transport-deferred", m.group(1))
        self.assertNotIn("RoutingSource -ceq 'routing-ambiguous-deferred'", m.group(1))

    def test_hardening_uses_structural_transient_branch_order_helper(self):
        src = self.text('tools/TEST-STREET-V25.1-HARDENING.ps1')
        self.assertIn('function Test-SoloTransientBranchBeforeFailureIncrement', src)
        self.assertIn("Test-SoloTransientBranchBeforeFailureIncrement -Source $solo -Classifier 'Test-StreetTransientResourcePressureMessage' -Minimum 2", src)
        self.assertIn("Test-SoloTransientBranchBeforeFailureIncrement -Source $solo -Classifier 'Test-StreetTransientHostRuntimeMessage' -Minimum 2", src)
        self.assertNotIn("[\\s\\S]{0,1200}?continue", src)
        self.assertNotIn("[\\s\\S]{0,1400}?without incrementing consecutiveFailures", src)

    def test_solo_loop_really_bypasses_failure_increment_for_both_transient_classes(self):
        solo = self.text('RUN-STREET-SOLO-LOOP.ps1')
        for classifier in ('Test-StreetTransientResourcePressureMessage', 'Test-StreetTransientHostRuntimeMessage'):
            starts = [m.start() for m in re.finditer(re.escape(classifier), solo)]
            self.assertGreaterEqual(len(starts), 2, classifier)
            for start in starts[-2:]:
                tail = solo[start:]
                c = tail.find('continue')
                f = tail.find('$failures++')
                self.assertGreaterEqual(c, 0, classifier)
                self.assertGreaterEqual(f, 0, classifier)
                self.assertLess(c, f, classifier)

    def test_fast_focused_report_opens_externally_not_in_terminal(self):
        src = self.text('TEST-STREET-FOCUSED.bat')
        self.assertNotIn('Show report in this terminal', src)
        self.assertNotIn('Get-Content -LiteralPath $r -Raw', src)
        self.assertRegex(src, r'(?i)Open report')
        self.assertRegex(src, r'(?i)Start-Process')

    def test_live_focused_report_opens_externally_not_in_terminal(self):
        src = self.text('TEST-STREET-LIVE-FOCUSED.bat')
        self.assertNotIn('LIVE FOCUSED REPORT', src)
        self.assertNotIn('Get-Content -LiteralPath $r -Raw', src)
        self.assertRegex(src, r'(?i)Start-Process')

    def test_role_report_viewer_remains_terminal_native(self):
        src = self.text('lib/TerminalReportViewer.ps1')
        self.assertRegex(src, r'(?i)Write-Host|Write-StreetConsole')
        self.assertRegex(src, r'(?i)Learner|Judge|Manager|Role')

    def test_fast_focused_operator_suite_includes_f3_regression(self):
        src = self.text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v25_1_final_candidate_f3_focused_native_repair.py', src)

    def test_final_candidate_fast_still_non_live(self):
        src = self.text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('FinalCandidateFast', src)
        self.assertIn('NO LIVE MODEL / CHAT / WEB', self.text('TEST-STREET-FOCUSED.bat'))

if __name__ == '__main__':
    unittest.main()
