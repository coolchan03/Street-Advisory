"""Source guards. Native behavioral tests live in Test-Hardening.ps1."""
from pathlib import Path
import unittest
import re

ROOT = Path(__file__).resolve().parents[1]
def text(path):
    p = ROOT / path
    return p.read_text(encoding='utf-8-sig') if p.exists() else ''

class HardeningSourceGuards(unittest.TestCase):
    def test_only_one_normal_windows_launcher(self):
        self.assertTrue((ROOT / 'START-STREET-ADVISORY.bat').is_file())
        self.assertFalse((ROOT / 'CLICK HERE TO OPEN STREET ADVISORY.bat').exists())
    def test_installed_schema_used_not_version_guess(self):
        s = text('lib/OpenClawCapabilities.ps1')
        self.assertIn("@('config','schema','--json')", s)
        self.assertIn('stuckSessionWarnMs', s)
        self.assertIn('stuckSessionAbortMs', s)
        self.assertIn('SupportsStuckSessionThresholds', s)
    def test_timeout_policy_can_omit_only_optional_keys(self):
        s = text('lib/OpenClawConfigMutation.ps1')
        self.assertIn('[bool]$SupportsStuckSessionThresholds', s)
        self.assertIn("Remove-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionWarnMs'", s)
        self.assertIn("Remove-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionAbortMs'", s)
    def test_runtime_validation_does_not_depend_on_changed_flag(self):
        s = text('lib/AgentContextProfile.ps1')
        self.assertIn('Get-StreetOpenClawRuntimeCapabilities', s)
        self.assertIn('Validation is required even when the desired bytes are already present', s)
        self.assertIn('-SupportsStuckSessionThresholds', s)
    def test_specific_policy_error_survives_dashboard(self):
        self.assertIn('$sync.EfficiencyPolicy.Detail', text('Street-Advisory-Dashboard.ps1'))
    def test_overnight_post_learning_requires_opt_in(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('[switch]$StartLearningAfterPass', s)
        self.assertIn('$NoPostPassWebLearning = -not [bool]$StartLearningAfterPass', s)
    def test_resume_does_not_reuse_failures(self):
        self.assertIn("$saved.status -in @('PASS','WARN')", text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))
    def test_resume_is_fingerprint_bound(self):
        self.assertIn('Get-StreetCertificationFingerprint', text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))
    def test_overnight_calls_portability_behavior(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1', s)
        self.assertIn("'-NonInteractive'", s)
        self.assertIn("'-SkipLiveChecks'", s)
    def test_focused_runner_not_full_replay(self):
        s = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('Schema', s)
        self.assertIn('FailedOnly', s)
        self.assertIn("'V251OvernightRepair'", s)
        self.assertIn('ForceLiveChecks', s)
        self.assertIn('fullCertification=$false', s)
        self.assertNotIn('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1', s)
    def test_model_preflight_and_longer_fresh_retry(self):
        s = text('tools/QUALIFY-STREET-MODEL.ps1')
        self.assertIn('/api/show', s)
        self.assertIn('/api/tags', s)
        self.assertIn('512', s)
        self.assertIn('PreviewOnly', s)
        self.assertIn('model-switch.json', s)
    def test_knowledge_bridge_missing_config_noninteractive_is_not_prompt(self):
        s = text('tools/SYNC-STREET-KNOWLEDGE.ps1')
        self.assertIn('[switch]$NonInteractive', s)
        self.assertIn('NOT_CONFIGURED', s)
    def test_learner_scope_isolates_peer_inbox(self):
        self.assertIn('learnerScope', text('tools/SYNC-STREET-KNOWLEDGE.ps1'))
    def test_portable_start_identity_before_runtime_probes(self):
        s = text('tools/START-STREET-PORTABLE.ps1')
        self.assertLess(s.index('$env:STREET_ADVISORY_HOME='), s.index('--version'))
    def test_portable_dependencies_and_storage_are_preflighted(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('PortablePythonRuntime', s)
        self.assertIn('Assert-StreetPortableDestinationCapacity', s)
    def test_sync_rejects_partial_learner_merge(self):
        self.assertIn('Assert-StreetPortableLearnerIdentity', text('lib/PortableSync.ps1'))
    def test_mutating_sync_has_explicit_preview(self):
        self.assertIn('[switch]$Preview', text('tools/SYNC-STREET-PORTABLE.ps1'))
    def test_portable_never_restarts_host_service(self):
        s=text('lib/OpenClawMemory.ps1')
        self.assertIn('Invoke-StreetPortableGatewayControl',s)
        self.assertIn('STREET_ADVISORY_PORTABLE_SESSION',s)
    def test_portable_uses_persistent_private_config(self):
        s=text('tools/START-STREET-PORTABLE.ps1')
        self.assertNotIn("$sessionConfig=Join-Path $runtimeDir",s)
        self.assertIn('$env:OPENCLAW_CONFIG_PATH=$baseOpenClawConfig',s)
        self.assertIn('Stop-StreetPortableOwnedProcess',s)
    def test_model_rollback_preserves_profile_bytes(self):
        self.assertIn('profileBeforeBase64',text('tools/QUALIFY-STREET-MODEL.ps1'))
        self.assertIn('FromBase64String',text('tools/ROLLBACK-STREET-MODEL.ps1'))
    def test_integrity_prunes_mutable_state_and_rejects_uninventoried_payload(self):
        s=text('lib/PortableRuntime.ps1')
        self.assertIn('Get-StreetPortableImmutableFiles',s)
        self.assertIn('Uninventoried immutable payload',s)
    def test_portable_sync_resolves_original_host_from_embedded_dashboard(self):
        s=text('tools/SYNC-STREET-PORTABLE.ps1')
        self.assertIn('$embeddedPortableRoot',s)
        self.assertIn('portable-integrity.sha256',s)
        self.assertIn('Immutable inventory checksum mismatch',s)
    def test_portable_recovery_cannot_kill_host_servers(self):
        s=text('lib/RuntimeTelemetry.ps1')
        for name in ('Clear-StreetOrphanedOllamaModelRunners','Repair-StreetOllamaDesktopSupervisorRace','Repair-StreetOllamaService','Reset-StreetOllamaService'):
            body=s.split('function '+name+' {',1)[1].split('\nfunction ',1)[0]
            self.assertIn('STREET_ADVISORY_PORTABLE_SESSION',body)
    def test_cleanup_preserves_failed_session_evidence(self):
        s=text('tools/START-STREET-PORTABLE.ps1')
        self.assertIn('$ollamaIdentity',s)
        self.assertIn('$cleanupErrors.Count -eq 0',s)
        self.assertIn('session evidence retained',s)
    def test_selected_external_checks_are_not_cached(self):
        s=text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn("$name -eq 'Native' -and -not $Force",s)
    def test_overnight_memory_use_bounded_without_losing_raw_logs(self):
        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('Read-OvernightLogTail',s)
        self.assertIn('rawStdoutPath=$stdoutPath',s)
    def test_model_mutations_own_inference_mutex(self):
        for path in ('tools/QUALIFY-STREET-MODEL.ps1','tools/ROLLBACK-STREET-MODEL.ps1'):
            s=text(path)
            self.assertIn('Get-StreetInferenceMutexName',s)
            self.assertIn('$maintenanceMutex.WaitOne(0)',s)
            self.assertIn('$maintenanceMutex.ReleaseMutex()',s)
    def test_model_rollback_has_durable_in_progress_guard(self):
        s=text('tools/ROLLBACK-STREET-MODEL.ps1')
        self.assertLess(s.index("$record.status='SWITCHING'"),s.index("($base+'/api/delete')"))
        self.assertIn('currentProfileHash',s)
    def test_export_probes_atomic_replacement_on_actual_destination(self):
        s=text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('Test-StreetPortableDestinationWriteSafety -Destination $dest',s)
        self.assertNotIn('unless -AllowHostOpenClawState',s)
    def test_overnight_runs_all_packaged_python_regressions(self):
        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('04G-PYTHON-REGRESSIONS',s)
        self.assertIn('tools/TEST-STREET-PYTHON.ps1',s)
        self.assertIn("'-B'",text('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1'))
    def test_partial_coverage_not_silently_certified(self):
        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('coverage', s.lower())
        self.assertIn('NOT_TESTED', s)

    def test_overnight_rechecks_external_safety_on_resume(self):
        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        start=s.index('$freshSafety = $StageName -in @(')
        end=s.index(')',start)
        fresh=s[start:end]
        for stage in ('00-V25.1-SOURCE-GATE','04C-INSTALLED-SCHEMA-POLICY','04N-V25.1-RELIABILITY-CHAOS','04O-V25.1-ACCELERATED-ENDURANCE','04P-V25.1-RUNTIME-HARDENING','05B-MANAGED-WEBONLY-END-TO-END','08-RUNTIME-READINESS','90-FINAL-SOURCE-GATE','91-FINAL-RUNTIME-READINESS'):
            self.assertIn(stage,fresh)
        self.assertIn('if(-not $freshSafety -and -not $SoakStage',s)
    def test_embedded_sync_requires_application_directory(self):
        self.assertIn("(Split-Path -Leaf $PackRoot) -eq 'Application'",text('tools/SYNC-STREET-PORTABLE.ps1'))

    def test_broad_test_expects_exact_packaged_launcher_surface(self):
        match=re.search(r"\$expectedRootBats=@\(([^\n]+)\)",text('RUN-STREET-SELF-TEST.ps1'))
        self.assertIsNotNone(match)
        declared=set(re.findall(r"'([^']+)'",match.group(1)))
        self.assertEqual(declared,{p.name for p in ROOT.glob('*.bat')})

if __name__ == '__main__':
    unittest.main(verbosity=2)
