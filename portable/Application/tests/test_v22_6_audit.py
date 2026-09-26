"""Package-contract guards. Native semantics live in TEST-STREET-AUDIT.ps1."""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
def read(name): return (ROOT / name).read_text(encoding='utf-8-sig')

class AuditContracts(unittest.TestCase):
    def test_neutral_default_preserves_identity_and_scope(self):
        p = json.loads(read('data/learner-profile.default.json'))
        self.assertEqual(p['displayName'], 'Learner')
        self.assertEqual(p['agentId'], 'street')
        self.assertEqual(p['compatibilityRoleKey'], 'street')
        self.assertEqual(p['objectiveId'], 'law-firm-pricing-profitability')

    def test_role_aliases_and_neutral_labels(self):
        s = read('lib/ReleaseProfile.ps1')
        block = s[s.index('function Get-StreetAdvisoryRoleDisplayName'):s.index('function Get-StreetAdvisoryAgentEfficiencyProfile')]
        for item in ("'student'", "'judge'", "'manager'", "return 'Judge'", "return 'Manager'"):
            self.assertIn(item, block)
        self.assertIn('ConfiguredDisplayName=', s)

    def test_managed_default_identity_has_no_forced_character(self):
        s = read('lib/AgentContextProfile.ps1')
        self.assertNotIn('You are Louis,', s)
        self.assertNotIn('You are Caine,', s)
        self.assertNotIn('use Louis-the-cat personality', s)
        self.assertNotIn('use an energetic digital-circus-style ringmaster personality', s)
        self.assertIn('Get-StreetAdvisoryRoleDisplayName', s)

    def test_broad_selftest_uses_new_names_not_old_characters(self):
        s=read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn("$defaultTemplate.DisplayName -eq 'Learner'",s)
        self.assertNotIn("$louisChat -match '(?i)Louis the cat|top-cat'",s)
        self.assertNotIn("$caineChat -match '(?i)ringmaster|digital-circus'",s)
        self.assertIn('04K-RELEASE-AUDIT',read('lib/OvernightHandoff.ps1'))

    def test_json_atomic_does_not_enumerate_collections(self):
        s = read('lib/AtomicFiles.ps1')
        b = s[s.index('function Write-StreetJsonAtomic'):s.index('function Write-StreetPreservedUtf8NoBom')]
        self.assertIn('ConvertTo-Json -InputObject $Object', b)
        self.assertNotIn('$Object|ConvertTo-Json', b)

    def test_python_evidence_is_nonce_bound_and_not_coerced_to_success(self):
        s = read('tools/TEST-STREET-PYTHON.ps1')
        self.assertIn('Assert-StreetPythonChildResult', s)
        self.assertIn('ExpectedRequestId', s)
        self.assertIn('Get-StreetPythonExecutedEvidence', s)
        self.assertNotIn('$exitCode=[int]$child.exitCode', s)
        self.assertNotIn('human-readable test count was unavailable', s)

    def test_python_logs_are_bounded_before_read(self):
        s=read('tools/TEST-STREET-PYTHON.ps1')
        self.assertIn('Read-StreetBoundedTestLog', s)
        helper=read('lib/TestEvidence.ps1')
        self.assertLess(helper.index('.Length -gt $MaximumBytes'),helper.index('[IO.File]::ReadAllText'))

    def test_child_resets_exit_code_and_echoes_request_id(self):
        s=read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')
        self.assertIn('$global:LASTEXITCODE=$null', s)
        self.assertIn('requestId=', s)
        self.assertIn('PYTHONIOENCODING', s)

    def test_same_console_never_defaults_missing_exit_to_zero(self):
        s=read('lib/HostAdapter.ps1')
        b=s[s.index('function Invoke-StreetPowerShellFile'):s.index('function ConvertTo-StreetNativeArgument')]
        self.assertNotIn('if($null -eq $LASTEXITCODE){0}', b)
        self.assertIn('EXIT_CODE_UNAVAILABLE', b)
        self.assertIn('$global:LASTEXITCODE=$null', b)

    def test_primary_log_leaf_checked_before_opening(self):
        s=read('lib/RuntimeTelemetry.ps1')
        b=s[s.index('function Start-StreetOperatorLogSession'):s.index('function Get-StreetRuntimeRoot')]
        self.assertIn('Assert-StreetOperatorLogTarget', b)
        self.assertIn('Get-StreetOperatorLogMutexName', b)

    def test_latest_reports_and_context_viewer_integrated(self):
        s=read('Street-Advisory-Dashboard.ps1')
        self.assertIn('Show-StreetReportContextStatus', s)
        self.assertIn('[V] Reports / context', s)
        self.assertIn("-Label 'JUDGE'",s)
        self.assertIn("-Label 'MANAGER'",s)

    def test_native_audit_and_focused_stage_exist(self):
        self.assertTrue((ROOT/'tools/TEST-STREET-AUDIT.ps1').is_file())
        self.assertIn("'Audit'",read('tools/TEST-STREET-FOCUSED.ps1'))

    def test_safety_policy_not_reduced(self):
        s=read('lib/ReleaseProfile.ps1')
        for key,val in [('PreferredContextTokens',50000),('AdaptiveStandardContextTokens',32000),
                        ('WebEvidenceSourceMinimum',3),('LouisDeepAuditHours',24),
                        ('CaineDeepAuditHours',72),('DeepAuditFailureRetryHours',6)]:
            self.assertRegex(s,rf'\b{key}\s*=\s*{val}\b')
        self.assertEqual(len(json.loads(read('data/objectives/law-firm-pricing-profitability/objective.json'))['researchQuestionBank']),1080)

if __name__=='__main__': unittest.main(verbosity=2)
