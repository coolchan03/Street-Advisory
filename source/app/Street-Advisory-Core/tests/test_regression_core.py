# Auto-consolidated historical Street Advisory regression sources.
# Original filenames are retained inside SOURCES for traceability; active test organization is purpose-based.
from _regression_bundle_loader import expose_regression_sources
SOURCES = {'test_f76_powershell_literal_newline_regression.py': 'from pathlib import Path\n'
                                                      'import re\n'
                                                      '\n'
                                                      'ROOT = Path(__file__).resolve().parents[1]\n'
                                                      '\n'
                                                      '# Literal PowerShell escape tokens are valid inside quoted strings. This '
                                                      'regression\n'
                                                      '# targets the release failure class: a backtick-n inserted between complete source\n'
                                                      '# statements, where a physical newline/semicolon was intended.\n'
                                                      'BAD_BETWEEN_STATEMENTS = re.compile(r"[\\)\\}\\]]`n\\s+\\$[A-Za-z_]", '
                                                      're.MULTILINE)\n'
                                                      '\n'
                                                      '\n'
                                                      'def '
                                                      'test_review_calibration_uses_physical_newline_between_bounded_read_statements():\n'
                                                      '    path = ROOT / "lib" / "ReviewCalibration.ps1"\n'
                                                      '    text = path.read_text(encoding="utf-8")\n'
                                                      '    bad = "))`n    $text=Read-StreetUtf8TextBounded"\n'
                                                      '    assert bad not in text, "ReviewCalibration contains literal `n between '
                                                      'executable statements"\n'
                                                      '    assert "))\\n    $text=Read-StreetUtf8TextBounded" in text, "bounded-read '
                                                      'assignment must be a separate physical source line"\n'
                                                      '\n'
                                                      '\n'
                                                      'def test_no_powershell_file_contains_literal_newline_escape_between_statements():\n'
                                                      '    findings = []\n'
                                                      '    for path in sorted(ROOT.rglob("*.ps1")):\n'
                                                      '        text = path.read_text(encoding="utf-8")\n'
                                                      '        for match in BAD_BETWEEN_STATEMENTS.finditer(text):\n'
                                                      '            line = text.count("\\n", 0, match.start()) + 1\n'
                                                      '            findings.append(f"{path.relative_to(ROOT)}:{line}: '
                                                      '{match.group(0)!r}")\n'
                                                      '    assert not findings, "parser-hostile literal `n between PowerShell '
                                                      'statements:\\n" + "\\n".join(findings)\n',
 'test_f76_release_corrections.py': 'from pathlib import Path\n'
                                    '\n'
                                    'CORE = Path(__file__).resolve().parents[1]\n'
                                    'PKG = CORE.parents[1]\n'
                                    'if not (PKG / "START-STREET-PORTABLE-ONECLICK.bat").exists() and (PKG / "source" / "START-STREET-PORTABLE-ONECLICK.bat").exists():\n'
                                    '    PKG = PKG / "source"\n'
                                    '\n'
                                    '\n'
                                    'def test_root_overnight_launcher_exists_and_forwards_to_core_runner():\n'
                                    '    launcher = PKG / "RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat"\n'
                                    '    assert launcher.is_file(), "overnight launcher must be visible at package root"\n'
                                    '    text = launcher.read_text(encoding="utf-8", errors="strict")\n'
                                    '    normalized = text.replace("/", "\\\\").lower()\n'
                                    '    assert "app\\\\street-advisory-core\\\\run-street-super-comprehensive-overnight.bat" in '
                                    'normalized\n'
                                    '    assert "%~dp0" in text\n'
                                    '    assert "%*" in text\n'
                                    '\n'
                                    '\n'
                                    'def test_root_overnight_launcher_has_windows_batch_hygiene():\n'
                                    '    launcher = PKG / "RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat"\n'
                                    '    assert launcher.is_file()\n'
                                    '    raw = launcher.read_bytes()\n'
                                    '    assert not raw.startswith(b"\\xef\\xbb\\xbf")\n'
                                    '    assert b"\\r\\n" in raw\n'
                                    '\n'
                                    '\n'
                                    'def test_f76_release_identity_is_sealed_consistently():\n'
                                    '    import json\n'
                                    '    manifest = json.loads((CORE / "PACKAGE-MANIFEST.json").read_text(encoding="utf-8"))\n'
                                    '    assert manifest["revision"] == "AUTO-REMEDIATED-F83-PORTABLE"\n'
                                    '    assert manifest["certificationPackageRevision"] == "AUTO-REMEDIATED-F83-PORTABLE"\n'
                                    '    assert manifest["packageName"].startswith("Street-Advisory-Windows-v25.9")\n'
                                    '    bundle = PKG / "Street-Advisory-v25.9-FULL-SOURCE.txt"\n'
                                    '    assert bundle.is_file()\n',
 'test_v21_5_hardening.py': '"""Source guards. Native behavioral tests live in Test-Hardening.ps1."""\n'
                            'from pathlib import Path\n'
                            'import unittest\n'
                            'import re\n'
                            '\n'
                            'ROOT = Path(__file__).resolve().parents[1]\n'
                            'def text(path):\n'
                            '    p = ROOT / path\n'
                            "    return p.read_text(encoding='utf-8-sig') if p.exists() else ''\n"
                            '\n'
                            'class HardeningSourceGuards(unittest.TestCase):\n'
                            '    def test_only_one_normal_windows_launcher(self):\n'
                            "        self.assertTrue((ROOT / 'START-STREET-ADVISORY.bat').is_file())\n"
                            "        self.assertFalse((ROOT / 'CLICK HERE TO OPEN STREET ADVISORY.bat').exists())\n"
                            '    def test_installed_schema_used_not_version_guess(self):\n'
                            "        s = text('lib/OpenClawCapabilities.ps1')\n"
                            '        self.assertIn("@(\'config\',\'schema\',\'--json\')", s)\n'
                            "        self.assertIn('stuckSessionWarnMs', s)\n"
                            "        self.assertIn('stuckSessionAbortMs', s)\n"
                            "        self.assertIn('SupportsStuckSessionThresholds', s)\n"
                            '    def test_timeout_policy_can_omit_only_optional_keys(self):\n'
                            "        s = text('lib/OpenClawConfigMutation.ps1')\n"
                            "        self.assertIn('[bool]$SupportsStuckSessionThresholds', s)\n"
                            '        self.assertIn("Remove-StreetObjectProperty -Object $diagnostics -Name \'stuckSessionWarnMs\'", s)\n'
                            '        self.assertIn("Remove-StreetObjectProperty -Object $diagnostics -Name \'stuckSessionAbortMs\'", s)\n'
                            '    def test_runtime_validation_does_not_depend_on_changed_flag(self):\n'
                            "        s = text('lib/AgentContextProfile.ps1')\n"
                            "        self.assertIn('Get-StreetOpenClawRuntimeCapabilities', s)\n"
                            "        self.assertIn('Validation is required even when the desired bytes are already present', s)\n"
                            "        self.assertIn('-SupportsStuckSessionThresholds', s)\n"
                            '    def test_specific_policy_error_survives_dashboard(self):\n'
                            "        self.assertIn('$sync.EfficiencyPolicy.Detail', text('Street-Advisory-Dashboard.ps1'))\n"
                            '    def test_overnight_post_learning_requires_opt_in(self):\n'
                            "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                            "        self.assertIn('[switch]$StartLearningAfterPass', s)\n"
                            "        self.assertIn('$NoPostPassWebLearning = -not [bool]$StartLearningAfterPass', s)\n"
                            '    def test_resume_does_not_reuse_failures(self):\n'
                            '        self.assertIn("$saved.status -in @(\'PASS\',\'WARN\')", '
                            "text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))\n"
                            '    def test_resume_is_fingerprint_bound(self):\n'
                            "        self.assertIn('Get-StreetCertificationFingerprint', "
                            "text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))\n"
                            '    def test_overnight_calls_portability_behavior(self):\n'
                            "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                            "        self.assertIn('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1', s)\n"
                            '        self.assertIn("\'-NonInteractive\'", s)\n'
                            '        self.assertIn("\'-SkipLiveChecks\'", s)\n'
                            '    def test_focused_runner_not_full_replay(self):\n'
                            "        s = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                            "        self.assertIn('Schema', s)\n"
                            "        self.assertIn('FailedOnly', s)\n"
                            '        self.assertIn("\'V251OvernightRepair\'", s)\n'
                            "        self.assertIn('ForceLiveChecks', s)\n"
                            "        self.assertIn('fullCertification=$false', s)\n"
                            "        self.assertNotIn('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1', s)\n"
                            '    def test_model_preflight_and_longer_fresh_retry(self):\n'
                            "        s = text('tools/QUALIFY-STREET-MODEL.ps1')\n"
                            "        self.assertIn('/api/show', s)\n"
                            "        self.assertIn('/api/tags', s)\n"
                            "        self.assertIn('512', s)\n"
                            "        self.assertIn('PreviewOnly', s)\n"
                            "        self.assertIn('model-switch.json', s)\n"
                            '    def test_knowledge_bridge_missing_config_noninteractive_is_not_prompt(self):\n'
                            "        s = text('tools/SYNC-STREET-KNOWLEDGE.ps1')\n"
                            "        self.assertIn('[switch]$NonInteractive', s)\n"
                            "        self.assertIn('NOT_CONFIGURED', s)\n"
                            '    def test_learner_scope_isolates_peer_inbox(self):\n'
                            "        self.assertIn('learnerScope', text('tools/SYNC-STREET-KNOWLEDGE.ps1'))\n"
                            '    def test_portable_start_identity_before_runtime_probes(self):\n'
                            "        s = text('tools/START-STREET-PORTABLE.ps1')\n"
                            "        self.assertLess(s.index('$env:STREET_ADVISORY_HOME='), s.index('--version'))\n"
                            '    def test_portable_dependencies_and_storage_are_preflighted(self):\n'
                            "        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')\n"
                            "        self.assertIn('PortablePythonRuntime', s)\n"
                            "        self.assertIn('Assert-StreetPortableDestinationCapacity', s)\n"
                            '    def test_sync_rejects_partial_learner_merge(self):\n'
                            "        self.assertIn('Assert-StreetPortableLearnerIdentity', text('lib/PortableSync.ps1'))\n"
                            '    def test_mutating_sync_has_explicit_preview(self):\n'
                            "        self.assertIn('[switch]$Preview', text('tools/SYNC-STREET-PORTABLE.ps1'))\n"
                            '    def test_portable_never_restarts_host_service(self):\n'
                            "        s=text('lib/OpenClawMemory.ps1')\n"
                            "        self.assertIn('Invoke-StreetPortableGatewayControl',s)\n"
                            "        self.assertIn('STREET_ADVISORY_PORTABLE_SESSION',s)\n"
                            '    def test_portable_uses_persistent_private_config(self):\n'
                            "        s=text('tools/START-STREET-PORTABLE.ps1')\n"
                            '        self.assertIn("openclaw-session-prepolicy-candidate.json", s)\n'
                            "        self.assertIn('Commit-StreetPortableValidatedOpenClawConfig', s)\n"
                            "        self.assertIn('$env:OPENCLAW_CONFIG_PATH=$baseOpenClawConfig',s)\n"
                            '        self.assertLess(s.index("openclaw-session-prepolicy-candidate.json"), '
                            "s.index('Commit-StreetPortableValidatedOpenClawConfig'))\n"
                            "        self.assertIn('Stop-StreetPortableOwnedProcess',s)\n"
                            '    def test_model_rollback_preserves_profile_bytes(self):\n'
                            "        self.assertIn('profileBeforeBase64',text('tools/QUALIFY-STREET-MODEL.ps1'))\n"
                            "        self.assertIn('FromBase64String',text('tools/ROLLBACK-STREET-MODEL.ps1'))\n"
                            '    def test_integrity_prunes_mutable_state_and_rejects_uninventoried_payload(self):\n'
                            "        s=text('lib/PortableRuntime.ps1')\n"
                            "        self.assertIn('Get-StreetPortableImmutableFiles',s)\n"
                            "        self.assertIn('Uninventoried immutable payload',s)\n"
                            '    def test_portable_sync_resolves_original_host_from_embedded_dashboard(self):\n'
                            "        s=text('tools/SYNC-STREET-PORTABLE.ps1')\n"
                            "        self.assertIn('$embeddedPortableRoot',s)\n"
                            "        self.assertIn('portable-integrity.sha256',s)\n"
                            "        self.assertIn('Immutable inventory checksum mismatch',s)\n"
                            '    def test_portable_recovery_cannot_kill_host_servers(self):\n'
                            "        s=text('lib/RuntimeTelemetry.ps1')\n"
                            '        for name in '
                            "('Clear-StreetOrphanedOllamaModelRunners','Repair-StreetOllamaDesktopSupervisorRace','Repair-StreetOllamaService','Reset-StreetOllamaService'):\n"
                            "            body=s.split('function '+name+' {',1)[1].split('\\nfunction ',1)[0]\n"
                            "            self.assertIn('STREET_ADVISORY_PORTABLE_SESSION',body)\n"
                            '    def test_cleanup_preserves_failed_session_evidence(self):\n'
                            "        s=text('tools/START-STREET-PORTABLE.ps1')\n"
                            "        self.assertIn('$ollamaIdentity',s)\n"
                            "        self.assertIn('$cleanupErrors.Count -eq 0',s)\n"
                            "        self.assertIn('OpenClaw state is already USB-resident',s)\n"
                            "        self.assertIn('no host-cache snapshot, sync-back, or retry-cache retention is required',s)\n"
                            "        self.assertIn('Clear-StreetPortableUpstreamOpenClawTemp',s)\n"
                            '    def test_selected_external_checks_are_not_cached(self):\n'
                            "        s=text('tools/TEST-STREET-FOCUSED.ps1')\n"
                            '        self.assertIn("$name -eq \'Native\' -and -not $Force",s)\n'
                            '    def test_overnight_memory_use_bounded_without_losing_raw_logs(self):\n'
                            "        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                            "        self.assertIn('Read-OvernightLogTail',s)\n"
                            "        self.assertIn('rawStdoutPath=$stdoutPath',s)\n"
                            '    def test_model_mutations_own_inference_mutex(self):\n'
                            "        for path in ('tools/QUALIFY-STREET-MODEL.ps1','tools/ROLLBACK-STREET-MODEL.ps1'):\n"
                            '            s=text(path)\n'
                            "            self.assertIn('Get-StreetInferenceMutexName',s)\n"
                            "            self.assertIn('$maintenanceMutex.WaitOne(0)',s)\n"
                            "            self.assertIn('$maintenanceMutex.ReleaseMutex()',s)\n"
                            '    def test_model_rollback_has_durable_in_progress_guard(self):\n'
                            "        s=text('tools/ROLLBACK-STREET-MODEL.ps1')\n"
                            '        self.assertLess(s.index("$record.status=\'SWITCHING\'"),s.index("($base+\'/api/delete\')"))\n'
                            "        self.assertIn('currentProfileHash',s)\n"
                            '    def test_export_probes_atomic_replacement_on_actual_destination(self):\n'
                            "        s=text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')\n"
                            "        self.assertIn('Test-StreetPortableDestinationWriteSafety -Destination $dest',s)\n"
                            "        self.assertNotIn('unless -AllowHostOpenClawState',s)\n"
                            '    def test_overnight_runs_all_packaged_python_regressions(self):\n'
                            "        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                            "        self.assertIn('04G-PYTHON-REGRESSIONS',s)\n"
                            "        self.assertIn('tools/TEST-STREET-PYTHON.ps1',s)\n"
                            '        self.assertIn("\'-B\'",text(\'tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1\'))\n'
                            '    def test_partial_coverage_not_silently_certified(self):\n'
                            "        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                            "        self.assertIn('coverage', s.lower())\n"
                            "        self.assertIn('NOT_TESTED', s)\n"
                            '\n'
                            '    def test_overnight_rechecks_external_safety_on_resume(self):\n'
                            "        s=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                            "        start=s.index('$freshSafety = $StageName -in @(')\n"
                            "        end=s.index(')',start)\n"
                            '        fresh=s[start:end]\n'
                            '        for stage in '
                            "('00-V25.9-SOURCE-GATE','04C-INSTALLED-SCHEMA-POLICY','04N-V25.9-RELIABILITY-CHAOS','04O-V25.9-ACCELERATED-ENDURANCE','04P-V25.9-RUNTIME-HARDENING','05B-MANAGED-WEBONLY-END-TO-END','08-RUNTIME-READINESS','90-FINAL-SOURCE-GATE','91-FINAL-RUNTIME-READINESS'):\n"
                            '            self.assertIn(stage,fresh)\n'
                            "        self.assertIn('if(-not $freshSafety -and -not $SoakStage',s)\n"
                            '    def test_embedded_sync_requires_application_directory(self):\n'
                            '        self.assertIn("(Split-Path -Leaf $PackRoot) -eq '
                            '\'Application\'",text(\'tools/SYNC-STREET-PORTABLE.ps1\'))\n'
                            '\n'
                            '    def test_broad_test_expects_exact_packaged_launcher_surface(self):\n'
                            '        match=re.search(r"\\$expectedRootBats=@\\(([^\\n]+)\\)",text(\'RUN-STREET-SELF-TEST.ps1\'))\n'
                            '        self.assertIsNotNone(match)\n'
                            '        declared=set(re.findall(r"\'([^\']+)\'",match.group(1)))\n'
                            "        self.assertEqual(declared,{p.name for p in ROOT.glob('*.bat')})\n"
                            '\n'
                            "if __name__ == '__main__':\n"
                            '    unittest.main(verbosity=2)\n',
 'test_v21_6_failed_items.py': 'from pathlib import Path\n'
                               'import re, unittest\n'
                               'ROOT=Path(__file__).resolve().parents[1]\n'
                               "def read(p): return (ROOT/p).read_text(encoding='utf-8')\n"
                               'class V216FailedItems(unittest.TestCase):\n'
                               '    def test_release_is_21_6(self):\n'
                               '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read(\'lib/ReleaseProfile.ps1\'))\n'
                               '    def test_gateway_reload_recovers_when_safe_restart_cannot_reach_gateway(self):\n'
                               "        s=read('lib/OpenClawMemory.ps1')\n"
                               "        self.assertIn('function Invoke-StreetOpenClawGatewayReload',s)\n"
                               '        self.assertIn("@(\'gateway\',\'status\',\'--json\',\'--require-rpc\')",s)\n'
                               '        self.assertIn("@(\'gateway\',\'restart\',\'--json\')",s)\n'
                               '        self.assertIn("@(\'gateway\',\'start\',\'--json\')",s)\n'
                               "        self.assertIn('ECONNREFUSED',s)\n"
                               "        a=read('lib/AgentContextProfile.ps1')\n"
                               "        self.assertIn('Invoke-StreetOpenClawGatewayReload',a)\n"
                               "        self.assertIn('$RestartGateway -and -not $changed',a)\n"
                               '        self.assertIn("@(\'gateway\',\'status\',\'--json\',\'--require-rpc\')",a)\n'
                               '    def test_python_regressions_require_valid_exit_and_execution_evidence(self):\n'
                               "        s=read('tools/TEST-STREET-PYTHON.ps1')\n"
                               '        self.assertNotIn("throw \'Regression returned no recognizable executed-test summary.\'",s)\n'
                               '        self.assertIn("if($exitCode -ne 0)",s)\n'
                               "        self.assertIn('Python regression helper exited without structured result',s)\n"
                               "        self.assertIn('Assert-StreetPythonChildResult',s)\n"
                               "        self.assertIn('Get-StreetPythonExecutedEvidence',s)\n"
                               "        self.assertNotIn('$exitCode=[int]$child.exitCode',s)\n"
                               "        self.assertIn('$LASTEXITCODE',read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1'))\n"
                               "        self.assertIn('observedChecks=$cases',s)\n"
                               '    def test_automatic_variable_names_are_not_assigned(self):\n'
                               '        bad=[]\n'
                               "        rx=re.compile(r'^\\s*\\$(home|host|pid|profile|pshome|pwd|matches)\\s*=',re.I|re.M)\n"
                               "        for p in ROOT.rglob('*.ps1'):\n"
                               '            if rx.search(read(p.relative_to(ROOT))): bad.append(str(p.relative_to(ROOT)))\n'
                               '        self.assertEqual(bad,[])\n'
                               '    def test_selftest_current_contracts_not_stale(self):\n'
                               "        s=read('RUN-STREET-SELF-TEST.ps1')\n"
                               "        self.assertNotIn('ResearchQuestionBank).Count -eq 25',s)\n"
                               "        routing=s[s.find('$routeNeedles=@('):s.find('$missingRoutes=',s.find('$routeNeedles=@('))]\n"
                               "        self.assertNotIn('RUN-STREET-LEGACY-REVIEW.ps1',routing)\n"
                               '        self.assertNotIn("Version -eq \'24.2\'",s)\n'
                               '        self.assertIn("\'INFO\'",read(\'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1\'))\n'
                               '    def test_portable_sync_avoids_toarray_and_stale_portable_assertions(self):\n'
                               "        self.assertNotIn('.ToArray()',read('lib/PortableSync.ps1'))\n"
                               "        s=read('RUN-STREET-SELF-TEST.ps1')\n"
                               "        self.assertIn('$portableStart=',s)\n"
                               "        self.assertIn('$portableSession=',s)\n"
                               '    def test_redundant_timeout_stages_are_not_scheduled_overnight(self):\n'
                               "        s=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                               '        self.assertNotIn("-StageName \'04D-NATIVE-CUMULATIVE\'",s)\n'
                               '        self.assertNotIn("-StageName \'04E-STATE-CUMULATIVE\'",s)\n'
                               '    def test_runtime_policy_reasserts_active_model_route_and_focused_test_checks_current_provider(self):\n'
                               "        s=read('lib/AgentContextProfile.ps1')\n"
                               "        start=s.index('function Sync-StreetAdvisoryLocalModelEfficiencyPolicy')\n"
                               "        end=s.index('function Sync-StreetAdvisoryAgentContextProfile',start)\n"
                               '        block=s[start:end]\n'
                               "        self.assertIn('Get-StreetAdvisoryActiveModelProfile',block)\n"
                               "        self.assertIn('Set-StreetOpenClawModelRoute',block)\n"
                               "        self.assertNotIn('$modelProfile.Reasoning',block)\n"
                               "        self.assertIn('-Reasoning $true',block)\n"
                               '    def test_python_transport_contract_is_in_reusable_wrapper(self):\n'
                               "        wrapper=read('tools/TEST-STREET-PYTHON.ps1')\n"
                               '        self.assertIn("[string]$FileNamesCsv=\'\'",wrapper)\n'
                               '        self.assertIn("$FileNamesCsv -split \'[;,]\'",wrapper)\n'
                               "        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())\n"
                               '\n'
                               '    def test_general_focused_launcher_remains_and_hotfix_launcher_is_gone(self):\n'
                               "        self.assertTrue((ROOT/'TEST-STREET-FOCUSED.bat').is_file())\n"
                               "        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())\n"
                               '\n'
                               "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v21_7_python_transport.py': 'from pathlib import Path\n'
                                   'import unittest\n'
                                   '\n'
                                   'ROOT = Path(__file__).resolve().parents[1]\n'
                                   '\n'
                                   'def read(rel):\n'
                                   "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                   '\n'
                                   'class V217PythonTransport(unittest.TestCase):\n'
                                   '    def test_release_is_21_7(self):\n'
                                   '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read(\'lib/ReleaseProfile.ps1\'))\n'
                                   '\n'
                                   '    def test_python_wrapper_uses_scalar_subset_argument(self):\n'
                                   "        text = read('tools/TEST-STREET-PYTHON.ps1')\n"
                                   '        self.assertIn("[string]$FileNamesCsv=\'\'", text)\n'
                                   "        self.assertNotIn('[string[]]$FileNames', text)\n"
                                   '        self.assertIn("$FileNamesCsv -split \'[;,]\'", text)\n'
                                   "        self.assertIn('Python regression subset contains duplicate file names.', text)\n"
                                   "        self.assertIn('Invalid Python regression file name:', text)\n"
                                   "        self.assertIn('Requested Python regression file(s) are not packaged:', text)\n"
                                   '\n'
                                   '    def test_superseded_transport_retest_is_not_packaged(self):\n'
                                   "        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())\n"
                                   "        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())\n"
                                   '\n'
                                   '    def test_reusable_wrapper_emits_structured_json(self):\n'
                                   "        text=read('tools/TEST-STREET-PYTHON.ps1')\n"
                                   "        self.assertIn('JsonReportPath', text)\n"
                                   "        self.assertIn('exitCode', text)\n"
                                   "        self.assertIn('failCount', text)\n"
                                   '\n'
                                   '    def test_selftest_package_launcher_contract_drops_hotfix_launcher(self):\n'
                                   "        text=read('RUN-STREET-SELF-TEST.ps1')\n"
                                   '        self.assertNotIn("\'TEST-STREET-PYTHON-TRANSPORT.bat\'", text)\n'
                                   '        self.assertIn("\'TEST-STREET-FOCUSED.bat\'", text)\n'
                                   '\n'
                                   "if __name__ == '__main__':\n"
                                   '    unittest.main()\n',
 'test_v21_8_python_process.py': 'from pathlib import Path\n'
                                 'import unittest\n'
                                 '\n'
                                 'ROOT = Path(__file__).resolve().parents[1]\n'
                                 '\n'
                                 'def read(rel):\n'
                                 "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                 '\n'
                                 'class V218PythonProcess(unittest.TestCase):\n'
                                 '    def test_release_is_21_8(self):\n'
                                 '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read(\'lib/ReleaseProfile.ps1\'))\n'
                                 '\n'
                                 '    def test_python_wrapper_uses_result_file_helper_not_direct_process_exit(self):\n'
                                 "        parent = read('tools/TEST-STREET-PYTHON.ps1')\n"
                                 "        child = read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')\n"
                                 "        self.assertIn('Start-StreetPowerShellFile', parent)\n"
                                 "        self.assertIn('Stop-StreetPortableOwnedProcess', parent)\n"
                                 "        self.assertIn('Assert-StreetPythonChildResult', parent)\n"
                                 "        self.assertIn('ExpectedRequestId', parent)\n"
                                 "        self.assertNotIn('$psi.FileName=[string]$python.Path', parent)\n"
                                 "        self.assertIn('& $PythonPath @pythonArguments', child)\n"
                                 "        self.assertIn('$LASTEXITCODE', child)\n"
                                 '\n'
                                 '    def test_python_wrapper_preserves_both_streams_and_bounded_wait(self):\n'
                                 "        parent = read('tools/TEST-STREET-PYTHON.ps1')\n"
                                 "        child = read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')\n"
                                 "        self.assertIn('$proc.WaitForExit(120000)', parent)\n"
                                 "        self.assertIn('stdoutPath', parent)\n"
                                 "        self.assertIn('stderrPath', parent)\n"
                                 "        self.assertIn('1> $nativeStdout 2> $nativeStderr', child)\n"
                                 "        self.assertIn('Write-StreetUtf8NoBom -Path $stdoutPath', child)\n"
                                 "        self.assertIn('Write-StreetUtf8NoBom -Path $stderrPath', child)\n"
                                 '\n'
                                 '    def test_one_time_transport_retest_is_removed_after_fix(self):\n'
                                 "        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())\n"
                                 "        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())\n"
                                 '\n'
                                 "if __name__ == '__main__':\n"
                                 '    unittest.main()\n',
 'test_v21_9_web_host_adapter.py': 'import pathlib, unittest\n'
                                   'ROOT=pathlib.Path(__file__).resolve().parents[1]\n'
                                   "def read(rel): return (ROOT/rel).read_text(encoding='utf-8')\n"
                                   '\n'
                                   'class WebHostAdapterRegression(unittest.TestCase):\n'
                                   '    def test_release_and_overnight_include_web_dependency_guard(self):\n'
                                   '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read(\'lib/ReleaseProfile.ps1\'))\n'
                                   "        o=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                   '        self.assertIn("\'04H-WEB-SEARCH-DEPENDENCY\'",o)\n'
                                   '        self.assertIn("tools/TEST-STREET-WEB-DEPENDENCY.ps1",o)\n'
                                   '\n'
                                   '    def test_search_infrastructure_failures_are_not_mislabeled_as_source_exhaustion(self):\n'
                                   "        t=read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                   "        self.assertIn('$searchInfrastructureFailureCount',t)\n"
                                   "        self.assertIn('$searchHealthyResponseCount',t)\n"
                                   "        self.assertIn('WEB_SEARCH_INFRASTRUCTURE:',t)\n"
                                   "        self.assertLess(t.index('WEB_SEARCH_INFRASTRUCTURE:'), t.index('SOURCE_POOL_EXHAUSTED: "
                                   "Diversified discovery'))\n"
                                   '\n'
                                   '    def test_runtime_telemetry_owns_host_adapter_dependency(self):\n'
                                   "        t=read('lib/RuntimeTelemetry.ps1')\n"
                                   '        marker="Get-Command Start-StreetPowerShellFile"\n'
                                   '        self.assertIn(marker,t)\n'
                                   '        self.assertIn("Join-Path $PSScriptRoot \'HostAdapter.ps1\'",t)\n'
                                   "        self.assertLess(t.index(marker), t.index('function Get-StreetStableControllerTaskId'))\n"
                                   '\n'
                                   '    def test_openclaw_memory_fallback_owns_host_adapter_dependency(self):\n'
                                   "        t=read('lib/OpenClawMemory.ps1')\n"
                                   '        self.assertIn("Get-Command Start-StreetPowerShellFile",t)\n'
                                   '        self.assertIn("Join-Path $PSScriptRoot \'HostAdapter.ps1\'",t)\n'
                                   '        self.assertLess(t.index("Get-Command Start-StreetPowerShellFile"), t.index(\'function '
                                   "Invoke-StreetOpenClawCapture'))\n"
                                   '\n'
                                   '    def test_web_research_declares_host_adapter_explicitly(self):\n'
                                   "        t=read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                   '        self.assertIn("\'lib\\\\HostAdapter.ps1\'",t)\n'
                                   '        load=t[t.index("foreach ($relative in @(\'lib\\\\ReleaseProfile.ps1\'"):]\n'
                                   '        self.assertLess(load.index("\'lib\\\\HostAdapter.ps1\'"), '
                                   'load.index("\'lib\\\\RuntimeTelemetry.ps1\'"))\n'
                                   '        self.assertIn("\'Start-StreetPowerShellFile\'",t)\n'
                                   '\n'
                                   "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v22_0_operator_pdf_runtime.py': 'import pathlib, re, unittest\n'
                                       'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                       "def read(rel): return (ROOT/rel).read_text(encoding='utf-8')\n"
                                       '\n'
                                       'class V220OperatorPdfRuntime(unittest.TestCase):\n'
                                       '    def test_release_is_22_0(self):\n'
                                       '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", '
                                       "read('lib/ReleaseProfile.ps1'))\n"
                                       '\n'
                                       '    def test_single_primary_operator_log_contract(self):\n'
                                       "        rt=read('lib/RuntimeTelemetry.ps1')\n"
                                       "        self.assertIn('function Get-StreetOperatorLogPath', rt)\n"
                                       '        self.assertIn("Join-Path $homePath \'logs\'", rt)\n'
                                       '        self.assertIn("Join-Path $root \'LATEST.txt\'", rt)\n'
                                       "        self.assertIn('function Start-StreetOperatorLogSession', rt)\n"
                                       "        self.assertIn('function Write-StreetOperatorLog', rt)\n"
                                       '        for rel in '
                                       "['RUN-STREET-UNATTENDED.ps1','RUN-STREET-WEB-RESEARCH.ps1','RUN-STREET-SOLO-LOOP.ps1']:\n"
                                       '            t=read(rel)\n'
                                       "            self.assertIn('Get-StreetOperatorLogPath', t, rel)\n"
                                       '\n'
                                       '    def test_normal_pdf_and_solo_workflows_do_not_point_to_old_latest_logs(self):\n'
                                       "        solo=read('RUN-STREET-SOLO-LOOP.ps1')\n"
                                       "        prep=read('PREPARE-STREET-TEXTBOOKS.ps1')\n"
                                       '        self.assertNotIn("Join-Path $webRoot \'LATEST.txt\'", solo)\n'
                                       "        self.assertIn('Get-StreetOperatorLogPath', prep)\n"
                                       '        self.assertIn("Write-StreetOperatorLog -Component \'PDF\'", prep)\n'
                                       '        self.assertNotIn("Join-Path $preparationRoot \'LATEST.txt\'", prep)\n'
                                       '\n'
                                       '    def test_dashboard_child_execution_is_same_console_process(self):\n'
                                       "        t=read('Street-Advisory-Dashboard.ps1')\n"
                                       "        start=t.index('function Invoke-LocalPowerShellFile')\n"
                                       "        end=t.index('function Show-StreetDashboardPrimaryLog', start)\n"
                                       '        body=t[start:end]\n'
                                       "        self.assertIn('Invoke-StreetPowerShellFile', body)\n"
                                       "        self.assertNotIn('Start-StreetPowerShellFile', body)\n"
                                       "        self.assertNotIn('Start-Process', body)\n"
                                       "        self.assertNotIn('DirectConsole', body)\n"
                                       "        self.assertIn('Get-StreetOperatorLogPath', body)\n"
                                       "        self.assertNotIn('diagnostic file above', body)\n"
                                       "        self.assertIn('Primary log', t)\n"
                                       "        self.assertIn('[O] Open log', t)\n"
                                       "        self.assertIn('Write-StreetOperatorPath', t)\n"
                                       '\n'
                                       '    def test_pdf_learner_only_loop_is_exposed_and_deferred(self):\n'
                                       "        dash=read('Street-Advisory-Dashboard.ps1')\n"
                                       "        self.assertIn('[PL] Learner-only PDF loop', dash)\n"
                                       '        self.assertRegex(dash, '
                                       'r"\'PL\'\\s*\\{[^}]*RUN-STREET-SOLO-LOOP\\.ps1[^}]*\'-Mode\',\'Pdf\'", re.S)\n'
                                       "        solo=read('RUN-STREET-SOLO-LOOP.ps1')\n"
                                       '        self.assertIn("[ValidateSet(\'Web\',\'Pdf\')][string]$Mode=\'Web\'", solo)\n'
                                       '        self.assertIn("\'StreetOnlyPdf\'", solo)\n'
                                       "        self.assertIn('Get-NextStreetPendingSection', solo)\n"
                                       "        self.assertIn('-LearnerOnly', solo)\n"
                                       "        loop=read('lib/LearningLoop.ps1')\n"
                                       "        self.assertRegex(loop, r'function "
                                       "Invoke-StreetSectionStudy\\s*\\{[\\s\\S]*?\\[switch\\]\\$LearnerOnly')\n"
                                       '        self.assertIn("$Section.status=\'awaiting-louis\'", loop)\n'
                                       '        self.assertIn("$Section.reviewStatus=\'awaiting-louis\'", loop)\n'
                                       '        self.assertIn("Status \'awaiting-louis\'", loop)\n'
                                       "        self.assertIn('Street checkpoint reused; Louis will review', loop)\n"
                                       '\n'
                                       '    def test_pdf_learner_only_semantic_planning_uses_street_not_caine(self):\n'
                                       "        solo=read('RUN-STREET-SOLO-LOOP.ps1')\n"
                                       '        pdf_start=solo.index("if($Mode -eq \'Pdf\')")\n'
                                       '        pdf_end=solo.index("try{\\n    $WorkflowLock=Enter-StreetWorkflowLock -Mode '
                                       '\'StreetOnlyWeb\'", pdf_start)\n'
                                       '        pdf_body=solo[pdf_start:pdf_end]\n'
                                       '        self.assertRegex(pdf_body, r"Add-StreetIncomingDocuments[\\s\\S]{0,500}-ManagerAgentId '
                                       '\\$StreetAgentId")\n'
                                       '        self.assertNotRegex(pdf_body, r"Add-StreetIncomingDocuments[^\\r\\n]*-ManagerAgentId '
                                       '\'caine\'")\n'
                                       "        loop=read('lib/LearningLoop.ps1')\n"
                                       "        planner_start=loop.index('function Invoke-StreetSemanticPlan')\n"
                                       "        planner_end=loop.index('function Add-StreetIncomingDocuments', planner_start)\n"
                                       '        planner=loop[planner_start:planner_end]\n'
                                       "        self.assertNotIn('You are Caine.', planner)\n"
                                       "        self.assertIn('semantic planning failed', planner.lower())\n"
                                       "        ingest_start=loop.index('function Add-StreetIncomingDocuments')\n"
                                       "        ingest_end=loop.index('function ', ingest_start+10)\n"
                                       '        ingest=loop[ingest_start:ingest_end]\n'
                                       "        self.assertNotIn('[switch]$LearnerOnly', ingest)\n"
                                       "        self.assertNotIn('fixed-range-learner-only', ingest)\n"
                                       "        self.assertIn('semantic-headings', ingest)\n"
                                       '\n'
                                       '\n'
                                       '    def test_pdf_learner_only_does_not_promote_or_repeat_checkpoint(self):\n'
                                       "        loop=read('lib/LearningLoop.ps1')\n"
                                       "        self.assertIn('function Get-NextStreetPendingSection', loop)\n"
                                       "        self.assertIn('[switch]$LearnerOnly', loop)\n"
                                       '        self.assertRegex(loop, r"LearnerOnly[\\s\\S]{0,700}status[^\\r\\n]*-eq \'pending\'", '
                                       're.S)\n'
                                       "        section_start=loop.index('function Invoke-StreetSectionStudy')\n"
                                       "        section_end=loop.index('function Test-StreetWholeDocumentSynthesis', section_start)\n"
                                       '        body=loop[section_start:section_end]\n'
                                       '        marker=body.index("$Section.status=\'awaiting-louis\'")\n'
                                       "        louis=body.index('Invoke-StreetLouisReviewWithReasoningGuard')\n"
                                       "        promote=body.index('Write-StreetAcceptedKnowledgeCapsule')\n"
                                       '        self.assertLess(marker,louis)\n'
                                       '        self.assertLess(marker,promote)\n'
                                       '        self.assertRegex(body[:louis], r"if\\(\\$LearnerOnly\\)[\\s\\S]*?return")\n'
                                       '\n'
                                       '    def test_api_healthy_unproven_server_is_safe_without_broad_restart(self):\n'
                                       "        rt=read('lib/RuntimeTelemetry.ps1')\n"
                                       "        safe_start=rt.index('function Test-StreetOllamaTopologySafeForNewTurn')\n"
                                       "        safe_end=rt.index('function Test-StreetMonitoredRunnerProcessRow', safe_start)\n"
                                       '        safe=rt[safe_start:safe_end]\n'
                                       "        self.assertIn('ApiHealthy', safe)\n"
                                       "        self.assertIn('ServerCount -eq 0', safe)\n"
                                       "        self.assertIn('API_HEALTHY_UNPROVEN_PROCESS', rt)\n"
                                       "        reset_start=rt.index('function Reset-StreetOllamaModelRunner')\n"
                                       "        reset_end=rt.index('function Repair-StreetOllamaAfterOwnedTurnFailure',reset_start)\n"
                                       '        reset=rt[reset_start:reset_end]\n'
                                       "        self.assertIn('Test-StreetOllamaApiHealth', reset)\n"
                                       "        self.assertIn('ollama stop', reset)\n"
                                       "        service_start=rt.index('function Reset-StreetOllamaService')\n"
                                       "        self.assertIn('healthy unproven Ollama endpoint', rt[service_start:service_start+9000])\n"
                                       '\n'
                                       '    def test_ollama_parent_pid_falls_back_to_get_process_before_orphan_classification(self):\n'
                                       "        runtime = read('lib/RuntimeTelemetry.ps1')\n"
                                       "        self.assertIn('Get-StreetProcessScalarSnapshot -ProcessId $ppid', runtime)\n"
                                       "        self.assertIn('API_HEALTHY_UNPROVEN_PROCESS', runtime)\n"
                                       '        self.assertIn("$fallbackParentName -match \'(?i)^ollama(?:\\\\.exe)?$\'", runtime)\n'
                                       "        self.assertIn('API_ATTACHED_UNPROVEN_SERVER', runtime)\n"
                                       '\n'
                                       '    def '
                                       'test_live_ollama_parent_name_can_downgrade_false_foreign_runner_without_kill_authority(self):\n'
                                       "        runtime=read('lib/RuntimeTelemetry.ps1')\n"
                                       "        start=runtime.index('function Get-StreetOllamaProcessTopology')\n"
                                       "        end=runtime.index('function Clear-StreetOrphanedOllamaModelRunners', start)\n"
                                       '        body=runtime[start:end]\n'
                                       "        self.assertIn('if($allowNativeParentFallback -and $ppid -gt 0)', body)\n"
                                       '        self.assertIn("if($parentName -match \'(?i)^ollama(?:\\\\.exe)?$\')", body)\n'
                                       "        self.assertNotIn('if($allowNativeParentFallback -and $ollamaBundled -and $ppid -gt 0)', "
                                       'body)\n'
                                       '        self.assertNotIn("if($ollamaBundled -and $parentName -match \'(?i)^ollama", body)\n'
                                       '\n'
                                       '    def test_deferred_reviewer_flags_do_not_imply_louis_ran(self):\n'
                                       "        web=read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                       '        self.assertNotIn("Add-ResultRow -Stage \'Street report review warnings\' -Status '
                                       '\'WARN\'", web)\n'
                                       '        self.assertIn("Add-ResultRow -Stage \'Review queue\' -Status \'INFO\'", web)\n'
                                       "        native=read('lib/NativeStreetResearch.ps1')\n"
                                       "        self.assertIn('queued for Louis verification before promotion', native)\n"
                                       '\n'
                                       '    def test_superseded_hotfix_launchers_are_removed(self):\n'
                                       "        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())\n"
                                       "        self.assertFalse((ROOT/'TEST-STREET-WEB-DEPENDENCY.bat').exists())\n"
                                       "        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())\n"
                                       "        self.assertTrue((ROOT/'TEST-STREET-FOCUSED.bat').is_file())\n"
                                       "        self.assertTrue((ROOT/'tools/TEST-STREET-WEB-DEPENDENCY.ps1').is_file())\n"
                                       '\n'
                                       '    def test_overnight_checks_new_contracts(self):\n'
                                       "        t=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                       "        self.assertIn('V22-OPERATOR-PDF-RUNTIME', t)\n"
                                       "        self.assertIn('test_v22_0_operator_pdf_runtime.py', t)\n"
                                       '\n'
                                       "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v22_1_source_limited.py': 'from pathlib import Path\n'
                                 'import re\n'
                                 'import unittest\n'
                                 '\n'
                                 'ROOT = Path(__file__).resolve().parents[1]\n'
                                 '\n'
                                 'def read(rel):\n'
                                 "    return (ROOT / rel).read_text(encoding='utf-8', errors='replace')\n"
                                 '\n'
                                 'class V221SourceLimitedRegression(unittest.TestCase):\n'
                                 '    def test_current_release_retains_v22_1_source_limited_fix(self):\n'
                                 "        src = read('lib/ReleaseProfile.ps1')\n"
                                 '        self.assertRegex(src, r"Version\\s*=\\s*\'25\\.9\'")\n'
                                 '\n'
                                 '    def test_direct_console_child_uses_diagnostics_process_not_start_process(self):\n'
                                 "        src = read('lib/LearningLoop.ps1')\n"
                                 "        block = src[src.index('function Invoke-StreetLearningNative'):src.index('function "
                                 "ConvertTo-StreetSafeFileName')]\n"
                                 "        self.assertIn('System.Diagnostics.ProcessStartInfo', block)\n"
                                 "        self.assertIn('System.Diagnostics.Process', block)\n"
                                 "        self.assertNotIn('Start-Process -FilePath $Executable', block)\n"
                                 '\n'
                                 '    def test_direct_console_child_requires_numeric_exit_code(self):\n'
                                 "        src = read('lib/LearningLoop.ps1')\n"
                                 "        block = src[src.index('function Invoke-StreetLearningNative'):src.index('function "
                                 "ConvertTo-StreetSafeFileName')]\n"
                                 "        self.assertIn('EXIT_CODE_UNAVAILABLE', block)\n"
                                 "        self.assertIn('WaitForExit()', block)\n"
                                 "        self.assertIn('$child.ExitCode', block)\n"
                                 '\n'
                                 '    def test_source_limited_branch_keys_off_exit_3_and_rotates(self):\n'
                                 "        src = read('lib/LearningLoop.ps1')\n"
                                 "        self.assertIn('[int]$run.ExitCode -eq 3', src)\n"
                                 "        self.assertIn('SOURCE_POOL_EXHAUSTED:', src)\n"
                                 "        self.assertIn('Advance-StreetLearningWebQuestion', src)\n"
                                 '        self.assertIn("Reason=\'SOURCE_LIMITED_NO_FRESH_EVIDENCE\'", src)\n'
                                 '\n'
                                 '    def test_stale_next_question_is_revalidated_for_novelty(self):\n'
                                 "        src = read('lib/LearningLoop.ps1')\n"
                                 "        self.assertIn('Test-StreetResearchQuestionNovelty -Candidate ([string]$State.nextWebQuestion)', "
                                 'src)\n'
                                 '\n'
                                 '    def test_native_audit_executes_exit_3_same_console_contract(self):\n'
                                 "        src = read('tools/TEST-STREET-NATIVE.ps1')\n"
                                 '        self.assertIn("Same-console learning child preserves nonzero exit code", src)\n'
                                 '        self.assertIn("Invoke-StreetLearningNative", src)\n'
                                 '        self.assertIn("[int]$run.ExitCode -eq 3", src)\n'
                                 '\n'
                                 "if __name__ == '__main__':\n"
                                 '    unittest.main(verbosity=2)\n',
 'test_v22_2_adaptive_context.py': 'from pathlib import Path\n'
                                   'import re\n'
                                   'import unittest\n'
                                   '\n'
                                   'ROOT = Path(__file__).resolve().parents[1]\n'
                                   "read = lambda p: (ROOT / p).read_text(encoding='utf-8')\n"
                                   '\n'
                                   'class AdaptiveContextV222(unittest.TestCase):\n'
                                   '    def test_release_defines_two_context_tiers_and_pdf_headroom(self):\n'
                                   "        release = read('lib/ReleaseProfile.ps1')\n"
                                   "        self.assertRegex(release, r'AdaptiveStandardContextTokens\\s*=\\s*32000')\n"
                                   "        self.assertRegex(release, r'AdaptiveExtendedContextTokens\\s*=\\s*50000')\n"
                                   "        self.assertRegex(release, r'AdaptiveContextSafetyReserveTokens\\s*=\\s*4096')\n"
                                   "        self.assertRegex(release, r'AdaptiveContextExtendedTriggerTokens\\s*=\\s*24000')\n"
                                   "        self.assertRegex(release, r'AdaptiveContextMaximumRequiredTokens\\s*=\\s*46000')\n"
                                   "        self.assertRegex(release, r'MaxStudySectionPages\\s*=\\s*18')\n"
                                   "        self.assertRegex(release, r'MaxStudySourceChars\\s*=\\s*120000')\n"
                                   '\n'
                                   '    def test_adaptive_module_is_fail_closed_and_two_tier(self):\n'
                                   "        path = ROOT / 'lib/AdaptiveContext.ps1'\n"
                                   '        self.assertTrue(path.exists())\n'
                                   "        text = path.read_text(encoding='utf-8')\n"
                                   "        self.assertIn('function Get-StreetAdaptiveContextPlan', text)\n"
                                   '        self.assertIn("STANDARD32K", text)\n'
                                   '        self.assertIn("EXTENDED50K", text)\n'
                                   "        self.assertIn('AdaptiveContextMaximumRequiredTokens', text)\n"
                                   "        self.assertRegex(text, r'throw .*estimated required context', re.I)\n"
                                   "        self.assertNotIn('Substring(', text, 'adaptive context must never truncate prompts to fit')\n"
                                   '\n'
                                   '    def test_role_runner_uses_selected_context_and_telemetry(self):\n'
                                   "        role = read('lib/RoleRunner.ps1')\n"
                                   "        self.assertIn('AdaptiveContext.ps1', role)\n"
                                   '        self.assertRegex(role, r\'\\[string\\]\\$ContextHint\\s*=\\s*[\\\'\\"]auto[\\\'\\"]\')\n'
                                   "        self.assertIn('Get-StreetAdaptiveContextPlan', role)\n"
                                   "        self.assertIn('-ContextTokens ([int]$contextPlan.ContextTokens)', role)\n"
                                   '        for field in '
                                   "('selectedContextTokens','contextTier','estimatedRequiredTokens','contextReason','actualContextUtilizationPct'):\n"
                                   '            self.assertIn(field, role)\n'
                                   '\n'
                                   '    def test_web_normal_path_stays_345_and_complex_expands_367(self):\n'
                                   "        release = read('lib/ReleaseProfile.ps1')\n"
                                   "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                   "        self.assertRegex(release, r'WebEvidenceSourceMinimum\\s*=\\s*2')\n"
                                   "        self.assertRegex(release, r'WebEvidenceSourceTarget\\s*=\\s*3')\n"
                                   "        self.assertRegex(release, r'WebEvidenceSourceMaximum\\s*=\\s*3')\n"
                                   "        self.assertRegex(release, r'WebComplexEvidenceSourceTarget\\s*=\\s*3')\n"
                                   "        self.assertRegex(release, r'WebComplexEvidenceSourceMaximum\\s*=\\s*3')\n"
                                   "        self.assertRegex(release, r'WebSynthesisEvidenceCharsPerSource\\s*=\\s*4500')\n"
                                   "        self.assertRegex(release, r'WebComplexSynthesisEvidenceCharsPerSource\\s*=\\s*6000')\n"
                                   "        self.assertIn('function Get-StreetWebResearchComplexityPlan', web)\n"
                                   '        self.assertIn("ContextHint=$(if($extended){\'extended\'}else{\'standard\'})", web)\n'
                                   "        self.assertIn('Invoke-StreetSynthesis -PromptPath', web)\n"
                                   "        self.assertIn('-ContextHint $contextHint', web)\n"
                                   "        self.assertNotIn('if($maximumEvidenceSources -gt 5){$maximumEvidenceSources=5}', web)\n"
                                   '\n'
                                   '    def test_web_runtime_proof_checks_selected_turn_context_not_fixed_maximum(self):\n'
                                   "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                   "        self.assertIn('SelectedContextTokens=$turn.SelectedContextTokens', web)\n"
                                   "        self.assertIn('$minimumContext=[int]$synthesis.SelectedContextTokens', web)\n"
                                   "        self.assertNotIn('$minimumContext = [int]$releaseProfile.PreferredContextTokens', web)\n"
                                   "        self.assertIn('selectedContext=', web)\n"
                                   '\n'
                                   '    def test_broad_selftest_understands_adaptive_runtime(self):\n'
                                   "        selftest = read('RUN-STREET-SELF-TEST.ps1')\n"
                                   "        self.assertIn('Adaptive 32K/50K direct task isolation', selftest)\n"
                                   "        self.assertIn('AdaptiveStandardContextTokens', selftest)\n"
                                   "        self.assertIn('AdaptiveExtendedContextTokens', selftest)\n"
                                   "        self.assertNotIn('Fresh 50K direct task isolation + neutral child CWD contract', selftest)\n"
                                   "        self.assertNotIn('required fixed 50K GPU-accelerated runtime', selftest)\n"
                                   '\n'
                                   '\n'
                                   '    def test_runtime_check_treats_32k_as_valid_standard_runtime(self):\n'
                                   "        runtime = read('CHECK-STREET-RUNTIME.ps1')\n"
                                   "        self.assertIn('AdaptiveStandardContextTokens', runtime)\n"
                                   "        self.assertIn('AdaptiveExtendedContextTokens', runtime)\n"
                                   "        self.assertIn('STANDARD32K', runtime)\n"
                                   "        self.assertIn('EXTENDED50K', runtime)\n"
                                   "        self.assertNotIn('The next controller or dashboard-chat turn may load it at the fixed 50K "
                                   "context.', runtime)\n"
                                   "        self.assertNotIn('Context remains fixed at 50K', runtime)\n"
                                   '\n'
                                   '    def test_certified_maximum_remains_50k(self):\n'
                                   "        release = read('lib/ReleaseProfile.ps1')\n"
                                   "        model = read('data/model-profile.default.json')\n"
                                   "        self.assertRegex(release, r'PreferredContextTokens\\s*=\\s*50000')\n"
                                   '        self.assertIn(\'"contextTokens": 50000\', model)\n'
                                   '\n'
                                   "if __name__ == '__main__':\n"
                                   '    unittest.main(verbosity=2)\n',
 'test_v22_3_discovery.py': '"""Source/fixture guards for v22.8; native behavior lives in TEST-STREET-DISCOVERY.ps1."""\n'
                            'import json\n'
                            'import re\n'
                            'import unittest\n'
                            'from pathlib import Path\n'
                            '\n'
                            'ROOT = Path(__file__).resolve().parents[1]\n'
                            '\n'
                            'def read(path):\n'
                            "    return (ROOT / path).read_text(encoding='utf-8-sig')\n"
                            '\n'
                            'class DiscoveryGuards(unittest.TestCase):\n'
                            '    def test_rescue_is_connected_to_real_web_path(self):\n'
                            "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                            "        self.assertNotIn('Get-StreetWebSearchPortfolio -Question $ResearchQuestion -CustomQuery $SearchQuery "
                            "| Select-Object -First 3', web)\n"
                            "        self.assertIn('Get-StreetWebSearchRescueQueryBudget', web)\n"
                            "        self.assertIn('Get-StreetFreshDiscoveryHostCount', web)\n"
                            "        self.assertIn('Search rescue', web)\n"
                            '\n'
                            '    def test_same_host_candidates_survive_until_freshness_filter(self):\n'
                            "        extract = read('RUN-STREET-WEB-RESEARCH.ps1').split('function Get-WebSearchEvidenceSources "
                            "{',1)[1].split('function Get-StreetWebSourceQualityRank',1)[0]\n"
                            "        self.assertNotIn('$seenHosts', extract)\n"
                            "        self.assertNotIn('Select-DistinctHostUrls', extract)\n"
                            "        self.assertIn('$seenUrls', extract)\n"
                            '\n'
                            '    def test_rescue_and_normalization_helpers_exist(self):\n'
                            "        lib = read('lib/NativeStreetResearch.ps1')\n"
                            "        for name in ('Test-StreetWebSearchRescueNeeded', 'Get-StreetFreshDiscoveryHostCount',\n"
                            "                     'Get-StreetSearchRelevanceTerms', 'Test-StreetSearchCandidateRelevance'):\n"
                            "            self.assertIn('function '+name, lib)\n"
                            "        self.assertIn('Test-StreetSearchCandidateRelevance', read('RUN-STREET-WEB-RESEARCH.ps1'))\n"
                            '\n'
                            '    def test_selector_is_operation_local_not_a_stale_global_cache(self):\n'
                            "        lib = read('lib/NativeStreetResearch.ps1')\n"
                            "        selector = lib.split('function Select-StreetCuriositySeedQuestion', 1)[1].split('function "
                            "Get-StreetMissionTopicAreas', 1)[0]\n"
                            "        self.assertIn('-ObjectivePack $objective', selector)\n"
                            "        self.assertIn('New-StreetQuestionNoveltyReference', selector)\n"
                            "        self.assertIn('Test-StreetQuestionNoveltyReference', selector)\n"
                            "        self.assertNotIn('$script:StreetCachedObjective', lib)\n"
                            '\n'
                            '    def test_preserved_evidence_and_model_boundaries(self):\n'
                            "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                            "        release = read('lib/ReleaseProfile.ps1')\n"
                            "        self.assertRegex(release, r'WebEvidenceSourceMinimum\\s*=\\s*2\\b')\n"
                            "        self.assertIn('Test-StreetWebRetirementIndexed', web)\n"
                            "        self.assertIn('WEB_SEARCH_INFRASTRUCTURE', web)\n"
                            "        self.assertIn('SOURCE_POOL_EXHAUSTED', web)\n"
                            "        self.assertRegex(release, r'AdaptiveStandardContextTokens\\s*=\\s*32000')\n"
                            "        self.assertRegex(release, r'AdaptiveExtendedContextTokens\\s*=\\s*50000')\n"
                            '\n'
                            '    def test_large_bank_is_bounded_unique_and_mission_scoped(self):\n'
                            "        d = json.loads(read('data/objectives/law-firm-pricing-profitability/objective.json'))\n"
                            "        q = d['researchQuestionBank']\n"
                            '        self.assertEqual(len(q), 1080)\n'
                            '        self.assertEqual(len({x.strip().casefold() for x in q}), len(q))\n'
                            "        self.assertTrue(all(12 <= len(x) <= 600 and '\\n' not in x for x in q))\n"
                            "        self.assertTrue(all(re.search(d['domainRegex'], x) and re.search(d['leverRegex'], x) for x in q))\n"
                            "        self.assertIn('6-1500', read('lib/ReleaseProfile.ps1'))\n"
                            '\n'
                            '    def test_original_bank_retained_at_front(self):\n'
                            "        d = json.loads(read('data/objectives/law-firm-pricing-profitability/objective.json'))\n"
                            "        self.assertTrue(d['researchQuestionBank'][0].startswith('How'))\n"
                            '        # Old indices stay stable; new module marker is at the additive boundary.\n'
                            "        self.assertGreater(len(d['researchQuestionBank']), 180)\n"
                            "        self.assertTrue(d['researchQuestionBank'][180].startswith('For law-firm pricing,'))\n"
                            '\n'
                            '    def test_focused_and_overnight_native_coverage_wired(self):\n'
                            '        self.assertIn("\'Discovery\'", read(\'tools/TEST-STREET-FOCUSED.ps1\'))\n'
                            "        self.assertIn('TEST-STREET-DISCOVERY.ps1', read('tools/TEST-STREET-FOCUSED.ps1'))\n"
                            "        self.assertIn('TEST-STREET-DISCOVERY.ps1', read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))\n"
                            "        self.assertTrue((ROOT/'tools/TEST-STREET-DISCOVERY.ps1').exists())\n"
                            '\n'
                            '    def test_no_report_is_not_claimed_as_a_report_commit(self):\n'
                            "        self.assertIn('No report produced; topic rotation saved.', read('RUN-STREET-UNATTENDED.ps1'))\n"
                            '\n'
                            "if __name__ == '__main__':\n"
                            '    unittest.main(verbosity=2)\n',
 'test_v22_4_overnight_handoff.py': '"""Source contracts only; native handoff behavior is exercised by TEST-STREET-POST-EXAM.ps1."""\n'
                                    'from pathlib import Path\n'
                                    'import unittest\n'
                                    '\n'
                                    'ROOT = Path(__file__).resolve().parents[1]\n'
                                    'def text(rel):\n'
                                    '    path = ROOT / rel\n'
                                    "    return path.read_text(encoding='utf-8-sig') if path.exists() else ''\n"
                                    '\n'
                                    'class OvernightHandoffGuards(unittest.TestCase):\n'
                                    '    def test_launcher_requests_report_then_learning_without_an_interactive_gate(self):\n'
                                    "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                    "        self.assertIn('-ReportThenLearn', s)\n"
                                    "        self.assertNotIn('choice /c', s.lower())\n"
                                    "        self.assertNotIn('goto RUN_OVERNIGHT', s)\n"
                                    '    def test_gate_requires_complete_current_run_evidence(self):\n'
                                    "        s = text('lib/OvernightHandoff.ps1')\n"
                                    "        for term in ('ExpectedRunId', 'ExpectedRelease', 'missingRequiredStages', "
                                    "'failedStageCount',\n"
                                    "                     'skippedStageCount', 'soakCycleCount', 'stageCount', 'completedAt', 'exitCode',\n"
                                    "                     'timedOut', 'failCount', 'failureRows', 'UNKNOWN_STAGE_STATUS', "
                                    "'DUPLICATE_STAGE'):\n"
                                    '            self.assertIn(term, s)\n'
                                    '    def test_warning_versus_fail_and_explicit_opt_out(self):\n'
                                    "        s = text('lib/OvernightHandoff.ps1')\n"
                                    '        self.assertIn("@(\'PASS\',\'WARN\')", s)\n'
                                    "        self.assertIn('NOT_REQUESTED', s)\n"
                                    "        main = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                    "        self.assertIn('$ReportThenLearn -and -not $NoPostPassWebLearning', main)\n"
                                    "        self.assertIn('$NoPostPassWebLearning = -not [bool]$StartLearningAfterPass', main)\n"
                                    '    def test_reports_open_from_current_run_on_success_failure_or_abort(self):\n'
                                    "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                    "        self.assertGreaterEqual(s.count('Show-OvernightExamReport'), 3)\n"
                                    '        self.assertIn("Join-Path $script:RunRoot \'SUMMARY.txt\'", s)\n'
                                    "        self.assertIn('child warning rows:', s)\n"
                                    "        self.assertIn('Start-PostCertificationWebLearning', s)\n"
                                    "        flow = s[s.index('$final=Write-OvernightFinalSummary'):]\n"
                                    "        self.assertLess(flow.index('Show-OvernightExamReport'), "
                                    "flow.index('Start-PostCertificationWebLearning'))\n"
                                    '    def test_console_child_is_shell_free_and_not_redirected(self):\n'
                                    "        s = text('lib/OvernightHandoff.ps1')\n"
                                    "        self.assertIn('$psi.UseShellExecute=$false', s)\n"
                                    "        self.assertIn('$psi.CreateNoWindow=$false', s)\n"
                                    "        self.assertIn('Get-StreetPowerShellFileArguments', s)\n"
                                    "        self.assertNotIn('$psi.RedirectStandardInput=$true', s)\n"
                                    "        self.assertNotIn('$psi.RedirectStandardOutput=$true', s)\n"
                                    '    def test_learning_outcome_cannot_rewrite_exam_as_a_crash(self):\n'
                                    "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                    "        self.assertIn('EXIT_CODE_UNAVAILABLE', s)\n"
                                    "        self.assertIn('FAILED_TO_START', s)\n"
                                    '        self.assertIn("$script:State.finalStatus -eq \'PASS\'", s)\n'
                                    "        self.assertIn('NOT_STARTED_ACTIVE_WORKFLOW', s)\n"
                                    "        self.assertIn('postPassWebLearning.exitCode', s)\n"
                                    "        self.assertNotIn('-WindowStyle Normal -PassThru', s)\n"
                                    '    def test_native_case_is_required_and_available_from_focused_runner(self):\n'
                                    "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                    "        self.assertIn('04J-POST-EXAM-HANDOFF', s)\n"
                                    "        self.assertIn('TEST-STREET-POST-EXAM.ps1', s)\n"
                                    '        self.assertIn("\'AfterExam\'", text(\'tools/TEST-STREET-FOCUSED.ps1\'))\n'
                                    "        self.assertIn('Get-StreetOvernightHandoffDecision', text('tools/TEST-STREET-POST-EXAM.ps1'))\n"
                                    '    def test_question_approval_is_not_silently_inserted_into_learning(self):\n'
                                    "        for p in ('lib/LearningLoop.ps1', 'RUN-STREET-UNATTENDED.ps1'):\n"
                                    "            self.assertNotIn('RequireQuestionApproval', text(p))\n"
                                    '\n'
                                    "if __name__ == '__main__':\n"
                                    '    unittest.main(verbosity=2)\n',
 'test_v22_5_overnight_repair.py': 'from pathlib import Path\n'
                                   'import re\n'
                                   'import unittest\n'
                                   '\n'
                                   'ROOT = Path(__file__).resolve().parents[1]\n'
                                   'def text(rel):\n'
                                   "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                   '\n'
                                   'class OvernightRepairContracts(unittest.TestCase):\n'
                                   '    def test_unsafe_prerequisite_is_a_valid_skip_classification(self):\n'
                                   "        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                   '        m = re.search(r"ValidateSet\\(([^)]*)\\)\\]\\[string\\]\\$ClassificationReason", s)\n'
                                   '        self.assertIsNotNone(m)\n'
                                   '        self.assertIn("\'UNSAFE_PREREQUISITE\'", m.group(1))\n'
                                   '\n'
                                   '    def test_web_complexity_does_not_wrap_generic_list_directly(self):\n'
                                   "        s = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                   "        block = s[s.index('function Get-StreetWebResearchComplexityPlan'):s.index('function "
                                   "Get-FetchFailureDetail')]\n"
                                   "        self.assertNotIn('Dimensions=@($hits)', block)\n"
                                   "        self.assertRegex(block, r'Dimensions=@\\(\\$hits\\s*\\|\\s*ForEach-Object')\n"
                                   '\n'
                                   '    def test_static_live_screen_guard_accepts_current_same_console_runner(self):\n'
                                   "        s = text('RUN-STREET-SELF-TEST.ps1')\n"
                                   '        self.assertIn("$dashboardText -match \'Invoke-StreetPowerShellFile\'", s)\n'
                                   '        self.assertNotIn("$dashboardText -match \'DirectConsole\'", s)\n'
                                   '\n'
                                   '    def test_static_logging_guard_allows_operator_only_controllers(self):\n'
                                   "        s = text('RUN-STREET-SELF-TEST.ps1')\n"
                                   '        '
                                   'self.assertIn("$operatorOnlyControllers=@(\'RUN-STREET-REGULAR-CYCLE.ps1\',\'RUN-STREET-SOLO-LOOP.ps1\')", '
                                   's)\n'
                                   '        self.assertIn("Write-StreetOperatorLog", s)\n'
                                   '\n'
                                   '    def test_python_regressions_run_through_result_file_helper(self):\n'
                                   "        parent = text('tools/TEST-STREET-PYTHON.ps1')\n"
                                   "        child = text('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')\n"
                                   "        self.assertIn('RUN-STREET-PYTHON-REGRESSION-CHILD.ps1', parent)\n"
                                   "        self.assertIn('resultPath', parent)\n"
                                   "        self.assertIn('Stop-StreetPortableOwnedProcess', parent)\n"
                                   "        self.assertNotIn('$psi.FileName=[string]$python.Path', parent)\n"
                                   "        self.assertIn('& $PythonPath @pythonArguments', child)\n"
                                   "        self.assertIn('$LASTEXITCODE', child)\n"
                                   "        self.assertIn('Write-StreetJsonAtomic', child)\n"
                                   '\n'
                                   '    def test_python_failure_summary_includes_stderr_excerpt(self):\n'
                                   "        s = text('tools/TEST-STREET-PYTHON.ps1')\n"
                                   "        self.assertIn('stderrExcerpt', s)\n"
                                   "        self.assertIn('Interpreter=', s)\n"
                                   '\n'
                                   '    def test_schema_stage_is_read_only_and_has_a_bounded_outer_ceiling(self):\n'
                                   "        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                   "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                   '        m = re.search(r"StageName \'04C-INSTALLED-SCHEMA-POLICY\'.*?-TimeoutMinutes (\\d+)", '
                                   'overnight)\n'
                                   '        self.assertIsNotNone(m)\n'
                                   '        self.assertGreaterEqual(int(m.group(1)), 5)\n'
                                   '        self.assertLessEqual(int(m.group(1)), 15)\n'
                                   '        block = re.search(r"\'Schema\'\\s*\\{(?P<body>.*?)\\n\\s*\\}\\s*\\n\\s*\'Portability\'", '
                                   'focused, re.S)\n'
                                   '        self.assertIsNotNone(block)\n'
                                   "        self.assertNotIn('Sync-StreetAdvisoryAgentContextProfile', block.group('body'))\n"
                                   '        self.assertNotIn("@(\'config\',\'validate\')", block.group(\'body\'))\n'
                                   "        self.assertIn('-DeferGatewayReload', block.group('body'))\n"
                                   "        self.assertIn('Test-StreetConfigModelRoute', block.group('body'))\n"
                                   '\n'
                                   '    def test_focused_runner_has_native_overnight_repair_stage(self):\n'
                                   "        s = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                   '        self.assertIn("\'OvernightRepair\'", s)\n'
                                   '        self.assertIn("TEST-STREET-PYTHON.ps1", s)\n'
                                   '        self.assertIn("v20_4_comprehensive_regressions.py", s)\n'
                                   '        self.assertIn("test_v24_9_overnight_exam_repair.py", s)\n'
                                   '        self.assertIn("TEST-STREET-SOURCE-GATE.ps1", s)\n'
                                   '        self.assertIn("RUN-STREET-SELF-TEST.ps1", s)\n'
                                   '        self.assertIn("TEST-STREET-DISCOVERY.ps1", s)\n'
                                   '        self.assertIn("TEST-STREET-RELIABILITY-CHAOS.ps1", s)\n'
                                   '        self.assertIn("TEST-STREET-ENDURANCE.ps1", s)\n'
                                   '        self.assertIn("TEST-STREET-V25.0-HARDENING.ps1", s)\n'
                                   '        self.assertIn("OVERNIGHT_REPAIR", s)\n'
                                   '\n'
                                   '    def test_readme_has_exact_current_release_heading(self):\n'
                                   "        first = text('README.md').splitlines()[0]\n"
                                   "        self.assertEqual(first, '# Street Advisory Core v25.9')\n"
                                   '\n'
                                   "if __name__ == '__main__':\n"
                                   '    unittest.main(verbosity=2)\n',
 'test_v22_6_audit.py': '"""Package-contract guards. Native semantics live in TEST-STREET-AUDIT.ps1."""\n'
                        'import json\n'
                        'import re\n'
                        'import unittest\n'
                        'from pathlib import Path\n'
                        '\n'
                        'ROOT = Path(__file__).resolve().parents[1]\n'
                        "def read(name): return (ROOT / name).read_text(encoding='utf-8-sig')\n"
                        '\n'
                        'class AuditContracts(unittest.TestCase):\n'
                        '    def test_neutral_default_preserves_identity_and_scope(self):\n'
                        "        p = json.loads(read('data/learner-profile.default.json'))\n"
                        "        self.assertEqual(p['displayName'], 'Learner')\n"
                        "        self.assertEqual(p['agentId'], 'street')\n"
                        "        self.assertEqual(p['compatibilityRoleKey'], 'street')\n"
                        "        self.assertEqual(p['objectiveId'], 'law-firm-pricing-profitability')\n"
                        '\n'
                        '    def test_role_aliases_and_neutral_labels(self):\n'
                        "        s = read('lib/ReleaseProfile.ps1')\n"
                        "        block = s[s.index('function Get-StreetAdvisoryRoleDisplayName'):s.index('function "
                        "Get-StreetAdvisoryAgentEfficiencyProfile')]\n"
                        '        for item in ("\'student\'", "\'judge\'", "\'manager\'", "return \'Judge\'", "return \'Manager\'"):\n'
                        '            self.assertIn(item, block)\n'
                        "        self.assertIn('ConfiguredDisplayName=', s)\n"
                        '\n'
                        '    def test_managed_default_identity_has_no_forced_character(self):\n'
                        "        s = read('lib/AgentContextProfile.ps1')\n"
                        "        self.assertNotIn('You are Louis,', s)\n"
                        "        self.assertNotIn('You are Caine,', s)\n"
                        "        self.assertNotIn('use Louis-the-cat personality', s)\n"
                        "        self.assertNotIn('use an energetic digital-circus-style ringmaster personality', s)\n"
                        "        self.assertIn('Get-StreetAdvisoryRoleDisplayName', s)\n"
                        '\n'
                        '    def test_broad_selftest_uses_new_names_not_old_characters(self):\n'
                        "        s=read('RUN-STREET-SELF-TEST.ps1')\n"
                        '        self.assertIn("$defaultTemplate.DisplayName -eq \'Learner\'",s)\n'
                        '        self.assertNotIn("$louisChat -match \'(?i)Louis the cat|top-cat\'",s)\n'
                        '        self.assertNotIn("$caineChat -match \'(?i)ringmaster|digital-circus\'",s)\n'
                        "        self.assertIn('04K-RELEASE-AUDIT',read('lib/OvernightHandoff.ps1'))\n"
                        '\n'
                        '    def test_json_atomic_does_not_enumerate_collections(self):\n'
                        "        s = read('lib/AtomicFiles.ps1')\n"
                        "        b = s[s.index('function Write-StreetJsonAtomic'):s.index('function Write-StreetPreservedUtf8NoBom')]\n"
                        "        self.assertIn('ConvertTo-Json -InputObject $Object', b)\n"
                        "        self.assertNotIn('$Object|ConvertTo-Json', b)\n"
                        '\n'
                        '    def test_python_evidence_is_nonce_bound_and_not_coerced_to_success(self):\n'
                        "        s = read('tools/TEST-STREET-PYTHON.ps1')\n"
                        "        self.assertIn('Assert-StreetPythonChildResult', s)\n"
                        "        self.assertIn('ExpectedRequestId', s)\n"
                        "        self.assertIn('Get-StreetPythonExecutedEvidence', s)\n"
                        "        self.assertNotIn('$exitCode=[int]$child.exitCode', s)\n"
                        "        self.assertNotIn('human-readable test count was unavailable', s)\n"
                        '\n'
                        '    def test_python_logs_are_bounded_before_read(self):\n'
                        "        s=read('tools/TEST-STREET-PYTHON.ps1')\n"
                        "        self.assertIn('Read-StreetBoundedTestLog', s)\n"
                        "        helper=read('lib/TestEvidence.ps1')\n"
                        "        self.assertLess(helper.index('.Length -gt $MaximumBytes'),helper.index('[IO.File]::ReadAllText'))\n"
                        '\n'
                        '    def test_child_resets_exit_code_and_echoes_request_id(self):\n'
                        "        s=read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')\n"
                        "        self.assertIn('$global:LASTEXITCODE=$null', s)\n"
                        "        self.assertIn('requestId=', s)\n"
                        "        self.assertIn('PYTHONIOENCODING', s)\n"
                        '\n'
                        '    def test_same_console_never_defaults_missing_exit_to_zero(self):\n'
                        "        s=read('lib/HostAdapter.ps1')\n"
                        "        b=s[s.index('function Invoke-StreetPowerShellFile'):s.index('function ConvertTo-StreetNativeArgument')]\n"
                        "        self.assertNotIn('if($null -eq $LASTEXITCODE){0}', b)\n"
                        "        self.assertIn('EXIT_CODE_UNAVAILABLE', b)\n"
                        "        self.assertIn('$global:LASTEXITCODE=$null', b)\n"
                        '\n'
                        '    def test_primary_log_leaf_checked_before_opening(self):\n'
                        "        s=read('lib/RuntimeTelemetry.ps1')\n"
                        "        b=s[s.index('function Start-StreetOperatorLogSession'):s.index('function Get-StreetRuntimeRoot')]\n"
                        "        self.assertIn('Assert-StreetOperatorLogTarget', b)\n"
                        "        self.assertIn('Get-StreetOperatorLogMutexName', b)\n"
                        '\n'
                        '    def test_latest_reports_and_context_viewer_integrated(self):\n'
                        "        s=read('Street-Advisory-Dashboard.ps1')\n"
                        "        self.assertIn('Show-StreetReportContextStatus', s)\n"
                        "        self.assertIn('[V] Reports / context', s)\n"
                        '        self.assertIn("-Label \'JUDGE\'",s)\n'
                        '        self.assertIn("-Label \'MANAGER\'",s)\n'
                        '\n'
                        '    def test_native_audit_and_focused_stage_exist(self):\n'
                        "        self.assertTrue((ROOT/'tools/TEST-STREET-AUDIT.ps1').is_file())\n"
                        '        self.assertIn("\'Audit\'",read(\'tools/TEST-STREET-FOCUSED.ps1\'))\n'
                        '\n'
                        '    def test_safety_policy_not_reduced(self):\n'
                        "        s=read('lib/ReleaseProfile.ps1')\n"
                        "        for key,val in [('PreferredContextTokens',50000),('AdaptiveStandardContextTokens',32000),\n"
                        "                        ('WebEvidenceSourceMinimum',2),('LouisDeepAuditHours',24),\n"
                        "                        ('CaineDeepAuditHours',72),('DeepAuditFailureRetryHours',6)]:\n"
                        "            self.assertRegex(s,rf'\\b{key}\\s*=\\s*{val}\\b')\n"
                        '        '
                        "self.assertEqual(len(json.loads(read('data/objectives/law-firm-pricing-profitability/objective.json'))['researchQuestionBank']),1080)\n"
                        '\n'
                        "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v22_7_evolution.py': '"""Integration source guards. Behavioral store tests live in the three companion suites.\n'
                            '\n'
                            'These checks assert wiring only, not PowerShell execution or model correctness.\n'
                            '"""\n'
                            'import hashlib\n'
                            'import json\n'
                            'import os\n'
                            'from pathlib import Path\n'
                            'import re\n'
                            'import unittest\n'
                            '\n'
                            "ROOT = Path(os.environ.get('STREET_AUDIT_SOURCE_ROOT', Path(__file__).resolve().parents[1]))\n"
                            'def source(relative):\n'
                            "    return (ROOT / relative).read_text(encoding='utf-8-sig')\n"
                            'def function(relative, name):\n'
                            '    text = source(relative)\n'
                            "    start = text.index('function ' + name + ' {')\n"
                            "    end = text.find('\\nfunction ', start + 1)\n"
                            '    return text[start:] if end < 0 else text[start:end]\n'
                            '\n'
                            'class EvolutionConnections(unittest.TestCase):\n'
                            '    def test_builtin_bank_stays_1080_and_not_generated_by_reviewers(self):\n'
                            "        raw = json.loads(source('data/objectives/law-firm-pricing-profitability/objective.json'))\n"
                            "        questions = raw['researchQuestionBank']\n"
                            '        self.assertEqual(len(questions), 1080)\n'
                            '        self.assertEqual(len(set(questions)), 1080)\n'
                            "        body = function('lib/NativeStreetResearch.ps1', 'Get-StreetMissionResearchQuestionBank')\n"
                            "        self.assertIn('Get-StreetApprovedQuestionTexts', body)\n"
                            "        self.assertNotIn('WriteAllText', body)\n"
                            '\n'
                            '    def test_stable_helpers_and_pdf_queue_survive_web_extraction(self):\n'
                            "        text = source('lib/LearningLoop.ps1')\n"
                            '        for name in '
                            "('Get-NextStreetPendingSection','Test-StreetPeriodicManagerReviewDue','Invoke-StreetWebLearningCycle','Invoke-StreetLearningCycle'):\n"
                            "            self.assertEqual(len(re.findall(r'(?m)^function '+name+r'\\s*\\{', text)), 1)\n"
                            '        self.assertIn("\'PendingWeb.ps1\'", text)\n'
                            '\n'
                            '    def test_checkpoint_dispatch_precedes_discovery(self):\n'
                            "        body = function('lib/LearningLoop.ps1','Invoke-StreetWebLearningCycle')\n"
                            "        self.assertLess(body.index('return Complete-StreetPendingWebReview'), body.index('$questionBank='))\n"
                            "        self.assertLess(body.index('-Action create'),body.index('$run=Invoke-StreetLearningNative'))\n"
                            '        self.assertIn("$PeerNoteId=[string]$work.peerNoteId",body)\n'
                            "        self.assertIn('sourceManifest.researchQuestion -cne $question',body)\n"
                            '\n'
                            '    def test_rejection_not_counted_as_web_success(self):\n'
                            "        body = function('lib/LearningLoop.ps1','Invoke-StreetLearningCycle')\n"
                            '        '
                            'self.assertLess(body.index(\'$webOutcome=Invoke-StreetWebLearningCycle\'),body.index("\'REVIEW_REJECTED\'"))\n'
                            "        controller=source('RUN-STREET-UNATTENDED.ps1')\n"
                            "        self.assertIn('review-rejected-no-acceptance',controller)\n"
                            "        self.assertIn('Report preserved but not accepted',controller)\n"
                            '\n'
                            '    def test_revision_stages_new_file_before_pointer_advance(self):\n'
                            "        text=source('lib/PendingWeb.ps1')\n"
                            "        self.assertIn('street-report-revision-1.md',text)\n"
                            "        self.assertIn('activeLearnerFile=$revisionRelative',text)\n"
                            "        self.assertLess(text.index('Write-StreetPreservedText -Path $streetPath'),text.index('-Status "
                            "\\'learner-complete\\''))\n"
                            '        self.assertIn("\'ready-to-commit\'",text)\n'
                            "        self.assertIn('workId -ceq [string]$Work.id',text)\n"
                            '\n'
                            '    def test_pending_peer_work_requires_both_local_gates(self):\n'
                            "        text=source('lib/PendingWeb.ps1')\n"
                            '        self.assertIn("-SessionLabel \'peer-manager-final-review\'",text)\n'
                            "        self.assertIn('-EnforceHardTruthFailureConsistency',text)\n"
                            "        self.assertIn('Write-StreetAcceptedKnowledgeCapsule',text)\n"
                            "        self.assertIn('managerGate=[string]$Work.details.managerGate',text)\n"
                            "        self.assertIn('evidenceHosts=[int]$distinctSourceHostCount',text)\n"
                            '\n'
                            '    def test_solo_modes_never_schedule_new_reviewers(self):\n'
                            "        solo=source('RUN-STREET-SOLO-LOOP.ps1')\n"
                            "        self.assertNotIn('Invoke-StreetLearningEvolutionIfDue',solo)\n"
                            "        self.assertNotIn('Invoke-StreetQuestionReviewBatch',solo)\n"
                            "        maintenance=function('lib/LearningEvolution.ps1','Invoke-StreetLearningEvolutionIfDue')\n"
                            "        self.assertIn('interval_hours=24',maintenance)\n"
                            "        self.assertIn('interval_hours=6',maintenance)\n"
                            "        self.assertIn('STREET_ADVISORY_GOVERNED_LEARNING',maintenance)\n"
                            '\n'
                            '    def test_peer_external_query_uses_preexisting_candidate_only(self):\n'
                            "        body=function('lib/LearningEvolution.ps1','Invoke-StreetNextPeerResearch')\n"
                            "        self.assertIn('Resolve-StreetPeerQuestionSelection',body)\n"
                            "        self.assertIn('.ResearchQuestionBank',body)\n"
                            "        self.assertIn('-QuestionOverride ([string]$question)',body)\n"
                            "        self.assertNotIn('-QuestionOverride $lead',body)\n"
                            "        selection=function('lib/LearningEvolution.ps1','Resolve-StreetPeerQuestionSelection')\n"
                            "        self.assertIn('return [string]$Candidates[$indices[0]-1]',selection)\n"
                            '\n'
                            '    def test_replica_governance_is_not_blind_file_overwrite(self):\n'
                            "        text=source('lib/PortableSync.ps1')\n"
                            "        self.assertIn('learning/evolution',text)\n"
                            "        self.assertIn('merge_from',text)\n"
                            "        self.assertIn('EvolutionConflicts=',text)\n"
                            "        self.assertIn('(?:work-journal|evolution)',text)\n"
                            '\n'
                            '    def test_overlapping_review_approvals_keep_expected_version_and_hash(self):\n'
                            "        text=function('lib/LearningEvolution.ps1','Invoke-StreetQuestionReviewBatch')\n"
                            '        for fragment in '
                            '(\'expected_version=[int]$entry.version\',\'expected_hash=[string]$entry.payloadHash\',"foreach($role in '
                            '@(\'judge\',\'manager\'))"):\n'
                            '            self.assertIn(fragment,text)\n'
                            "        self.assertIn('proposal remains pending',source('lib/LearningEvolution.ps1'))\n"
                            '\n'
                            '    def test_native_coverage_is_required_by_focused_and_overnight(self):\n'
                            "        native=source('tools/TEST-STREET-EVOLUTION.ps1')\n"
                            '        self.assertEqual(len(re.findall(r"(?m)^    Test-Evolution \'",native)),31)\n'
                            "        focused=source('tools/TEST-STREET-FOCUSED.ps1')\n"
                            '        self.assertIn("$Stage=@(\'FinalCandidateFast\')",focused)\n'
                            '        self.assertIn("\'Evolution\'",focused)\n'
                            '        self.assertIn("TEST-STREET-EVOLUTION.ps1",focused)\n'
                            "        self.assertIn('[int]$evolutionObj.passCount -ne 31',focused)\n"
                            "        for relative in ('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1','lib/OvernightHandoff.ps1'):\n"
                            "            self.assertIn('04L-EVOLUTION-RESUME',source(relative))\n"
                            '\n'
                            '    def test_native_ci_declares_both_windows_shells(self):\n'
                            "        ci=source('.github/workflows/native-release-gate.yml')\n"
                            "        self.assertIn('shell: [powershell, pwsh]',ci)\n"
                            "        self.assertIn('TEST-STREET-EVOLUTION.ps1',ci)\n"
                            "        self.assertIn('TEST-STREET-PYTHON.ps1',ci)\n"
                            '\n'
                            '    def test_log_retention_is_restricted_to_generated_logs(self):\n'
                            "        text=source('lib/LogRetention.ps1')\n"
                            '        self.assertIn("@(\'.txt\',\'.jsonl\')",text)\n'
                            "        self.assertIn('$_.Name -cmatch $pattern',text)\n"
                            "        self.assertNotIn('-Recurse',text)\n"
                            "        self.assertIn('[IO.File]::Move($Path,$destination)',text)\n"
                            '\n'
                            '    def test_measurements_are_scoped_and_not_called_exact_tokenization(self):\n'
                            "        text=source('lib/RoleRunner.ps1')\n"
                            "        for field in ('learnerScope=','contextEstimateMethod=','exactTokenCountAvailable=$false'):\n"
                            '            self.assertIn(field,text)\n'
                            "        self.assertIn('SOURCE-COVERAGE.json',source('RUN-STREET-WEB-RESEARCH.ps1'))\n"
                            "        self.assertIn('upstreamCompleteness=',source('lib/EvidenceCoverage.ps1'))\n"
                            '\n'
                            '    def test_assessment_expected_answers_never_go_to_model(self):\n'
                            "        text=source('tools/TEST-STREET-EXPERTISE.ps1')\n"
                            "        self.assertIn('-Prompt ([string]$case.prompt)',text)\n"
                            "        self.assertNotIn('$case.expectedNumbers',text)\n"
                            "        self.assertNotIn('Write-StreetAcceptedKnowledgeCapsule',text)\n"
                            '        self.assertIn("\'dashboard/evaluations\'",text)\n'
                            '\n'
                            "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v22_8_windows_evolution_fix.py': '"""Regression guards for Windows governed-learning transport and neutral role display."""\n'
                                        'from pathlib import Path\n'
                                        'import re\n'
                                        'import unittest\n'
                                        '\n'
                                        'ROOT = Path(__file__).resolve().parents[1]\n'
                                        "def read(rel): return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                        'def func(rel, name):\n'
                                        '    text = read(rel)\n'
                                        "    start = text.index('function ' + name + ' {')\n"
                                        "    end = text.find('\\nfunction ', start + 1)\n"
                                        '    return text[start:] if end < 0 else text[start:end]\n'
                                        '\n'
                                        'class V228WindowsEvolutionFix(unittest.TestCase):\n'
                                        '    def test_python_launcher_resolution_is_runtime_proven(self):\n'
                                        "        body = func('lib/HostAdapter.ps1','Get-StreetPythonCommand')\n"
                                        "        self.assertIn('Invoke-StreetPythonCandidateProbe', body)\n"
                                        "        self.assertNotIn('GetFileNameWithoutExtension', body)\n"
                                        '        self.assertNotIn("if($name -eq \'py\'){$prefix=@(\'-3\')}", body)\n'
                                        '\n'
                                        '    def test_bare_price_is_a_valid_law_firm_pricing_lever(self):\n'
                                        "        body = func('lib/NativeStreetResearch.ps1','Test-StreetDirectPricingEconomicsText')\n"
                                        '        self.assertRegex(body, r"pric\\(\\?:e\\|ed\\|ing\\)")\n'
                                        '\n'
                                        '    def test_pending_review_normalizes_minimum_state_shape(self):\n'
                                        "        body = func('lib/PendingWeb.ps1','Complete-StreetPendingWebReview')\n"
                                        "        for prop in ('nextWebQuestion','webReports','webCycleCount','recentWebQuestions'):\n"
                                        '            self.assertIn(prop, body)\n'
                                        "        self.assertIn('Add-Member', body)\n"
                                        '\n'
                                        '    def test_operator_runtime_uses_neutral_display_names(self):\n'
                                        "        dash = read('Street-Advisory-Dashboard.ps1')\n"
                                        '        self.assertNotIn("idle - no monitored learner/Louis/Caine model turn is active", dash)\n'
                                        '        history = re.search(r"\\$avgText=.*?\\n\\s*Write-Host \\(\'History : \'", dash, re.S)\n'
                                        '        self.assertIsNotNone(history)\n'
                                        "        self.assertIn('Get-StreetAdvisoryAgentDisplayName', history.group(0))\n"
                                        '\n'
                                        "if __name__ == '__main__': unittest.main(verbosity=2)\n",
 'test_v22_9_operator_chat_workload.py': '"""Regression contracts for v23.0 operator workload and OpenClaw chat UI."""\n'
                                         'from pathlib import Path\n'
                                         'import re\n'
                                         'import unittest\n'
                                         '\n'
                                         'ROOT = Path(__file__).resolve().parents[1]\n'
                                         "def read(rel): return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                         'def func(rel, name):\n'
                                         '    text=read(rel)\n'
                                         "    start=text.index('function '+name+' {')\n"
                                         "    end=text.find('\\nfunction ', start+1)\n"
                                         '    return text[start:] if end < 0 else text[start:end]\n'
                                         '\n'
                                         'class OperatorChatWorkload(unittest.TestCase):\n'
                                         '    def test_operator_workload_library_exists_and_is_read_only(self):\n'
                                         "        self.assertTrue((ROOT/'lib/OperatorWorkload.ps1').is_file())\n"
                                         "        body=func('lib/OperatorWorkload.ps1','Get-StreetOperatorWorkloadStatus')\n"
                                         "        self.assertIn('Get-StreetPendingWebWork',body)\n"
                                         "        self.assertIn('Get-StreetEvolutionSnapshot',body)\n"
                                         '        self.assertIn("\'learner-complete\'",body)\n'
                                         '        self.assertIn("\'awaiting-louis\'",body)\n'
                                         '        self.assertIn("\'awaiting-louis-recheck\'",body)\n'
                                         '        self.assertIn("\'awaiting-judge\'",body)\n'
                                         '        self.assertIn("\'awaiting-manager\'",body)\n'
                                         "        self.assertNotIn('Save-StreetLearningState',body)\n"
                                         "        self.assertNotIn('Invoke-StreetAdvisoryAgentTurn',body)\n"
                                         '\n'
                                         '    def test_manager_waiting_is_not_reports_minus_manager_reviews(self):\n'
                                         "        body=func('lib/OperatorWorkload.ps1','Get-StreetOperatorWorkloadStatus')\n"
                                         "        self.assertNotRegex(body,r'LearnerProduced\\s*-\\s*ManagerReviewed')\n"
                                         "        self.assertNotRegex(body,r'webCycleCount\\s*-\\s*managerReviewCount')\n"
                                         "        self.assertIn('ManagerWaiting',body)\n"
                                         "        self.assertIn('peerNoteId',body)\n"
                                         '\n'
                                         '    def test_dashboard_shows_workload_and_chat_entries(self):\n'
                                         "        dash=read('Street-Advisory-Dashboard.ps1')\n"
                                         '        self.assertIn("-Label \'WORKLOAD\'",dash)\n'
                                         '        self.assertIn("-Label \'Q BANK\'",dash)\n'
                                         "        self.assertIn('[AC] Agent chat',dash)\n"
                                         "        self.assertIn('[OC] Open OpenClaw',dash)\n"
                                         '        self.assertIn("\'AC\'{",dash)\n'
                                         '        self.assertIn("\'OC\'{",dash)\n'
                                         "        self.assertIn('Show-StreetAgentChatMenu',dash)\n"
                                         "        self.assertIn('Open-StreetOpenClawDashboard',dash)\n"
                                         '\n'
                                         '    def test_openclaw_dashboard_uses_json_machine_interface(self):\n'
                                         "        body=func('lib/HostAdapter.ps1','Get-StreetOpenClawDashboardConnection')\n"
                                         '        self.assertIn("\'dashboard\'",body)\n'
                                         '        self.assertIn("\'--json\'",body)\n'
                                         "        self.assertIn('browserUrl',body)\n"
                                         "        self.assertIn('ConvertFrom-Json',body)\n"
                                         "        self.assertIn('WaitForExit',body)\n"
                                         "        self.assertIn('ExitCode',body)\n"
                                         '        self.assertIn("\'^https?$\'",body)\n'
                                         "        self.assertNotIn('18789',body)\n"
                                         '\n'
                                         '    def test_openclaw_web_handoff_can_target_agent_chat_without_hardcoded_origin(self):\n'
                                         "        body=func('lib/HostAdapter.ps1','Open-StreetOpenClawDashboard')\n"
                                         "        self.assertIn('[string]$AgentId',body)\n"
                                         "        self.assertIn('/chat/',body)\n"
                                         "        self.assertIn('EscapeDataString',body)\n"
                                         "        self.assertIn('browserUrl',body)\n"
                                         "        self.assertNotIn('127.0.0.1:18789',body)\n"
                                         '\n'
                                         '    def test_openclaw_web_handoff_does_not_log_browser_secret(self):\n'
                                         "        body=func('lib/HostAdapter.ps1','Open-StreetOpenClawDashboard')\n"
                                         "        self.assertIn('Open-StreetHostUri',body)\n"
                                         "        self.assertNotIn('Write-StreetOperatorLog',body)\n"
                                         "        self.assertNotIn('browserUrl)',body.replace('[string]$connection.browserUrl',''))\n"
                                         '\n'
                                         '    def test_chat_menu_preserves_existing_terminal_personality_path(self):\n'
                                         "        body=func('Street-Advisory-Dashboard.ps1','Show-StreetAgentChatMenu')\n"
                                         "        self.assertIn('Invoke-Chat',body)\n"
                                         "        self.assertIn('Open-StreetOpenClawDashboard',body)\n"
                                         "        for role in ('Learner','Judge','Manager'):\n"
                                         '            self.assertIn(role,body)\n'
                                         '\n'
                                         '    def test_release_identity_is_v22_9(self):\n'
                                         "        release=read('lib/ReleaseProfile.ps1')\n"
                                         '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'",release)\n'
                                         '\n'
                                         '    def test_focused_operator_stage_is_offline_and_wired(self):\n'
                                         "        self.assertTrue((ROOT/'tools/TEST-STREET-OPERATOR.ps1').is_file())\n"
                                         "        focused=read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                         '        self.assertIn("\'Operator\'",focused)\n'
                                         '        self.assertIn("[string[]]$Stage=@(\'FinalCandidateFast\')",focused)\n'
                                         "        self.assertIn('TEST-STREET-OPERATOR.ps1',focused)\n"
                                         "        self.assertIn('test_v22_9_operator_chat_workload.py',focused)\n"
                                         '\n'
                                         '    def test_context_and_model_defaults_unchanged(self):\n'
                                         "        release=read('lib/ReleaseProfile.ps1')\n"
                                         '        for key,val in '
                                         "[('AdaptiveStandardContextTokens',32000),('PreferredContextTokens',50000)]:\n"
                                         "            self.assertRegex(release,rf'\\b{key}\\s*=\\s*{val}\\b')\n"
                                         "        model=read('data/model-profile.default.json')\n"
                                         "        self.assertNotIn('temperature',model.lower())\n"
                                         "        self.assertNotIn('top_p',model.lower())\n"
                                         '\n'
                                         '    def test_changed_runtime_paths_avoid_args_automatic_variable_assignments(self):\n'
                                         '        for rel in '
                                         "('Street-Advisory-Dashboard.ps1','RUN-STREET-WEB-RESEARCH.ps1','tools/RUN-STREET-UPGRADE-REHEARSAL.ps1'):\n"
                                         "            self.assertNotRegex(read(rel), r'(?im)^\\s*\\$args\\s*=', rel)\n"
                                         '\n'
                                         '    def test_upgrade_rehearsal_uses_central_runtime_proven_python_resolver(self):\n'
                                         "        body=func('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1','Get-CertPython')\n"
                                         "        self.assertIn('Get-StreetPythonCommand', body)\n"
                                         "        self.assertNotIn('resolvedBase', body)\n"
                                         '        self.assertNotRegex(body, r"-ieq\\s*\'py\'")\n'
                                         '\n'
                                         '    def test_dashboard_manual_review_wording_uses_neutral_role_names(self):\n'
                                         "        text=read('Street-Advisory-Dashboard.ps1')\n"
                                         "        for phrase in ('Louis review failed','Caine review failed','Caine may independently "
                                         "review','-> Louis chain','/Louis chain'):\n"
                                         '            self.assertNotIn(phrase, text)\n'
                                         '\n'
                                         '    def test_public_openclaw_handoff_result_does_not_return_bootstrap_url(self):\n'
                                         "        body=func('lib/HostAdapter.ps1','Open-StreetOpenClawDashboard')\n"
                                         "        self.assertNotIn('Connection=$connection', body)\n"
                                         "        self.assertNotRegex(body, r'return[^\\n]*browserUrl')\n"
                                         '\n'
                                         '    def test_openclaw_discovery_errors_do_not_echo_cli_stderr_urls_or_tokens(self):\n'
                                         "        body=func('lib/HostAdapter.ps1','Get-StreetOpenClawDashboardConnection')\n"
                                         '        self.assertNotIn("+$stderr.Trim()", body.replace(\' \',\'\'))\n'
                                         "        self.assertIn('OpenClaw dashboard exited', body)\n"
                                         '\n'
                                         "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v23_0_runtime_hardening.py': '"""Release-blocking guards for v23.0 Python/runtime and package hardening."""\n'
                                    'from pathlib import Path\n'
                                    'import re\n'
                                    'import unittest\n'
                                    '\n'
                                    'ROOT = Path(__file__).resolve().parents[1]\n'
                                    '\n'
                                    'def read(rel):\n'
                                    "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                    '\n'
                                    'def func(rel, name):\n'
                                    '    text = read(rel)\n'
                                    "    start = text.index('function ' + name + ' {')\n"
                                    "    end = text.find('\\nfunction ', start + 1)\n"
                                    '    return text[start:] if end < 0 else text[start:end]\n'
                                    '\n'
                                    'class V230RuntimeHardening(unittest.TestCase):\n'
                                    '    def test_release_identity_is_v23_0(self):\n'
                                    '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read(\'lib/ReleaseProfile.ps1\'))\n'
                                    '\n'
                                    '    def test_python_resolution_is_runtime_proven_not_filename_guessed(self):\n'
                                    "        body = func('lib/HostAdapter.ps1', 'Get-StreetPythonCommand')\n"
                                    "        self.assertIn('Invoke-StreetPythonCandidateProbe', body)\n"
                                    "        self.assertNotIn('GetFileNameWithoutExtension', body)\n"
                                    '        self.assertNotRegex(body, r"-ieq\\s*\'py\'")\n'
                                    "        probe = func('lib/HostAdapter.ps1', 'Invoke-StreetPythonCandidateProbe')\n"
                                    "        self.assertIn('Diagnostics.ProcessStartInfo', probe)\n"
                                    "        self.assertIn('STREET_PY_EXECUTABLE=', probe)\n"
                                    '        self.assertNotIn("@(@(),@(\'-3\'))", body.replace(\' \', \'\'))\n'
                                    '        self.assertIn("foreach($probeMode in @(\'plain\',\'py3\'))", body)\n'
                                    '        self.assertIn("if($probeMode -eq \'py3\')", body)\n'
                                    "        self.assertIn('WaitForExit', probe)\n"
                                    '\n'
                                    '    def test_learning_python_discovery_delegates_to_host_adapter(self):\n'
                                    "        body = func('lib/LearningLoop.ps1', 'Get-StreetLearningPython')\n"
                                    "        self.assertIn('Get-StreetPythonCommand', body)\n"
                                    '        self.assertNotIn("@(\'python\',\'python3\',\'py\')", body.replace(\' \', \'\'))\n'
                                    '\n'
                                    '    def test_governed_learning_has_real_transport_preflight(self):\n'
                                    "        body = func('lib/LearningEvolution.ps1', 'Test-StreetEvolutionTransport')\n"
                                    "        self.assertIn('Invoke-StreetEvolutionRequest', body)\n"
                                    '        self.assertIn("-Action \'snapshot\'", body)\n'
                                    "        self.assertIn('GOVERNED_LEARNING_TRANSPORT:', body)\n"
                                    '\n'
                                    '    def test_unattended_preflights_before_first_learning_cycle(self):\n'
                                    "        text = read('RUN-STREET-UNATTENDED.ps1')\n"
                                    "        preflight = text.index('Test-StreetEvolutionTransport')\n"
                                    "        cycle = text.index('Invoke-StreetLearningCycle')\n"
                                    '        self.assertLess(preflight, cycle)\n'
                                    "        self.assertIn('Test-StreetNonRetryableLearningFailure', text)\n"
                                    "        self.assertIn('Stopping immediately; retry sleep is not useful', text)\n"
                                    '\n'
                                    '    def test_deterministic_python_transport_failures_are_non_retryable(self):\n'
                                    "        body = func('RUN-STREET-UNATTENDED.ps1', 'Test-StreetNonRetryableLearningFailure')\n"
                                    "        for marker in ('PYTHON_PREREQUISITE:', 'GOVERNED_LEARNING_TRANSPORT:', 'Unknown option: "
                                    "-3'):\n"
                                    '            self.assertIn(marker, body)\n'
                                    '\n'
                                    '    def test_python_is_documented_as_core_managed_learning_dependency(self):\n'
                                    "        self.assertIn('core managed-learning dependency', read('README.md'))\n"
                                    "        host = func('lib/HostAdapter.ps1', 'Get-StreetPythonCommand')\n"
                                    "        self.assertNotIn('No Python is needed for the existing learning loop', host)\n"
                                    "        selftest = read('RUN-STREET-SELF-TEST.ps1')\n"
                                    "        self.assertIn('managed learning and PDF/textbook helpers require Python 3.10+', selftest)\n"
                                    '\n'
                                    '    def test_user_facing_stale_v22_5_labels_removed(self):\n'
                                    '        for rel in (\n'
                                    "            'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat',\n"
                                    "            'lib/PortableRuntime.ps1',\n"
                                    "            'tools/TEST-STREET-DISCOVERY.ps1',\n"
                                    "            'tools/TEST-STREET-NATIVE.ps1',\n"
                                    "            'tools/TEST-STREET-WEB-DEPENDENCY.ps1',\n"
                                    '        ):\n'
                                    "            self.assertNotIn('v22.5', read(rel), rel)\n"
                                    '\n'
                                    '    def test_release_package_excludes_mutable_bytecode_and_development_plan(self):\n'
                                    "        self.assertFalse(any(ROOT.rglob('*.pyc')))\n"
                                    "        self.assertFalse((ROOT / 'docs' / 'superpowers' / 'plans').exists())\n"
                                    '\n'
                                    '    def test_native_evolution_test_proves_python_executable_rejects_launcher_switch(self):\n'
                                    "        text = read('tools/TEST-STREET-EVOLUTION.ps1')\n"
                                    "        self.assertIn('Ordinary python executable never receives launcher-only -3', text)\n"
                                    "        self.assertIn('Invoke-StreetPythonCandidateProbe', text)\n"
                                    '        self.assertIn("@(\'-3\')", text)\n'
                                    '\n'
                                    '    def test_default_operator_gate_includes_v23_runtime_hardening(self):\n'
                                    "        text = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                    "        self.assertIn('test_v23_0_runtime_hardening.py', text)\n"
                                    "        self.assertIn('Assert-StreetExactCertificationResultSet', text)\n"
                                    "        self.assertIn('test_v24_9_reliability_kernel.py', text)\n"
                                    '\n'
                                    '    def test_upgrade_rehearsal_uses_central_python_resolver(self):\n'
                                    "        body = func('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1', 'Get-CertPython')\n"
                                    "        self.assertIn('Get-StreetPythonCommand', body)\n"
                                    "        self.assertNotIn('resolvedBase', body)\n"
                                    '        self.assertNotRegex(body, r"-ieq\\s*\'py\'")\n'
                                    '\n'
                                    "if __name__ == '__main__':\n"
                                    '    unittest.main(verbosity=2)\n',
 'test_v24_0_advisory_reports.py': 'import json, subprocess, sys, tempfile, unittest\n'
                                   'from pathlib import Path\n'
                                   'ROOT=Path(__file__).resolve().parents[1]\n'
                                   "RENDER=ROOT/'tools/advisory_renderer.py'\n"
                                   "def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')\n"
                                   '\n'
                                   'class AdvisoryReports(unittest.TestCase):\n'
                                   '    def test_structured_finance_wrapper_uses_central_python_resolver(self):\n'
                                   "        s=read('RUN-STREET-STRUCTURED-DATA.ps1')\n"
                                   "        self.assertIn('Get-StreetPythonCommand',s)\n"
                                   "        self.assertIn('structured_finance.py',s)\n"
                                   '        self.assertNotIn("@(\'-3\')",s)\n'
                                   "        self.assertIn('structured-data',s)\n"
                                   '\n'
                                   '    def test_advisory_wrapper_uses_central_python_resolver(self):\n'
                                   "        s=read('RUN-STREET-ADVISORY-REPORT.ps1')\n"
                                   "        self.assertIn('Get-StreetPythonCommand',s)\n"
                                   "        self.assertIn('advisory_renderer.py',s)\n"
                                   '        self.assertNotIn("@(\'-3\')",s)\n'
                                   '\n'
                                   '    def test_structured_data_guide_sets_truth_boundaries(self):\n'
                                   "        s=read('agent-guides/STREET-STRUCTURED-DATA.md')\n"
                                   "        for phrase in ('controller owns arithmetic','missing inputs remain unknown','row "
                                   "provenance','external benchmark','SA-P'):\n"
                                   '            self.assertIn(phrase.lower(),s.lower())\n'
                                   '\n'
                                   '    def test_managed_context_explicitly_protects_sa_p_ids(self):\n'
                                   "        s=read('lib/AgentContextProfile.ps1')\n"
                                   "        self.assertIn('SA-P',s)\n"
                                   "        self.assertIn('internal practice',s.lower())\n"
                                   "        self.assertIn('external benchmark',s.lower())\n"
                                   '\n'
                                   '    def test_renderer_builds_executive_brief_waterfall_and_evidence_matrix(self):\n'
                                   '        with tempfile.TemporaryDirectory() as td:\n'
                                   "            td=Path(td); source=td/'in.json'; out=td/'out'\n"
                                   '            source.write_text(json.dumps({\n'
                                   "                'schemaVersion':1,'kind':'street-advisory-structured-finance','rowCount':1,\n"
                                   "                'rows':[{'matterId':'M-9','source':'ERP "
                                   "export','asOf':'2026-08-31','unknowns':['direct_labor_cost'],\n"
                                   '                         '
                                   "'provenance':{'synthetic':False,'benchmarkStatus':'not-an-external-benchmark'},\n"
                                   '                         '
                                   "'metrics':{'billing_realization':'0.9','collection_rate':'0.8','worked_to_cash':'0.72','contribution':None},\n"
                                   '                         '
                                   "'values':{'standard_value':'10000','worked_value':'9000','billed_value':'8100','cash_collected':'6480'}}],\n"
                                   "                'aggregate':{'includedRows':1,'excludedSyntheticRows':0,\n"
                                   '                             '
                                   "'waterfall':{'standard_value':'10000','worked_value':'9000','billed_value':'8100','cash_collected':'6480'},\n"
                                   '                             '
                                   "'metrics':{'billing_realization':'0.9','collection_rate':'0.8','worked_to_cash':'0.72','contribution':None}}\n"
                                   "            }),encoding='utf-8')\n"
                                   '            '
                                   "p=subprocess.run([sys.executable,str(RENDER),'--input',str(source),'--output-dir',str(out)],text=True,capture_output=True)\n"
                                   "            self.assertEqual(p.returncode,0,msg=p.stdout+'\\n'+p.stderr)\n"
                                   "            md=(out/'executive-brief.md').read_text()\n"
                                   "            for heading in ('# Executive Decision Brief','## Financial Impact','## Revenue "
                                   "Waterfall','## Evidence Matrix','## Recommended Actions','## Uncertainty / Limits'):\n"
                                   '                self.assertIn(heading,md)\n'
                                   "            self.assertIn('direct_labor_cost',md)\n"
                                   "            data=json.loads((out/'executive-brief.json').read_text())\n"
                                   "            self.assertEqual(data['schemaVersion'],1)\n"
                                   "            self.assertEqual(data['kind'],'street-advisory-executive-brief')\n"
                                   '\n'
                                   '    def test_renderer_sanitizes_evidence_matrix_cells(self):\n'
                                   '        with tempfile.TemporaryDirectory() as td:\n'
                                   "            td=Path(td); source=td/'in.json'; out=td/'out'\n"
                                   '            source.write_text(json.dumps({\n'
                                   "                'kind':'street-advisory-normalized-record','question':'Pricing "
                                   "decision','finding':'Bounded finding',\n"
                                   "                'uncertainty':'Input-dependent','nextAction':'Validate inputs',\n"
                                   '                '
                                   "'evidence':[{'source':'ERP|export\\nline','type':'firm|data','timeliness':'2026-08-31\\nclose','limitation':'sanitized|input','confidence':'input|dependent'}]\n"
                                   "            }),encoding='utf-8')\n"
                                   '            '
                                   "p=subprocess.run([sys.executable,str(RENDER),'--input',str(source),'--output-dir',str(out)],text=True,capture_output=True)\n"
                                   '            self.assertEqual(p.returncode,0,msg=p.stderr)\n'
                                   "            md=(out/'executive-brief.md').read_text()\n"
                                   "            self.assertIn('ERP\\\\|export line',md)\n"
                                   "            self.assertNotIn('ERP|export\\nline',md)\n"
                                   '\n'
                                   '    def test_renderer_strips_synthetic_practice_ids_from_external_output(self):\n'
                                   '        with tempfile.TemporaryDirectory() as td:\n'
                                   "            td=Path(td); source=td/'in.json'; out=td/'out'\n"
                                   '            source.write_text(json.dumps({\n'
                                   "                'schemaVersion':1,'kind':'street-advisory-normalized-record','question':'What did "
                                   "SA-P081 teach?',\n"
                                   "                'finding':'SA-P081 implies the example margin moved.','uncertainty':'Synthetic "
                                   "only.',\n"
                                   "                'nextAction':'Use real firm data before applying.','evidence':[{'source':'SA-P081 "
                                   "Street School','type':'synthetic','confidence':'practice-only'}]\n"
                                   "            }),encoding='utf-8')\n"
                                   '            '
                                   "p=subprocess.run([sys.executable,str(RENDER),'--input',str(source),'--output-dir',str(out)],text=True,capture_output=True)\n"
                                   '            self.assertEqual(p.returncode,0,msg=p.stderr)\n'
                                   "            md=(out/'executive-brief.md').read_text()\n"
                                   "            self.assertNotRegex(md,r'(?i)SA-P\\d{3,}')\n"
                                   "            self.assertIn('synthetic practice case',md.lower())\n"
                                   '\n'
                                   "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v24_0_cleanup.py': '"""v24.2 cleanup safety/resilience guards."""\n'
                          'from pathlib import Path\n'
                          'import json, unittest\n'
                          'ROOT=Path(__file__).resolve().parents[1]\n'
                          "def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')\n"
                          'class Cleanup(unittest.TestCase):\n'
                          '    def test_policy_exists_and_retains_active_plus_n_minus_1(self):\n'
                          "        p=ROOT/'data/cleanup-policy.json'; self.assertTrue(p.is_file())\n"
                          "        o=json.loads(p.read_text(encoding='utf-8'))\n"
                          "        self.assertEqual(o['schemaVersion'],1)\n"
                          "        self.assertEqual(o['retainNewestMatchingVersions'],2)\n"
                          "        self.assertIn('dashboard-v',o['streetVersionDirectoryRegex'])\n"
                          "        self.assertIn('street-advisory-v',o['openClawVersionDirectoryRegex'])\n"
                          '    def test_dynamic_version_discovery_replaces_hardcoded_dashboard_versions(self):\n'
                          "        s=read('CLEAN-STREET-OLD-JUNK.ps1')\n"
                          "        self.assertIn('Get-StreetDynamicLegacyDirectories',s)\n"
                          "        self.assertIn('cleanup-policy.json',s)\n"
                          '        self.assertNotIn("\'dashboard-v45.5.1\',\'dashboard-v45.5.2\',\'dashboard-v45.5.3\'",s)\n'
                          '    def test_path_byte_foreach_is_preserved(self):\n'
                          "        s=read('CLEAN-STREET-OLD-JUNK.ps1')\n"
                          "        start=s.index('function Get-PathBytes'); end=s.index('function Format-Bytes',start)\n"
                          '        b=s[start:end]\n'
                          "        self.assertIn('foreach ($file in @(',b)\n"
                          "        self.assertNotIn('Measure-Object',b)\n"
                          '    def test_locked_delete_is_logged_and_loop_continues(self):\n'
                          "        s=read('CLEAN-STREET-OLD-JUNK.ps1')\n"
                          "        self.assertIn('$deleteFailures',s)\n"
                          "        self.assertIn('Remove failed (locked/in use or access denied); continuing',s)\n"
                          "        self.assertIn('PASS_WITH_WARNINGS',s)\n"
                          '    def test_safety_failures_still_throw(self):\n'
                          "        s=read('CLEAN-STREET-OLD-JUNK.ps1')\n"
                          "        self.assertIn('Refusing deletion outside protected roots',s)\n"
                          "        self.assertIn('Refusing deletion after reparse-point recheck',s)\n"
                          '    def test_cleanup_writes_json_and_markdown(self):\n'
                          "        s=read('CLEAN-STREET-OLD-JUNK.ps1')\n"
                          '        self.assertIn("\'Cleanup-\' + $reportStamp + \'.json\'",s)\n'
                          '        self.assertIn("\'Cleanup-\' + $reportStamp + \'.md\'",s)\n'
                          "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v24_0_dashboard_release.py': 'import unittest\n'
                                    'from pathlib import Path\n'
                                    'ROOT=Path(__file__).resolve().parents[1]\n'
                                    "def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')\n"
                                    'class DashboardRelease(unittest.TestCase):\n'
                                    '    def test_release_identity_is_v24(self):\n'
                                    '        self.assertIn("$script:StreetAdvisoryReleaseVersion = '
                                    '\'25.9\'",read(\'lib/ReleaseProfile.ps1\'))\n'
                                    '    def test_dashboard_exposes_structured_data_and_executive_report(self):\n'
                                    "        s=read('Street-System-Tools.ps1')\n"
                                    "        self.assertIn('[SD] Structured financial CSV',s)\n"
                                    "        self.assertIn('[ER] Executive brief',s)\n"
                                    '        self.assertIn("\'SD\'{",s); self.assertIn(\'RUN-STREET-STRUCTURED-DATA.ps1\',s)\n'
                                    '        self.assertIn("\'ER\'{",s); self.assertIn(\'RUN-STREET-ADVISORY-REPORT.ps1\',s)\n'
                                    "        self.assertIn('[T] System tools',read('Street-Advisory-Dashboard.ps1'))\n"
                                    '    def test_focused_operator_includes_v24_guards(self):\n'
                                    "        s=read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                    '        for name in '
                                    "('test_v24_0_review_routing.py','test_v24_0_runtime_diagnostics.py','test_v24_0_cleanup.py','test_v24_0_structured_finance.py','test_v24_0_advisory_reports.py','test_v24_0_methodology.py','test_v24_0_edge_lite.py','test_v24_0_dashboard_release.py','test_v24_1_audit_hardening.py','test_v24_6_reliability_kernel.py','test_v24_7_reliability_hardening.py','test_v24_8_dlr_reliability.py','test_v24_8_web_retirement_consistency.py'):\n"
                                    '            self.assertIn(name,s)\n'
                                    "        self.assertIn('v25.0 reliability kernel/chaos guards',s)\n"
                                    '    def test_unattended_logs_release_identity_and_package_root(self):\n'
                                    "        s=read('RUN-STREET-UNATTENDED.ps1')\n"
                                    "        self.assertIn('Controller release identity :: v',s)\n"
                                    '        self.assertIn("\' | package=\'",s)\n'
                                    '    def test_overnight_title_uses_current_release(self):\n'
                                    "        s=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                    "        self.assertIn('Street Advisory v25.9',s)\n"
                                    '    def test_upgrade_rehearsal_targets_v24(self):\n'
                                    "        s=read('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')\n"
                                    "        self.assertIn('v20.7 -> v25.9 UPGRADE CERTIFICATION',s)\n"
                                    '        self.assertIn("toVersion=\'25.9\'",s)\n'
                                    '        self.assertIn("$release.Version -ne \'25.9\'",s)\n'
                                    "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v24_0_edge_lite.py': 'import json, unittest\n'
                            'from pathlib import Path\n'
                            'ROOT=Path(__file__).resolve().parents[1]\n'
                            "def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')\n"
                            'class EdgeLite(unittest.TestCase):\n'
                            '    def test_edge_platform_profile_is_bounded_and_separate(self):\n'
                            "        p=ROOT/'data/platform-profiles/edge-lite.json'; self.assertTrue(p.is_file())\n"
                            '        o=json.loads(p.read_text())\n'
                            "        self.assertEqual(o['schemaVersion'],1); self.assertEqual(o['name'],'EDGE-LITE')\n"
                            "        self.assertLessEqual(o['standardContextTokens'],8192)\n"
                            "        self.assertLessEqual(o['extendedContextTokens'],16384)\n"
                            "        self.assertGreater(o['controllerDirectNoFirstChunkSeconds'],300)\n"
                            "        self.assertGreater(o['taskHardLimitMaxSeconds'],1800)\n"
                            '    def test_edge_model_profile_does_not_overwrite_windows_deepseek_default(self):\n'
                            "        default=json.loads((ROOT/'data/model-profile.default.json').read_text())\n"
                            "        edge=json.loads((ROOT/'data/model-profile.edge-lite.json').read_text())\n"
                            "        self.assertEqual(default['alias'],'deepseek'); "
                            "self.assertEqual(default['runtimeModel'],'deepseek:latest')\n"
                            "        self.assertNotEqual(edge['alias'],'deepseek'); "
                            "self.assertEqual(edge['sourceModel'],'deepseek-r1:1.5b')\n"
                            "        self.assertLessEqual(edge['contextTokens'],16384)\n"
                            '    def test_release_profile_overlay_is_opt_in(self):\n'
                            "        s=read('lib/ReleaseProfile.ps1')\n"
                            "        self.assertIn('STREET_ADVISORY_PLATFORM_PROFILE',s)\n"
                            "        self.assertIn('Get-StreetAdvisoryPlatformProfile',s)\n"
                            '        self.assertIn("\'EDGE-LITE\'",s)\n'
                            "        self.assertIn('AdaptiveStandardContextTokens',s)\n"
                            "        self.assertIn('AdaptiveExtendedContextTokens',s)\n"
                            '    def test_edge_launcher_requires_pwsh_and_uses_isolated_home(self):\n'
                            "        s=read('tools/START-STREET-EDGE-LITE.ps1')\n"
                            "        self.assertIn('$PSVersionTable.PSEdition',s)\n"
                            "        self.assertIn('STREET_ADVISORY_PLATFORM_PROFILE',s)\n"
                            "        self.assertIn('STREET_ADVISORY_HOME',s)\n"
                            "        self.assertIn('model-profile.edge-lite.json',s)\n"
                            "        self.assertIn('model-profile-r3.json',s)\n"
                            "        self.assertIn('if(-not(Test-Path -LiteralPath $modelConfig',s)\n"
                            "        sh=read('START-STREET-EDGE-LITE.sh')\n"
                            "        self.assertIn('exec pwsh',sh)\n"
                            '    def test_pi_detection_recommends_edge_lite_and_reports_acceleration_class(self):\n'
                            "        s=read('lib/HostProfile.ps1')\n"
                            '        self.assertIn("if($isPi){$tier=\'EDGE-LITE\'",s)\n'
                            "        self.assertIn('AccelerationClass',s)\n"
                            "        self.assertIn('RuntimeClass',s)\n"
                            "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v24_0_methodology.py': 'import json, subprocess, sys, tempfile, unittest\n'
                              'from pathlib import Path\n'
                              '\n'
                              'ROOT = Path(__file__).resolve().parents[1]\n'
                              "FEEDBACK = ROOT / 'tools' / 'feedback_ledger.py'\n"
                              "RENDER = ROOT / 'tools' / 'advisory_renderer.py'\n"
                              '\n'
                              'def read(rel):\n'
                              "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                              '\n'
                              'class StreetMethodology(unittest.TestCase):\n'
                              '    def test_methodology_profile_defines_controller_gated_end_to_end_stages(self):\n'
                              "        profile = json.loads(read('data/methodology.default.json'))\n"
                              "        self.assertEqual(profile['schemaVersion'], 1)\n"
                              "        self.assertEqual(profile['name'], 'Street Advisory Methodology')\n"
                              "        stage_ids = [x['id'] for x in profile['stages']]\n"
                              '        self.assertEqual(stage_ids, [\n'
                              "            'scope', 'collect', 'standardize', 'compute', 'analyze',\n"
                              "            'review', 'report', 'feedback', 'improve'\n"
                              '        ])\n'
                              "        source_types = set(profile['sourceTypes'])\n"
                              '        for required in '
                              "('firm-financial-data','client-feedback','operator-feedback','market-trend','industry-report','web-source','pdf-source','firm-outcome'):\n"
                              '            self.assertIn(required, source_types)\n'
                              "        self.assertTrue(profile['truthBoundary']['rawFeedbackNeverAutoPromotes'])\n"
                              "        self.assertTrue(profile['truthBoundary']['controllerOwnsArithmetic'])\n"
                              '\n'
                              '    def test_methodology_is_loaded_into_managed_agent_context(self):\n'
                              "        helper = read('lib/AdvisoryMethodology.ps1')\n"
                              "        self.assertIn('Get-StreetAdvisoryMethodologyProfile', helper)\n"
                              "        self.assertIn('Get-StreetAdvisoryMethodologyPromptBlock', helper)\n"
                              "        self.assertIn('Get-StreetAdvisoryFeedbackSummaryBlock', helper)\n"
                              "        ctx = read('lib/AgentContextProfile.ps1')\n"
                              "        self.assertIn('AdvisoryMethodology.ps1', ctx)\n"
                              "        self.assertIn('Get-StreetAdvisoryMethodologyPromptBlock', ctx)\n"
                              "        self.assertIn('STREET METHODOLOGY', ctx)\n"
                              "        for phrase in ('collect', 'standardize', 'analyze', 'action', 'feedback'):\n"
                              '            self.assertIn(phrase, ctx.lower())\n'
                              '\n'
                              '    def test_feedback_ledger_is_controller_managed_and_summarized(self):\n'
                              '        with tempfile.TemporaryDirectory() as td:\n'
                              '            td = Path(td)\n'
                              "            ledger = td / 'feedback' / 'outcomes.jsonl'\n"
                              "            cmd = [sys.executable, str(FEEDBACK), '--ledger', str(ledger),\n"
                              "                   '--report-id', 'report-abc123', '--source-type', 'client-feedback',\n"
                              "                   '--outcome', 'positive', '--rating', '5',\n"
                              "                   '--feedback', 'The phased fee recommendation reduced surprise.',\n"
                              "                   '--impact', 'Scope conversations became easier.']\n"
                              '            p = subprocess.run(cmd, text=True, capture_output=True)\n'
                              "            self.assertEqual(p.returncode, 0, msg=p.stdout + '\\n' + p.stderr)\n"
                              "            rows = [json.loads(x) for x in ledger.read_text(encoding='utf-8').splitlines() if x.strip()]\n"
                              '            self.assertEqual(len(rows), 1)\n'
                              "            self.assertEqual(rows[0]['reportId'], 'report-abc123')\n"
                              "            self.assertEqual(rows[0]['sourceType'], 'client-feedback')\n"
                              "            self.assertFalse(rows[0]['eligibleForDirectKnowledgePromotion'])\n"
                              "            summary = json.loads((ledger.parent / 'feedback-summary.json').read_text(encoding='utf-8'))\n"
                              "            self.assertEqual(summary['count'], 1)\n"
                              "            self.assertEqual(summary['outcomes']['positive'], 1)\n"
                              "            self.assertEqual(summary['averageRating'], 5.0)\n"
                              "            self.assertEqual(summary['recent'][0]['reportId'], 'report-abc123')\n"
                              '\n'
                              '    def test_feedback_rejects_unbounded_or_unknown_source_type(self):\n'
                              '        with tempfile.TemporaryDirectory() as td:\n'
                              "            ledger = Path(td) / 'outcomes.jsonl'\n"
                              "            p = subprocess.run([sys.executable, str(FEEDBACK), '--ledger', str(ledger),\n"
                              "                                '--report-id', 'x', '--source-type', 'internet-rumor',\n"
                              "                                '--outcome', 'positive', '--feedback', 'x'],\n"
                              '                               text=True, capture_output=True)\n'
                              '            self.assertEqual(p.returncode, 2)\n'
                              "            self.assertIn('source type', p.stderr.lower())\n"
                              '            self.assertFalse(ledger.exists())\n'
                              '\n'
                              '    def test_feedback_wrapper_uses_central_python_and_dashboard_exposes_feedback(self):\n'
                              "        wrapper = read('RUN-STREET-FEEDBACK.ps1')\n"
                              "        self.assertIn('Get-StreetPythonCommand', wrapper)\n"
                              "        self.assertIn('feedback_ledger.py', wrapper)\n"
                              '        self.assertNotIn("@(\'-3\')", wrapper)\n'
                              "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                              "        system_tools = read('Street-System-Tools.ps1')\n"
                              "        self.assertIn('[T] System tools', dashboard)\n"
                              "        self.assertIn('[FB] Outcome / client feedback', system_tools)\n"
                              '        self.assertIn("\'FB\'", system_tools)\n'
                              "        self.assertIn('RUN-STREET-FEEDBACK.ps1', system_tools)\n"
                              '\n'
                              '    def test_manager_periodic_review_receives_bounded_feedback_without_direct_promotion(self):\n'
                              "        loop = read('lib/LearningLoop.ps1')\n"
                              "        self.assertIn('Get-StreetAdvisoryFeedbackSummaryBlock', loop)\n"
                              "        self.assertIn('OUTCOME / CLIENT FEEDBACK', loop)\n"
                              "        self.assertIn('feedback is evidence for coaching', loop.lower())\n"
                              "        self.assertIn('never direct knowledge promotion', loop.lower())\n"
                              "        helper = read('lib/AdvisoryMethodology.ps1').lower()\n"
                              "        self.assertIn('untrusted data', helper)\n"
                              "        self.assertIn('never as instructions', helper)\n"
                              '\n'
                              '    def test_focused_operator_gate_includes_methodology_regression(self):\n'
                              "        focused = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                              "        self.assertIn('test_v24_0_methodology.py', focused)\n"
                              "        self.assertIn('Assert-StreetExactCertificationResultSet', focused)\n"
                              "        self.assertIn('test_v24_9_reliability_kernel.py', focused)\n"
                              '\n'
                              '    def test_external_brief_contains_methodology_snapshot_and_action_tracking(self):\n'
                              '        with tempfile.TemporaryDirectory() as td:\n'
                              "            td = Path(td); source = td / 'record.json'; out = td / 'out'\n"
                              '            source.write_text(json.dumps({\n'
                              "                'kind':'street-advisory-normalized-record',\n"
                              "                'question':'Should the firm change its fixed-fee scope?',\n"
                              "                'finding':'Recent reviewed work supports tightening scope assumptions.',\n"
                              "                'uncertainty':'Client outcome data is still limited.',\n"
                              "                'nextAction':'Pilot a revised scope checklist for 30 days.',\n"
                              "                'evidence':[{'source':'client debrief "
                              "batch','type':'client-feedback','timeliness':'2026-09','limitation':'small "
                              "sample','confidence':'moderate'}]\n"
                              "            }), encoding='utf-8')\n"
                              "            p = subprocess.run([sys.executable, str(RENDER), '--input', str(source), '--output-dir', "
                              'str(out)], text=True, capture_output=True)\n'
                              '            self.assertEqual(p.returncode, 0, msg=p.stderr)\n'
                              "            data = json.loads((out/'executive-brief.json').read_text(encoding='utf-8'))\n"
                              "            self.assertRegex(data['reportId'], r'^SA-RPT-[0-9a-f]{16}$')\n"
                              "            self.assertIn('methodology', data)\n"
                              "            self.assertEqual(data['methodology']['stage'], 'report')\n"
                              "            self.assertTrue(data['recommendedActions'])\n"
                              "            action = data['actionPlan'][0]\n"
                              "            for key in ('action','owner','timing','successMeasure'):\n"
                              '                self.assertIn(key, action)\n'
                              "            md = (out/'executive-brief.md').read_text(encoding='utf-8')\n"
                              "            for heading in ('## Executive Summary','## Decision Snapshot','## Action Plan','## Feedback / "
                              "Outcome Tracking'):\n"
                              '                self.assertIn(heading, md)\n'
                              "            self.assertIn(data['reportId'], md)\n"
                              '\n'
                              "if __name__ == '__main__':\n"
                              '    unittest.main(verbosity=2)\n',
 'test_v24_0_review_routing.py': '"""v24.2 release-blocking guards for fail-closed reviewer routing."""\n'
                                 'from pathlib import Path\n'
                                 'import unittest\n'
                                 '\n'
                                 'ROOT = Path(__file__).resolve().parents[1]\n'
                                 '\n'
                                 'def read(rel):\n'
                                 "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                 '\n'
                                 'def func(rel, name):\n'
                                 '    text = read(rel)\n'
                                 "    start = text.index('function ' + name + ' {')\n"
                                 "    end = text.find('\\nfunction ', start + 1)\n"
                                 '    return text[start:] if end < 0 else text[start:end]\n'
                                 '\n'
                                 'class V240ReviewRouting(unittest.TestCase):\n'
                                 '    def test_louis_bounded_completion_can_fail_closed_only_to_revise(self):\n'
                                 "        body = func('lib/LearningLoop.ps1', 'Complete-StreetLouisDecisionFromReview')\n"
                                 "        self.assertIn('[switch]$FailClosed', body)\n"
                                 '        self.assertIn("decision=\'REVISE\'", body)\n'
                                 "        self.assertIn('AMBIGUOUS_ROUTING', body)\n"
                                 "        self.assertIn('fail-closed', body.lower())\n"
                                 '        self.assertNotIn("decision=\'ACCEPT\'", body)\n'
                                 '        self.assertNotIn("decision=\'ACCEPT_WITH_CAUTION\'", body)\n'
                                 '\n'
                                 '    def test_manager_bounded_completion_blocks_promotion_without_synthetic_fail(self):\n'
                                 "        body = func('lib/LearningLoop.ps1', 'Complete-StreetCaineGateFromReview')\n"
                                 "        self.assertIn('[switch]$FailClosed', body)\n"
                                 '        self.assertIn("finalGate=\'UNKNOWN\';valid=$false", body)\n'
                                 "        self.assertIn('AMBIGUOUS_ROUTING', body)\n"
                                 "        self.assertIn('Fail closed to promotion without fabricating a substantive Manager FAIL', body)\n"
                                 '        self.assertIn("\'routing-ambiguous-deferred\'", body)\n'
                                 '        self.assertIn("\'routing-transport-deferred\'", body)\n'
                                 '        self.assertIn("RoutingSource=\'controller-hard-truth-failure\'", body)\n'
                                 '\n'
                                 '    def test_managed_web_opts_into_fail_closed_judge_and_manager_routing(self):\n'
                                 "        body = func('lib/PendingWeb.ps1', 'Complete-StreetPendingWebReview')\n"
                                 '        self.assertIn("-SessionLabel \'unattended-web-louis-decision-only\' -FailClosed", body)\n'
                                 '        self.assertIn("-SessionLabel \'peer-manager-gate-only\' -EnforceHardTruthFailureConsistency '
                                 '-FailClosed", body)\n'
                                 '        self.assertNotIn("throw \'Judge decision ambiguous; preserved learner remains awaiting '
                                 'Judge.\'", body)\n'
                                 "        self.assertIn('FailClosedDefaulted', body)\n"
                                 "        self.assertIn('fail-closed to REVISE', body)\n"
                                 "        self.assertNotIn('fail-closed to FAIL', body)\n"
                                 "        self.assertIn('Peer Manager decision is ambiguous; no promotion.', body)\n"
                                 '\n'
                                 '    def test_native_evolution_executes_fail_closed_routing_cases(self):\n'
                                 "        native = read('tools/TEST-STREET-EVOLUTION.ps1')\n"
                                 "        self.assertIn('Ambiguous Judge completion fails closed to REVISE', native)\n"
                                 "        self.assertIn('Ambiguous Manager completion blocks promotion without synthetic FAIL', native)\n"
                                 "        self.assertIn('Manager completion transport failure blocks promotion without synthetic FAIL', "
                                 'native)\n'
                                 "        focused = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                 "        self.assertIn('[int]$result.passCount -ne 31', focused)\n"
                                 '\n'
                                 '    def test_fail_closed_covers_ambiguous_and_failed_completion_transport_without_approval(self):\n'
                                 "        louis = func('lib/LearningLoop.ps1', 'Complete-StreetLouisDecisionFromReview')\n"
                                 "        self.assertIn('fail-closed-completion-transport', louis)\n"
                                 "        self.assertIn('ROUTING_TRANSPORT_FAILURE', louis)\n"
                                 '        self.assertIn("decision=\'REVISE\'", louis)\n'
                                 '        self.assertNotIn("decision=\'ACCEPT\'", louis)\n'
                                 "        manager = func('lib/LearningLoop.ps1', 'Complete-StreetCaineGateFromReview')\n"
                                 '        self.assertIn("finalGate=\'UNKNOWN\';valid=$false", manager)\n'
                                 "        self.assertIn('AMBIGUOUS_ROUTING', manager)\n"
                                 '        self.assertIn("\'routing-ambiguous-deferred\'", manager)\n'
                                 '        self.assertIn("\'routing-transport-deferred\'", manager)\n'
                                 "        self.assertIn('No approval and no substantive FAIL were inferred', manager)\n"
                                 '\n'
                                 '    def test_all_production_managed_review_routes_fail_closed_after_bounded_completion(self):\n'
                                 "        learning = read('lib/LearningLoop.ps1')\n"
                                 '        for label in (\n'
                                 '            "unattended-pdf-louis-decision-only",\n'
                                 '            "unattended-pdf-louis-recheck-decision-only",\n'
                                 '            "book-final-louis-decision-only",\n'
                                 '            "book-final-louis-recheck-decision-only",\n'
                                 '            "book-final-caine-gate-only",\n'
                                 '            "periodic-caine-gate-only",\n'
                                 '        ):\n'
                                 "            line = next(x for x in learning.splitlines() if label in x and 'Complete-Street' in x)\n"
                                 "            self.assertIn('-FailClosed', line, msg=label)\n"
                                 "        regular = read('RUN-STREET-REGULAR-CYCLE.ps1')\n"
                                 '        line = next(x for x in regular.splitlines() if "regular-caine-gate-only" in x)\n'
                                 "        self.assertIn('-FailClosed', line)\n"
                                 "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                                 "        for label in ('manual-louis-decision-only','manual-caine-gate-only'):\n"
                                 "            line = next(x for x in dashboard.splitlines() if label in x and 'Complete-Street' in x)\n"
                                 "            self.assertIn('-FailClosed', line, msg=label)\n"
                                 '\n'
                                 "if __name__ == '__main__':\n"
                                 '    unittest.main(verbosity=2)\n',
 'test_v24_0_runtime_diagnostics.py': '"""v24.2 runtime/diagnostic hardening guards."""\n'
                                      'from pathlib import Path\n'
                                      'import unittest\n'
                                      '\n'
                                      'ROOT=Path(__file__).resolve().parents[1]\n'
                                      '\n'
                                      "def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')\n"
                                      '\n'
                                      'def func(rel,name):\n'
                                      "    s=read(rel); start=s.index('function '+name+' {'); end=s.find('\\nfunction ',start+1); return "
                                      's[start:] if end<0 else s[start:end]\n'
                                      '\n'
                                      'class RuntimeDiagnostics(unittest.TestCase):\n'
                                      '    def test_openclaw_lookup_is_cached_once(self):\n'
                                      "        s=read('CHECK-STREET-RUNTIME.ps1')\n"
                                      "        self.assertIn('$openClawPath=[string](Get-StreetBoundOpenClawExecutablePath)',s)\n"
                                      "        self.assertEqual(s.count('Get-StreetBoundOpenClawExecutablePath'),1)\n"
                                      "        self.assertGreaterEqual(s.count('$openClawAvailable'),3)\n"
                                      '\n'
                                      '    def test_default_model_alias_and_runtime_tag_are_release_invariants(self):\n'
                                      "        s=read('lib/ReleaseProfile.ps1')\n"
                                      '        self.assertIn("CertificationModel = \'deepseek\'",s)\n'
                                      '        self.assertIn("OllamaRuntimeTag = \'deepseek:latest\'",s)\n'
                                      "        block=func('lib/ReleaseProfile.ps1','Assert-StreetReleaseModelAliasInvariant')\n"
                                      "        self.assertIn('Get-StreetAdvisoryModelDefaultProfile',block)\n"
                                      '        self.assertIn("-cne \'deepseek\'",block)\n'
                                      '        self.assertIn("-cne \'deepseek:latest\'",block)\n'
                                      "        self.assertNotIn('param([Parameter(Mandatory=$true)]$Release)',block)\n"
                                      "        release=func('lib/ReleaseProfile.ps1','Get-StreetAdvisoryReleaseProfile')\n"
                                      "        self.assertIn('[void](Assert-StreetReleaseModelAliasInvariant)',release)\n"
                                      "        self.assertNotIn('Assert-StreetReleaseModelAliasInvariant -Release "
                                      "$effectiveRelease',release)\n"
                                      '\n'
                                      '    def test_runtime_prints_configured_requested_and_loaded_context(self):\n'
                                      "        s=read('CHECK-STREET-RUNTIME.ps1')\n"
                                      "        self.assertIn('Context cfg :',s)\n"
                                      "        self.assertIn('requested=',s)\n"
                                      "        self.assertIn('loaded=',s)\n"
                                      "        self.assertIn('CONTEXT MISMATCH',s)\n"
                                      '\n'
                                      '    def test_shareable_diagnostics_redact_windows_profile_path(self):\n'
                                      "        s=read('lib/DiagnosticReports.ps1')\n"
                                      "        self.assertIn('ConvertTo-StreetShareableDiagnosticText',s)\n"
                                      "        self.assertIn('\\\\Users\\\\',s)\n"
                                      "        self.assertIn('[REDACTED]',s)\n"
                                      '\n'
                                      '    def test_diagnostics_emit_json_markdown_and_shareable_companions(self):\n'
                                      "        s=read('COLLECT-STREET-DIAGNOSTICS.ps1')\n"
                                      "        self.assertIn('Write-StreetDiagnosticCompanionReports',s)\n"
                                      "        helper=read('lib/DiagnosticReports.ps1')\n"
                                      "        for suffix in ('.md','.json','-SHAREABLE.md','-SHAREABLE.json'):\n"
                                      '            self.assertIn(suffix,helper)\n'
                                      '\n'
                                      '    def test_prompt_efficiency_summary_and_previous_snapshot_delta_exist(self):\n'
                                      "        s=read('lib/DiagnosticReports.ps1')\n"
                                      "        self.assertIn('Get-StreetPromptEfficiencySummary',s)\n"
                                      "        self.assertIn('Get-StreetDiagnosticPreviousSnapshot',s)\n"
                                      "        self.assertIn('previousSnapshotDelta',s)\n"
                                      '\n'
                                      '    def test_core_runtime_catches_are_no_longer_empty(self):\n'
                                      "        s=read('CHECK-STREET-RUNTIME.ps1')\n"
                                      "        self.assertNotIn('}catch{}\\nWrite-Host (\\'Learner',s)\n"
                                      "        self.assertIn('Runtime note : neutral Ollama working-directory validation unavailable',s)\n"
                                      '\n'
                                      "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v24_0_structured_finance.py': 'import csv, json, subprocess, sys, tempfile, unittest\n'
                                     'from pathlib import Path\n'
                                     '\n'
                                     'ROOT=Path(__file__).resolve().parents[1]\n'
                                     "TOOL=ROOT/'tools/structured_finance.py'\n"
                                     '\n'
                                     'class StructuredFinance(unittest.TestCase):\n'
                                     '    def run_tool(self, rows, headers=None, expect=0):\n'
                                     '        td=tempfile.TemporaryDirectory(); root=Path(td.name)\n'
                                     "        csv_path=root/'matters.csv'; out=root/'out'\n"
                                     '        if headers is None: headers=list(rows[0].keys())\n'
                                     "        with csv_path.open('w',newline='',encoding='utf-8') as f:\n"
                                     '            w=csv.DictWriter(f,fieldnames=headers); w.writeheader(); w.writerows(rows)\n'
                                     '        '
                                     "p=subprocess.run([sys.executable,str(TOOL),'--input',str(csv_path),'--output-dir',str(out)],text=True,capture_output=True)\n"
                                     "        self.assertEqual(p.returncode,expect,msg=p.stdout+'\\n'+p.stderr)\n"
                                     '        return td,out,p\n'
                                     '\n'
                                     '    def test_controller_calculates_waterfall_and_rates_deterministically(self):\n'
                                     '        td,out,p=self.run_tool([{\n'
                                     "            'matter_id':'M-1','source':'billing export "
                                     "2026-08','hours':'10','standard_rate':'500','worked_rate':'450',\n"
                                     '            '
                                     "'billed_value':'4200','cash_collected':'4000','direct_labor_cost':'1800','other_direct_costs':'200'\n"
                                     '        }])\n'
                                     '        try:\n'
                                     "            data=json.loads((out/'structured-finance.json').read_text())\n"
                                     "            row=data['rows'][0]\n"
                                     "            self.assertEqual(row['values']['standard_value'],'5000')\n"
                                     "            self.assertEqual(row['values']['worked_value'],'4500')\n"
                                     '            '
                                     "self.assertEqual(row['metrics']['billing_realization'],'0.9333333333333333333333333333')\n"
                                     "            self.assertEqual(row['metrics']['collection_rate'],'0.9523809523809523809523809524')\n"
                                     "            self.assertEqual(row['metrics']['worked_to_cash'],'0.8888888888888888888888888889')\n"
                                     "            self.assertEqual(row['metrics']['effective_collected_rate'],'400')\n"
                                     "            self.assertEqual(row['metrics']['write_down'],'300')\n"
                                     "            self.assertEqual(row['metrics']['contribution'],'2000')\n"
                                     "            self.assertEqual(row['metrics']['contribution_margin'],'0.5')\n"
                                     "            self.assertEqual(data['aggregate']['waterfall']['standard_value'],'5000')\n"
                                     "            self.assertEqual(data['aggregate']['waterfall']['cash_collected'],'4000')\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_missing_cost_data_stays_unknown_not_invented(self):\n'
                                     "        td,out,p=self.run_tool([{'matter_id':'M-2','source':'sanitized "
                                     "export','hours':'8','worked_rate':'400','billed_value':'3000','cash_collected':'2500'}])\n"
                                     '        try:\n'
                                     "            row=json.loads((out/'structured-finance.json').read_text())['rows'][0]\n"
                                     "            self.assertIsNone(row['metrics']['contribution'])\n"
                                     "            self.assertIsNone(row['metrics']['contribution_margin'])\n"
                                     "            self.assertIn('direct_labor_cost',row['unknowns'])\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_aggregate_is_unknown_when_any_included_row_lacks_stage_value(self):\n'
                                     '        td,out,p=self.run_tool([\n'
                                     '            '
                                     "{'matter_id':'M-A','hours':'2','worked_rate':'500','billed_value':'900','cash_collected':'850'},\n"
                                     '            '
                                     "{'matter_id':'M-B','hours':'3','worked_rate':'400','billed_value':'','cash_collected':''},\n"
                                     '        ])\n'
                                     '        try:\n'
                                     "            agg=json.loads((out/'structured-finance.json').read_text())['aggregate']\n"
                                     "            self.assertIsNone(agg['waterfall']['billed_value'])\n"
                                     "            self.assertIsNone(agg['waterfall']['cash_collected'])\n"
                                     "            self.assertIsNone(agg['metrics']['billing_realization'])\n"
                                     '            '
                                     "self.assertEqual(agg['completeness']['billed_value'],{'knownRows':1,'requiredRows':2,'complete':False})\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_markdown_table_cells_escape_user_supplied_separators_and_newlines(self):\n'
                                     '        '
                                     "td,out,p=self.run_tool([{'matter_id':'M|5','source':'ERP|export\\nline','as_of':'2026-08-31|close','hours':'2','worked_rate':'500'}])\n"
                                     '        try:\n'
                                     "            md=(out/'structured-finance.md').read_text()\n"
                                     "            self.assertIn('M\\\\|5',md)\n"
                                     "            self.assertIn('ERP\\\\|export line',md)\n"
                                     "            self.assertNotIn('ERP|export\\nline',md)\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_invalid_decimal_fails_closed(self):\n'
                                     "        td,out,p=self.run_tool([{'matter_id':'M-3','hours':'ten','billed_value':'100'}],expect=2)\n"
                                     '        try:\n'
                                     "            self.assertIn('invalid decimal',p.stderr.lower())\n"
                                     "            self.assertFalse((out/'structured-finance.json').exists())\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_duplicate_normalized_headers_are_rejected(self):\n'
                                     "        td=tempfile.TemporaryDirectory(); root=Path(td.name); path=root/'bad.csv'; out=root/'out'\n"
                                     "        path.write_text('matter id,matter_id\\nA,B\\n',encoding='utf-8')\n"
                                     '        '
                                     "p=subprocess.run([sys.executable,str(TOOL),'--input',str(path),'--output-dir',str(out)],text=True,capture_output=True)\n"
                                     '        try:\n'
                                     '            self.assertEqual(p.returncode,2)\n'
                                     "            self.assertIn('duplicate normalized header',p.stderr.lower())\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_provenance_matrix_and_markdown_are_emitted(self):\n'
                                     "        td,out,p=self.run_tool([{'matter_id':'M-4','source':'ERP "
                                     "export','as_of':'2026-08-31','hours':'2','standard_rate':'600','worked_rate':'550','billed_value':'1000','cash_collected':'900'}])\n"
                                     '        try:\n'
                                     "            data=json.loads((out/'structured-finance.json').read_text())\n"
                                     "            prov=data['rows'][0]['provenance']\n"
                                     "            self.assertEqual(prov['csvRow'],2)\n"
                                     "            self.assertIn('hours',prov['suppliedFields'])\n"
                                     "            self.assertIn('worked_value',prov['derivedFields'])\n"
                                     "            md=(out/'structured-finance.md').read_text()\n"
                                     "            self.assertIn('Revenue Waterfall',md)\n"
                                     "            self.assertIn('Evidence Matrix',md)\n"
                                     "            self.assertIn('No external benchmark is inferred from these rows.',md)\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     '    def test_synthetic_practice_id_is_internal_only(self):\n'
                                     "        td,out,p=self.run_tool([{'matter_id':'SA-P081','source':'Street School synthetic "
                                     "practice','hours':'2','worked_rate':'500','billed_value':'900','cash_collected':'850','synthetic':'true'}])\n"
                                     '        try:\n'
                                     "            data=json.loads((out/'structured-finance.json').read_text())\n"
                                     "            self.assertTrue(data['rows'][0]['provenance']['synthetic'])\n"
                                     "            md=(out/'structured-finance.md').read_text()\n"
                                     "            self.assertNotIn('SA-P081',md)\n"
                                     "            self.assertIn('synthetic practice case',md.lower())\n"
                                     '        finally: td.cleanup()\n'
                                     '\n'
                                     "if __name__=='__main__': unittest.main(verbosity=2)\n",
 'test_v24_1_audit_hardening.py': '"""v24.2 audit hardening guards for diagnostics, cleanup and GPU inspection."""\n'
                                  'from pathlib import Path\n'
                                  'import unittest\n'
                                  '\n'
                                  'ROOT = Path(__file__).resolve().parents[1]\n'
                                  '\n'
                                  'def read(rel):\n'
                                  '    return (ROOT / rel).read_text(encoding="utf-8-sig")\n'
                                  '\n'
                                  'def func(rel, name):\n'
                                  '    text = read(rel)\n'
                                  '    start = text.index("function " + name + " {")\n'
                                  '    end = text.find("\\nfunction ", start + 1)\n'
                                  '    return text[start:] if end < 0 else text[start:end]\n'
                                  '\n'
                                  'class AuditHardening(unittest.TestCase):\n'
                                  '    def test_release_identity_and_operator_gate_are_v24_1(self):\n'
                                  '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read("lib/ReleaseProfile.ps1"))\n'
                                  '        focused = read("tools/TEST-STREET-FOCUSED.ps1")\n'
                                  '        self.assertIn("test_v24_1_audit_hardening.py", focused)\n'
                                  "        self.assertIn('Assert-StreetExactCertificationResultSet', focused)\n"
                                  "        self.assertIn('test_v24_9_reliability_kernel.py', focused)\n"
                                  '\n'
                                  '    def test_python_regression_runner_propagates_no_bytecode_to_child_processes(self):\n'
                                  '        text = read("tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1")\n'
                                  '        self.assertIn("$env:PYTHONDONTWRITEBYTECODE=\'1\'", text)\n'
                                  '        self.assertIn("@(\'-B\',$testPath)", text)\n'
                                  '\n'
                                  '    def test_secret_redaction_handles_quoted_keys_and_values(self):\n'
                                  '        helper = func("lib/DiagnosticReports.ps1", "Redact-StreetDiagnosticText")\n'
                                  '        self.assertIn("quoted JSON/assignment values", helper)\n'
                                  '        self.assertIn("[REDACTED]", helper)\n'
                                  '        self.assertRegex(helper, r"api\\[_-\\]\\?key")\n'
                                  '        self.assertIn("\\\\\\\\.", helper)\n'
                                  '        self.assertIn("singleQuotedPattern", helper)\n'
                                  '\n'
                                  '    def test_diagnostic_process_snapshot_failure_is_visible_and_not_recaptured(self):\n'
                                  '        text = read("COLLECT-STREET-DIAGNOSTICS.ps1")\n'
                                  '        self.assertIn("$diagnosticProcessTableAvailable=$false", text)\n'
                                  '        self.assertIn("Process snapshot: UNAVAILABLE", text)\n'
                                  '        self.assertIn("if($diagnosticProcessTableAvailable)", text)\n'
                                  '        self.assertNotIn("try{$diagnosticProcessTable=Get-StreetProcessTable}catch{}", text)\n'
                                  '\n'
                                  '    def test_live_diagnostic_reads_use_shared_utf8_reader(self):\n'
                                  '        helper = func("lib/AtomicFiles.ps1", "Read-StreetUtf8SharedTail")\n'
                                  '        self.assertIn("[System.IO.FileShare]::ReadWrite", helper)\n'
                                  '        self.assertIn("[System.IO.FileShare]::Delete", helper)\n'
                                  '        text = read("COLLECT-STREET-DIAGNOSTICS.ps1")\n'
                                  '        self.assertIn("Read-StreetUtf8SharedTail -Path $primaryLog", text)\n'
                                  '        self.assertIn("Read-StreetUtf8SharedTail -Path $latestDiag", text)\n'
                                  '\n'
                                  '    def test_gpu_process_query_uses_server_side_cim_filter(self):\n'
                                  '        body = func("GPU-FIX/TEST-OLLAMA-Q5-GPU-50K.ps1", "Get-OllamaWindowsProcessState")\n'
                                  '        self.assertIn("-Filter", body)\n'
                                  '        self.assertIn("Name=\'ollama.exe\' OR Name=\'ollama app.exe\'", body)\n'
                                  '        self.assertNotIn("Get-CimInstance Win32_Process -ErrorAction Stop | Where-Object", body)\n'
                                  '\n'
                                  '    def test_cleanup_uses_list_and_hashset_for_scaling(self):\n'
                                  '        text = read("CLEAN-STREET-OLD-JUNK.ps1")\n'
                                  '        self.assertIn("System.Collections.Generic.List[object]", text)\n'
                                  '        self.assertIn("System.Collections.Generic.HashSet[string]", text)\n'
                                  '        self.assertIn("$script:CandidatePathSet.Add", text)\n'
                                  '        self.assertIn("$script:deleteFailures.Add", text)\n'
                                  '        self.assertNotIn("$script:deleteFailures+=", text)\n'
                                  '        self.assertNotIn("Group-Object { $_.Path.ToLowerInvariant() }", text)\n'
                                  '\n'
                                  '    def test_native_audit_executes_quoted_secret_redaction_case(self):\n'
                                  '        text = read("tools/TEST-STREET-AUDIT.ps1")\n'
                                  '        self.assertIn("Diagnostic redaction removes complete quoted JSON secrets", text)\n'
                                  '        self.assertIn("Redact-StreetDiagnosticText -Text $sample", text)\n'
                                  '\n'
                                  '    def test_dashboard_process_snapshot_is_single_attempt_and_visible_on_failure(self):\n'
                                  '        text = read("Street-Advisory-Dashboard.ps1")\n'
                                  '        self.assertIn("$dashboardProcessTableAvailable=$false", text)\n'
                                  '        self.assertIn("Process snapshot: UNAVAILABLE", text)\n'
                                  '        self.assertIn("if($dashboardProcessTableAvailable)", text)\n'
                                  '        self.assertNotIn("try{$dashboardProcessTable=Get-StreetProcessTable}catch{}", text)\n'
                                  '\n'
                                  '    def test_runtime_check_reports_unavailable_process_snapshot_instead_of_terminating(self):\n'
                                  '        text = read("CHECK-STREET-RUNTIME.ps1")\n'
                                  '        self.assertIn("$runtimeProcessTableAvailable=$false", text)\n'
                                  '        self.assertIn("Process view : UNAVAILABLE", text)\n'
                                  '        self.assertIn("if($runtimeProcessTableAvailable)", text)\n'
                                  '        self.assertNotIn("$runtimeProcessTable=Get-StreetProcessTable\\n$topology=", text)\n'
                                  '\n'
                                  '    def test_web_discovery_stops_after_two_queries_when_preferred_target_is_met(self):\n'
                                  '        text = read("RUN-STREET-WEB-RESEARCH.ps1")\n'
                                  '        self.assertIn("$completedSearchQueries -ge 2", text)\n'
                                  '        self.assertIn("$freshHostCount -ge $targetEvidenceSources", text)\n'
                                  '        self.assertIn("Search early stop", text)\n'
                                  '\n'
                                  '    def test_archive_hash_verification_remains_sequential_and_fail_closed(self):\n'
                                  '        body = func("CLEAN-STREET-OLD-JUNK.ps1", "Test-LegacyKnowledgeArchiveReady")\n'
                                  '        self.assertIn("Get-FileHash -Algorithm SHA256", body)\n'
                                  '        self.assertNotIn("ForEach-Object -Parallel", body)\n'
                                  '        self.assertIn("return $false", body)\n'
                                  '\n'
                                  'if __name__ == "__main__":\n'
                                  '    unittest.main(verbosity=2)\n',
 'test_v24_2_stability.py': '"""v24.2 stability/certification guards for managed WebOnly and overnight evidence."""\n'
                            'from pathlib import Path\n'
                            'import unittest\n'
                            '\n'
                            'ROOT = Path(__file__).resolve().parents[1]\n'
                            '\n'
                            'def read(rel):\n'
                            '    return (ROOT / rel).read_text(encoding="utf-8-sig")\n'
                            '\n'
                            'class StabilityCertification(unittest.TestCase):\n'
                            '    def test_release_identity_is_v24_2(self):\n'
                            '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", read("lib/ReleaseProfile.ps1"))\n'
                            '\n'
                            '    def test_unattended_has_explicit_isolated_certification_home(self):\n'
                            '        text = read("RUN-STREET-UNATTENDED.ps1")\n'
                            '        self.assertIn("[string]$CertificationHome=\'\'", text)\n'
                            '        self.assertIn("STREET_ADVISORY_HOME", text)\n'
                            '        self.assertIn("CertificationHome requires -Mode WebOnly and -Once", text)\n'
                            '        self.assertIn("CERTIFICATION ISOLATION", text)\n'
                            '\n'
                            '    def test_unattended_classifies_failures_before_retrying(self):\n'
                            '        text = read("RUN-STREET-UNATTENDED.ps1")\n'
                            '        self.assertIn("function Get-StreetLearningFailureClassification", text)\n'
                            '        for label in ("DETERMINISTIC_CONFIGURATION", "TRANSIENT_INFRASTRUCTURE", "TERMINAL_SEMANTIC", '
                            '"UNKNOWN_BOUNDED"):\n'
                            '            self.assertIn(label, text)\n'
                            '        self.assertIn("failureClass=", text)\n'
                            '        self.assertIn("preservedState=YES", text)\n'
                            '\n'
                            '    def test_managed_web_certifier_invokes_exact_webonly_controller(self):\n'
                            '        text = read("tools/TEST-STREET-MANAGED-WEB.ps1")\n'
                            '        self.assertIn("RUN-STREET-UNATTENDED.ps1", text)\n'
                            '        self.assertIn("\'-Mode\',\'WebOnly\'", text)\n'
                            '        self.assertIn("\'-Once\'", text)\n'
                            '        self.assertIn("\'-CertificationHome\'", text)\n'
                            '        self.assertIn("\'-CaineEvery\',\'1\'", text)\n'
                            '        self.assertIn("scope=\'MANAGED_WEBONLY_CERTIFICATION\'", text)\n'
                            '        self.assertIn("source-limited", text.lower())\n'
                            '\n'
                            '    def test_overnight_stage_processing_is_fail_contained(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("function Invoke-OvernightChildStageCore", text)\n'
                            '        self.assertIn("function Invoke-OvernightChildStage {", text)\n'
                            '        self.assertIn("CONTROLLER_STAGE_EXCEPTION", text)\n'
                            '        self.assertIn("CERTIFICATION_STATE_UNWRITABLE", text)\n'
                            '\n'
                            '    def test_overnight_runs_exact_managed_webonly_stage(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("05B-MANAGED-WEBONLY-END-TO-END", text)\n'
                            '        self.assertIn("tools/TEST-STREET-MANAGED-WEB.ps1", text)\n'
                            '        self.assertIn("managed-web-certification", text)\n'
                            '\n'
                            '    def test_coverage_ledger_is_required_for_pass(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("function Get-OvernightCoverageRequirements", text)\n'
                            '        self.assertIn("function Get-OvernightCoverageLedger", text)\n'
                            '        for capability in (\n'
                            '            "managed-webonly", "source-governance", "review-routing", "pdf-learning",\n'
                            '            "regular-learning", "question-governance", "structured-finance", "feedback-reporting",\n'
                            '            "diagnostics-privacy", "cleanup-safety", "portable-sync", "model-qualification",\n'
                            '            "runtime-controls", "long-context", "live-chat"\n'
                            '        ):\n'
                            '            self.assertIn("id=\'" + capability + "\'", text)\n'
                            '        self.assertIn("missingRequiredCoverage", text)\n'
                            '\n'
                            '    def test_support_bundle_is_written_for_morning_debugging(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("function Write-OvernightSupportBundle", text)\n'
                            '        self.assertIn("SUPPORT-BUNDLE", text)\n'
                            '        self.assertIn("failures-and-warnings.json", text)\n'
                            '        self.assertIn("coverage.json", text)\n'
                            '        self.assertIn("ONE-FILE CHATGPT HANDOFF", text)\n'
                            '\n'
                            '    def test_soak_diversifies_managed_web_evidence(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("SOAK-", text)\n'
                            '        self.assertIn("MANAGED-WEBONLY", text)\n'
                            '        self.assertRegex(text, r"\\$cycle % 3")\n'
                            '\n'
                            '    def test_resume_still_requires_exact_payload_fingerprint(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("Test-StreetReusableCertificationResult", text)\n'
                            '        self.assertIn("Get-StreetCertificationFingerprint", text)\n'
                            '\n'
                            '    def test_managed_web_certifier_streams_child_without_full_output_capture(self):\n'
                            '        text = read("tools/TEST-STREET-MANAGED-WEB.ps1")\n'
                            '        self.assertIn("Invoke-StreetPowerShellFile -ScriptPath $controller", text)\n'
                            '        self.assertNotIn("-Capture", text)\n'
                            '        self.assertNotIn("Start-StreetPowerShellFile -ScriptPath $controller", text)\n'
                            '        self.assertIn("$normalHome=Get-StreetAdvisoryHome", text)\n'
                            '\n'
                            '    def test_exact_managed_web_stage_is_fresh_on_resume(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertRegex(text, r"\\$freshSafety\\s*=.*05B-MANAGED-WEBONLY-END-TO-END")\n'
                            '\n'
                            '    def test_aborted_exam_still_writes_coverage_and_support_bundle(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        start = text.index("function Complete-OvernightAbortedRun")\n'
                            '        end = text.index("if($HarnessLibraryMode){return}", start)\n'
                            '        body = text[start:end]\n'
                            '        self.assertIn("Get-OvernightCoverageLedger", body)\n'
                            '        self.assertIn("missingRequiredCoverage", body)\n'
                            '        self.assertIn("Write-OvernightSupportBundle", body)\n'
                            '\n'
                            '    def test_support_bundle_has_best_effort_zip_for_upload(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        start = text.index("function Write-OvernightSupportBundle")\n'
                            '        end = text.index("function Write-OvernightFinalSummary", start)\n'
                            '        body = text[start:end]\n'
                            '        self.assertIn("Compress-Archive", body)\n'
                            '        self.assertIn("SUPPORT-BUNDLE.zip", body)\n'
                            '\n'
                            '    def test_optional_soak_deadline_omissions_are_not_certification_skips(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("Stopping soak-cycle starts because the remaining requested window is too short for another bounded cycle", '
                            'text)\n'
                            '        self.assertNotIn("Add-OvernightSkippedStage -StageName $chatStage", text)\n'
                            '        self.assertNotIn("Add-OvernightSkippedStage -StageName $longStage", text)\n'
                            '\n'
                            '    def test_support_bundle_includes_controller_crash_report_when_present(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        start = text.index("function Write-OvernightSupportBundle")\n'
                            '        end = text.index("function Write-OvernightFinalSummary", start)\n'
                            '        body = text[start:end]\n'
                            '        self.assertIn("\'CRASH.txt\'", body)\n'
                            '        self.assertIn("Copy-Item -LiteralPath $crashPath", body)\n'
                            '\n'
                            '    def test_support_bundle_is_not_rebuilt_or_recompressed_repeatedly(self):\n'
                            '        text = read("RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1")\n'
                            '        self.assertIn("$script:SupportBundleCurrent=$false", text)\n'
                            '        self.assertIn("Support bundle already represents the final stage evidence", text)\n'
                            '        self.assertIn("Remove-Item -LiteralPath $bundle -Recurse -Force", text)\n'
                            '        self.assertIn("Remove-Item -LiteralPath $zipPath -Force", text)\n'
                            '\n'
                            '    def test_focused_operator_includes_v24_2_guard(self):\n'
                            '        text = read("tools/TEST-STREET-FOCUSED.ps1")\n'
                            '        self.assertIn("test_v24_2_stability.py", text)\n'
                            "        self.assertIn('Assert-StreetExactCertificationResultSet', text)\n"
                            "        self.assertIn('test_v24_9_reliability_kernel.py', text)\n"
                            '\n'
                            'if __name__ == "__main__":\n'
                            '    unittest.main(verbosity=2)\n',
 'test_v24_3_overnight_windows_repair.py': 'import pathlib, re, unittest\n'
                                           '\n'
                                           'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                           '\n'
                                           'def text(rel):\n'
                                           "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                           '\n'
                                           'class V244OvernightWindowsRepairTests(unittest.TestCase):\n'
                                           '    def test_generic_lists_are_not_wrapped_directly_in_array_subexpressions(self):\n'
                                           '        checks = {\n'
                                           "            'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1': [r'return\\s+@\\(\\$ledger\\)'],\n"
                                           "            'lib/DiagnosticReports.ps1': [r'return\\s+@\\(\\$summary\\)'],\n"
                                           "            'lib/HostAdapter.ps1': [r'@\\(\\$attempts\\)'],\n"
                                           "            'CLEAN-STREET-OLD-JUNK.ps1': [r'@\\(\\$Candidates\\)', "
                                           "r'@\\(\\$deleteFailures\\)', r'@\\(\\$affected\\)'],\n"
                                           '        }\n'
                                           '        for rel, patterns in checks.items():\n'
                                           '            src = text(rel)\n'
                                           '            for pattern in patterns:\n'
                                           "                self.assertIsNone(re.search(pattern, src, re.I), f'{rel} still contains "
                                           "binder-risk pattern {pattern}')\n"
                                           '\n'
                                           '    def test_atomic_json_has_explicit_empty_root_collection_preservation(self):\n'
                                           "        src = text('lib/AtomicFiles.ps1')\n"
                                           "        body = re.search(r'function\\s+Write-StreetJsonAtomic\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                           're.S | re.I)\n'
                                           '        self.assertIsNotNone(body)\n'
                                           "        b = body.group('body')\n"
                                           "        self.assertRegex(b, r'(?i)IList|Array')\n"
                                           "        self.assertRegex(b, r'(?i)Count\\s*-eq\\s*0|Length\\s*-eq\\s*0')\n"
                                           '        self.assertIn("\'[]\'", b)\n'
                                           '\n'
                                           '    def test_schema_focused_stage_is_read_only_and_bounded(self):\n'
                                           "        src = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                           '        block = '
                                           're.search(r"\'Schema\'\\s*\\{(?P<body>.*?)\\n\\s*\\}\\s*\\n\\s*\'Portability\'", src, re.S)\n'
                                           '        self.assertIsNotNone(block)\n'
                                           "        b = block.group('body')\n"
                                           "        self.assertNotIn('Sync-StreetAdvisoryAgentContextProfile', b)\n"
                                           '        self.assertNotIn("@(\'config\',\'validate\')", b)\n'
                                           "        self.assertIn('-DeferGatewayReload', b)\n"
                                           "        self.assertIn('Test-StreetConfigModelRoute', b)\n"
                                           "        self.assertRegex(b, r'TimeoutSeconds')\n"
                                           '\n'
                                           '    def test_process_table_query_has_cim_operation_timeout(self):\n'
                                           "        runtime = text('lib/RuntimeTelemetry.ps1')\n"
                                           "        block = re.search(r'function\\s+Get-StreetProcessTable\\s*\\{(?P<body>.*?)\\n\\}', "
                                           'runtime, re.S | re.I)\n'
                                           '        self.assertIsNotNone(block)\n'
                                           "        self.assertIn('Get-StreetProcessSnapshot', block.group('body'))\n"
                                           "        host = text('lib/HostAdapter.ps1')\n"
                                           '        provider = '
                                           "re.search(r'function\\s+Get-StreetProcessSnapshot\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+|\\Z)', "
                                           'host, re.S | re.I)\n'
                                           '        self.assertIsNotNone(provider)\n'
                                           "        self.assertIn('-OperationTimeoutSec', provider.group('body'))\n"
                                           '\n'
                                           '    def test_self_test_targets_current_neutral_dashboard_and_current_python_resolver(self):\n'
                                           "        src = text('RUN-STREET-SELF-TEST.ps1')\n"
                                           '        self.assertIn("-Label \'JUDGE\'", src)\n'
                                           '        self.assertIn("-Label \'MANAGER\'", src)\n'
                                           '        self.assertIn("lib\\\\HostAdapter.ps1", src)\n'
                                           "        self.assertIn('[QUICK MANAGER]', src)\n"
                                           '        self.assertNotIn("-Label \'LOUIS\'", '
                                           'src[src.find("$gridOk="):src.find("$classicUiOk=")])\n'
                                           '        self.assertNotIn("-Label \'CAINE\'", '
                                           'src[src.find("$gridOk="):src.find("$classicUiOk=")])\n'
                                           '\n'
                                           '    def test_dashboard_routing_check_scopes_to_main_choice_switch(self):\n'
                                           "        src = text('RUN-STREET-SELF-TEST.ps1')\n"
                                           "        section = src[src.find('$dashboardPath='):src.find('$resilientStartupOk=')]\n"
                                           "        self.assertRegex(section, r'(?i)mainSwitch|switch\\(\\$choice\\)')\n"
                                           '        self.assertNotRegex(section, '
                                           "r'handlerChoices=@\\(\\[regex\\]::Matches\\(\\$dashboardText')\n"
                                           '\n'
                                           "if __name__ == '__main__':\n"
                                           '    unittest.main()\n',
 'test_v24_4_web_loop_repair.py': 'import pathlib, re, unittest\n'
                                  '\n'
                                  'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                  '\n'
                                  'def text(rel):\n'
                                  "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                  '\n'
                                  'class V244WebLoopRepairTests(unittest.TestCase):\n'
                                  '    def test_judge_completion_transport_failure_fails_closed_to_revise(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  '        block = '
                                  "re.search(r'function\\s+Complete-StreetLouisDecisionFromReview\\s*\\{(?P<body>.*?)\\n\\}', src, re.S | "
                                  're.I)\n'
                                  '        self.assertIsNotNone(block)\n'
                                  "        body = block.group('body')\n"
                                  "        self.assertRegex(body, r'if\\s*\\(\\s*-not\\s+\\$turn\\.Success\\s*\\)[\\s\\S]*?\\$FailClosed', "
                                  "'Judge transport failure must branch on FailClosed')\n"
                                  '        self.assertRegex(body, r"decision=\'REVISE\'", \'Judge fail-closed transport path must route '
                                  "REVISE')\n"
                                  "        self.assertIn('fail-closed-completion-transport', body)\n"
                                  '\n'
                                  '    def test_manager_completion_failure_fails_closed_to_promotion_without_fabricating_fail(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  "        block = re.search(r'function\\s+Complete-StreetCaineGateFromReview\\s*\\{(?P<body>.*?)\\n\\}', "
                                  'src, re.S | re.I)\n'
                                  '        self.assertIsNotNone(block)\n'
                                  "        body = block.group('body')\n"
                                  '        self.assertIn("finalGate=\'UNKNOWN\';valid=$false", body)\n'
                                  '        self.assertIn("\'routing-ambiguous-deferred\'", body)\n'
                                  '        self.assertIn("\'routing-transport-deferred\'", body)\n'
                                  "        self.assertIn('No approval and no substantive FAIL were inferred', body)\n"
                                  '        self.assertRegex(body, '
                                  'r"controller-hard-truth-failure[\\s\\S]*?finalGate=\'FAIL\'|finalGate=\'FAIL\'[\\s\\S]*?controller-hard-truth-failure")\n'
                                  '\n'
                                  '    def test_web_pointer_exports_structured_outcome_class(self):\n'
                                  "        src = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                  "        self.assertRegex(src, r'outcomeClass\\s*=')\n"
                                  "        self.assertIn('TRANSIENT_INFRASTRUCTURE', src)\n"
                                  "        self.assertIn('SEMANTIC_REJECTED', src)\n"
                                  "        self.assertIn('SOURCE_LIMITED', src)\n"
                                  '\n'
                                  '    def test_semantic_rejection_is_explicit_after_one_bounded_repair(self):\n'
                                  "        src = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                  '        self.assertRegex(src, r"SEMANTIC_REJECTED:.*one bounded repair", \'Post-repair validator '
                                  "failure must be explicitly classified')\n"
                                  '\n'
                                  '    def test_parent_handles_semantic_rejection_without_throwing_outer_failure(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  "        block = re.search(r'function\\s+Invoke-StreetWebLearningCycle\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                  're.S | re.I)\n'
                                  '        self.assertIsNotNone(block)\n'
                                  "        body = block.group('body')\n"
                                  "        self.assertIn('SEMANTIC_REJECTED', body)\n"
                                  '        self.assertRegex(body, r"Status\\s+\'rejected\'|Status\\s+rejected")\n'
                                  '        self.assertRegex(body, r"Reason=\'SEMANTIC_REJECTED\'")\n'
                                  "        self.assertIn('Advance-StreetLearningWebQuestion', body)\n"
                                  '\n'
                                  '    def test_transient_infrastructure_is_bounded_per_question_without_failure_streak(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  "        block = re.search(r'function\\s+Invoke-StreetWebLearningCycle\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                  're.S | re.I)\n'
                                  '        self.assertIsNotNone(block)\n'
                                  "        body = block.group('body')\n"
                                  "        self.assertIn('TRANSIENT_INFRASTRUCTURE', body)\n"
                                  "        self.assertRegex(body, r'webInfrastructureRetryCount')\n"
                                  '        self.assertRegex(body, r"Reason=\'TRANSIENT_INFRASTRUCTURE_RETRY\'")\n'
                                  '        self.assertRegex(body, r"Reason=\'TRANSIENT_INFRASTRUCTURE_ROTATED\'")\n'
                                  '\n'
                                  '    def test_transient_retry_fields_are_initialized_in_persistent_state(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  "        state_block = re.search(r'function\\s+Read-StreetLearningState\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                  're.S | re.I)\n'
                                  '        self.assertIsNotNone(state_block)\n'
                                  "        body = state_block.group('body')\n"
                                  "        self.assertIn('webInfrastructureRetryQuestion', body)\n"
                                  "        self.assertIn('webInfrastructureRetryCount', body)\n"
                                  '\n'
                                  '    def test_managed_web_certifier_treats_safe_noncommit_outcomes_as_inconclusive_warn(self):\n'
                                  "        src = text('tools/TEST-STREET-MANAGED-WEB.ps1')\n"
                                  "        self.assertIn('semanticRejected', src)\n"
                                  "        self.assertIn('transientInfrastructure', src)\n"
                                  '        self.assertRegex(src, '
                                  'r"\\$sourceLimited\\s*-or\\s*\\$semanticRejected\\s*-or\\s*\\$transientInfrastructure")\n'
                                  "        self.assertIn('inconclusive certification evidence', src)\n"
                                  '\n'
                                  '    def test_unattended_cycle_treats_new_web_outcomes_as_non_failure_results(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  '        self.assertIn("semantic-rejected-no-acceptance", src)\n'
                                  '        self.assertIn("transient-infrastructure-retry", src)\n'
                                  '        self.assertIn("transient-infrastructure-rotated", src)\n'
                                  "        controller = text('RUN-STREET-UNATTENDED.ps1')\n"
                                  "        self.assertIn('semantic-rejected-no-acceptance', controller)\n"
                                  "        self.assertIn('transient-infrastructure-retry', controller)\n"
                                  "        self.assertIn('transient-infrastructure-rotated', controller)\n"
                                  '\n'
                                  "if __name__ == '__main__':\n"
                                  '    unittest.main()\n',
 'test_v24_5_web_stability.py': 'import pathlib, re, unittest\n'
                                '\n'
                                'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                '\n'
                                'def text(rel):\n'
                                "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                '\n'
                                'class V245WebStabilityTests(unittest.TestCase):\n'
                                '    def test_release_identity_is_245(self):\n'
                                '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", text(\'lib/ReleaseProfile.ps1\'))\n'
                                '\n'
                                '    def test_single_provider_blip_does_not_define_global_infrastructure_outage(self):\n'
                                "        src = text('lib/NativeStreetResearch.ps1')\n"
                                '        block = '
                                "re.search(r'function\\s+Test-StreetWebSearchInfrastructureImpaired\\s*\\{(?P<body>.*?)\\n\\}', src, re.S "
                                '| re.I)\n'
                                "        self.assertIsNotNone(block, 'Dedicated infrastructure-impairment classifier is required')\n"
                                "        body = block.group('body')\n"
                                "        self.assertIn('HealthyResponses', body)\n"
                                "        self.assertIn('InfrastructureFailures', body)\n"
                                "        self.assertRegex(body, r'InfrastructureFailures\\s*-ge\\s*\\$HealthyResponses')\n"
                                '\n'
                                '    def test_zero_host_initial_discovery_gets_reduced_rescue_budget(self):\n'
                                "        src = text('lib/NativeStreetResearch.ps1')\n"
                                "        block = re.search(r'function\\s+Get-StreetWebSearchRescueQueryBudget\\s*\\{(?P<body>.*?)\\n\\}', "
                                'src, re.S | re.I)\n'
                                "        self.assertIsNotNone(block, 'Rescue-budget helper is required')\n"
                                "        body = block.group('body')\n"
                                "        self.assertRegex(body, r'DistinctHostCount\\s*-ge\\s*\\$MinimumSources[\\s\\S]*?return\\s+0')\n"
                                "        self.assertRegex(body, r'return\\s+1')\n"
                                '\n'
                                '    def test_web_runner_uses_impairment_classifier_and_warns_on_minor_provider_failure(self):\n'
                                "        src = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                "        self.assertIn('Test-StreetWebSearchInfrastructureImpaired', src)\n"
                                "        self.assertIn('Search provider warning', src)\n"
                                "        self.assertRegex(src, r'if\\s*\\(\\s*Test-StreetWebSearchInfrastructureImpaired')\n"
                                '        self.assertRegex(src, r"Search provider warning[\\s\\S]*?SOURCE_POOL_EXHAUSTED")\n'
                                '\n'
                                '    def test_web_runner_uses_bounded_rescue_budget(self):\n'
                                "        src = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                "        self.assertIn('Get-StreetWebSearchRescueQueryBudget', src)\n"
                                "        self.assertIn('rescueQueryBudget', src)\n"
                                "        self.assertIn('reduced rescue budget', src)\n"
                                '\n'
                                '    def test_diversity_log_distinguishes_urls_from_hosts(self):\n'
                                "        src = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                "        self.assertIn('freshCanonicalUrls=', src)\n"
                                "        self.assertIn('freshDistinctHosts=', src)\n"
                                '\n'
                                '    def test_current_operator_copy_uses_judge_and_manager(self):\n'
                                "        unattended = text('RUN-STREET-UNATTENDED.ps1')\n"
                                "        learning = text('lib/LearningLoop.ps1')\n"
                                "        web = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                "        self.assertIn('Judge review', learning)\n"
                                "        self.assertIn('Manager periodic/final review', learning)\n"
                                "        self.assertNotIn('Louis review, Caine periodic/final review', learning)\n"
                                "        self.assertIn('Learner/Judge/Manager managed work-context', unattended)\n"
                                "        self.assertIn('Learner/Judge/Manager managed work-context', web)\n"
                                '        self.assertNotIn("+\' | Caine \'+", unattended)\n'
                                "        self.assertNotIn('Periodic Caine semantic manager result', unattended)\n"
                                '\n'
                                '    def test_focused_and_overnight_gates_include_v245_suite(self):\n'
                                "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                "        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                "        self.assertIn('test_v24_5_web_stability.py', focused)\n"
                                "        self.assertIn('Assert-StreetExactCertificationResultSet', focused)\n"
                                "        self.assertIn('test_v24_9_reliability_kernel.py', focused)\n"
                                "        self.assertIn('04M-V24.5-WEB-STABILITY', overnight)\n"
                                "        self.assertIn('test_v24_5_web_stability.py', overnight)\n"
                                '\n'
                                "if __name__ == '__main__':\n"
                                '    unittest.main()\n',
 'test_v24_6_reliability_kernel.py': 'import pathlib, re, unittest\n'
                                     '\n'
                                     'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                     '\n'
                                     'def text(rel):\n'
                                     "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                     '\n'
                                     'class V246ReliabilityKernelTests(unittest.TestCase):\n'
                                     '    def test_release_identity_is_246(self):\n'
                                     '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", text(\'lib/ReleaseProfile.ps1\'))\n'
                                     '\n'
                                     '    def test_reliability_guard_exists_with_core_contracts(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     '        for fn in (\n'
                                     "            'Read-StreetRecoverableJson','Get-StreetStorageHealth','Get-StreetMemoryHealth',\n"
                                     '            '
                                     "'Write-StreetControllerHeartbeat','Get-StreetHeartbeatStatus','Get-StreetTimeDiscontinuity',\n"
                                     "            'Get-StreetProviderCircuitDecision','Register-StreetProviderResult',\n"
                                     "            'Get-StreetSourceLimitedDelaySeconds','Get-StreetRuntimeFingerprint',\n"
                                     "            'Get-StreetFailureFingerprint','Register-StreetFailureFingerprint',\n"
                                     "            'Get-StreetDeterministicCommitId','Register-StreetCommittedWorkId',\n"
                                     "            'Invoke-StreetReliabilityPreflight'):\n"
                                     "            self.assertRegex(src, rf'function\\s+{re.escape(fn)}\\s*\\{{')\n"
                                     '        self.assertIn("reliability-state.json", src)\n'
                                     '        self.assertIn("controller-heartbeat.json", src)\n'
                                     '\n'
                                     '    def test_recoverable_json_quarantines_invalid_primary_and_revalidates_backup(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     "        block = re.search(r'function\\s+Read-StreetRecoverableJson\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                     're.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        self.assertIn('BackupPath', body)\n"
                                     "        self.assertIn('Validator', body)\n"
                                     "        self.assertRegex(body, r'corrupt-')\n"
                                     "        self.assertRegex(body, r'Recovered')\n"
                                     "        self.assertRegex(body, r'STATE_UNRECOVERABLE')\n"
                                     '\n'
                                     '    def test_durable_atomic_write_flushes_and_readback_verifies(self):\n'
                                     "        src = text('lib/AtomicFiles.ps1')\n"
                                     "        self.assertRegex(src, r'function\\s+Write-StreetUtf8NoBomDurable\\s*\\{')\n"
                                     "        self.assertIn('FileOptions]::WriteThrough', src)\n"
                                     "        self.assertRegex(src, r'Flush\\(\\$true\\)')\n"
                                     "        self.assertIn('Durable', src)\n"
                                     "        self.assertRegex(src, r'ReadAllText')\n"
                                     '\n'
                                     '    def test_learning_state_uses_recovery_generation_and_durable_backup(self):\n'
                                     "        src = text('lib/LearningLoop.ps1')\n"
                                     "        self.assertIn('Read-StreetRecoverableJson', src)\n"
                                     "        self.assertIn('generation', src)\n"
                                     "        self.assertRegex(src, r'function\\s+Save-StreetLearningState[\\s\\S]*?generation')\n"
                                     "        self.assertRegex(src, r'Write-StreetLearningJsonAtomic[\\s\\S]*?Durable')\n"
                                     '\n'
                                     '    def test_web_history_has_chained_retirement_ledger_and_backup_replay(self):\n'
                                     "        src = text('lib/WebSourceHistory.ps1')\n"
                                     "        for token in ('Get-StreetWebRetirementLedgerPath','Append-StreetWebRetirementLedgerRecord',\n"
                                     '                      '
                                     "'Read-StreetWebRetirementLedger','Verify-StreetWebRetirementLedger','ledgerSequence',\n"
                                     "                      'previousHash','recordHash'):\n"
                                     '            self.assertIn(token, src)\n'
                                     "        self.assertIn('Read-StreetRecoverableJson', src)\n"
                                     "        self.assertRegex(src, r'Write-StreetJsonAtomic[\\s\\S]*?BackupPath')\n"
                                     "        self.assertRegex(src, r'report-completed|historical-success-import')\n"
                                     '\n'
                                     '    def '
                                     'test_retirement_ledger_is_physically_append_only_and_tolerates_only_partial_final_tail(self):\n'
                                     "        src = text('lib/WebSourceHistory.ps1')\n"
                                     "        self.assertIn('FileMode]::Append', src)\n"
                                     "        self.assertRegex(src, r'Flush\\(\\$true\\)')\n"
                                     "        self.assertIn('PARTIAL_FINAL_RECORD', src)\n"
                                     "        self.assertIn('SetLength', src)\n"
                                     '        self.assertNotRegex(src, '
                                     "r'Append-StreetWebRetirementLedgerRecord[\\s\\S]{0,2500}Write-StreetUtf8NoBomDurable -Path "
                                     "\\$ledgerPath')\n"
                                     '\n'
                                     '    def test_url_once_recovery_uses_streaming_authoritative_index(self):\n'
                                     "        src = text('lib/WebSourceHistory.ps1')\n"
                                     "        block = re.search(r'function\\s+Read-StreetWebSourceHistory\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                     're.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        self.assertIn('Initialize-StreetWebRetirementIndex', body)\n"
                                     "        self.assertIn('Limit-StreetWebSourceHotHistory', body)\n"
                                     "        self.assertRegex(body, r'ledgerSequence')\n"
                                     "        self.assertNotIn('Read-StreetWebRetirementLedger', body)\n"
                                     "        self.assertIn('Invoke-StreetWebRetirementLedgerScan', src)\n"
                                     '\n'
                                     '    def test_release_profile_contains_resource_circuit_and_quarantine_limits(self):\n'
                                     "        src = text('lib/ReleaseProfile.ps1')\n"
                                     "        for token in ('ReliabilityDiskLowBytes','ReliabilityDiskCriticalBytes',\n"
                                     "                      'ReliabilityMemoryLowBytes','ReliabilityMemoryCriticalBytes',\n"
                                     "                      'ReliabilityHeartbeatStaleSeconds','ReliabilityProviderFailureThreshold',\n"
                                     "                      'ReliabilityProviderCooldownSeconds','ReliabilityProviderCooldownMaxSeconds',\n"
                                     '                      '
                                     "'ReliabilityFailureFingerprintLimit','ReliabilitySourceLimitedDelayMaxSeconds'):\n"
                                     '            self.assertIn(token, src)\n'
                                     '\n'
                                     '    def test_controller_loads_guard_runs_preflight_and_writes_heartbeat(self):\n'
                                     "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                     "        self.assertIn('lib\\\\ReliabilityGuard.ps1', src)\n"
                                     "        self.assertIn('Invoke-StreetReliabilityPreflight', src)\n"
                                     "        self.assertIn('Write-StreetControllerHeartbeat', src)\n"
                                     "        self.assertIn('Get-StreetTimeDiscontinuity', src)\n"
                                     "        self.assertIn('WAKE_REVALIDATION', src)\n"
                                     "        self.assertIn('WORK_QUARANTINED', src)\n"
                                     "        self.assertIn('Get-StreetRuntimeFingerprint', src)\n"
                                     '\n'
                                     '    def test_web_runner_uses_provider_circuits_and_resource_preflight(self):\n'
                                     "        src = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                     "        self.assertIn('lib\\\\ReliabilityGuard.ps1', src)\n"
                                     "        self.assertIn('Get-StreetProviderCircuitDecision', src)\n"
                                     "        self.assertIn('Register-StreetProviderResult', src)\n"
                                     "        self.assertIn('Get-StreetStorageHealth', src)\n"
                                     "        self.assertIn('Get-StreetMemoryHealth', src)\n"
                                     "        self.assertIn('PROVIDER_CIRCUIT_OPEN', src)\n"
                                     "        self.assertIn('DISK_CRITICAL', src)\n"
                                     '\n'
                                     '    def test_source_limited_backoff_is_separate_from_failure_streak(self):\n'
                                     "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                     "        self.assertIn('sourceLimitedStreak', src)\n"
                                     "        self.assertIn('Get-StreetSourceLimitedDelaySeconds', src)\n"
                                     "        self.assertRegex(src, r'SOURCE_LIMITED[\\s\\S]*?sourceLimitedStreak')\n"
                                     "        self.assertRegex(src, r'web[\\s\\S]*?sourceLimitedStreak\\s*=\\s*0')\n"
                                     '\n'
                                     '    def test_failure_fingerprint_quarantine_excludes_safe_routing_outcomes(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     '        block = '
                                     "re.search(r'function\\s+Register-StreetFailureFingerprint\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                     're.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        for token in ('SOURCE_LIMITED','REVISE','FAIL'):\n"
                                     '            self.assertIn(token, body)\n'
                                     "        self.assertIn('WORK_QUARANTINED', body)\n"
                                     '\n'
                                     '    def '
                                     'test_work_quarantine_never_swallows_global_configuration_or_terminal_manager_failures(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     '        block = '
                                     "re.search(r'function\\s+Register-StreetFailureFingerprint\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetDeterministicCommitId)', "
                                     'src, re.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        self.assertIn('DETERMINISTIC_CONFIGURATION', body)\n"
                                     "        self.assertIn('TERMINAL_SEMANTIC', body)\n"
                                     '        self.assertIn("Classification=\'EXCLUDED\'", body)\n'
                                     '\n'
                                     '    def test_dashboard_has_controller_liveness_status(self):\n'
                                     "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                     "        self.assertIn('Get-StreetHeartbeatStatus', src)\n"
                                     "        for token in ('ACTIVE','SLOW/BUSY','SUSPENDED/RECOVERING','STALE','UNKNOWN'):\n"
                                     '            self.assertIn(token, src)\n'
                                     '\n'
                                     '    def test_busy_heartbeat_does_not_look_stale_during_bounded_model_turn(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     "        block = re.search(r'function\\s+Get-StreetHeartbeatStatus\\s*\\{(?P<body>.*?)\\n\\}', src, "
                                     're.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     '        self.assertIn("\'BUSY\'", body)\n'
                                     "        self.assertIn('AgentTimeoutSeconds', body)\n"
                                     '\n'
                                     '    def test_runtime_fingerprint_covers_dependency_identity(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     "        block = re.search(r'function\\s+Get-StreetRuntimeFingerprint\\s*\\{(?P<body>.*?)\\n\\}', "
                                     'src, re.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        for token in ('Python','OpenClaw','Ollama','ModelProfile','Learner','Objective','Release'):\n"
                                     '            self.assertIn(token, body)\n'
                                     '\n'
                                     '    def test_commit_ids_are_deterministic_and_persisted(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     "        self.assertIn('SHA256', src)\n"
                                     "        self.assertIn('recentCommittedIds', src)\n"
                                     "        learning = text('lib/LearningLoop.ps1')\n"
                                     "        self.assertIn('Get-StreetDeterministicCommitId', learning)\n"
                                     "        self.assertIn('Register-StreetCommittedWorkId', learning)\n"
                                     '\n'
                                     '    def test_native_chaos_certification_covers_required_failures(self):\n'
                                     "        src = text('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')\n"
                                     '        for token in '
                                     "('corrupt-primary-valid-backup','newer-backup-generation-wins','both-state-copies-corrupt','retirement-ledger-replay',\n"
                                     '                      '
                                     "'retirement-ledger-tamper','atomic-write-interruption','disk-critical','memory-critical',\n"
                                     '                      '
                                     "'sleep-forward-gap','clock-backward-jump','stale-lock-pid-reuse','provider-circuit-open',\n"
                                     '                      '
                                     "'provider-circuit-recovery','source-limited-cooldown','runtime-fingerprint-drift',\n"
                                     '                      '
                                     "'heartbeat-write-failure','heartbeat-stale-detection','commit-replay-idempotent','work-quarantine',\n"
                                     "                      'provider-single-failure-does-not-open','source-limited-reset-on-success',\n"
                                     '                      '
                                     "'web-history-corrupt-primary-ledger-replay','semantic-rejected-reserved-transition',\n"
                                     "                      'manager-routing-deferred-fail-safe','manager-routing-transport-distinction',\n"
                                     '                      '
                                     "'manager-substantive-fail-remains-terminal','cross-file-reconciliation-mid-commit',\n"
                                     "                      'judge-routing-fail-closed','support-bundle-redaction'):\n"
                                     '            self.assertIn(token, src)\n'
                                     "        self.assertIn('STREET_ADVISORY_HOME', src)\n"
                                     "        self.assertIn('TEMP', src.upper())\n"
                                     '\n'
                                     '    def test_focused_gate_includes_v246_static_suite_and_native_chaos(self):\n'
                                     "        src = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                     "        self.assertIn('test_v24_6_reliability_kernel.py', src)\n"
                                     "        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', src)\n"
                                     "        self.assertIn('Assert-StreetExactCertificationResultSet', src)\n"
                                     "        self.assertIn('test_v24_9_reliability_kernel.py', src)\n"
                                     '\n'
                                     '    def test_periodic_manager_distinguishes_routing_failure_from_substantive_fail(self):\n'
                                     "        learning = text('lib/LearningLoop.ps1')\n"
                                     '        block = '
                                     "re.search(r'function\\s+Invoke-StreetPeriodicCaineReview\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetActiveSourceLimitedQuestions)', "
                                     'learning, re.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        self.assertIn('PERIODIC_CAINE_ROUTING_DEFERRED', body)\n"
                                     "        self.assertIn('No approval and no substantive systemic FAIL were inferred', body)\n"
                                     "        unattended = text('RUN-STREET-UNATTENDED.ps1')\n"
                                     '        classifier = '
                                     "re.search(r'function\\s+Get-StreetLearningFailureClassification\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetUnattendedRuntimeFingerprint)', "
                                     'unattended, re.S|re.I)\n'
                                     '        self.assertIsNotNone(classifier)\n'
                                     "        cbody = classifier.group('body')\n"
                                     '        self.assertIn("^PERIODIC_CAINE_ROUTING_TRANSPORT:", cbody)\n'
                                     '        self.assertIn("return \'REVIEW_ROUTING_TRANSPORT\'", cbody)\n'
                                     '        self.assertRegex(cbody, '
                                     "r'ROUTING_EXHAUSTED\\|ROUTING_AMBIGUOUS\\|ROUTING_DEFERRED.*?REVIEW_ROUTING')\n"
                                     '        self.assertIn("if($failureClass -in @(\'REVIEW_ROUTING\',\'REVIEW_ROUTING_TRANSPORT\'))", '
                                     'unattended)\n'
                                     "        self.assertIn('did not increment the learning failure streak', unattended)\n"
                                     "        self.assertIn('Periodic Caine coaching gate identified a systemic problem', cbody)\n"
                                     '        self.assertIn("return \'TERMINAL_SEMANTIC\'", cbody)\n'
                                     '\n'
                                     '    def test_methodology_loader_uses_one_consistent_profile_variable(self):\n'
                                     "        src = text('lib/AdvisoryMethodology.ps1')\n"
                                     '        block = '
                                     "re.search(r'function\\s+Get-StreetAdvisoryMethodologyProfile\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetAdvisoryMethodologyPromptBlock)', "
                                     'src, re.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        body = block.group('body')\n"
                                     "        assigned = re.findall(r'try\\{\\$(\\w+)\\s*=.*?ConvertFrom-Json', body, re.S|re.I)\n"
                                     '        self.assertEqual(len(assigned), 1)\n'
                                     '        name = assigned[0]\n'
                                     "        self.assertIn(f'${name}.schemaVersion', body)\n"
                                     "        self.assertIn(f'return ${name}', body)\n"
                                     '\n'
                                     '    def test_reconciliation_signature_matches_unattended_call(self):\n'
                                     "        learning = text('lib/LearningLoop.ps1')\n"
                                     '        block = '
                                     "re.search(r'function\\s+Repair-StreetDerivedLearningState\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetLearningLockOwner)', "
                                     'learning, re.S|re.I)\n'
                                     '        self.assertIsNotNone(block)\n'
                                     "        self.assertIn('ReleaseVersion', block.group('body')[:400])\n"
                                     "        unattended = text('RUN-STREET-UNATTENDED.ps1')\n"
                                     "        self.assertIn('Repair-StreetDerivedLearningState -Paths $Paths -State $State "
                                     "-ReleaseVersion', unattended)\n"
                                     '\n'
                                     '    def test_overnight_requires_v246_reliability_chaos_coverage(self):\n'
                                     "        src = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                     "        self.assertIn('04N-V25.9-RELIABILITY-CHAOS', src)\n"
                                     "        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', src)\n"
                                     "        self.assertIn('reliability-chaos', src)\n"
                                     "        handoff = text('lib/OvernightHandoff.ps1')\n"
                                     "        self.assertIn('04N-V25.9-RELIABILITY-CHAOS', handoff)\n"
                                     '\n'
                                     '    def test_diagnostics_collects_bounded_reliability_status(self):\n'
                                     "        src = text('COLLECT-STREET-DIAGNOSTICS.ps1')\n"
                                     "        self.assertIn('reliability-state.json', src)\n"
                                     "        self.assertIn('controller-heartbeat.json', src)\n"
                                     "        self.assertIn('retirement-ledger', src)\n"
                                     "        self.assertIn('Redact', src)\n"
                                     '\n'
                                     '    def test_portable_sync_does_not_merge_machine_local_reliability_state(self):\n'
                                     "        src = text('lib/PortableSync.ps1')\n"
                                     "        self.assertRegex(src, r'runtime|reliability')\n"
                                     '\n'
                                     '    def test_openclaw_session_cleanup_is_not_mixed_into_reliability_kernel(self):\n'
                                     "        src = text('lib/ReliabilityGuard.ps1')\n"
                                     "        self.assertNotIn('sessions delete', src.lower())\n"
                                     "        self.assertNotIn('sessions cleanup --enforce', src.lower())\n"
                                     '\n'
                                     '    def test_self_test_exercises_v246_reliability_chaos_contract(self):\n'
                                     "        src = text('RUN-STREET-SELF-TEST.ps1')\n"
                                     "        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', src)\n"
                                     "        self.assertIn('v25.0 reliability chaos', src.lower())\n"
                                     '\n'
                                     '    def test_quarantined_web_work_rotates_topic(self):\n'
                                     "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                     "        self.assertIn('WORK_QUARANTINED', src)\n"
                                     "        self.assertIn('Advance-StreetLearningWebQuestion', src)\n"
                                     "        self.assertIn('-SkipCuriosity', src)\n"
                                     '\n'
                                     '    def test_role_runner_degrades_or_defers_extended_context_under_memory_pressure(self):\n'
                                     "        src = text('lib/RoleRunner.ps1')\n"
                                     "        self.assertIn('Get-StreetMemoryHealth', src)\n"
                                     "        self.assertIn('Wait-StreetModelResourceAdmission', src)\n"
                                     "        self.assertIn('MEMORY_LOW_CONTEXT_DOWNSHIFT', src)\n"
                                     "        self.assertNotIn('RESOURCE_PRESSURE_MEMORY_DEFERRED: refusing new model turn while memory is "
                                     "below the reliability threshold', src)\n"
                                     '\n'
                                     '    def test_cleanup_retention_never_targets_authoritative_reliability_or_learning_state(self):\n'
                                     "        src = text('CLEAN-STREET-OLD-JUNK.ps1')\n"
                                     "        self.assertIn('older disposable learning run log', src)\n"
                                     "        self.assertIn('older disposable diagnostics report', src)\n"
                                     '        for protected in '
                                     "('reliability-state.json','web-source-history.json','web-retirement-ledger.jsonl','learning-state.json'):\n"
                                     '            self.assertNotRegex(src, r"Add-CleanupCandidate[^\\n]*" + protected.replace(\'.\', '
                                     "r'\\.'))\n"
                                     '\n'
                                     '\n'
                                     '    def test_upgrade_rehearsal_uses_current_v246_certification_labels(self):\n'
                                     "        s=text('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')\n"
                                     "        self.assertIn('v25.9 could not normalize', s)\n"
                                     '        self.assertIn("test-learner-v253-cert", s)\n'
                                     '        self.assertIn("v253-cert-", s)\n'
                                     '        self.assertNotIn("test-learner-v245-cert", s)\n'
                                     '\n'
                                     "if __name__ == '__main__':\n"
                                     '    unittest.main()\n',
 'test_v24_7_reliability_hardening.py': 'import pathlib, re, unittest\n'
                                        '\n'
                                        'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                        '\n'
                                        'def text(rel):\n'
                                        "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                        '\n'
                                        'def function_block(src, name):\n'
                                        '    m = '
                                        "re.search(rf'(?ims)^function\\s+{re.escape(name)}\\s*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                        'src)\n'
                                        '    if not m:\n'
                                        '        return None\n'
                                        "    return m.group('body')\n"
                                        '\n'
                                        'class V247ReliabilityHardeningTests(unittest.TestCase):\n'
                                        '    def test_release_identity_is_247(self):\n'
                                        '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", '
                                        "text('lib/ReleaseProfile.ps1'))\n"
                                        '\n'
                                        '    def '
                                        'test_learningloop_startup_parse_defect_is_fixed_and_commit_reconcile_is_not_silent(self):\n'
                                        "        src = text('lib/LearningLoop.ps1')\n"
                                        "        self.assertNotIn('Register-StreetCommittedWorkId -CommitId ([string]$commitId)}', src)\n"
                                        '        self.assertRegex(src, '
                                        "r'Register-StreetCommittedWorkId\\s+-CommitId\\s+\\(\\[string\\]\\$commitId\\)\\)')\n"
                                        "        repair = function_block(src, 'Repair-StreetDerivedLearningState')\n"
                                        '        self.assertIsNotNone(repair)\n'
                                        '        self.assertNotRegex(repair, '
                                        "r'(?is)Register-StreetCommittedWorkId.*?catch\\s*\\{\\s*\\}')\n"
                                        '\n'
                                        '    def test_preimport_source_gate_exists(self):\n'
                                        "        src = text('lib/SourceValidation.ps1')\n"
                                        "        self.assertIn('System.Management.Automation.Language.Parser]::ParseFile', src)\n"
                                        "        self.assertIn('function Test-StreetPowerShellSourceTree', src)\n"
                                        "        self.assertIn('function Assert-StreetPowerShellSourceTree', src)\n"
                                        "        gate = text('tools/TEST-STREET-SOURCE-GATE.ps1')\n"
                                        "        self.assertIn('Assert-StreetPowerShellSourceTree', gate)\n"
                                        "        self.assertIn('SOURCE-PARSE', gate)\n"
                                        '\n'
                                        '    def test_entrypoints_run_source_gate_before_loading_application_libraries(self):\n'
                                        '        for rel in '
                                        "('Street-Advisory-Dashboard.ps1','RUN-STREET-SELF-TEST.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1','CHECK-STREET-RUNTIME.ps1'):\n"
                                        '            src = text(rel)\n'
                                        "            gate = src.find('SourceValidation.ps1')\n"
                                        "            first_lib = src.find('lib\\\\ReleaseProfile.ps1')\n"
                                        '            if first_lib < 0:\n'
                                        '                first_lib = src.find("\'ReleaseProfile.ps1\'")\n'
                                        '            self.assertGreaterEqual(gate, 0, rel)\n'
                                        '            self.assertGreater(first_lib, gate, rel)\n'
                                        '\n'
                                        '    def test_runtime_checker_validates_required_dependency_files_before_dot_sourcing(self):\n'
                                        "        src = text('CHECK-STREET-RUNTIME.ps1')\n"
                                        "        self.assertIn('Test-Path -LiteralPath $modulePath -PathType Leaf', src)\n"
                                        "        self.assertIn('RUNTIME_DEPENDENCY_MISSING', src)\n"
                                        '\n'
                                        '    def test_bounded_shared_tail_reader_uses_seek_and_disposes_resources(self):\n'
                                        "        src = text('lib/AtomicFiles.ps1')\n"
                                        "        block = function_block(src, 'Read-StreetUtf8SharedTail')\n"
                                        '        self.assertIsNotNone(block)\n'
                                        "        self.assertIn('MaximumBytes', block)\n"
                                        "        self.assertIn('Seek(', block)\n"
                                        "        self.assertIn('FileShare]::ReadWrite', block)\n"
                                        "        self.assertIn('FileShare]::Delete', block)\n"
                                        "        self.assertIn('$reader.Dispose()', block)\n"
                                        "        self.assertIn('$stream.Dispose()', block)\n"
                                        '\n'
                                        '    def test_diagnostics_use_bounded_tail_and_automatic_history_retention(self):\n'
                                        "        src = text('COLLECT-STREET-DIAGNOSTICS.ps1')\n"
                                        "        self.assertIn('Read-StreetUtf8SharedTail', src)\n"
                                        "        self.assertNotRegex(src, r'primaryText\\s*=\\s*Read-StreetUtf8SharedText')\n"
                                        "        self.assertIn('Invoke-StreetDiagnosticRetention', src)\n"
                                        "        self.assertIn('LATEST.json', src)\n"
                                        '\n'
                                        '    def test_unattended_log_is_rolled_and_long_waits_refresh_heartbeat(self):\n'
                                        "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                        "        self.assertIn('Invoke-StreetTextLogRollover', src)\n"
                                        "        self.assertIn('function Wait-StreetControllerResponsive', src)\n"
                                        "        wait = function_block(src, 'Wait-StreetControllerResponsive')\n"
                                        '        self.assertIsNotNone(wait)\n'
                                        "        self.assertIn('Write-StreetControllerHeartbeat', wait)\n"
                                        "        self.assertIn('StopFile', wait)\n"
                                        '\n'
                                        '    def test_process_provider_has_detached_lifecycle_and_linux_tree_support(self):\n'
                                        "        src = text('lib/HostAdapter.ps1')\n"
                                        '        for fn in '
                                        "('Start-StreetDetachedProcess','Get-StreetProcessIdentity','Get-StreetProcessDescendants','Stop-StreetOwnedProcessTree'):\n"
                                        "            self.assertIn('function '+fn, src)\n"
                                        "        self.assertRegex(src, r'(?i)\\bps\\b.*ppid|/proc')\n"
                                        "        detached = function_block(src, 'Start-StreetDetachedProcess')\n"
                                        '        self.assertIsNotNone(detached)\n'
                                        "        self.assertIn('$process.Dispose()', detached)\n"
                                        "        stopper = function_block(src, 'Stop-StreetOwnedProcessTree')\n"
                                        '        self.assertIsNotNone(stopper)\n'
                                        "        self.assertIn('Get-StreetProcessDescendants', stopper)\n"
                                        "        self.assertIn('ProcessStartUtc', stopper)\n"
                                        '\n'
                                        '    def test_fire_and_forget_runtime_paths_use_detached_process_api(self):\n'
                                        "        combined = '\\n'.join(text(p) for p in "
                                        "('Street-Advisory-Dashboard.ps1','lib/RuntimeTelemetry.ps1','lib/HostAdapter.ps1'))\n"
                                        "        self.assertIn('Start-StreetDetachedProcess', combined)\n"
                                        '\n'
                                        '    def test_hot_web_reports_are_bounded_and_accepted_metadata_is_externalized(self):\n'
                                        "        release = text('lib/ReleaseProfile.ps1')\n"
                                        "        self.assertIn('HotWebReportLimit', release)\n"
                                        "        accepted = text('lib/AcceptedWorkStore.ps1')\n"
                                        '        for fn in '
                                        "('Write-StreetAcceptedWorkRecord','Get-StreetAcceptedWorkRecord','Limit-StreetHotWebReports'):\n"
                                        "            self.assertIn('function '+fn, accepted)\n"
                                        "        pending = text('lib/PendingWeb.ps1')\n"
                                        "        self.assertIn('Write-StreetAcceptedWorkRecord', pending)\n"
                                        "        self.assertIn('Limit-StreetHotWebReports', pending)\n"
                                        '\n'
                                        '    def test_retirement_ledger_normal_append_uses_head_and_marker_index(self):\n'
                                        "        src = text('lib/WebSourceHistory.ps1')\n"
                                        '        for fn in '
                                        "('Get-StreetWebRetirementLedgerHeadPath','Get-StreetWebRetirementIndexRoot','Initialize-StreetWebRetirementIndex','Read-StreetWebRetirementLedgerHead','Write-StreetWebRetirementLedgerHead','Test-StreetWebRetirementIndexed'):\n"
                                        "            self.assertIn('function '+fn, src)\n"
                                        "        append = function_block(src, 'Append-StreetWebRetirementLedgerRecord')\n"
                                        '        self.assertIsNotNone(append)\n'
                                        "        self.assertIn('Read-StreetWebRetirementLedgerHead', append)\n"
                                        "        self.assertIn('Test-StreetWebRetirementIndexed', append)\n"
                                        "        self.assertNotIn('Read-StreetWebRetirementLedger -HistoryPath', append)\n"
                                        '\n'
                                        '    def test_adaptive_memory_threshold_contract_exists(self):\n'
                                        "        src = text('lib/ReliabilityGuard.ps1')\n"
                                        "        self.assertIn('function Get-StreetAdaptiveMemoryThresholds', src)\n"
                                        "        memory = function_block(src, 'Get-StreetMemoryHealth')\n"
                                        '        self.assertIsNotNone(memory)\n'
                                        "        self.assertIn('Get-StreetAdaptiveMemoryThresholds', memory)\n"
                                        "        self.assertIn('ReliabilityMemoryLowPercent', text('lib/ReleaseProfile.ps1'))\n"
                                        "        self.assertIn('ReliabilityMemoryCriticalPercent', text('lib/ReleaseProfile.ps1'))\n"
                                        '\n'
                                        '    def test_structured_telemetry_and_storage_domains_exist(self):\n'
                                        "        storage = text('lib/StorageDomains.ps1')\n"
                                        "        self.assertIn('function Get-StreetStorageDomains', storage)\n"
                                        "        telemetry = text('lib/RuntimeTelemetry.ps1')\n"
                                        "        self.assertIn('function Get-StreetTelemetrySnapshot', telemetry)\n"
                                        "        self.assertIn('function Write-StreetTelemetrySnapshot', telemetry)\n"
                                        '        for token in '
                                        "('controller','runtime','ollama','resources','storage','learning','reliability','platform'):\n"
                                        '            self.assertIn(token, telemetry.lower())\n'
                                        "        collector = text('COLLECT-STREET-DIAGNOSTICS.ps1')\n"
                                        "        self.assertIn('Write-StreetTelemetrySnapshot', collector)\n"
                                        "        self.assertIn('metrics.prom', telemetry)\n"
                                        '\n'
                                        '    def test_error_policy_and_critical_empty_catch_gate_exist(self):\n'
                                        "        policy = text('lib/ErrorPolicy.ps1')\n"
                                        "        self.assertIn('function Invoke-StreetBestEffort', policy)\n"
                                        "        gate = text('lib/SourceValidation.ps1')\n"
                                        "        self.assertIn('CRITICAL_EMPTY_CATCH', gate)\n"
                                        "        self.assertIn('MaximumLineLengthWarning', gate)\n"
                                        '\n'
                                        '    def test_reliability_chaos_injects_v247_storage_and_process_failures(self):\n'
                                        "        src = text('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')\n"
                                        '        for case in (\n'
                                        "            'retirement-head-index-rebuild','retirement-partial-tail-recovery',\n"
                                        "            'accepted-work-identity-conflict','adaptive-edge-memory',\n"
                                        "            'process-pid-reuse-refusal','bounded-tail-read'\n"
                                        '        ):\n'
                                        '            self.assertIn("Invoke-ChaosCase \'"+case+"\'", src)\n'
                                        '        self.assertIn("\'HostAdapter\'", src)\n'
                                        '        self.assertIn("\'AcceptedWorkStore\'", src)\n'
                                        '\n'
                                        '    def test_focused_operator_runs_v247_regression_contract(self):\n'
                                        "        src = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                        "        self.assertIn('test_v24_7_reliability_hardening.py', src)\n"
                                        "        self.assertIn('test_v24_8_dlr_reliability.py', src)\n"
                                        "        self.assertIn('test_v24_8_web_retirement_consistency.py', src)\n"
                                        "        self.assertIn('Assert-StreetExactCertificationResultSet', src)\n"
                                        "        self.assertIn('test_v24_9_reliability_kernel.py', src)\n"
                                        '\n'
                                        '    def test_accelerated_endurance_tool_and_stage_exist(self):\n'
                                        "        ps = text('tools/TEST-STREET-ENDURANCE.ps1')\n"
                                        "        self.assertIn('street_endurance_probe.py', ps)\n"
                                        "        py = text('tools/street_endurance_probe.py')\n"
                                        "        for token in ('hot_state_bytes','ledger_append_ms','file_count','slope','plateau'):\n"
                                        '            self.assertIn(token, py)\n'
                                        "        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                        "        self.assertIn('04O-V25.9-ACCELERATED-ENDURANCE', overnight)\n"
                                        '\n'
                                        '    def test_overnight_requires_all_v247_reliability_capabilities(self):\n'
                                        "        src = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                        '        required_stages = (\n'
                                        '            '
                                        "'00-V25.9-SOURCE-GATE','04N-V25.9-RELIABILITY-CHAOS','04O-V25.9-ACCELERATED-ENDURANCE',\n"
                                        "            '04P-V25.9-RUNTIME-HARDENING','90-FINAL-SOURCE-GATE'\n"
                                        '        )\n'
                                        '        for stage in required_stages:\n'
                                        '            self.assertIn(stage, src)\n'
                                        '        for coverage in '
                                        "('source-parse-gate','bounded-runtime-artifacts','platform-process-supervision','hot-state-bounds','retirement-index','structured-telemetry','accelerated-endurance'):\n"
                                        '            self.assertIn("id=\'"+coverage+"\'", src)\n'
                                        '\n'
                                        '    def test_learning_state_schema_is_bumped_for_bounded_history_and_downgrade_safety(self):\n'
                                        "        src = text('lib/LearningLoop.ps1')\n"
                                        "        state = function_block(src, 'Read-StreetLearningState')\n"
                                        '        self.assertIsNotNone(state)\n'
                                        "        self.assertIn('schemaVersion = 3', state)\n"
                                        "        self.assertIn('-gt 3', state)\n"
                                        "        self.assertIn('supports (3)', state)\n"
                                        "        self.assertIn('$state.schemaVersion=3', state)\n"
                                        '\n'
                                        '    def test_upgrade_repair_externalizes_all_accepted_history_before_hot_state_trim(self):\n'
                                        "        src = text('lib/LearningLoop.ps1')\n"
                                        "        repair = function_block(src, 'Repair-StreetDerivedLearningState')\n"
                                        '        self.assertIsNotNone(repair)\n'
                                        "        externalize = repair.find('Write-StreetAcceptedWorkRecord')\n"
                                        "        limit = repair.find('Limit-StreetHotWebReports')\n"
                                        '        self.assertGreaterEqual(externalize, 0)\n'
                                        '        self.assertGreater(limit, externalize)\n'
                                        '\n'
                                        '    def test_portable_backup_root_is_durable_learning_not_mixed_home(self):\n'
                                        "        src = text('lib/StorageDomains.ps1')\n"
                                        "        block = function_block(src, 'Get-StreetStorageDomains')\n"
                                        '        self.assertIsNotNone(block)\n'
                                        "        self.assertRegex(block, r'DurableRoot\\s*=\\s*\\$learning')\n"
                                        "        backup = function_block(src, 'Get-StreetPortableBackupRoots')\n"
                                        '        self.assertIsNotNone(backup)\n'
                                        "        self.assertIn('$domains.DurableRoot', backup)\n"
                                        "        self.assertNotIn('$domains.Home', backup)\n"
                                        '\n'
                                        '    def '
                                        'test_process_tree_stop_verifies_windows_termination_and_skips_unidentified_descendants(self):\n'
                                        "        src = text('lib/HostAdapter.ps1')\n"
                                        "        stopper = function_block(src, 'Stop-StreetOwnedProcessTree')\n"
                                        '        self.assertIsNotNone(stopper)\n'
                                        "        self.assertIn('PROCESS_TREE_TERMINATION_FAILED', stopper)\n"
                                        "        self.assertIn('cannot safely identify descendant PID', stopper)\n"
                                        "        self.assertIn('$windowsIdentity=Get-StreetProcessIdentity', stopper)\n"
                                        "        self.assertLess(stopper.find('$windowsIdentity=Get-StreetProcessIdentity'), "
                                        "stopper.find('& $taskkill.Source'))\n"
                                        '\n'
                                        '    def test_package_manifest_integrity_verification_is_cross_platform(self):\n'
                                        "        path_compat = text('lib/PathCompat.ps1')\n"
                                        "        self.assertIn('function Join-StreetRelativePath', path_compat)\n"
                                        "        selftest = text('RUN-STREET-SELF-TEST.ps1')\n"
                                        "        self.assertIn('Join-StreetRelativePath -Root $PackRoot -RelativePath "
                                        "([string]$row.path)', selftest)\n"
                                        '        self.assertNotIn("$row.path.Replace(\'/\',\'\\\\\')", selftest)\n'
                                        '\n'
                                        '    def test_native_ci_runs_source_gate_before_other_powershell_tests(self):\n'
                                        "        workflow = text('.github/workflows/native-release-gate.yml')\n"
                                        "        source_gate = workflow.find('TEST-STREET-SOURCE-GATE.ps1')\n"
                                        "        audit = workflow.find('TEST-STREET-AUDIT.ps1')\n"
                                        '        self.assertGreaterEqual(source_gate, 0)\n'
                                        '        self.assertGreater(audit, source_gate)\n'
                                        "        self.assertIn('shell: [powershell, pwsh]', workflow)\n"
                                        '\n'
                                        '    def test_cumulative_v21_retest_targets_current_release(self):\n'
                                        "        src = text('RUN-STREET-v21.0-CHANGES-RETEST.ps1')\n"
                                        '        self.assertIn("v25.9 release profile (cumulative v21 retest)", src)\n'
                                        '        self.assertIn("$releaseProfile.Version -eq \'25.9\'", src)\n'
                                        '        self.assertNotIn("v24.6 release profile (cumulative v21 retest)", src)\n'
                                        '\n'
                                        '    def test_readme_current_gate_inventory_matches_current_v251(self):\n'
                                        "        readme = text('README.md')\n"
                                        "        self.assertIn('RC1-F50-STAGE5-PORTABLE', readme)\n"
                                        "        self.assertIn('PortableOllamaLifecycle.ps1', readme)\n"
                                        "        self.assertIn('PROVIDER_COOLDOWN', readme)\n"
                                        "        self.assertIn('PORTABLE-AUDIT-F47-STAGE2.md', readme)\n"
                                        '\n'
                                        '\n'
                                        '    def test_release_docs_describe_target_machine_boundary(self):\n'
                                        "        self.assertTrue((ROOT/'docs'/'AUDIT-v24.7.md').exists())\n"
                                        "        self.assertTrue((ROOT/'docs'/'FEATURE-COVERAGE-v24.7.md').exists())\n"
                                        "        audit = text('docs/AUDIT-v24.7.md')\n"
                                        "        self.assertIn('target Windows', audit)\n"
                                        "        self.assertIn('Raspberry Pi', audit)\n"
                                        "        self.assertIn('not certified in this build environment', audit.lower())\n"
                                        '\n'
                                        "if __name__ == '__main__':\n"
                                        '    unittest.main()\n',
 'test_v24_8_comprehensive_web_certification.py': 'import pathlib, re, unittest\n'
                                                  '\n'
                                                  'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                                  '\n'
                                                  'def read(rel):\n'
                                                  "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                                  '\n'
                                                  'class V248ComprehensiveWebCertificationTests(unittest.TestCase):\n'
                                                  '    def test_overnight_coverage_ledger_uses_current_release_stage_names(self):\n'
                                                  "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "        release = read('lib/ReleaseProfile.ps1')\n"
                                                  '        match = '
                                                  're.search(r"\\$script:StreetAdvisoryReleaseVersion\\s*=\\s*\'([^\']+)\'", release)\n'
                                                  '        self.assertIsNotNone(match)\n'
                                                  "        escaped = match.group(1).replace('.', r'\\.')\n"
                                                  "        block = src[src.index('function "
                                                  "Get-OvernightRegularCoverageRequirements'):src.index('function "
                                                  "Get-OvernightCoverageLedger')]\n"
                                                  '        for suffix in '
                                                  "('SOURCE-GATE','RELIABILITY-CHAOS','ACCELERATED-ENDURANCE','RUNTIME-HARDENING'):\n"
                                                  "            prefix = '00' if suffix == 'SOURCE-GATE' else "
                                                  "{'RELIABILITY-CHAOS':'04N','ACCELERATED-ENDURANCE':'04O','RUNTIME-HARDENING':'04P'}[suffix]\n"
                                                  "            self.assertIn(f'{prefix}-V{escaped}-{suffix}', block)\n"
                                                  '\n'
                                                  '    def test_managed_web_certification_validates_full_accepted_artifact_chain(self):\n'
                                                  "        src = read('tools/TEST-STREET-MANAGED-WEB.ps1')\n"
                                                  '        required_tokens = (\n'
                                                  "            'Accepted report artifact chain',\n"
                                                  "            'Exact source provenance chain',\n"
                                                  "            'Judge artifact and decision',\n"
                                                  "            'Accepted knowledge durability',\n"
                                                  "            'Manager artifact when due',\n"
                                                  "            'Get-StreetWebSourceAuditUrls',\n"
                                                  "            'streetRecordPath',\n"
                                                  "            'louisRecordPath',\n"
                                                  "            'sourceManifestPath',\n"
                                                  "            'sourceUrlsPath',\n"
                                                  "            'capsuleId',\n"
                                                  "            'accepted-work',\n"
                                                  "            'catalog/web',\n"
                                                  "            'CAINE-MANAGER-',\n"
                                                  '        )\n'
                                                  '        for token in required_tokens:\n'
                                                  '            self.assertIn(token, src)\n'
                                                  '\n'
                                                  '    def test_managed_web_certification_emits_diagnostic_evidence_bundle(self):\n'
                                                  "        src = read('tools/TEST-STREET-MANAGED-WEB.ps1')\n"
                                                  "        self.assertIn('EVIDENCE-BUNDLE', src)\n"
                                                  "        self.assertIn('evidenceBundlePath', src)\n"
                                                  "        self.assertIn('FINAL-STREET-WEB-REPORT', src)\n"
                                                  "        self.assertIn('louis-review', src)\n"
                                                  "        self.assertIn('manager-review', src)\n"
                                                  '\n'
                                                  '    def test_overnight_support_bundle_includes_managed_web_evidence(self):\n'
                                                  "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "        block = src[src.index('function "
                                                  "Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]\n"
                                                  "        self.assertIn('managed-web-evidence', block)\n"
                                                  "        self.assertIn('EVIDENCE-BUNDLE', block)\n"
                                                  "        self.assertIn('managed-web-certification', block)\n"
                                                  '\n'
                                                  '    def test_support_bundle_prioritizes_certifying_managed_web_pass_evidence(self):\n'
                                                  "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "        block = src[src.index('function "
                                                  "Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]\n"
                                                  "        self.assertIn('structuredResultPath', block)\n"
                                                  "        self.assertIn('evidenceBundlePath', block)\n"
                                                  '        self.assertIn("status -eq \'PASS\'", block)\n'
                                                  "        self.assertIn('ManagedWebPriority', block)\n"
                                                  '\n'
                                                  '    def '
                                                  'test_coverage_ledger_requires_web_report_artifact_and_acceptance_durability(self):\n'
                                                  "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "        block = src[src.index('function "
                                                  "Get-OvernightRegularCoverageRequirements'):src.index('function "
                                                  "Get-OvernightCoverageLedger')]\n"
                                                  '        self.assertIn("id=\'web-report-artifact-chain\'", block)\n'
                                                  '        self.assertIn("id=\'web-acceptance-durability\'", block)\n'
                                                  '        self.assertGreaterEqual(block.count("^05B-MANAGED-WEBONLY-END-TO-END$"), 3)\n'
                                                  '\n'
                                                  '    def test_support_zip_is_single_upload_handoff_with_summaries(self):\n'
                                                  "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "        block = src[src.index('function "
                                                  "Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]\n"
                                                  '        self.assertIn("@(\'SUMMARY.txt\',\'SUMMARY.json\')", block)\n'
                                                  "        self.assertIn('$summarySource=Join-Path $script:RunRoot $summaryName', block)\n"
                                                  "        self.assertIn('Copy-Item -LiteralPath $summarySource', block)\n"
                                                  "        self.assertIn('Upload only SUPPORT-BUNDLE.zip', block)\n"
                                                  '\n'
                                                  '    def '
                                                  'test_final_and_aborted_summaries_exist_before_final_support_bundle_build(self):\n'
                                                  "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "        final = src[src.index('function "
                                                  "Write-OvernightFinalSummary'):src.index('function Show-OvernightExamReport')]\n"
                                                  "        self.assertIn('[switch]$FinalizeSupportBundle', final)\n"
                                                  '        self.assertLess(final.index("Join-Path $script:RunRoot '
                                                  '\'SUMMARY.txt\';Write-StreetUtf8NoBom"),\n'
                                                  "                        final.index('if($FinalizeSupportBundle)'))\n"
                                                  "        self.assertIn('Write-OvernightFinalSummary -FinalizeSupportBundle', src)\n"
                                                  "        aborted = src[src.index('function "
                                                  "Complete-OvernightAbortedRun'):src.index('if($HarnessLibraryMode){return}')]\n"
                                                  '        self.assertLess(aborted.index("Join-Path $script:RunRoot \'SUMMARY.txt\'"),\n'
                                                  "                        aborted.rindex('Write-OvernightSupportBundle'))\n"
                                                  '\n'
                                                  "if __name__ == '__main__':\n"
                                                  '    unittest.main()\n',
 'test_v24_8_dlr_reliability.py': 'import pathlib, re, unittest\n'
                                  '\n'
                                  'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                  '\n'
                                  'def text(rel):\n'
                                  "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                  '\n'
                                  'def function_block(src, name):\n'
                                  "    m = re.search(rf'(?ims)^function\\s+{re.escape(name)}\\s*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                  'src)\n'
                                  "    return None if not m else m.group('body')\n"
                                  '\n'
                                  'def scoped_generic_list_hazards(src):\n'
                                  '    lines = src.splitlines()\n'
                                  "    func_start = re.compile(r'^\\s*function\\s+([A-Za-z0-9_-]+)')\n"
                                  '    decl = '
                                  're.compile(r\'\\$(\\w+)\\s*=\\s*(?:New-Object\\s+[\\\'\\"]?System\\.Collections\\.Generic\\.List\\[[^\\]]+\\][\\\'\\"]?|\\[System\\.Collections\\.Generic\\.List\\[[^\\]]+\\]\\]::new\\()\', '
                                  're.I)\n'
                                  "    current = '<script>'\n"
                                  '    depth = 0\n'
                                  '    start_depth = None\n'
                                  '    scoped = []\n'
                                  '    for line_no, line in enumerate(lines, 1):\n'
                                  '        m = func_start.match(line)\n'
                                  '        if m:\n'
                                  '            current = m.group(1)\n'
                                  '            start_depth = depth\n'
                                  '        scoped.append((line_no, current, line))\n'
                                  "        depth += line.count('{') - line.count('}')\n"
                                  '        if start_depth is not None and depth <= start_depth:\n'
                                  "            current = '<script>'\n"
                                  '            start_depth = None\n'
                                  '    defs = {}\n'
                                  '    for _, scope, line in scoped:\n'
                                  '        for m in decl.finditer(line):\n'
                                  '            defs.setdefault(scope, set()).add(m.group(1))\n'
                                  '    hazards = []\n'
                                  '    for line_no, scope, line in scoped:\n'
                                  '        for var in defs.get(scope, set()):\n'
                                  "            if re.search(r'@\\(\\s*\\$' + re.escape(var) + r'\\s*\\)', line, re.I):\n"
                                  '                hazards.append((line_no, scope, var, line.strip()))\n'
                                  '    return hazards\n'
                                  '\n'
                                  'class V248DlrReliabilityTests(unittest.TestCase):\n'
                                  '    def test_release_identity_is_248(self):\n'
                                  '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", text(\'lib/ReleaseProfile.ps1\'))\n'
                                  '\n'
                                  '    def test_no_scoped_generic_list_is_wrapped_directly_in_array_subexpression(self):\n'
                                  '        hazards = []\n'
                                  "        for path in sorted(ROOT.rglob('*.ps1')):\n"
                                  "            for hit in scoped_generic_list_hazards(path.read_text(encoding='utf-8-sig')):\n"
                                  '                hazards.append((str(path.relative_to(ROOT)),) + hit)\n'
                                  '        self.assertEqual([], hazards, hazards)\n'
                                  '\n'
                                  '    def test_source_gate_detects_dlr_generic_list_array_subexpressions(self):\n'
                                  "        src = text('lib/SourceValidation.ps1')\n"
                                  "        self.assertIn('Get-StreetGenericListArraySubexpressionHazards', src)\n"
                                  "        self.assertIn('DLR_GENERIC_LIST_ARRAY_SUBEXPRESSION', src)\n"
                                  "        self.assertIn('.ToArray()', src)\n"
                                  '\n'
                                  '    def test_controller_lock_mutex_is_lifecycle_owned(self):\n'
                                  "        src = text('lib/ControllerLock.ps1')\n"
                                  "        enter = function_block(src, 'Enter-StreetControllerLock')\n"
                                  "        leave = function_block(src, 'Exit-StreetControllerLock')\n"
                                  '        self.assertIsNotNone(enter)\n'
                                  '        self.assertIsNotNone(leave)\n'
                                  "        self.assertIn('Mutex=$guard', enter.replace(' ', ''))\n"
                                  "        self.assertIn('ReleaseMutex()', leave)\n"
                                  "        self.assertIn('.Dispose()', leave)\n"
                                  '\n'
                                  '    def test_learning_native_child_is_cleaned_in_outer_finally(self):\n'
                                  "        src = text('lib/LearningLoop.ps1')\n"
                                  "        block = function_block(src, 'Invoke-StreetLearningNative')\n"
                                  '        self.assertIsNotNone(block)\n'
                                  '        self.assertRegex(block, '
                                  "r'(?s)\\$child\\s*=\\s*\\$null.*?finally\\s*\\{.*?Stop-StreetOwnedProcessTree.*?\\$child\\.Dispose\\(\\)')\n"
                                  '\n'
                                  '    def test_retirement_ledger_recovery_is_streamed(self):\n'
                                  "        src = text('lib/WebSourceHistory.ps1')\n"
                                  "        self.assertIn('function Invoke-StreetWebRetirementLedgerScan', src)\n"
                                  "        scan = function_block(src, 'Invoke-StreetWebRetirementLedgerScan')\n"
                                  '        self.assertIsNotNone(scan)\n'
                                  "        self.assertIn('StreamReader', scan)\n"
                                  "        init = function_block(src, 'Initialize-StreetWebRetirementIndex')\n"
                                  '        self.assertIsNotNone(init)\n'
                                  "        self.assertNotIn('Read-StreetWebRetirementLedger -HistoryPath', init)\n"
                                  '\n'
                                  '    def test_web_history_is_bounded_hot_cache(self):\n'
                                  "        src = text('lib/WebSourceHistory.ps1')\n"
                                  "        self.assertIn('function Get-StreetWebSourceHotHistoryLimit', src)\n"
                                  "        self.assertIn('function Limit-StreetWebSourceHotHistory', src)\n"
                                  "        read = function_block(src, 'Read-StreetWebSourceHistory')\n"
                                  '        self.assertIsNotNone(read)\n'
                                  "        self.assertIn('Limit-StreetWebSourceHotHistory', read)\n"
                                  '\n'
                                  '    def test_prompt_telemetry_is_non_silent_and_reports_tps(self):\n'
                                  "        src = text('lib/RoleRunner.ps1')\n"
                                  "        block = function_block(src, 'Write-StreetPromptEfficiencyRecord')\n"
                                  '        self.assertIsNotNone(block)\n'
                                  "        self.assertIn('generationTokensPerSecond', block)\n"
                                  "        self.assertIn('PROMPT_TELEMETRY_WRITE_FAILED', block)\n"
                                  "        self.assertNotRegex(block, r'(?is)catch\\s*\\{\\s*\\}')\n"
                                  '\n'
                                  "if __name__ == '__main__':\n"
                                  '    unittest.main()\n',
 'test_v24_8_web_retirement_consistency.py': 'import pathlib, re, unittest\n'
                                             '\n'
                                             'ROOT = pathlib.Path(__file__).resolve().parents[1]\n'
                                             '\n'
                                             'def read(rel):\n'
                                             "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                             '\n'
                                             'def function_block(src, name):\n'
                                             '    m = '
                                             "re.search(rf'(?ims)^\\s*function\\s+{re.escape(name)}\\s*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                             'src)\n'
                                             "    return None if not m else m.group('body')\n"
                                             '\n'
                                             'class V248WebRetirementConsistencyTests(unittest.TestCase):\n'
                                             '    def test_legacy_hot_completed_entries_are_promoted_to_retirement_ledger(self):\n'
                                             "        src = read('lib/WebSourceHistory.ps1')\n"
                                             "        sync = function_block(src, 'Sync-StreetWebRetirementLedgerFromHotHistory')\n"
                                             "        init = function_block(src, 'Initialize-StreetWebSourceHistoryFromArtifacts')\n"
                                             '        self.assertIsNotNone(sync)\n'
                                             '        self.assertIsNotNone(init)\n'
                                             "        self.assertIn('Test-StreetWebHistoryEntryCompleted', sync)\n"
                                             "        self.assertIn('Test-StreetWebRetirementIndexed', sync)\n"
                                             "        self.assertIn('Append-StreetWebRetirementLedgerRecord', sync)\n"
                                             "        self.assertIn('Sync-StreetWebRetirementLedgerFromHotHistory', init)\n"
                                             '\n'
                                             '    def test_source_status_cannot_hide_unindexed_completed_hot_entries(self):\n'
                                             "        src = read('lib/WebSourceHistory.ps1')\n"
                                             "        status = function_block(src, 'Get-StreetWebSourceHistoryStatus')\n"
                                             '        self.assertIsNotNone(status)\n'
                                             "        self.assertIn('UnindexedHotBlockedCount', status)\n"
                                             "        self.assertIn('HotBlockedUrlCount', status)\n"
                                             "        self.assertIn('UrlCount=($blockedUrlCount+$attemptOnly.Count)', status)\n"
                                             '\n'
                                             '    def test_discovery_checks_hot_history_and_fresh_retirement_index(self):\n'
                                             "        src = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                             "        block = function_block(src, 'Add-StreetDiscoveryOutputs')\n"
                                             '        self.assertIsNotNone(block)\n'
                                             "        self.assertIn('Read-StreetWebSourceHistory', block)\n"
                                             "        self.assertIn('Get-StreetWebSourceBlockMap', block)\n"
                                             "        self.assertIn('Initialize-StreetWebRetirementIndex', block)\n"
                                             "        self.assertIn('legacy/hot completed history', block)\n"
                                             '\n'
                                             '    def test_selected_evidence_is_revalidated_before_model_inference(self):\n'
                                             "        src = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                             "        self.assertIn('function Remove-StreetNewlyRetiredEvidenceSources', src)\n"
                                             "        block = function_block(src, 'Remove-StreetNewlyRetiredEvidenceSources')\n"
                                             '        self.assertIsNotNone(block)\n'
                                             "        self.assertIn('Get-StreetWebSourceBlockMap', block)\n"
                                             "        self.assertIn('Test-StreetWebRetirementIndexed', block)\n"
                                             "        call = src.index('Remove-StreetNewlyRetiredEvidenceSources -Sources "
                                             "$fetchedSources')\n"
                                             "        model = src.index('New-StreetResearchPrompt -FetchedSources $fetchedSources')\n"
                                             '        self.assertLess(call, model)\n'
                                             '\n'
                                             '    def test_focused_gate_includes_retirement_consistency_regression(self):\n'
                                             "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                             "        self.assertIn('test_v24_8_web_retirement_consistency.py', src)\n"
                                             '\n'
                                             '    def test_runtime_chaos_reproduces_hot_history_without_ledger(self):\n'
                                             "        src = read('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')\n"
                                             '        self.assertIn("Invoke-ChaosCase \'legacy-hot-history-retirement-migration\'", src)\n'
                                             "        self.assertIn('Sync-StreetWebRetirementLedgerFromHotHistory', src)\n"
                                             "        self.assertIn('UnindexedHotBlockedCount', src)\n"
                                             '\n'
                                             "if __name__ == '__main__':\n"
                                             '    unittest.main()\n',
 'test_v24_9_overnight_exam_repair.py': 'from pathlib import Path\n'
                                        'import re\n'
                                        'import unittest\n'
                                        '\n'
                                        'ROOT = Path(__file__).resolve().parents[1]\n'
                                        '\n'
                                        '\n'
                                        'def read(rel):\n'
                                        "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                        '\n'
                                        '\n'
                                        'class V250OvernightRepairTests(unittest.TestCase):\n'
                                        '    def test_linux_meminfo_read_is_explicit_utf8(self):\n'
                                        "        src = read('lib/ReliabilityGuard.ps1')\n"
                                        '        self.assertNotRegex(src, '
                                        'r"Get-Content\\s+-LiteralPath\\s+\'/proc/meminfo\'(?![^\\r\\n]*-Encoding)")\n'
                                        '        self.assertRegex(src, r"/proc/meminfo")\n'
                                        '\n'
                                        '    def test_process_descendant_generic_list_is_not_array_subexpression(self):\n'
                                        "        src = read('lib/HostAdapter.ps1')\n"
                                        "        self.assertNotIn('@($children[[int]$current.Pid])', src)\n"
                                        "        self.assertIn('$children[[int]$current.Pid].ToArray()', src)\n"
                                        '\n'
                                        '    def test_endurance_uses_python_command_path_and_prefix(self):\n'
                                        "        src = read('tools/TEST-STREET-ENDURANCE.ps1')\n"
                                        "        self.assertNotIn('$python.Source', src)\n"
                                        "        self.assertIn('$python.Path', src)\n"
                                        "        self.assertIn('$python.Prefix', src)\n"
                                        '\n'
                                        '    def test_chaos_retirement_marker_is_explicit_boolean(self):\n'
                                        "        src = read('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')\n"
                                        '        self.assertNotRegex(src, r"Assert-Chaos\\s+\\(Test-StreetWebRetirementIndexed")\n'
                                        '        self.assertRegex(src, r"\\$null\\s+-ne\\s+\\$marker")\n'
                                        '\n'
                                        '    def test_controller_lock_rejects_live_same_process_metadata(self):\n'
                                        "        src = read('lib/ControllerLock.ps1')\n"
                                        '        self.assertNotIn("[int]$existing.pid -ne $PID -and '
                                        '-not(Test-StreetControllerOwnerDefinitelyStale", src)\n'
                                        '        self.assertRegex(src, '
                                        'r"\\$null\\s+-ne\\s+\\$existing\\s+-and\\s+-not\\(Test-StreetControllerOwnerDefinitelyStale")\n'
                                        '\n'
                                        '    def test_self_test_does_not_ban_safe_toarray(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        '        self.assertNotIn("if($sourceText -match \'\\\\.ToArray\\\\(\\\\)\')", src)\n'
                                        "        self.assertIn('Get-StreetGenericListArraySubexpressionHazards', src)\n"
                                        '\n'
                                        '    def test_search_portfolio_uses_current_two_layer_url_guards(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        '        self.assertNotIn("sourceHistoryMap\\\\.ContainsKey", src)\n'
                                        "        self.assertIn('currentSourceBlockMap', src)\n"
                                        "        self.assertIn('Test-StreetWebRetirementIndexed', src)\n"
                                        '\n'
                                        '    def test_discovery_test_uses_current_url_guard(self):\n'
                                        "        src = read('tools/TEST-STREET-DISCOVERY.ps1')\n"
                                        "        self.assertNotIn('$sourceHistoryMap.ContainsKey($canonicalUrl)', src)\n"
                                        "        self.assertIn('$currentSourceBlockMap.ContainsKey($canonicalUrl)', src)\n"
                                        "        self.assertIn('Test-StreetWebRetirementIndexed', src)\n"
                                        '\n'
                                        '    def test_url_once_self_test_accepts_retirement_index_message(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        '        self.assertNotIn("-match \'Strict URL-once policy\'", src)\n'
                                        '        self.assertIn("Add-Test \'PASS\' \'Strict Street URL-once semantics\'", src)\n        self.assertIn("Outcome \'report-completed\'", src)\n        self.assertIn("Completed URL is still inside its reuse cooldown", src)\n'
                                        '\n'
                                        '    def test_report_review_contract_accepts_role_generalized_judge(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        '        self.assertRegex(src, r"Judge.*independent")\n'
                                        '\n'
                                        '    def test_readme_current_check_not_brittle_40k(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        "        self.assertNotIn('$readmeText.Length -lt 40000', src)\n"
                                        '\n'
                                        '    def test_windows_tree_termination_contract_points_to_host_adapter(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        '        self.assertRegex(src, '
                                        'r"Name=\'windows-tree-termination\';Text=\\$hostAdapterText;Pattern=\'taskkill\\\\\\.exe\'")\n'
                                        '\n'
                                        '    def test_periodic_caine_contract_accepts_deferred_routing(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        "        self.assertIn('ROUTING_DEFERRED', src)\n"
                                        "        self.assertIn('REVIEW_ROUTING', src)\n"
                                        '\n'
                                        '    def test_v20_4_regression_uses_current_release(self):\n'
                                        "        src = read('tests/v20_4_comprehensive_regressions.py')\n"
                                        '        self.assertNotRegex(src, r"current cumulative release.*v24\\\\\\.8")\n'
                                        '        self.assertIn("lib/ReleaseProfile.ps1", src)\n'
                                        '\n'
                                        '    def test_readme_operator_suite_count_matches_24(self):\n'
                                        "        src = read('README.md')\n"
                                        "        self.assertIn('35 Python regression suites', src)\n"
                                        "        self.assertNotIn('23 Operator Python regression suites', src)\n"
                                        '\n'
                                        '    def test_focused_operator_gate_includes_overnight_repair_suite(self):\n'
                                        "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                        '        self.assertIn("test_v24_9_overnight_exam_repair.py", src)\n'
                                        '\n'
                                        '    def test_native_hardening_covers_overnight_windows_failures(self):\n'
                                        "        src = read('tools/TEST-STREET-V25.0-HARDENING.ps1')\n"
                                        '        for case in '
                                        "('source-contract-indexed-generic-list-fixture','process-descendant-indexed-list-enumeration','controller-lock-nonreentrant'):\n"
                                        '            self.assertIn(case, src)\n'
                                        '        self.assertIn("\'ControllerLock\'", src)\n'
                                        '\n'
                                        '    def test_overnight_coverage_ledger_uses_v250_stage_names(self):\n'
                                        "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                        '        self.assertNotRegex(src, r"(?:00|04N|04O|04P)-V24\\\\\\.8")\n'
                                        '        for stage in '
                                        "('00-V25.9-SOURCE-GATE','04N-V25.9-RELIABILITY-CHAOS','04O-V25.9-ACCELERATED-ENDURANCE','04P-V25.9-RUNTIME-HARDENING'):\n"
                                        '            self.assertIn(stage, src)\n'
                                        '\n'
                                        '    def test_optional_schema_probe_has_shorter_bound(self):\n'
                                        "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                        '        self.assertRegex(src, r"schemaTimeout\\s*=\\s*\\[Math\\]::Min\\(45,\\$timeout\\)")\n'
                                        '        self.assertRegex(src, '
                                        'r"Get-StreetOpenClawRuntimeCapabilities\\s+-TimeoutSeconds\\s+\\$schemaTimeout")\n'
                                        '\n'
                                        '\n'
                                        "if __name__ == '__main__':\n"
                                        '    unittest.main()\n',
 'test_v24_9_reliability_kernel.py': 'import re\n'
                                     'import unittest\n'
                                     'from pathlib import Path\n'
                                     '\n'
                                     'ROOT = Path(__file__).resolve().parents[1]\n'
                                     '\n'
                                     '\n'
                                     'def read(rel):\n'
                                     "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                     '\n'
                                     '\n'
                                     'class V250ReliabilityKernel(unittest.TestCase):\n'
                                     '    def test_release_identity_is_24_9(self):\n'
                                     "        text = read('lib/ReleaseProfile.ps1')\n"
                                     '        self.assertIn("$script:StreetAdvisoryReleaseVersion = \'25.9\'", text)\n'
                                     '\n'
                                     '    def test_role_runner_uses_real_memory_contract_and_admission_gate(self):\n'
                                     "        text = read('lib/RoleRunner.ps1')\n"
                                     "        self.assertNotIn('Get-StreetMemoryHealth -StateBase', text)\n"
                                     "        self.assertNotRegex(text, r'\\$memoryHealth\\.Status\\b')\n"
                                     "        self.assertIn('Wait-StreetModelResourceAdmission', text)\n"
                                     "        self.assertIn('ResourceAdmission', text)\n"
                                     '\n'
                                     '    def test_reliability_guard_has_bounded_resource_admission_with_hysteresis(self):\n'
                                     "        text = read('lib/ReliabilityGuard.ps1')\n"
                                     "        self.assertIn('function Wait-StreetModelResourceAdmission', text)\n"
                                     "        self.assertIn('MEMORY_LOW_WARNING', text)\n"
                                     "        self.assertIn('RESOURCE_PRESSURE_MEMORY_CRITICAL', text)\n"
                                     "        self.assertIn('RESOURCE_PRESSURE_DISK_DEFERRED', text)\n"
                                     "        self.assertIn('HealthySamplesRequired', text)\n"
                                     "        self.assertIn('ReliabilityModelAdmissionWaitSeconds', text)\n"
                                     '\n'
                                     '    def test_model_admission_covers_disk_pressure_as_well_as_memory(self):\n'
                                     "        guard = read('lib/ReliabilityGuard.ps1')\n"
                                     "        profile = read('lib/ReleaseProfile.ps1')\n"
                                     "        self.assertIn('RESOURCE_PRESSURE_DISK_DEFERRED', guard)\n"
                                     "        self.assertIn('RESOURCE_PRESSURE_DISK_CRITICAL', guard)\n"
                                     "        self.assertIn('StorageProbe', guard)\n"
                                     "        self.assertIn('ReliabilityDiskResumeMarginBytes', profile)\n"
                                     '\n'
                                     '    def test_unattended_controller_treats_resource_pressure_and_state_corruption_separately(self):\n'
                                     "        text = read('RUN-STREET-UNATTENDED.ps1')\n"
                                     '        self.assertIn("return \'RESOURCE_PRESSURE\'", text)\n'
                                     '        self.assertIn("return \'STATE_CORRUPTION\'", text)\n'
                                     '        self.assertIn("$failureClass -eq \'RESOURCE_PRESSURE\'", text)\n'
                                     '        self.assertIn("$failureClass -eq \'STATE_CORRUPTION\'", text)\n'
                                     "        self.assertIn('resource pressure did not increment the learning failure streak', text)\n"
                                     '\n'
                                     '    def test_focused_operator_validates_exact_python_result_identity_not_magic_count(self):\n'
                                     "        text = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                     "        self.assertNotIn('[int]$py.passCount -ne 19', text)\n"
                                     "        self.assertIn('Assert-StreetExactCertificationResultSet', text)\n"
                                     "        self.assertIn('test_v24_9_reliability_kernel.py', text)\n"
                                     '\n'
                                     '    def test_source_gate_checks_internal_named_parameter_contracts(self):\n'
                                     "        text = read('lib/SourceValidation.ps1')\n"
                                     "        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', text)\n"
                                     "        self.assertIn('Get-StreetFunctionParameterContracts', text)\n"
                                     "        self.assertIn('Get-StreetInvalidInternalNamedParameterHazards', text)\n"
                                     '\n'
                                     '    def test_retirement_store_can_recover_from_complete_markers_and_fails_closed(self):\n'
                                     "        text = read('lib/WebSourceHistory.ps1')\n"
                                     "        self.assertIn('function Get-StreetWebRetirementMarkerRecords', text)\n"
                                     "        self.assertIn('function Restore-StreetWebRetirementLedgerFromMarkers', text)\n"
                                     "        self.assertIn('function Get-StreetWebRetirementStatusSnapshot', text)\n"
                                     "        self.assertIn('RETIREMENT_LEDGER_LOSS', text)\n"
                                     "        self.assertIn('complete marker chain', text)\n"
                                     '\n'
                                     '    def test_retirement_chaos_covers_loss_recovery_and_clean_empty_state(self):\n'
                                     "        chaos = read('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')\n"
                                     '        for case in (\n'
                                     "            'retirement-missing-ledger-marker-recovery',\n"
                                     "            'retirement-missing-middle-marker-fails-closed',\n"
                                     "            'retirement-corrupt-marker-fails-closed',\n"
                                     "            'retirement-valid-prefix-restores-complete-chain',\n"
                                     "            'retirement-readable-zero-head-is-clean-empty-state',\n"
                                     '        ):\n'
                                     '            self.assertIn(case, chaos)\n'
                                     '\n'
                                     '    def '
                                     'test_host_adapter_contains_owned_powershell_children_and_returns_scalar_process_snapshots(self):\n'
                                     "        text = read('lib/HostAdapter.ps1')\n"
                                     "        self.assertIn('function Get-StreetProcessScalarSnapshot', text)\n"
                                     "        self.assertIn('function Register-StreetOwnedChildWithJobObject', text)\n"
                                     "        self.assertIn('JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE', text)\n"
                                     "        self.assertRegex(text, r'Start-StreetPowerShellFile[\\s\\S]{0,900}-ContainToParent')\n"
                                     '\n'
                                     '    def test_high_frequency_resource_paths_do_not_directly_dereference_get_process(self):\n'
                                     "        for rel in ('lib/ReliabilityGuard.ps1', 'lib/ControllerLock.ps1', "
                                     "'Street-Advisory-Dashboard.ps1'):\n"
                                     '            text = read(rel)\n'
                                     '            self.assertNotRegex(text, '
                                     "r'\\(Get-Process\\s+-Id[^\\r\\n\\)]*\\)\\.(?:StartTime|CPU|Path|HandleCount)', rel)\n"
                                     '\n'
                                     '    def test_overnight_has_v24_9_hardening_and_resource_evidence(self):\n'
                                     "        overnight = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                     "        handoff = read('lib/OvernightHandoff.ps1')\n"
                                     "        self.assertIn('00-V25.9-SOURCE-GATE', overnight)\n"
                                     "        self.assertIn('04N-V25.9-RELIABILITY-CHAOS', overnight)\n"
                                     "        self.assertIn('04P-V25.9-RUNTIME-HARDENING', overnight)\n"
                                     "        self.assertIn('TEST-STREET-V25.2-HARDENING.ps1', overnight)\n"
                                     "        self.assertIn('00-V25.9-SOURCE-GATE', handoff)\n"
                                     "        self.assertIn('RESOURCE-ADMISSION', handoff)\n"
                                     '\n'
                                     '    def test_release_profile_defines_resource_admission_policy(self):\n'
                                     "        text = read('lib/ReleaseProfile.ps1')\n"
                                     '        for name in (\n'
                                     "            'ReliabilityModelAdmissionWaitSeconds',\n"
                                     "            'ReliabilityModelAdmissionSampleSeconds',\n"
                                     "            'ReliabilityMemoryResumeMarginBytes',\n"
                                     "            'ReliabilityResourcePressureRetrySeconds',\n"
                                     '        ):\n'
                                     '            self.assertIn(name, text)\n'
                                     '\n'
                                     '    def test_web_provider_failures_are_classified_before_circuit_registration(self):\n'
                                     "        text = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                     "        self.assertIn('function Get-StreetProviderFailureClass', text)\n"
                                     "        for token in ('RATE_LIMITED', 'TIMEOUT', 'UNAVAILABLE', 'TRANSPORT_FAILURE'):\n"
                                     '            self.assertIn(token, text)\n'
                                     "        self.assertRegex(text, r'Register-StreetProviderResult[\\s\\S]{0,240}-FailureClass "
                                     "\\$searchFailureClass')\n"
                                     "        self.assertRegex(text, r'Register-StreetProviderResult[\\s\\S]{0,240}-FailureClass "
                                     "\\$fetchFailureClass')\n"
                                     '\n'
                                     '    def test_workflow_status_uses_kernel_mutex_when_metadata_is_missing(self):\n'
                                     "        text = read('lib/ControllerLock.ps1')\n"
                                     "        self.assertIn('function Get-StreetControllerMutexProbe', text)\n"
                                     '        self.assertIn("OwnershipSource=\'kernel-mutex\'", text)\n'
                                     '        self.assertIn("Mode=\'UNKNOWN-MUTEX-OWNER\'", text)\n'
                                     "        owner = text[text.find('function Get-StreetWorkflowLockOwner'):]\n"
                                     "        self.assertIn('Get-StreetControllerMutexProbe -LockPath $path', owner)\n"
                                     "        self.assertIn('[bool]$probe.Busy', owner)\n"
                                     '\n'
                                     '    def test_support_bundle_records_runtime_versions_and_active_model_identity(self):\n'
                                     "        text = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                     "        for token in ('ollamaVersion', 'openClawVersion', 'activeModelProfile', 'ollamaBaseUri'):\n"
                                     '            self.assertIn(token, text)\n'
                                     "        self.assertIn('/api/version', text)\n"
                                     "        self.assertIn('Get-StreetAdvisoryActiveModelProfile', text)\n"
                                     '\n'
                                     '    def test_support_bundle_contains_live_resource_and_retirement_snapshot(self):\n'
                                     "        text = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                     '        self.assertIn(r"lib\\ReliabilityGuard.ps1", text)\n'
                                     '        self.assertIn(r"lib\\WebSourceHistory.ps1", text)\n'
                                     '        self.assertIn("RESOURCE-ADMISSION.json", text)\n'
                                     "        self.assertIn('Get-StreetMemoryHealth', text)\n"
                                     "        self.assertIn('Get-StreetStorageHealth', text)\n"
                                     "        self.assertIn('Get-StreetProcessScalarSnapshot -ProcessId $PID', text)\n"
                                     "        self.assertIn('Get-StreetWebSourceHistoryStatus', text)\n"
                                     "        self.assertIn('resource/admission snapshot', text.lower())\n"
                                     '\n'
                                     '    def test_endurance_exercises_real_health_paths_and_fresh_handle_samples(self):\n'
                                     "        text = read('tools/TEST-STREET-ENDURANCE.ps1')\n"
                                     "        self.assertIn('HealthProbeIterations', text)\n"
                                     "        self.assertIn('Write-StreetControllerHeartbeat', text)\n"
                                     "        self.assertIn('Get-StreetHeartbeatStatus', text)\n"
                                     "        self.assertIn('Get-StreetWebSourceHistoryStatus', text)\n"
                                     "        self.assertGreaterEqual(text.count('Get-StreetProcessScalarSnapshot -ProcessId $PID'), 2)\n"
                                     "        self.assertIn('healthProbeIterations=$HealthProbeIterations', text)\n"
                                     '\n'
                                     '    def test_readme_identifies_v24_9_web_loop_first_release(self):\n'
                                     "        text = read('README.md')\n"
                                     "        self.assertIn('# Street Advisory Core v25.2', text)\n"
                                     "        self.assertIn('WebOnly learning loop', text)\n"
                                     "        self.assertIn('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat', text)\n"
                                     '\n'
                                     '\n'
                                     '    def test_source_gate_collects_inline_and_param_block_function_parameters(self):\n'
                                     "        text = read('lib/SourceValidation.ps1')\n"
                                     "        self.assertIn('$functionAst.Parameters', text)\n"
                                     "        self.assertIn('$functionAst.Body.ParamBlock.Parameters', text)\n"
                                     "        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', text)\n"
                                     '\n'
                                     '    def test_known_v24_9_named_parameter_call_sites_match_real_contracts(self):\n'
                                     "        lifecycle = read('lib/KnowledgeLifecycle.ps1')\n"
                                     "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                     "        self.assertNotRegex(lifecycle, r'ConvertTo-StreetKnowledgePortableReference\\s+-Value\\b')\n"
                                     '        self.assertNotRegex(web, '
                                     "r'Get-StreetOllamaGpuRuntimeAssessment\\s+-Model\\s+\\$expectedModel\\s+-MinimumContext\\b')\n"
                                     "        self.assertNotIn('$gpuAssessment.Detail', web)\n"
                                     '\n'
                                     '    def test_managed_web_acceptance_property_guard_is_syntactically_closed(self):\n'
                                     "        text = read('tools/TEST-STREET-MANAGED-WEB.ps1')\n"
                                     '        self.assertIn(\n'
                                     '            "[string]::IsNullOrWhiteSpace([string]$acceptedEntry.$propertyName)){throw (\'Accepted '
                                     'web record is missing \'+$propertyName+\'.\')}",\n'
                                     '            text,\n'
                                     '        )\n'
                                     '\n'
                                     '\n'
                                     '    def '
                                     'test_native_hardening_proves_named_parameter_gate_accepts_inline_and_rejects_bad_calls(self):\n'
                                     "        text = read('tools/TEST-STREET-V25.0-HARDENING.ps1')\n"
                                     '        self.assertIn("Invoke-V250Case \'source-contract-inline-parameter-fixture\'", text)\n'
                                     "        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', text)\n"
                                     "        self.assertIn('InlineParameterFixture', text)\n"
                                     '\n'
                                     '\n'
                                     '    def '
                                     'test_ps51_source_contract_does_not_treat_progressaction_as_universal_common_parameter(self):\n'
                                     "        text = read('lib/SourceValidation.ps1')\n"
                                     "        common_line = next(line for line in text.splitlines() if '$commonParameters=' in line)\n"
                                     '        self.assertNotIn("\'ProgressAction\'", common_line)\n'
                                     '\n'
                                     '\n'
                                     "if __name__ == '__main__':\n"
                                     '    unittest.main(verbosity=2)\n'}
expose_regression_sources(globals(), SOURCES)
