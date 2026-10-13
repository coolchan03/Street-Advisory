from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
CERT = ROOT / 'tools/RUN-STREET-UPGRADE-REHEARSAL.ps1'


class UpgradeCertificationGuards(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = CERT.read_text(encoding='utf-8')

    def test_reusable_engine_is_wired_to_focused_and_overnight(self):
        self.assertIn('[switch]$NonInteractive',self.text)
        self.assertIn('[switch]$SkipLiveChecks',self.text)
        for caller in ['tools/TEST-STREET-FOCUSED.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1']:
            self.assertIn('RUN-STREET-UPGRADE-REHEARSAL.ps1',(ROOT/caller).read_text(encoding='utf-8'))
        focused=(ROOT/'TEST-STREET-FOCUSED.bat').read_text(encoding='utf-8')
        self.assertIn('[O] Open report', focused)
        self.assertIn('Start-Process', focused)
        self.assertNotIn('Get-Content -LiteralPath $r -Raw', focused)
        self.assertNotIn('notepad.exe', focused.lower())

    def test_release_and_core_suites(self):
        self.assertIn("Version -ne '25.9'", self.text)
        self.assertIn('TEST-STREET-NATIVE.ps1', self.text)
        for name in ('RUN-STREET-v21.0-CHANGES-RETEST.ps1','v20_8_learner_modularity_regressions.py',
                     'v20_9_portability_regressions.py','v21_stage3_regressions.py',
                     'v21_1_audit_regressions.py','test_knowledge_bridge.py','test_ollama_subset.py',
                     'test_release_regressions.py','test_upgrade_rehearsal.py'):
            self.assertIn(name, self.text)

    def test_original_state_protection(self):
        for needle in ('Get-UpgradeDurableInventory','Compare-UpgradeInventory',
                       'Original durable state changed during certification',
                       '$script:OriginalOpenClawConfigHashBefore','OpenClaw config hash changed',
                       'Assert-StreetNoReparsePointAncestors -Path $script:OriginalOpenClawConfig'):
            self.assertIn(needle, self.text)
        self.assertNotIn('Invoke-StreetAdvisoryLearnerMigrationCommit', self.text)

    def test_generated_nondurable_paths_are_pruned_but_other_reparse_points_fail(self):
        self.assertIn('Test-UpgradeNonDurableRelativePath', self.text)
        self.assertIn("'node_modules'", self.text)
        self.assertIn("-eq 'npm'", self.text)
        self.assertIn("-eq 'plugin-skills'", self.text)
        self.assertIn('Certification refuses durable state containing a reparse point', self.text)
        self.assertIn('Get-UpgradeDurableTreeItems', self.text)

    def test_fast_clone_keeps_independent_durable_files(self):
        clone = self.text.split('function Clone-UpgradeDurableTree {', 1)[1].split('function Get-UpgradeAgentRecordJson', 1)[0]
        self.assertIn('Get-UpgradeDurableTreeItems', clone)
        self.assertIn('[IO.File]::Copy', clone)
        self.assertIn('$false)', clone)  # fail if a clone unexpectedly already exists
        self.assertNotIn('CreateHardLink', clone)
        self.assertNotIn('Copy-Item -LiteralPath $file.FullName', clone)
        self.assertIn('Upgrade certification cloned ', clone)

    def test_learner_and_model_rehearsal(self):
        for needle in ('New-StreetAdvisoryLearnerMigrationPlan','test-learner-v253-cert',
                       'Louis/Caine unchanged during learner replacement rehearsal',
                       'Learner rollback restores exact config/profile bytes',
                       'Model route unchanged by learner replacement rehearsal',
                       'Replacement learner starts with isolated knowledge namespace'):
            self.assertIn(needle, self.text)

    def test_clone_rebases_proven_historical_portable_paths_before_freshness_checks(self):
        self.assertIn("portable-location.json", self.text)
        self.assertIn("$portableLocation.priorRoots", self.text)
        self.assertIn("-SourceStateRoot (Join-Path ([string]$priorRoot) 'OpenClawState')", self.text)
        self.assertIn("-PortableStateRoot $CloneOpenClaw", self.text)
        rebase = self.text.index("foreach($priorRoot in @($portableLocation.priorRoots))")
        plan = self.text.index("New-StreetAdvisoryLearnerMigrationPlan")
        self.assertLess(rebase, plan)

    def test_portable_sync_and_pi_coverage(self):
        self.assertIn("Join-Path $relocatedPortable 'portable-runtime.json'", self.text)
        self.assertNotIn("Join-Path $relocatedPortable 'portable-manifest.json'", self.text)
        for needle in ('EXPORT-STREET-PORTABLE-RUNTIME.ps1','VERIFY-STREET-PORTABLE.ps1',
                       'host-only change synchronizes to portable','portable-only change synchronizes to host',
                       'bilateral edit is preserved as conflict','missing-side file is restored instead of deleted',
                       'Relocated v20.7-derived portable export','Pi bridge local fixture','RUN REAL PI BRIDGE PREVIEW'):
            self.assertIn(needle, self.text)
        segment = self.text[self.text.find('RUN REAL PI BRIDGE PREVIEW'):self.text.find('RUN LIVE MODEL TESTS')]
        self.assertNotIn("'--apply'", segment)
        self.assertIn('Original state unchanged after Pi preview', self.text)

    def test_live_warning_semantics_and_reports(self):
        self.assertIn('RUN LIVE MODEL TESTS', self.text)
        self.assertIn('$long.ActualPromptTokens', self.text)
        self.assertNotIn('$long.maximumActualPromptTokens', self.text)
        self.assertIn('PASS WITH CAUTION', self.text)
        self.assertIn('supportingReportRoot=$ReportRoot', self.text)
        self.assertIn("'Supporting reports: '+$ReportRoot", self.text)
        focused=(ROOT/'TEST-STREET-FOCUSED.bat').read_text(encoding='utf-8')
        self.assertIn('[O] Open report', focused)
        self.assertIn('Start-Process', focused)
        self.assertNotIn('Get-Content -LiteralPath $r -Raw', focused)
        self.assertNotIn('notepad.exe', focused.lower())

    def test_both_portable_verifiers_are_noninteractive(self):
        # Both the initial and relocated scratch verifiers run under unattended certification.
        for root_var in ('$PortableRoot', '$relocatedPortable'):
            self.assertIn("-Arguments @('-Root'," + root_var + ",'-NoPause')", self.text)

    def test_powershell_51_list_safety_and_cleanup(self):
        for bad in ('differences=@($diff)','results=@($script:Results)','foreach($row in @($script:Results))'):
            self.assertNotIn(bad, self.text)
        self.assertIn('differences=@($diff|ForEach-Object{$_})', self.text)
        self.assertIn('results=@($script:Results|ForEach-Object{$_})', self.text)
        self.assertNotIn('Set-StrictMode', self.text)
        self.assertIn('Remove-Item -LiteralPath $ScratchRoot -Recurse -Force', self.text)
        self.assertLess(self.text.rfind('Remove-Item -LiteralPath $ScratchRoot -Recurse -Force'),
                        self.text.rfind('$ExitCode=Complete-CertificationReport'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
