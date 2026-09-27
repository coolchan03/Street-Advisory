"""v24.2 runtime/diagnostic hardening guards."""
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]

def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')

def func(rel,name):
    s=read(rel); start=s.index('function '+name+' {'); end=s.find('\nfunction ',start+1); return s[start:] if end<0 else s[start:end]

class RuntimeDiagnostics(unittest.TestCase):
    def test_openclaw_lookup_is_cached_once(self):
        s=read('CHECK-STREET-RUNTIME.ps1')
        self.assertIn('$openClawAvailable = [bool](Get-Command openclaw -ErrorAction SilentlyContinue)',s)
        self.assertEqual(s.count('Get-Command openclaw -ErrorAction SilentlyContinue'),1)
        self.assertGreaterEqual(s.count('$openClawAvailable'),3)

    def test_default_model_alias_and_runtime_tag_are_release_invariants(self):
        s=read('lib/ReleaseProfile.ps1')
        self.assertIn("CertificationModel = 'deepseek'",s)
        self.assertIn("OllamaRuntimeTag = 'deepseek:latest'",s)
        block=func('lib/ReleaseProfile.ps1','Assert-StreetReleaseModelAliasInvariant')
        self.assertIn('Get-StreetAdvisoryModelDefaultProfile',block)
        self.assertIn("-cne 'deepseek'",block)
        self.assertIn("-cne 'deepseek:latest'",block)
        self.assertNotIn('param([Parameter(Mandatory=$true)]$Release)',block)
        release=func('lib/ReleaseProfile.ps1','Get-StreetAdvisoryReleaseProfile')
        self.assertIn('[void](Assert-StreetReleaseModelAliasInvariant)',release)
        self.assertNotIn('Assert-StreetReleaseModelAliasInvariant -Release $effectiveRelease',release)

    def test_runtime_prints_configured_requested_and_loaded_context(self):
        s=read('CHECK-STREET-RUNTIME.ps1')
        self.assertIn('Context cfg :',s)
        self.assertIn('requested=',s)
        self.assertIn('loaded=',s)
        self.assertIn('CONTEXT MISMATCH',s)

    def test_shareable_diagnostics_redact_windows_profile_path(self):
        s=read('lib/DiagnosticReports.ps1')
        self.assertIn('ConvertTo-StreetShareableDiagnosticText',s)
        self.assertIn('\\Users\\',s)
        self.assertIn('[REDACTED]',s)

    def test_diagnostics_emit_json_markdown_and_shareable_companions(self):
        s=read('COLLECT-STREET-DIAGNOSTICS.ps1')
        self.assertIn('Write-StreetDiagnosticCompanionReports',s)
        helper=read('lib/DiagnosticReports.ps1')
        for suffix in ('.md','.json','-SHAREABLE.md','-SHAREABLE.json'):
            self.assertIn(suffix,helper)

    def test_prompt_efficiency_summary_and_previous_snapshot_delta_exist(self):
        s=read('lib/DiagnosticReports.ps1')
        self.assertIn('Get-StreetPromptEfficiencySummary',s)
        self.assertIn('Get-StreetDiagnosticPreviousSnapshot',s)
        self.assertIn('previousSnapshotDelta',s)

    def test_core_runtime_catches_are_no_longer_empty(self):
        s=read('CHECK-STREET-RUNTIME.ps1')
        self.assertNotIn('}catch{}\nWrite-Host (\'Learner',s)
        self.assertIn('Runtime note : neutral Ollama working-directory validation unavailable',s)

if __name__=='__main__': unittest.main(verbosity=2)
