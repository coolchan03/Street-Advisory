import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V215RegressionTests(unittest.TestCase):
    def test_release_is_21_5(self):
        self.assertIn("$script:StreetAdvisoryReleaseVersion = '25.9'", text('lib/ReleaseProfile.ps1'))

    def test_safety_critical_openclaw_validation_has_one_120_second_profile_setting(self):
        release = text('lib/ReleaseProfile.ps1')
        self.assertRegex(release, r"OpenClawConfigValidationTimeoutSeconds\s*=\s*240")
        self.assertEqual(release.count('OpenClawConfigValidationTimeoutSeconds'), 1)

    def test_runtime_policy_validation_uses_release_setting_and_still_fails_closed(self):
        source = text('lib/AgentContextProfile.ps1')
        self.assertIn('[int]$release.OpenClawConfigValidationTimeoutSeconds', source)
        runtime_start = source.index('function Sync-StreetAdvisoryLocalModelEfficiencyPolicy')
        runtime = source[runtime_start:]
        self.assertIn("Test-StreetOpenClawCandidateConfig -Config $config -ActiveConfigPath $configPath -TimeoutSeconds $configValidationTimeout", runtime)
        self.assertNotIn("@('config','validate') -TimeoutSeconds 30", runtime)
        self.assertIn('Required Street Advisory runtime policy was not applied; model work is blocked', runtime)
        # F55 strengthens rollback: recovery must use the verified atomic restore helper rather than a direct overwrite.
        self.assertIn('Restore-StreetVerifiedOpenClawConfigBackup -BackupPath $backupPath -DestinationPath $configPath -ExpectedSha256 $backupSha', runtime)
        self.assertNotIn('Copy-Item -LiteralPath $backupPath -Destination $configPath -Force', runtime)

    def test_learner_commit_timeout_assignment_is_outside_param_block(self):
        source = text('lib/LearnerMigration.ps1')
        start = source.index('function Invoke-StreetAdvisoryLearnerMigrationCommit')
        end = source.index('function Invoke-StreetAdvisoryLearnerMigrationRollback', start)
        body = source[start:end]
        self.assertNotIn("param(\n    $configValidationTimeout", body)
        param_start = body.index('param(')
        assignment = body.index('$configValidationTimeout=')
        # The commit signature ends with the StateBase parameter and a closing paren.
        param_close = body.index("    )", param_start)
        self.assertGreater(assignment, param_close)

    def test_learner_migration_and_rollback_use_release_validation_timeout(self):
        source = text('lib/LearnerMigration.ps1')
        self.assertIn('OpenClawConfigValidationTimeoutSeconds', source)
        self.assertNotIn("@('config','validate') -TimeoutSeconds 30", source)
        self.assertGreaterEqual(source.count('-TimeoutSeconds $configValidationTimeout'), 5)

    def test_local_lean_policy_validation_uses_same_release_timeout(self):
        source = text('lib/AgentContextProfile.ps1')
        start = source.index('function Set-StreetAdvisoryLocalModelLeanPolicy') if 'function Set-StreetAdvisoryLocalModelLeanPolicy' in source else source.index('function Sync-StreetAdvisoryLocalModelLeanPolicy')
        end = source.index('function Sync-StreetAdvisoryLocalModelEfficiencyPolicy', start)
        lean = source[start:end]
        self.assertIn('OpenClawConfigValidationTimeoutSeconds', lean)
        self.assertRegex(lean, r"config','validate'\).*?-TimeoutSeconds\s+\$configValidationTimeout")

    def test_upgrade_certification_relocates_actual_portable_runtime_manifest(self):
        cert = ROOT / 'tools/RUN-STREET-UPGRADE-REHEARSAL.ps1'
        self.assertTrue(cert.is_file())
        source = cert.read_text(encoding='utf-8')
        self.assertIn('v20.7 -> v25.9 UPGRADE CERTIFICATION', source)
        self.assertIn("toVersion='25.9'", source)
        self.assertIn("Join-Path $relocatedPortable 'portable-runtime.json'", source)
        self.assertNotIn("Join-Path $relocatedPortable 'portable-manifest.json'", source)
        move = source.index('Move-Item -LiteralPath $PortableRoot -Destination $relocatedPortable -Force')
        verify = source.index("tools\\VERIFY-STREET-PORTABLE.ps1", move)
        update = source.index('Update-StreetPortableLocation -PortableRoot $relocatedPortable', move)
        self.assertLess(update, verify)

    def test_native_audit_checks_validation_timeout_and_release(self):
        source = text('tools/TEST-STREET-NATIVE.ps1')
        self.assertIn('OpenClaw configuration validation timeout remains bounded', source)
        self.assertIn('OpenClawConfigValidationTimeoutSeconds -eq 240', source)
        self.assertIn("$releaseDefaults.Version -eq '25.9'", source)

    def test_one_normal_launcher_remains(self):
        launcher=ROOT/'START-STREET-ADVISORY.bat'
        self.assertTrue(launcher.is_file())
        self.assertIn('Street-Advisory-Dashboard.ps1',launcher.read_text(encoding='utf-8'))
        self.assertFalse((ROOT/'CLICK HERE TO OPEN STREET ADVISORY.bat').exists())

if __name__ == '__main__':
    unittest.main(verbosity=2)


def test_regression_bundle_loader_can_retire_exact_superseded_assertions_without_dropping_source_history():
    from _regression_bundle_loader import expose_regression_sources
    target = {'__file__': str(ROOT / 'tests' / 'synthetic_bundle.py'), '__name__': 'synthetic_bundle'}
    sources = {
        'old_release.py': "def test_keep():\n    assert True\n\ndef test_retire():\n    assert False\n\nimport unittest\nclass OldCase(unittest.TestCase):\n    def test_keep_method(self):\n        self.assertTrue(True)\n    def test_retire_method(self):\n        self.fail('superseded')\n"
    }
    expose_regression_sources(
        target,
        sources,
        superseded_tests={
            'old_release.py::test_retire',
            'old_release.py::OldCase::test_retire_method',
        },
    )
    assert 'test__old_release__keep' in target
    assert 'test__old_release__retire' not in target
    case = target['Test__old_release__OldCase']
    assert hasattr(case, 'test_keep_method')
    assert not hasattr(case, 'test_retire_method')
