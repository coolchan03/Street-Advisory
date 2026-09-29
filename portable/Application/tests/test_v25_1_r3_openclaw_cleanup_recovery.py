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


class V251R3OpenClawCleanupRecoveryTests(unittest.TestCase):
    def test_package_identity_preserves_v251_r3_or_newer_lineage(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        revision = manifest['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 3)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_windows_tree_cleanup_has_identity_checked_cim_terminate_fallback(self):
        src = text('lib/HostAdapter.ps1')
        body = function_block(src, 'Stop-StreetOwnedProcessTree')
        self.assertIsNotNone(body)
        self.assertIn('Invoke-StreetIdentityCheckedCimTerminate', body)
        helper = function_block(src, 'Invoke-StreetIdentityCheckedCimTerminate')
        self.assertIsNotNone(helper)
        self.assertIn('Win32_Process', helper)
        self.assertIn('Invoke-CimMethod', helper)
        self.assertIn('Terminate', helper)
        self.assertIn('MatchesExpected', helper)
        self.assertIn('PROCESS_IDENTITY_MISMATCH', helper)

    def test_quarantine_record_contains_process_identity_and_cleanup_diagnostics(self):
        src = text('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Set-StreetUtilityCleanupQuarantine')
        self.assertIsNotNone(body)
        for token in ('ProcessName', 'ParentProcessId', 'ExecutablePath', 'cleanupAttemptCount', 'lastCleanupAttemptUtc'):
            self.assertIn(token, body)
        self.assertIn('cleanupFailure', body)

    def test_cleanup_pending_is_retried_and_stale_quarantine_is_removed(self):
        src = text('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Clear-StreetOrphanedOpenClawUtilities')
        self.assertIsNotNone(body)
        self.assertIn('cleanupPending', body)
        self.assertIn('Stop-StreetOwnedProcessTree', body)
        self.assertRegex(body, r'(?s)stillPending\.Count\s*-eq\s*0.*?Remove-Item')
        self.assertIn('lastCleanupAttemptUtc', body)

    def test_transient_host_runtime_classifier_covers_dll_init_and_cleanup_pending(self):
        src = text('lib/ReliabilityGuard.ps1')
        body = function_block(src, 'Test-StreetTransientHostRuntimeMessage')
        self.assertIsNotNone(body)
        for token in ('OPENCLAW_UTILITY_CLEANUP_PENDING', '-1073741502', 'C0000142', 'STATUS_DLL_INIT_FAILED'):
            self.assertIn(token, body)

    def test_solo_pdf_and_web_do_not_count_transient_host_runtime_failures(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        branches = [m.start() for m in re.finditer(r'Test-StreetTransientHostRuntimeMessage', src)]
        self.assertGreaterEqual(len(branches), 3)  # startup sync plus PDF and Web loops
        for start in branches[-2:]:
            chunk = src[start:start + 1700]
            self.assertIn('without incrementing consecutiveFailures', chunk)
            self.assertLess(chunk.index('continue'), chunk.index('$failures++'))

    def test_solo_startup_context_sync_retries_cleanup_pending_instead_of_exiting(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        self.assertIn('Sync-StreetSoloContextWithRecovery', src)
        body = function_block(src, 'Sync-StreetSoloContextWithRecovery')
        self.assertIsNotNone(body)
        self.assertIn('Sync-StreetAdvisoryAgentContextProfile', body)
        self.assertIn('Test-StreetTransientHostRuntimeMessage', body)
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('Get-StreetOpenClawCleanupRecoveryPolicy', body)
        self.assertIn('Start-Sleep', body)

    def test_unattended_startup_context_sync_retries_transient_host_runtime(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        body = function_block(src, 'Sync-StreetUnattendedContextWithRecovery')
        self.assertIsNotNone(body)
        self.assertIn('Sync-StreetAdvisoryAgentContextProfile', body)
        self.assertIn('Test-StreetTransientHostRuntimeMessage', body)
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('Get-StreetOpenClawCleanupRecoveryPolicy', body)
        self.assertIn('did not increment the learning failure streak', body)
        self.assertIn('$sync=Sync-StreetUnattendedContextWithRecovery', src)

    def test_unattended_controller_classifies_host_runtime_transients_without_failure_streak(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        classifier = function_block(src, 'Get-StreetLearningFailureClassification')
        self.assertIsNotNone(classifier)
        self.assertIn('Test-StreetTransientHostRuntimeMessage', classifier)
        self.assertIn('TRANSIENT_HOST_RUNTIME', classifier)
        self.assertRegex(src, r"(?s)if\(\$failureClass\s*-eq\s*'TRANSIENT_HOST_RUNTIME'\).*?did not increment the learning failure streak.*?continue")

    def test_dashboard_deferred_context_sync_retries_transient_cleanup_without_returning_failure(self):
        src = text('Street-Advisory-Dashboard.ps1')
        body = function_block(src, 'Ensure-StreetDashboardContextSynchronized')
        self.assertIsNotNone(body)
        self.assertIn('Test-StreetTransientHostRuntimeMessage', body)
        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)
        self.assertIn('Get-StreetOpenClawCleanupRecoveryPolicy', body)
        self.assertIn('Start-Sleep', body)
        self.assertIn('OpenClaw cleanup/runtime recovery', body)

    def test_dashboard_retries_transient_exceptions_during_agent_discovery(self):
        src = text('Street-Advisory-Dashboard.ps1')
        body = function_block(src, 'Ensure-StreetDashboardContextSynchronized')
        self.assertIsNotNone(body)
        self.assertRegex(body, r'(?s)catch\s*\{.*?Exception\.Message.*?Test-StreetTransientHostRuntimeMessage.*?transientReason')

    def test_v251_hardening_has_r3_cleanup_recovery_cases(self):
        src = text('tools/TEST-STREET-V25.1-HARDENING.ps1')
        for case in (
            'openclaw-utility-cim-fallback-contract',
            'openclaw-utility-quarantine-self-clears',
            'openclaw-dll-init-transient-classification',
            'solo-openclaw-cleanup-pending-does-not-poison-failure-streak',
        ):
            self.assertIn(case, src)

    def test_default_focused_gate_runs_r3_regression(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        bat = text('TEST-STREET-FOCUSED.bat')
        self.assertIn('test_v25_1_r3_openclaw_cleanup_recovery.py', focused)
        self.assertIn('-Stage FinalCandidateFast', bat)
        fast=focused[focused.index("'FinalCandidateFast' {"):focused.index("'V251OvernightRepair' {")]
        self.assertIn('test_v25_1_r3_openclaw_cleanup_recovery.py', fast)


if __name__ == '__main__':
    unittest.main()
