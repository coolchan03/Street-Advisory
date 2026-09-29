import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

def function_block(src, name):
    m = re.search(rf'(?ims)^function\s+{re.escape(name)}\s*\{{(?P<body>.*?)(?=^function\s+|\Z)', src)
    if not m:
        return None
    return m.group('body')

class V247ReliabilityHardeningTests(unittest.TestCase):
    def test_release_identity_is_247(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", text('lib/ReleaseProfile.ps1'))

    def test_learningloop_startup_parse_defect_is_fixed_and_commit_reconcile_is_not_silent(self):
        src = text('lib/LearningLoop.ps1')
        self.assertNotIn('Register-StreetCommittedWorkId -CommitId ([string]$commitId)}', src)
        self.assertRegex(src, r'Register-StreetCommittedWorkId\s+-CommitId\s+\(\[string\]\$commitId\)\)')
        repair = function_block(src, 'Repair-StreetDerivedLearningState')
        self.assertIsNotNone(repair)
        self.assertNotRegex(repair, r'(?is)Register-StreetCommittedWorkId.*?catch\s*\{\s*\}')

    def test_preimport_source_gate_exists(self):
        src = text('lib/SourceValidation.ps1')
        self.assertIn('System.Management.Automation.Language.Parser]::ParseFile', src)
        self.assertIn('function Test-StreetPowerShellSourceTree', src)
        self.assertIn('function Assert-StreetPowerShellSourceTree', src)
        gate = text('tools/TEST-STREET-SOURCE-GATE.ps1')
        self.assertIn('Assert-StreetPowerShellSourceTree', gate)
        self.assertIn('SOURCE-PARSE', gate)

    def test_entrypoints_run_source_gate_before_loading_application_libraries(self):
        for rel in ('Street-Advisory-Dashboard.ps1','RUN-STREET-SELF-TEST.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1','CHECK-STREET-RUNTIME.ps1'):
            src = text(rel)
            gate = src.find('SourceValidation.ps1')
            first_lib = src.find('lib\\ReleaseProfile.ps1')
            if first_lib < 0:
                first_lib = src.find("'ReleaseProfile.ps1'")
            self.assertGreaterEqual(gate, 0, rel)
            self.assertGreater(first_lib, gate, rel)

    def test_runtime_checker_validates_required_dependency_files_before_dot_sourcing(self):
        src = text('CHECK-STREET-RUNTIME.ps1')
        self.assertIn('Test-Path -LiteralPath $modulePath -PathType Leaf', src)
        self.assertIn('RUNTIME_DEPENDENCY_MISSING', src)

    def test_bounded_shared_tail_reader_uses_seek_and_disposes_resources(self):
        src = text('lib/AtomicFiles.ps1')
        block = function_block(src, 'Read-StreetUtf8SharedTail')
        self.assertIsNotNone(block)
        self.assertIn('MaximumBytes', block)
        self.assertIn('Seek(', block)
        self.assertIn('FileShare]::ReadWrite', block)
        self.assertIn('FileShare]::Delete', block)
        self.assertIn('$reader.Dispose()', block)
        self.assertIn('$stream.Dispose()', block)

    def test_diagnostics_use_bounded_tail_and_automatic_history_retention(self):
        src = text('COLLECT-STREET-DIAGNOSTICS.ps1')
        self.assertIn('Read-StreetUtf8SharedTail', src)
        self.assertNotRegex(src, r'primaryText\s*=\s*Read-StreetUtf8SharedText')
        self.assertIn('Invoke-StreetDiagnosticRetention', src)
        self.assertIn('LATEST.json', src)

    def test_unattended_log_is_rolled_and_long_waits_refresh_heartbeat(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('Invoke-StreetTextLogRollover', src)
        self.assertIn('function Wait-StreetControllerResponsive', src)
        wait = function_block(src, 'Wait-StreetControllerResponsive')
        self.assertIsNotNone(wait)
        self.assertIn('Write-StreetControllerHeartbeat', wait)
        self.assertIn('StopFile', wait)

    def test_process_provider_has_detached_lifecycle_and_linux_tree_support(self):
        src = text('lib/HostAdapter.ps1')
        for fn in ('Start-StreetDetachedProcess','Get-StreetProcessIdentity','Get-StreetProcessDescendants','Stop-StreetOwnedProcessTree'):
            self.assertIn('function '+fn, src)
        self.assertRegex(src, r'(?i)\bps\b.*ppid|/proc')
        detached = function_block(src, 'Start-StreetDetachedProcess')
        self.assertIsNotNone(detached)
        self.assertIn('$process.Dispose()', detached)
        stopper = function_block(src, 'Stop-StreetOwnedProcessTree')
        self.assertIsNotNone(stopper)
        self.assertIn('Get-StreetProcessDescendants', stopper)
        self.assertIn('ProcessStartUtc', stopper)

    def test_fire_and_forget_runtime_paths_use_detached_process_api(self):
        combined = '\n'.join(text(p) for p in ('Street-Advisory-Dashboard.ps1','lib/RuntimeTelemetry.ps1','lib/HostAdapter.ps1'))
        self.assertIn('Start-StreetDetachedProcess', combined)

    def test_hot_web_reports_are_bounded_and_accepted_metadata_is_externalized(self):
        release = text('lib/ReleaseProfile.ps1')
        self.assertIn('HotWebReportLimit', release)
        accepted = text('lib/AcceptedWorkStore.ps1')
        for fn in ('Write-StreetAcceptedWorkRecord','Get-StreetAcceptedWorkRecord','Limit-StreetHotWebReports'):
            self.assertIn('function '+fn, accepted)
        pending = text('lib/PendingWeb.ps1')
        self.assertIn('Write-StreetAcceptedWorkRecord', pending)
        self.assertIn('Limit-StreetHotWebReports', pending)

    def test_retirement_ledger_normal_append_uses_head_and_marker_index(self):
        src = text('lib/WebSourceHistory.ps1')
        for fn in ('Get-StreetWebRetirementLedgerHeadPath','Get-StreetWebRetirementIndexRoot','Initialize-StreetWebRetirementIndex','Read-StreetWebRetirementLedgerHead','Write-StreetWebRetirementLedgerHead','Test-StreetWebRetirementIndexed'):
            self.assertIn('function '+fn, src)
        append = function_block(src, 'Append-StreetWebRetirementLedgerRecord')
        self.assertIsNotNone(append)
        self.assertIn('Read-StreetWebRetirementLedgerHead', append)
        self.assertIn('Test-StreetWebRetirementIndexed', append)
        self.assertNotIn('Read-StreetWebRetirementLedger -HistoryPath', append)

    def test_adaptive_memory_threshold_contract_exists(self):
        src = text('lib/ReliabilityGuard.ps1')
        self.assertIn('function Get-StreetAdaptiveMemoryThresholds', src)
        memory = function_block(src, 'Get-StreetMemoryHealth')
        self.assertIsNotNone(memory)
        self.assertIn('Get-StreetAdaptiveMemoryThresholds', memory)
        self.assertIn('ReliabilityMemoryLowPercent', text('lib/ReleaseProfile.ps1'))
        self.assertIn('ReliabilityMemoryCriticalPercent', text('lib/ReleaseProfile.ps1'))

    def test_structured_telemetry_and_storage_domains_exist(self):
        storage = text('lib/StorageDomains.ps1')
        self.assertIn('function Get-StreetStorageDomains', storage)
        telemetry = text('lib/RuntimeTelemetry.ps1')
        self.assertIn('function Get-StreetTelemetrySnapshot', telemetry)
        self.assertIn('function Write-StreetTelemetrySnapshot', telemetry)
        for token in ('controller','runtime','ollama','resources','storage','learning','reliability','platform'):
            self.assertIn(token, telemetry.lower())
        collector = text('COLLECT-STREET-DIAGNOSTICS.ps1')
        self.assertIn('Write-StreetTelemetrySnapshot', collector)
        self.assertIn('metrics.prom', telemetry)

    def test_error_policy_and_critical_empty_catch_gate_exist(self):
        policy = text('lib/ErrorPolicy.ps1')
        self.assertIn('function Invoke-StreetBestEffort', policy)
        gate = text('lib/SourceValidation.ps1')
        self.assertIn('CRITICAL_EMPTY_CATCH', gate)
        self.assertIn('MaximumLineLengthWarning', gate)

    def test_reliability_chaos_injects_v247_storage_and_process_failures(self):
        src = text('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')
        for case in (
            'retirement-head-index-rebuild','retirement-partial-tail-recovery',
            'accepted-work-identity-conflict','adaptive-edge-memory',
            'process-pid-reuse-refusal','bounded-tail-read'
        ):
            self.assertIn("Invoke-ChaosCase '"+case+"'", src)
        self.assertIn("'HostAdapter'", src)
        self.assertIn("'AcceptedWorkStore'", src)

    def test_focused_operator_runs_v247_regression_contract(self):
        src = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v24_7_reliability_hardening.py', src)
        self.assertIn('test_v24_8_dlr_reliability.py', src)
        self.assertIn('test_v24_8_web_retirement_consistency.py', src)
        self.assertIn('Assert-StreetExactCertificationResultSet', src)
        self.assertIn('test_v24_9_reliability_kernel.py', src)

    def test_accelerated_endurance_tool_and_stage_exist(self):
        ps = text('tools/TEST-STREET-ENDURANCE.ps1')
        self.assertIn('street_endurance_probe.py', ps)
        py = text('tools/street_endurance_probe.py')
        for token in ('hot_state_bytes','ledger_append_ms','file_count','slope','plateau'):
            self.assertIn(token, py)
        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('04O-V25.1-ACCELERATED-ENDURANCE', overnight)

    def test_overnight_requires_all_v247_reliability_capabilities(self):
        src = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        required_stages = (
            '00-V25.1-SOURCE-GATE','04N-V25.1-RELIABILITY-CHAOS','04O-V25.1-ACCELERATED-ENDURANCE',
            '04P-V25.1-RUNTIME-HARDENING','90-FINAL-SOURCE-GATE'
        )
        for stage in required_stages:
            self.assertIn(stage, src)
        for coverage in ('source-parse-gate','bounded-runtime-artifacts','platform-process-supervision','hot-state-bounds','retirement-index','structured-telemetry','accelerated-endurance'):
            self.assertIn("id='"+coverage+"'", src)

    def test_learning_state_schema_is_bumped_for_bounded_history_and_downgrade_safety(self):
        src = text('lib/LearningLoop.ps1')
        state = function_block(src, 'Read-StreetLearningState')
        self.assertIsNotNone(state)
        self.assertIn('schemaVersion = 3', state)
        self.assertIn('-gt 3', state)
        self.assertIn('supports (3)', state)
        self.assertIn('$state.schemaVersion=3', state)

    def test_upgrade_repair_externalizes_all_accepted_history_before_hot_state_trim(self):
        src = text('lib/LearningLoop.ps1')
        repair = function_block(src, 'Repair-StreetDerivedLearningState')
        self.assertIsNotNone(repair)
        externalize = repair.find('Write-StreetAcceptedWorkRecord')
        limit = repair.find('Limit-StreetHotWebReports')
        self.assertGreaterEqual(externalize, 0)
        self.assertGreater(limit, externalize)

    def test_portable_backup_root_is_durable_learning_not_mixed_home(self):
        src = text('lib/StorageDomains.ps1')
        block = function_block(src, 'Get-StreetStorageDomains')
        self.assertIsNotNone(block)
        self.assertRegex(block, r'DurableRoot\s*=\s*\$learning')
        backup = function_block(src, 'Get-StreetPortableBackupRoots')
        self.assertIsNotNone(backup)
        self.assertIn('$domains.DurableRoot', backup)
        self.assertNotIn('$domains.Home', backup)

    def test_process_tree_stop_verifies_windows_termination_and_skips_unidentified_descendants(self):
        src = text('lib/HostAdapter.ps1')
        stopper = function_block(src, 'Stop-StreetOwnedProcessTree')
        self.assertIsNotNone(stopper)
        self.assertIn('PROCESS_TREE_TERMINATION_FAILED', stopper)
        self.assertIn('cannot safely identify descendant PID', stopper)
        self.assertIn('$windowsIdentity=Get-StreetProcessIdentity', stopper)
        self.assertLess(stopper.find('$windowsIdentity=Get-StreetProcessIdentity'), stopper.find('& $taskkill.Source'))

    def test_package_manifest_integrity_verification_is_cross_platform(self):
        path_compat = text('lib/PathCompat.ps1')
        self.assertIn('function Join-StreetRelativePath', path_compat)
        selftest = text('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('Join-StreetRelativePath -Root $PackRoot -RelativePath ([string]$row.path)', selftest)
        self.assertNotIn("$row.path.Replace('/','\\')", selftest)

    def test_native_ci_runs_source_gate_before_other_powershell_tests(self):
        workflow = text('.github/workflows/native-release-gate.yml')
        source_gate = workflow.find('TEST-STREET-SOURCE-GATE.ps1')
        audit = workflow.find('TEST-STREET-AUDIT.ps1')
        self.assertGreaterEqual(source_gate, 0)
        self.assertGreater(audit, source_gate)
        self.assertIn('shell: [powershell, pwsh]', workflow)

    def test_cumulative_v21_retest_targets_current_release(self):
        src = text('RUN-STREET-v21.0-CHANGES-RETEST.ps1')
        self.assertIn("v25.1 release profile (cumulative v21 retest)", src)
        self.assertIn("$releaseProfile.Version -eq '25.1'", src)
        self.assertNotIn("v24.6 release profile (cumulative v21 retest)", src)

    def test_readme_current_gate_inventory_matches_current_v250(self):
        readme = text('README.md')
        self.assertIn('35 Python regression suites', readme)
        self.assertIn('41-case isolated reliability-chaos certification', readme)
        for stage in ('04N-V25.1-RELIABILITY-CHAOS', '04O-V25.1-ACCELERATED-ENDURANCE', '04P-V25.1-RUNTIME-HARDENING', '90-FINAL-SOURCE-GATE'):
            self.assertIn(stage, readme)

    def test_release_docs_describe_target_machine_boundary(self):
        self.assertTrue((ROOT/'docs'/'AUDIT-v24.7.md').exists())
        self.assertTrue((ROOT/'docs'/'FEATURE-COVERAGE-v24.7.md').exists())
        audit = text('docs/AUDIT-v24.7.md')
        self.assertIn('target Windows', audit)
        self.assertIn('Raspberry Pi', audit)
        self.assertIn('not certified in this build environment', audit.lower())

if __name__ == '__main__':
    unittest.main()
