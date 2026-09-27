from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
read = lambda p: (ROOT / p).read_text(encoding='utf-8')

class AdaptiveContextV222(unittest.TestCase):
    def test_release_defines_two_context_tiers_and_pdf_headroom(self):
        release = read('lib/ReleaseProfile.ps1')
        self.assertRegex(release, r'AdaptiveStandardContextTokens\s*=\s*32000')
        self.assertRegex(release, r'AdaptiveExtendedContextTokens\s*=\s*50000')
        self.assertRegex(release, r'AdaptiveContextSafetyReserveTokens\s*=\s*4096')
        self.assertRegex(release, r'AdaptiveContextExtendedTriggerTokens\s*=\s*24000')
        self.assertRegex(release, r'AdaptiveContextMaximumRequiredTokens\s*=\s*46000')
        self.assertRegex(release, r'MaxStudySectionPages\s*=\s*18')
        self.assertRegex(release, r'MaxStudySourceChars\s*=\s*120000')

    def test_adaptive_module_is_fail_closed_and_two_tier(self):
        path = ROOT / 'lib/AdaptiveContext.ps1'
        self.assertTrue(path.exists())
        text = path.read_text(encoding='utf-8')
        self.assertIn('function Get-StreetAdaptiveContextPlan', text)
        self.assertIn("STANDARD32K", text)
        self.assertIn("EXTENDED50K", text)
        self.assertIn('AdaptiveContextMaximumRequiredTokens', text)
        self.assertRegex(text, r'throw .*estimated required context', re.I)
        self.assertNotIn('Substring(', text, 'adaptive context must never truncate prompts to fit')

    def test_role_runner_uses_selected_context_and_telemetry(self):
        role = read('lib/RoleRunner.ps1')
        self.assertIn('AdaptiveContext.ps1', role)
        self.assertRegex(role, r'\[string\]\$ContextHint\s*=\s*[\'\"]auto[\'\"]')
        self.assertIn('Get-StreetAdaptiveContextPlan', role)
        self.assertIn('-ContextTokens ([int]$contextPlan.ContextTokens)', role)
        for field in ('selectedContextTokens','contextTier','estimatedRequiredTokens','contextReason','actualContextUtilizationPct'):
            self.assertIn(field, role)

    def test_web_normal_path_stays_345_and_complex_expands_367(self):
        release = read('lib/ReleaseProfile.ps1')
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertRegex(release, r'WebEvidenceSourceMinimum\s*=\s*3')
        self.assertRegex(release, r'WebEvidenceSourceTarget\s*=\s*4')
        self.assertRegex(release, r'WebEvidenceSourceMaximum\s*=\s*5')
        self.assertRegex(release, r'WebComplexEvidenceSourceTarget\s*=\s*6')
        self.assertRegex(release, r'WebComplexEvidenceSourceMaximum\s*=\s*7')
        self.assertRegex(release, r'WebSynthesisEvidenceCharsPerSource\s*=\s*4500')
        self.assertRegex(release, r'WebComplexSynthesisEvidenceCharsPerSource\s*=\s*6000')
        self.assertIn('function Get-StreetWebResearchComplexityPlan', web)
        self.assertIn("ContextHint=$(if($extended){'extended'}else{'standard'})", web)
        self.assertIn('Invoke-StreetSynthesis -PromptPath', web)
        self.assertIn('-ContextHint $contextHint', web)
        self.assertNotIn('if($maximumEvidenceSources -gt 5){$maximumEvidenceSources=5}', web)

    def test_web_runtime_proof_checks_selected_turn_context_not_fixed_maximum(self):
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('SelectedContextTokens=$turn.SelectedContextTokens', web)
        self.assertIn('$minimumContext=[int]$synthesis.SelectedContextTokens', web)
        self.assertNotIn('$minimumContext = [int]$releaseProfile.PreferredContextTokens', web)
        self.assertIn('selectedContext=', web)

    def test_broad_selftest_understands_adaptive_runtime(self):
        selftest = read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('Adaptive 32K/50K direct task isolation', selftest)
        self.assertIn('AdaptiveStandardContextTokens', selftest)
        self.assertIn('AdaptiveExtendedContextTokens', selftest)
        self.assertNotIn('Fresh 50K direct task isolation + neutral child CWD contract', selftest)
        self.assertNotIn('required fixed 50K GPU-accelerated runtime', selftest)


    def test_runtime_check_treats_32k_as_valid_standard_runtime(self):
        runtime = read('CHECK-STREET-RUNTIME.ps1')
        self.assertIn('AdaptiveStandardContextTokens', runtime)
        self.assertIn('AdaptiveExtendedContextTokens', runtime)
        self.assertIn('STANDARD32K', runtime)
        self.assertIn('EXTENDED50K', runtime)
        self.assertNotIn('The next controller or dashboard-chat turn may load it at the fixed 50K context.', runtime)
        self.assertNotIn('Context remains fixed at 50K', runtime)

    def test_certified_maximum_remains_50k(self):
        release = read('lib/ReleaseProfile.ps1')
        model = read('data/model-profile.default.json')
        self.assertRegex(release, r'PreferredContextTokens\s*=\s*50000')
        self.assertIn('"contextTokens": 50000', model)

if __name__ == '__main__':
    unittest.main(verbosity=2)
