"""Source contracts only; native handoff behavior is exercised by TEST-STREET-POST-EXAM.ps1."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
def text(rel):
    path = ROOT / rel
    return path.read_text(encoding='utf-8-sig') if path.exists() else ''

class OvernightHandoffGuards(unittest.TestCase):
    def test_launcher_requests_report_then_learning_without_an_interactive_gate(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')
        self.assertIn('-ReportThenLearn', s)
        self.assertNotIn('choice /c', s.lower())
        self.assertNotIn('goto RUN_OVERNIGHT', s)
    def test_gate_requires_complete_current_run_evidence(self):
        s = text('lib/OvernightHandoff.ps1')
        for term in ('ExpectedRunId', 'ExpectedRelease', 'missingRequiredStages', 'failedStageCount',
                     'skippedStageCount', 'soakCycleCount', 'stageCount', 'completedAt', 'exitCode',
                     'timedOut', 'failCount', 'failureRows', 'UNKNOWN_STAGE_STATUS', 'DUPLICATE_STAGE'):
            self.assertIn(term, s)
    def test_warning_versus_fail_and_explicit_opt_out(self):
        s = text('lib/OvernightHandoff.ps1')
        self.assertIn("@('PASS','WARN')", s)
        self.assertIn('NOT_REQUESTED', s)
        main = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('$ReportThenLearn -and -not $NoPostPassWebLearning', main)
        self.assertIn('$NoPostPassWebLearning = -not [bool]$StartLearningAfterPass', main)
    def test_reports_open_from_current_run_on_success_failure_or_abort(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertGreaterEqual(s.count('Show-OvernightExamReport'), 3)
        self.assertIn("Join-Path $script:RunRoot 'SUMMARY.txt'", s)
        self.assertIn('child warning rows:', s)
        self.assertIn('Start-PostCertificationWebLearning', s)
        flow = s[s.index('$final=Write-OvernightFinalSummary'):]
        self.assertLess(flow.index('Show-OvernightExamReport'), flow.index('Start-PostCertificationWebLearning'))
    def test_console_child_is_shell_free_and_not_redirected(self):
        s = text('lib/OvernightHandoff.ps1')
        self.assertIn('$psi.UseShellExecute=$false', s)
        self.assertIn('$psi.CreateNoWindow=$false', s)
        self.assertIn('Get-StreetPowerShellFileArguments', s)
        self.assertNotIn('$psi.RedirectStandardInput=$true', s)
        self.assertNotIn('$psi.RedirectStandardOutput=$true', s)
    def test_learning_outcome_cannot_rewrite_exam_as_a_crash(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('EXIT_CODE_UNAVAILABLE', s)
        self.assertIn('FAILED_TO_START', s)
        self.assertIn("$script:State.finalStatus -eq 'PASS'", s)
        self.assertIn('NOT_STARTED_ACTIVE_WORKFLOW', s)
        self.assertIn('postPassWebLearning.exitCode', s)
        self.assertNotIn('-WindowStyle Normal -PassThru', s)
    def test_native_case_is_required_and_available_from_focused_runner(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('04J-POST-EXAM-HANDOFF', s)
        self.assertIn('TEST-STREET-POST-EXAM.ps1', s)
        self.assertIn("'AfterExam'", text('tools/TEST-STREET-FOCUSED.ps1'))
        self.assertIn('Get-StreetOvernightHandoffDecision', text('tools/TEST-STREET-POST-EXAM.ps1'))
    def test_question_approval_is_not_silently_inserted_into_learning(self):
        for p in ('lib/LearningLoop.ps1', 'RUN-STREET-UNATTENDED.ps1'):
            self.assertNotIn('RequireQuestionApproval', text(p))

if __name__ == '__main__':
    unittest.main(verbosity=2)
