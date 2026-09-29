from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


def function_block(src, name):
    m = re.search(rf'(?ims)^function\s+{re.escape(name)}\b[^{{]*\{{(?P<body>.*?)(?=^function\s+|\Z)', src)
    return None if not m else m.group('body')


class V251R4CleanupEscapeTests(unittest.TestCase):
    def test_package_identity_preserves_v251_r4_or_newer_lineage(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        revision = manifest['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 4)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_openclaw_utility_runner_is_contained_in_kill_on_close_job(self):
        host = text('lib/HostAdapter.ps1')
        helper = function_block(host, 'Start-StreetPowerShellFile')
        self.assertIsNotNone(helper)
        self.assertIn('Start-StreetHostProcess', helper)
        self.assertIn('-ContainToParent', helper)
        runtime = text('lib/RuntimeTelemetry.ps1')
        for line in runtime.splitlines():
            if 'Start-StreetPowerShellFile' in line:
                self.assertNotIn('-ContainToParent', line)

    def test_windows_cleanup_has_identity_checked_native_terminate_fallback(self):
        src = text('lib/HostAdapter.ps1')
        native = function_block(src, 'Invoke-StreetIdentityCheckedNativeTerminate')
        self.assertIsNotNone(native)
        for token in ('TerminateProcessById', 'MatchesExpected', 'PROCESS_IDENTITY_MISMATCH'):
            self.assertIn(token, native)
        tree = function_block(src, 'Stop-StreetOwnedProcessTree')
        self.assertIsNotNone(tree)
        self.assertIn('Invoke-StreetIdentityCheckedNativeTerminate', tree)
        self.assertIn('TerminateProcess', src)
        self.assertIn('OpenProcess', src)
        self.assertIn('CloseHandle', src)

    def test_job_object_can_be_recycled_in_process(self):
        src = text('lib/HostAdapter.ps1')
        body = function_block(src, 'Reset-StreetOwnedChildJobObject')
        self.assertIsNotNone(body)
        self.assertIn('CloseKillOnCloseJob', body)
        self.assertIn('StreetOwnedChildJobHandle', body)
        self.assertIn('Initialize-StreetOwnedChildJobObject', body)

    def test_job_recycle_safety_refuses_active_model_or_nonquarantined_utility(self):
        src = text('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Test-StreetOpenClawJobRecycleSafe')
        self.assertIsNotNone(body)
        self.assertIn('Get-StreetInferenceSlotOwner', body)
        self.assertIn('Test-StreetInferenceSlotOwnerAlive', body)
        self.assertIn('Get-StreetRuntimeActiveOperations', body)
        self.assertIn('cleanupPending', body)
        self.assertIn('active non-quarantined OpenClaw utility', body)

    def test_cleanup_recovery_policy_is_bounded_then_degraded(self):
        src = text('lib/ReliabilityGuard.ps1')
        body = function_block(src, 'Get-StreetOpenClawCleanupRecoveryPolicy')
        self.assertIsNotNone(body)
        for token in ('FAST', 'JOB_RECYCLE', 'DEGRADED', 'NextRetrySeconds', 'ShouldLog'):
            self.assertIn(token, body)
        profile = text('lib/ReleaseProfile.ps1')
        for token in ('OpenClawUtilityRecoveryFastAttempts', 'OpenClawUtilityJobRecycleAttempt', 'OpenClawUtilityRecoveryDegradedRetrySeconds'):
            self.assertIn(token, profile)

    def test_runtime_cleanup_recovery_escalates_and_reports_state(self):
        src = text('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Invoke-StreetOpenClawCleanupRecovery')
        self.assertIsNotNone(body)
        for token in ('Get-StreetOpenClawCleanupRecoveryPolicy', 'Clear-StreetOrphanedOpenClawUtilities', 'Test-StreetOpenClawJobRecycleSafe', 'Reset-StreetOwnedChildJobObject'):
            self.assertIn(token, body)
        for state in ('RECOVERED', 'RETRY', 'DEGRADED'):
            self.assertIn(state, body)

    def test_dashboard_cleanup_loop_uses_policy_and_accepts_z_q(self):
        src = text('Street-Advisory-Dashboard.ps1')
        body = function_block(src, 'Ensure-StreetDashboardContextSynchronized')
        self.assertIsNotNone(body)
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('Read-StreetConsoleControlHotkey', body)
        self.assertIn("@('DASHBOARD','QUIT','PAUSE')", body)
        self.assertIn('NextRetrySeconds', body)
        self.assertNotIn('Retrying identity-safe cleanup in 10 seconds', body)

    def test_solo_cleanup_loop_uses_policy_and_accepts_z_q(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        body = function_block(src, 'Sync-StreetSoloContextWithRecovery')
        self.assertIsNotNone(body)
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('Read-StreetConsoleControlHotkey', body)
        self.assertIn("@('DASHBOARD','QUIT','PAUSE')", body)
        self.assertIn('NextRetrySeconds', body)

    def test_unattended_startup_cleanup_uses_recovery_policy(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        body = function_block(src, 'Sync-StreetUnattendedContextWithRecovery')
        self.assertIsNotNone(body)
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('NextRetrySeconds', body)
        self.assertIn('DEGRADED', body)
        self.assertIn('Read-StreetConsoleControlHotkey', body)
        self.assertIn("@('DASHBOARD','QUIT','PAUSE')", body)


    def test_solo_runtime_transient_branches_use_cleanup_recovery_policy(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        chunks = [src[m.start():m.start()+1800] for m in re.finditer(r'Test-StreetTransientHostRuntimeMessage', src)]
        runtime_chunks = [c for c in chunks if 'consecutiveFailures' in c and '$failures++' in c]
        self.assertGreaterEqual(len(runtime_chunks), 2)
        for chunk in runtime_chunks[:2]:
            self.assertIn('Invoke-StreetOpenClawCleanupRecovery', chunk)
            self.assertIn('NextRetrySeconds', chunk)

    def test_unattended_runtime_transient_branch_uses_cleanup_recovery_policy(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        m = re.search(r"(?s)if\(\$failureClass\s*-eq\s*'TRANSIENT_HOST_RUNTIME'\)\{(?P<body>.*?)(?=\n\s*if\(\$failureClass)", src)
        self.assertIsNotNone(m)
        body = m.group('body')
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('NextRetrySeconds', body)
        self.assertIn('ShouldLog', body)

    def test_hardening_simulates_100_cleanup_pending_checks(self):
        src = text('tools/TEST-STREET-V25.1-HARDENING.ps1')
        self.assertIn('openclaw-cleanup-100-pending-checks-bounded', src)
        self.assertRegex(src, r'(?s)1\.\.100.*?Get-StreetOpenClawCleanupRecoveryPolicy')
        self.assertIn("'DEGRADED'", src)

    def test_default_focused_gate_runs_r4_regression(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v25_1_r4_cleanup_escape.py', focused)
        self.assertIn('test_v25_1_r3_openclaw_cleanup_recovery.py', focused)

    def test_r4_does_not_relax_learning_evidence_or_review_semantics(self):
        unattended = text('RUN-STREET-UNATTENDED.ps1')
        web = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('exact URL-once remains strict', web)
        self.assertIn('TERMINAL_SEMANTIC', unattended)
        self.assertIn('Judge', unattended)
        self.assertIn('Manager', unattended)


if __name__ == '__main__':
    unittest.main()
