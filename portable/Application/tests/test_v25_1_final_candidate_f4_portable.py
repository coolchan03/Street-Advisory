import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class FinalCandidateF4PortableTests(unittest.TestCase):
    def test_01_portable_lineage_is_retained_in_f6(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest.get('revision'), 'FINAL-CANDIDATE-F6-PORTABLE')

    def test_02_portable_dashboard_has_clear_u1_u4_flow_and_real_knowledge_sync(self):
        s = text('Street-Portable-Dashboard.ps1')
        for token in [
            '[U1] Create / refresh fully portable Street Advisory',
            '[U2] Sync governed knowledge',
            '[U3] Verify portable copy',
            '[U4] Portability certification test',
            'tools/TEST-STREET-PORTABLE.ps1',
            '-AutoBundleHostRuntimes',
            '-IncludeVerifiedOpenClawBackup',
        ]:
            self.assertIn(token, s)
        self.assertNotIn('full portable knowledge-only merge will be finalized', s)

    def test_03_exporter_supports_auto_bundle_and_schema5(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('[switch]$AutoBundleHostRuntimes', s)
        self.assertIn('[switch]$IncludeVerifiedOpenClawBackup', s)
        self.assertRegex(s, r'schemaVersion\s*=\s*5')
        self.assertIn('portableMode', s)
        self.assertIn('fully-self-contained-windows', s)

    def test_04_openclaw_export_is_quiesced_and_verified(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        for token in [
            "@('gateway','status','--require-rpc','--json')",
            "@('gateway','stop','--force','--json')",
            "@('backup','create','--output'",
            "'--verify','--json'",
            "@('gateway','start','--json')",
            'OpenClawBackup',
            'verifiedOpenClawBackup',
        ]:
            self.assertIn(token, s)
        # State copy must occur after the stop/backup path is established.
        self.assertLess(s.find("@('gateway','stop','--force','--json')"), s.find('Copy-PortableFilteredTree -Source $openclawSource'))

    def test_05_runtime_library_can_discover_installed_windows_components(self):
        s = text('lib/PortableRuntime.ps1')
        for fn in [
            'Get-StreetPortableInstalledOllamaRuntimeRoot',
            'Get-StreetPortableInstalledPythonRuntimeRoot',
            'Get-StreetPortableInstalledNodeRuntimeRoot',
            'New-StreetPortableOpenClawRuntimeStage',
            'Invoke-StreetPortableCommandCapture',
        ]:
            self.assertIn('function ' + fn, s)
        self.assertIn("node_modules", s)
        self.assertIn("openclaw.cmd", s)

    def test_06_auto_bundle_verifies_copied_python_node_openclaw_ollama(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        for marker in [
            'Portable Python runtime verification failed',
            'Portable Node runtime verification failed',
            'Portable Ollama runtime verification failed',
            'Portable OpenClaw runtime verification failed',
        ]:
            self.assertIn(marker, s)

    def test_07_verifier_requires_fully_portable_schema5_assets(self):
        s = text('tools/VERIFY-STREET-PORTABLE.ps1')
        self.assertIn('@(3,4,5)', s.replace(' ',''))
        for token in [
            'includedPortableOllamaRuntime',
            'includedPortableOpenClawRuntime',
            'includedPortablePythonRuntime',
            'includedPortableNodeRuntime',
            'includedOllamaModels',
            'includedOpenClawState',
            'verifiedOpenClawBackup',
        ]:
            self.assertIn(token, s)

    def test_08_start_accepts_schema5_without_host_runtime_fallback_for_full_mode(self):
        s = text('tools/START-STREET-PORTABLE.ps1')
        self.assertIn('@(3,4,5)', s.replace(' ',''))
        self.assertIn('fully-self-contained-windows', s)
        self.assertIn('Fully portable manifest requires bundled', s)

    def test_09_u2_sync_is_knowledge_only_not_raw_openclaw(self):
        dash = text('Street-Portable-Dashboard.ps1')
        sync = text('tools/SYNC-STREET-PORTABLE.ps1')
        self.assertIn('-KnowledgeOnly', dash)
        self.assertIn('[switch]$KnowledgeOnly', sync)
        portable_sync = text('lib/PortableSync.ps1')
        self.assertIn('Merge-StreetPortableKnowledgeBothWays', sync)
        self.assertIn('function Invoke-StreetPortableKnowledgeOnlySync', portable_sync)
        self.assertIn('Merge-StreetPortableKnowledgeBothWays -HostStreetRoot', portable_sync)
        # Dashboard ordinary U2 delegates to the knowledge-only helper; the helper must
        # invoke the sync tool with -KnowledgeOnly for both preview and apply.
        self.assertIn("'U2'{Invoke-KnowledgeSyncFlow $settings}", dash)
        flow = re.search(r'function Invoke-KnowledgeSyncFlow\(\$Settings\)\{(.+?)\n\}', dash, re.S)
        self.assertIsNotNone(flow)
        self.assertGreaterEqual(flow.group(1).count('-KnowledgeOnly'), 2)

    def test_10_portability_certification_exists_and_is_nonlearning(self):
        s = text('tools/TEST-STREET-PORTABLE.ps1')
        for token in [
            'PORTABLE_CERTIFICATION',
            'VERIFY-STREET-PORTABLE.ps1',
            "'--version'",
            'import fitz',
            'requiredOllamaTag',
            'portable-certification',
        ]:
            self.assertIn(token, s)
        for forbidden in ['RUN-STREET-UNATTENDED.ps1','RUN-STREET-WEB-RESEARCH.ps1','Invoke-StreetEvolutionRequest']:
            self.assertNotIn(forbidden, s)

    def test_11_portability_certification_reports_runtime_sources_and_failures(self):
        s = text('tools/TEST-STREET-PORTABLE.ps1')
        for token in ['Ollama runtime','OpenClaw runtime','Node runtime','Python runtime','Model store','OpenClaw backup','failCount','passCount']:
            self.assertIn(token, s)

    def test_12_pi_path_remains_knowledge_only_and_target_is_configured(self):
        dash = text('Street-Portable-Dashboard.ps1')
        self.assertIn('100.96.212.65', dash)
        self.assertIn('SYNC-STREET-KNOWLEDGE.ps1', dash)
        self.assertNotIn('Pi full runtime copy', dash)

    def test_13_focused_gate_remains_nonlive_and_separate_from_portability(self):
        s = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('FinalCandidateFast', s)
        self.assertNotIn('TEST-STREET-PORTABLE.ps1', s)

    def test_14_readme_documents_u1_u3_u4_then_run_and_knowledge_sync(self):
        s = text('README.md')
        for token in ['U1', 'U3', 'U4', 'fully portable', 'OpenClaw backup', 'OLLAMA_MODELS', 'knowledge-only']:
            self.assertIn(token, s)

    def test_15_learning_core_authority_contract_remains_present(self):
        loop = text('lib/LearningLoop.ps1')
        evidence = text('lib/EvidenceLedger.ps1')
        self.assertIn('SEMANTIC_REJECTED', loop)
        self.assertIn('SOURCE_LIMITED_NO_FRESH_EVIDENCE', loop)
        self.assertIn('UNSUPPORTED', evidence)

    def test_16_portable_command_timeout_terminates_owned_process_tree(self):
        s = text('lib/PortableRuntime.ps1')
        block = s[s.index('function Invoke-StreetPortableCommandCapture'):s.index('function Get-StreetPortableInstalledOllamaRuntimeRoot')]
        self.assertIn('Register-StreetOwnedChildWithJobObject', block)
        self.assertIn('Stop-StreetOwnedProcessTree', block)
        self.assertIn('ProcessStartUtc', block)

    def test_17_active_model_capacity_preview_matches_copy_selection(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        # One release-derived selected-model set must feed both the preview and copy.
        self.assertNotIn('$modelProfile=Get-StreetAdvisoryModelProfile', s)
        self.assertEqual(s.count('$selectedModels=@(@('), 1)
        self.assertGreaterEqual(s.count("foreach($modelName in $selectedModels)"), 2)
        self.assertIn('OllamaRuntimeTag', s)
        self.assertIn('DeepSeekSourceModel', s)

    def test_18_export_lock_precedes_auto_bundle_temp_staging(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        lock = s.index("Enter-StreetWorkflowLock -Mode 'portable-export'")
        discovery = s.index('$PortableOllamaRuntime=Get-StreetPortableInstalledOllamaRuntimeRoot')
        temp = s.index("StreetPortableF4-")
        self.assertLess(lock, discovery)
        self.assertLess(lock, temp)
        # Runtime discovery/temp staging must be inside the try/finally protected region.
        self.assertLess(s.index('try{', lock), discovery)
        self.assertLess(s.index('try{', lock), temp)

    def test_19_exported_usb_includes_destination_runnable_u4_test(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn("'TEST-STREET-PORTABLE.ps1'", s)
        self.assertIn("'TEST-STREET-PORTABLE.bat'", s)
        self.assertIn('-PortableRoot', s)
        self.assertIn('%~dp0', s)

    def test_20_full_portable_manifest_declares_no_host_runtime_fallback(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn("runtimeSelectionPolicy=$(if($AutoBundleHostRuntimes){'portable-only'}else{'portable-first-then-host'})", s)

    def test_21_knowledge_only_sync_uses_quick_integrity_not_full_model_hash(self):
        s = text('tools/SYNC-STREET-PORTABLE.ps1')
        branch = s[s.index('if($KnowledgeOnly){'):s.index("if($runningFromPortableRoot", s.index('if($KnowledgeOnly){'))]
        self.assertIn('Test-StreetPortableKnowledgeSyncPreflight', branch)
        self.assertNotIn('Test-StreetPortableIntegrityInventory', branch)
        runtime = text('lib/PortableRuntime.ps1')
        self.assertIn('function Test-StreetPortableKnowledgeSyncPreflight', runtime)
        for critical in ['portable-runtime.json','Application/lib/KnowledgeTransfer.ps1','Application/lib/PortableSync.ps1','Application/tools/SYNC-STREET-PORTABLE.ps1']:
            self.assertIn(critical, runtime)

    def test_22_full_manifest_declares_hybrid_local_mutable_state(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('portableInstanceId=', s)
        self.assertIn("portableStatePolicy=$(if($AutoBundleHostRuntimes){'hybrid-local-mutable-state'}", s)
        verify = text('tools/VERIFY-STREET-PORTABLE.ps1')
        self.assertIn('portableInstanceId', verify)
        self.assertIn('hybrid-local-mutable-state', verify)

    def test_23_portable_launcher_stages_mutable_state_locally_and_commits_on_clean_exit(self):
        s = text('tools/START-STREET-PORTABLE.ps1')
        self.assertIn('Start-StreetPortableHybridStateSession', s)
        self.assertIn('Complete-StreetPortableHybridStateSession', s)
        self.assertIn('$env:STREET_ADVISORY_HOME=[string]$hybridSession.StreetRoot', s)
        self.assertIn('$env:OPENCLAW_STATE_DIR=[string]$hybridSession.OpenClawRoot', s)
        self.assertIn("Join-Path $Root '.portable-runtime/portable-launcher.lock.json'", s)
        self.assertNotIn("$env:STREET_ADVISORY_HOME=Join-Path $Root 'StreetAdvisoryData'", s)
        self.assertNotIn("$env:OPENCLAW_STATE_DIR=Join-Path $Root 'OpenClawState'", s)

    def test_24_hybrid_session_is_recoverable_and_cross_host_fail_closed(self):
        s = text('lib/PortableSession.ps1')
        for token in [
            'function Start-StreetPortableHybridStateSession',
            'function Complete-StreetPortableHybridStateSession',
            'function Repair-StreetPortableInterruptedStateCommit',
            'portable-session-active.json',
            'portable-state-commit.json',
            'LOCALAPPDATA',
            'MachineName',
            'A portable session from another host is still pending',
            '$resumed=$true',
            'Rebase-StreetPortableSessionTree',
        ]:
            self.assertIn(token, s)

    def test_25_gateway_session_uses_explicit_portable_root_with_local_state(self):
        s = text('lib/PortableSession.ps1')
        self.assertIn('STREET_ADVISORY_PORTABLE_ROOT', s)
        self.assertIn('OPENCLAW_STATE_DIR', s)
        self.assertNotIn("$portableRoot=Split-Path -Parent $dataRoot", s)
        start = text('tools/START-STREET-PORTABLE.ps1')
        self.assertIn("$env:STREET_ADVISORY_PORTABLE_ROOT=$Root", start)

    def test_26_u4_certification_checks_hybrid_policy(self):
        s = text('tools/TEST-STREET-PORTABLE.ps1')
        self.assertIn('Hybrid mutable-state policy', s)
        self.assertIn('hybrid-local-mutable-state', s)
        self.assertIn('portableInstanceId', s)

    def test_27_u4_executes_scratch_hybrid_round_trip_and_quick_sync_preflight(self):
        s = text('tools/TEST-STREET-PORTABLE.ps1')
        self.assertIn('Hybrid session round-trip', s)
        self.assertIn('Start-StreetPortableHybridStateSession', s)
        self.assertIn('Complete-StreetPortableHybridStateSession', s)
        self.assertIn('Test-StreetPortableKnowledgeSyncPreflight', s)
        self.assertIn('Knowledge-sync quick preflight', s)
        self.assertIn('StreetPortableHybridProbe-', s)

    def test_28_interrupted_commit_never_deletes_other_hosts_local_path(self):
        s = text('lib/PortableSession.ps1')
        block = s[s.index('function Repair-StreetPortableInterruptedStateCommit'):s.index('function Start-StreetPortableHybridStateSession')]
        self.assertIn("[string]$journal.hostName -ceq [Environment]::MachineName", block)
        self.assertIn('Get-StreetPortableLocalSessionBase -Manifest $Manifest', block)
        self.assertIn('Assert-StreetPathWithinRoot -Root $localBase -Path $localRoot', block)

    def test_29_u1_restarts_healthy_gateway_before_large_model_copy(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        restart = s.index('Portable export restarted the host OpenClaw Gateway after its quiesced state snapshot.')
        model_copy = s.index('$copyArgs=@(')
        self.assertLess(restart, model_copy)
        self.assertIn('$openClawGatewayStopped=$false', s[restart-900:restart+600])

    def test_30_normal_portable_start_uses_quick_integrity_u3_remains_full(self):
        verify = text('tools/VERIFY-STREET-PORTABLE.ps1')
        self.assertIn('[switch]$Quick', verify)
        self.assertIn('Test-StreetPortableKnowledgeSyncPreflight', verify)
        start = text('tools/START-STREET-PORTABLE.ps1')
        self.assertIn('& $verifyScript -Root $Root -Quick', start)
        dash = text('Street-Portable-Dashboard.ps1')
        u3 = dash[dash.index("'U3'"):dash.index("'U4'")]
        self.assertNotIn('-Quick', u3)

    def test_31_fresh_hybrid_staging_failure_removes_unmarked_local_directory(self):
        s = text('lib/PortableSession.ps1')
        block = s[s.index('function Start-StreetPortableHybridStateSession'):s.index('function Complete-StreetPortableHybridStateSession')]
        self.assertIn('$freshStageCreated=$false', block)
        self.assertIn('$freshStageCreated=$true', block)
        self.assertIn('catch{', block)
        self.assertIn('Remove-Item -LiteralPath $localRoot -Recurse -Force -ErrorAction SilentlyContinue', block)
        self.assertIn('if($freshStageCreated -and -not $resumed', block)

if __name__ == '__main__':
    unittest.main(verbosity=2)
