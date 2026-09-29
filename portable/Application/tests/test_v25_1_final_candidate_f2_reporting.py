import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

class FinalCandidateF2ReportingTests(unittest.TestCase):
    def text(self, rel):
        return (ROOT / rel).read_text(encoding='utf-8', errors='replace')

    def test_f2_reporting_repairs_survive_current_candidate(self):
        manifest=json.loads(self.text('PACKAGE-MANIFEST.json'))
        self.assertRegex(manifest['package'],r'Street-Advisory-Windows-v25\.1-FINAL-CANDIDATE-F[2-9][0-9]*')
        self.assertRegex(manifest['revision'],r'FINAL-CANDIDATE-F[2-9][0-9]*')

    def test_dashboard_discovery_preserves_bounded_native_diagnostic(self):
        body=self.text('lib/HostAdapter.ps1')
        self.assertIn('OpenClaw dashboard exited', body)
        self.assertRegex(body, r'(?i)stderr|stdout')
        self.assertRegex(body, r'(?i)diagnostic')
        self.assertNotIn("Run OpenClaw dashboard/status directly for its detailed diagnostic.", body)

    def test_live_chat_retest_records_role_specific_exception_details(self):
        body=self.text('RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1')
        self.assertIn('gatewayDiagnostic', body)
        self.assertIn('exceptionType', body)
        self.assertIn('exceptionMessage', body)
        self.assertRegex(body, r'(?i)role.*exception|exception.*role')

    def test_parent_live_focused_report_reads_child_json_even_on_nonzero_exit(self):
        body=self.text('tools/TEST-STREET-FOCUSED.ps1')
        live=body[body.index("'V251OvernightRepair'"):]
        segment=live[live.index('$chatJson='):live.index('$managedHome=')]
        read_pos=segment.find('ConvertFrom-Json')
        exit_pos=segment.find('$code -ne 0')
        self.assertGreaterEqual(read_pos,0)
        self.assertGreaterEqual(exit_pos,0)
        self.assertLess(read_pos, exit_pos, 'child JSON must be parsed before nonzero exit is converted into parent failure')
        self.assertIn('child failures=', segment)

    def test_focused_text_report_has_operator_summary_metadata(self):
        body=self.text('tools/TEST-STREET-FOCUSED.ps1')
        for token in ['Mode:', 'Stage:', 'Started:', 'Completed:', 'Duration:', 'PRIMARY FAILURE', 'NEXT ACTION']:
            self.assertIn(token, body)

    def test_focused_json_report_has_mode_and_duration(self):
        body=self.text('tools/TEST-STREET-FOCUSED.ps1')
        for token in ['testMode=', 'requestedStages=', 'durationSeconds=', 'startedAt=', 'completedAt=']:
            self.assertIn(token, body)

    def test_fast_bat_is_explicitly_fast_and_opens_system_report_externally(self):
        body=self.text('TEST-STREET-FOCUSED.bat')
        self.assertIn('FAST FOCUSED', body)
        self.assertIn('2-5 minutes', body)
        self.assertIn('NO LIVE MODEL / CHAT / WEB', body)
        self.assertNotIn('notepad.exe', body.lower())
        self.assertIn('Start-Process', body)
        self.assertNotIn('Get-Content -LiteralPath $r -Raw', body)

    def test_live_bat_requires_explicit_confirmation(self):
        body=self.text('TEST-STREET-LIVE-FOCUSED.bat')
        self.assertIn('LIVE FOCUSED', body)
        self.assertIn('TYPE LIVE', body.upper())
        self.assertRegex(body, r'(?i)model.*chat|chat.*model')

    def test_system_tools_names_fast_and_live_unambiguously(self):
        body=self.text('Street-System-Tools.ps1')
        self.assertIn('FAST focused regression', body)
        self.assertIn('LIVE focused test', body)
        self.assertIn('requires confirmation', body)

if __name__ == '__main__':
    unittest.main()
