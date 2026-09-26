from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8', errors='replace')

class V221SourceLimitedRegression(unittest.TestCase):
    def test_current_release_retains_v22_1_source_limited_fix(self):
        src = read('lib/ReleaseProfile.ps1')
        self.assertRegex(src, r"Version\s*=\s*'25\.1'")

    def test_direct_console_child_uses_diagnostics_process_not_start_process(self):
        src = read('lib/LearningLoop.ps1')
        block = src[src.index('function Invoke-StreetLearningNative'):src.index('function ConvertTo-StreetSafeFileName')]
        self.assertIn('System.Diagnostics.ProcessStartInfo', block)
        self.assertIn('System.Diagnostics.Process', block)
        self.assertNotIn('Start-Process -FilePath $Executable', block)

    def test_direct_console_child_requires_numeric_exit_code(self):
        src = read('lib/LearningLoop.ps1')
        block = src[src.index('function Invoke-StreetLearningNative'):src.index('function ConvertTo-StreetSafeFileName')]
        self.assertIn('EXIT_CODE_UNAVAILABLE', block)
        self.assertIn('WaitForExit()', block)
        self.assertIn('$child.ExitCode', block)

    def test_source_limited_branch_keys_off_exit_3_and_rotates(self):
        src = read('lib/LearningLoop.ps1')
        self.assertIn('[int]$run.ExitCode -eq 3', src)
        self.assertIn('SOURCE_POOL_EXHAUSTED:', src)
        self.assertIn('Advance-StreetLearningWebQuestion', src)
        self.assertIn("Reason='SOURCE_LIMITED_NO_FRESH_EVIDENCE'", src)

    def test_stale_next_question_is_revalidated_for_novelty(self):
        src = read('lib/LearningLoop.ps1')
        self.assertIn('Test-StreetResearchQuestionNovelty -Candidate ([string]$State.nextWebQuestion)', src)

    def test_native_audit_executes_exit_3_same_console_contract(self):
        src = read('tools/TEST-STREET-NATIVE.ps1')
        self.assertIn("Same-console learning child preserves nonzero exit code", src)
        self.assertIn("Invoke-StreetLearningNative", src)
        self.assertIn("[int]$run.ExitCode -eq 3", src)

if __name__ == '__main__':
    unittest.main(verbosity=2)
