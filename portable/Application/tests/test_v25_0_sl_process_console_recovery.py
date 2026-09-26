from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

def function_block(src, name):
    m = re.search(rf'(?ims)^function\s+{re.escape(name)}\b[^{{]*\{{(?P<body>.*?)(?=^function\s+|\Z)', src)
    return None if not m else m.group('body')

class SlProcessConsoleRecoveryTests(unittest.TestCase):
    def test_host_adapter_has_identity_safe_windows_fallback_after_taskkill_failure(self):
        src = read('lib/HostAdapter.ps1')
        body = function_block(src, 'Stop-StreetOwnedProcessTree')
        self.assertIsNotNone(body)
        self.assertIn('taskkill', body.lower())
        self.assertIn('Stop-Process', body)
        self.assertIn('Windows fallback', body)
        self.assertIn('MatchesExpected', body)
        self.assertRegex(body, r'(?s)taskkillExit.*?Stop-Process.*?PROCESS_TREE_TERMINATION_FAILED')

    def test_utility_capture_tracks_owned_process_start_identity_and_quarantines_cleanup_failure(self):
        src = read('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Invoke-StreetOpenClawUtilityCaptureMonitored')
        self.assertIsNotNone(body)
        self.assertIn('$knownOwned[[int]$proc.Id]=$runnerStart', body)
        self.assertIn('CreationDateUtc', body)
        self.assertIn('Set-StreetUtilityCleanupQuarantine', body)
        self.assertIn('CleanupPending', body)
        self.assertIn('cleanup failure was quarantined', body)
        self.assertRegex(body, r'Stop-StreetOwnedProcessTree\s+-ProcessId\s+\(\[int\]\$ownedPid\)\s+-ProcessStartUtc')

    def test_orphan_cleanup_retries_quarantined_owned_processes_even_while_owner_is_alive(self):
        src = read('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Clear-StreetOrphanedOpenClawUtilities')
        self.assertIsNotNone(body)
        self.assertIn('cleanupPending', body)
        self.assertIn('quarantinedOwnedProcesses', body)
        self.assertIn('ProcessStartUtc', body)
        # Quarantine recovery must be considered before the normal owner-alive skip.
        self.assertLess(body.find('cleanupPending'), body.find('if($ownerAlive){continue}'))

    def test_web_result_rows_write_durable_log_before_best_effort_console(self):
        src = read('RUN-STREET-WEB-RESEARCH.ps1')
        body = function_block(src, 'Add-ResultRow')
        self.assertIsNotNone(body)
        self.assertIn('Write-StreetOperatorLog', body)
        self.assertIn('Write-StreetConsoleBestEffort', body)
        self.assertNotIn('Write-Host', body)
        self.assertLess(body.find('Write-StreetOperatorLog'), body.find('Write-StreetConsoleBestEffort'))
        stage = function_block(src, 'Show-LiveStage')
        self.assertIsNotNone(stage)
        self.assertIn('Write-StreetConsoleBestEffort', stage)
        self.assertNotIn('Write-Host', stage)

    def test_solo_loop_log_is_durable_first_and_console_failure_tolerant(self):
        src = read('RUN-STREET-SOLO-LOOP.ps1')
        body = function_block(src, 'Log')
        self.assertIsNotNone(body)
        self.assertIn('Write-StreetOperatorLog', body)
        self.assertIn('Write-StreetConsoleBestEffort', body)
        self.assertNotIn('Write-Host', body)
        self.assertLess(body.find('Write-StreetOperatorLog'), body.find('Write-StreetConsoleBestEffort'))

    def test_unattended_controller_log_is_durable_first_and_console_failure_tolerant(self):
        src = read('RUN-STREET-UNATTENDED.ps1')
        body = function_block(src, 'Write-RunLine')
        self.assertIsNotNone(body)
        self.assertIn('Add-StreetUtf8NoBomLine', body)
        self.assertIn('Write-StreetOperatorLog', body)
        self.assertIn('Write-StreetConsoleBestEffort', body)
        self.assertNotIn('Write-Host', body)
        self.assertLess(body.find('Add-StreetUtf8NoBomLine'), body.find('Write-StreetConsoleBestEffort'))

    def test_child_powershell_forwarding_does_not_use_out_host(self):
        src = read('lib/HostAdapter.ps1')
        body = function_block(src, 'Invoke-StreetPowerShellFile')
        self.assertIsNotNone(body)
        self.assertNotIn('| Out-Host', body)
        self.assertIn('Write-StreetConsoleBestEffort', body)
        self.assertIn('2>&1', body)


    def test_quarantined_utility_blocks_new_tree_until_identity_safe_cleanup_finishes(self):
        src = read('lib/RuntimeTelemetry.ps1')
        body = function_block(src, 'Invoke-StreetOpenClawUtilityCaptureMonitored')
        self.assertIsNotNone(body)
        self.assertIn('OPENCLAW_UTILITY_CLEANUP_PENDING', body)
        self.assertIn('cleanupPending', body)
        self.assertLess(body.find('OPENCLAW_UTILITY_CLEANUP_PENDING'), body.find("$runId=[Guid]::NewGuid()"))

    def test_option2_runtime_status_renderers_swallow_console_failures(self):
        src = read('lib/RuntimeTelemetry.ps1')
        live = function_block(src, 'Show-StreetRuntimeLiveScreen')
        line = function_block(src, 'Write-StreetRuntimeConsoleLine')
        self.assertIsNotNone(live)
        self.assertIsNotNone(line)
        for body in (live, line):
            self.assertIn('Write-Host', body)
            self.assertIn('catch{return}', body)
            self.assertLess(body.find('try{'), body.find('Write-Host'))

    def test_focused_runner_has_sl_process_console_repair_stage(self):
        bat = read('TEST-STREET-FOCUSED.bat')
        live_bat = read('TEST-STREET-LIVE-FOCUSED.bat')
        ps = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('-Stage FinalCandidateFast', bat)
        self.assertIn('-Stage V251OvernightRepair', live_bat)
        self.assertIn("'SlProcessConsoleRepair'", ps)
        self.assertIn('test_v25_0_live_status_console_repair.py', ps)
        self.assertIn('test_v25_0_sl_process_console_recovery.py', ps)

if __name__ == '__main__':
    unittest.main()
