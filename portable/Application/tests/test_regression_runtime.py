# Auto-consolidated historical Street Advisory regression sources.
# Original filenames are retained inside SOURCES for traceability; active test organization is purpose-based.
from _regression_bundle_loader import expose_regression_sources
SOURCES = {'test_v25_0_endurance_phase_baseline.py': 'from pathlib import Path\n'
                                           'import re\n'
                                           'import unittest\n'
                                           '\n'
                                           'ROOT = Path(__file__).resolve().parents[1]\n'
                                           '\n'
                                           '\n'
                                           'def text(rel: str) -> str:\n'
                                           '    return (ROOT / rel).read_text(encoding="utf-8")\n'
                                           '\n'
                                           '\n'
                                           'class V250EndurancePhaseBaselineTests(unittest.TestCase):\n'
                                           '    def test_runtime_artifacts_are_primed_before_first_endurance_sample(self):\n'
                                           '        src = text("tools/TEST-STREET-ENDURANCE.ps1")\n'
                                           '        prime = src.find("ENDURANCE-PRIME")\n'
                                           '        first_snapshot = src.find("$startSnapshot=Get-StreetProcessScalarSnapshot")\n'
                                           '        first_loop = src.find("for($i=1;$i -le $Iterations;$i++)")\n'
                                           '        self.assertGreaterEqual(prime, 0, "endurance must explicitly prime bounded runtime '
                                           'artifacts")\n'
                                           '        self.assertGreater(first_snapshot, prime, "runtime priming must precede the baseline '
                                           'process snapshot")\n'
                                           '        self.assertGreater(first_loop, prime, "runtime priming must precede the first sampled '
                                           'workload loop")\n'
                                           '        prefix = src[:first_snapshot]\n'
                                           '        self.assertIn("Write-StreetControllerHeartbeat", prefix)\n'
                                           '        self.assertIn("Get-StreetHeartbeatStatus", prefix)\n'
                                           '\n'
                                           '    def test_endurance_repair_stage_remains_narrow_and_available(self):\n'
                                           '        ps = text("tools/TEST-STREET-FOCUSED.ps1")\n'
                                           '        self.assertIn("\'EnduranceRepair\'", ps)\n'
                                           '        block = ps[ps.find("\'EnduranceRepair\' {"):ps.find("\'OvernightRepair\' {")]\n'
                                           '        self.assertIn("TEST-STREET-SOURCE-GATE.ps1", block)\n'
                                           '        self.assertIn("TEST-STREET-ENDURANCE.ps1", block)\n'
                                           '        for forbidden in (\n'
                                           '            "RUN-STREET-SELF-TEST.ps1",\n'
                                           '            "TEST-STREET-RELIABILITY-CHAOS.ps1",\n'
                                           '            "TEST-STREET-DISCOVERY.ps1",\n'
                                           '            "TEST-STREET-V25.0-HARDENING.ps1",\n'
                                           '        ):\n'
                                           '            self.assertNotIn(forbidden, block)\n'
                                           '\n'
                                           '\n'
                                           'if __name__ == "__main__":\n'
                                           '    unittest.main()\n',
 'test_v25_0_focused_static_repair.py': 'from pathlib import Path\n'
                                        'import unittest\n'
                                        'import json\n'
                                        '\n'
                                        'ROOT = Path(__file__).resolve().parents[1]\n'
                                        '\n'
                                        '\n'
                                        'def read(rel):\n'
                                        "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                        '\n'
                                        '\n'
                                        'class V250FocusedStaticRepairTests(unittest.TestCase):\n'
                                        '    def test_coordination_fixtures_reject_corrupt_metadata_and_preserve_guarded_recovery(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        "        self.assertIn('$corruptControllerRejected=$false', src)\n"
                                        "        self.assertIn('CONTROLLER_LOCK_METADATA_CORRUPT', src)\n"
                                        "        self.assertIn('$corruptStopRejected=$false', src)\n"
                                        "        self.assertIn('GLOBAL_STOP_RECORD_CORRUPT', src)\n"
                                        "        self.assertIn('$corruptInferenceRejected=$false', src)\n"
                                        "        self.assertIn('INFERENCE_SLOT_METADATA_CORRUPT', src)\n"
                                        "        self.assertIn('$guardedReplacement', src)\n"
                                        "        self.assertIn('$guardedSlotReplacement', src)\n"
                                        "        self.assertNotIn('$corruptRecovered=$false', src)\n"
                                        '\n'
                                        '    def test_url_once_fixture_uses_unique_directory_for_all_sidecars(self):\n'
                                        "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                        '        self.assertIn("(\'street-history-selftest-\'+[guid]::NewGuid().ToString(\'N\'))", src)\n'
                                        '        self.assertIn("$historyTemp=Join-Path $historyTempRoot \'web-source-history.json\'", '
                                        'src)\n'
                                        "        self.assertIn('Remove-Item -LiteralPath $historyTempRoot -Recurse -Force', src)\n"
                                        '\n'
                                        '    def test_focused_overnight_repair_collects_all_substage_failures(self):\n'
                                        "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                        "        self.assertIn('$overnightRepairFailures=New-Object', src)\n"
                                        "        self.assertIn('OVERNIGHT_REPAIR failed domain(s):', src)\n"
                                        "        self.assertIn('$overnightRepairFailures.ToArray()', src)\n"
                                        '\n'
                                        '    def test_current_verification_metadata_matches_corrected_package(self):\n'
                                        "        doc = json.loads(read('docs/VERIFICATION-v25.9.json'))\n"
                                        "        self.assertEqual(doc['releaseVersion'], '25.9')\n"
                                        "        self.assertEqual(doc['packageName'], 'Street-Advisory-Windows-v25.9')\n"
                                        "        self.assertIn('wholeProgramPytestCases', doc['offlineVerification'])\n"
                                        "        self.assertIn('wholeProgramPytestFailures', doc['offlineVerification'])\n"
                                        '        \n'
                                        "        manifest = json.loads(read('PACKAGE-MANIFEST.json'))\n"
                                        "        self.assertEqual(doc['offlineVerification']['payloadFileCountBeforeManifestFiles'], "
                                        "manifest['payloadFileCount'], 'verification payloadFileCountBeforeManifestFiles does not match "
                                        "PACKAGE-MANIFEST payloadFileCount')\n"
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF28UsbAuthoritativePortabilityTests'], "
                                        '14)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF29PortableValidationDiagnosticTests'], "
                                        '6)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF30OpenClawSchemaRepairTests'], "
                                        '6)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF31PortableLifecycleHardeningTests'], "
                                        '19)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF21ToF32PortableLineageCases'], "
                                        '116)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF32PortableRootResolutionTests'], "
                                        '4)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF33ImageModelU5VisibilityTests'], "
                                        '5)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF21ToF33PortableLineageCases'], "
                                        '121)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF34LegacyValueCountArrayWrapperTests'], "
                                        '5)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF21ToF34PortableLineageCases'], "
                                        '126)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF35CleanPortableArchitectureTests'], "
                                        '53)\n'
                                        '        '
                                        "self.assertEqual(doc['offlineVerification']['v251FinalCandidateF21ToF35PortableLineageCases'], "
                                        '179)\n'
                                        "        self.assertEqual(doc['offlineVerification']['v250FocusedStaticRepairTests'], 4)\n"
                                        '\n'
                                        '\n'
                                        "if __name__ == '__main__':\n"
                                        '    unittest.main()\n',
 'test_v25_0_live_status_console_repair.py': 'from pathlib import Path\n'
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
                                             'def function_block(src, name):\n'
                                             '    match = re.search(\n'
                                             '        '
                                             "rf'(?ims)^function\\s+{re.escape(name)}\\b[^{{]*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)',\n"
                                             '        src,\n'
                                             '    )\n'
                                             "    return None if match is None else match.group('body')\n"
                                             '\n'
                                             '\n'
                                             'class LiveStatusConsoleRepairTests(unittest.TestCase):\n'
                                             '    def test_interactive_dashboard_child_inherits_console_without_stdout_pipeline(self):\n'
                                             "        src = read('lib/HostAdapter.ps1')\n"
                                             "        body = function_block(src, 'Invoke-StreetPowerShellFile')\n"
                                             '        self.assertIsNotNone(body)\n'
                                             '\n'
                                             '        # Normal interactive dashboard children must not be launched through the\n'
                                             '        # PowerShell object pipeline: that makes Console.IsOutputRedirected true\n'
                                             '        # in the child and forces RuntimeTelemetry into the scrolling AI STATUS\n'
                                             '        # fallback instead of the single refreshed live screen.\n'
                                             "        self.assertIn('[Console]::IsOutputRedirected', body)\n"
                                             "        self.assertIn('[Console]::IsInputRedirected', body)\n"
                                             "        self.assertIn('System.Diagnostics.ProcessStartInfo', body)\n"
                                             "        self.assertIn('System.Diagnostics.Process', body)\n"
                                             "        self.assertIn('$psi.UseShellExecute=$false', body)\n"
                                             "        self.assertIn('$psi.CreateNoWindow=$false', body)\n"
                                             "        self.assertIn('$psi.RedirectStandardInput=$false', body)\n"
                                             "        self.assertIn('$psi.RedirectStandardOutput=$false', body)\n"
                                             "        self.assertIn('$psi.RedirectStandardError=$false', body)\n"
                                             "        self.assertIn('$child.WaitForExit()', body)\n"
                                             "        self.assertIn('$child.ExitCode', body)\n"
                                             '\n'
                                             '        # The old best-effort pipeline remains allowed only as the noninteractive\n'
                                             '        # fallback. The interactive branch must appear before it.\n'
                                             "        interactive_start = body.find('System.Diagnostics.ProcessStartInfo')\n"
                                             "        fallback_pipe = body.find('2>&1 | ForEach-Object')\n"
                                             '        self.assertGreaterEqual(fallback_pipe, 0)\n'
                                             '        self.assertLess(interactive_start, fallback_pipe)\n'
                                             '\n'
                                             '    def test_runtime_screen_still_redraws_and_line_mode_is_redirect_only_fallback(self):\n'
                                             "        src = read('lib/RuntimeTelemetry.ps1')\n"
                                             "        predicate = function_block(src, 'Test-StreetRuntimeInteractiveScreen')\n"
                                             "        screen = function_block(src, 'Show-StreetRuntimeLiveScreen')\n"
                                             "        line = function_block(src, 'Write-StreetRuntimeConsoleLine')\n"
                                             '        self.assertIsNotNone(predicate)\n'
                                             '        self.assertIsNotNone(screen)\n'
                                             '        self.assertIsNotNone(line)\n'
                                             "        self.assertIn('[Console]::IsOutputRedirected', predicate)\n"
                                             "        self.assertIn('Clear-Host', screen)\n"
                                             "        self.assertIn('Show-StreetRuntimeLiveScreen -Record $Record -Prefix $Prefix;return', "
                                             'line)\n'
                                             '        self.assertIn("$Prefix=\'AI STATUS\'", line)\n'
                                             '\n'
                                             '    def test_focused_console_repair_runs_live_status_regression(self):\n'
                                             "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                             '        self.assertIn("\'SlProcessConsoleRepair\'", src)\n'
                                             "        self.assertIn('test_v25_0_live_status_console_repair.py', src)\n"
                                             '\n'
                                             '    def test_full_operator_regression_set_keeps_live_status_repair(self):\n'
                                             "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                             '        start = src.index("\'Operator\' {")\n'
                                             '        end = src.index("\'Evolution\' {", start)\n'
                                             '        operator_block = src[start:end]\n'
                                             "        self.assertIn('test_v25_0_live_status_console_repair.py', operator_block)\n"
                                             '\n'
                                             '\n'
                                             "if __name__ == '__main__':\n"
                                             '    unittest.main(verbosity=2)\n',
 'test_v25_0_manager_routing_recovery.py': 'from pathlib import Path\n'
                                           'import re\n'
                                           'import unittest\n'
                                           '\n'
                                           'ROOT = Path(__file__).resolve().parents[1]\n'
                                           '\n'
                                           'def read(rel):\n'
                                           "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                           '\n'
                                           'class ManagerRoutingRecoveryTests(unittest.TestCase):\n'
                                           '    def test_routing_helpers_have_1024_visible_token_budget(self):\n'
                                           "        src = read('lib/RoleRunner.ps1')\n"
                                           '        self.assertRegex(src, r"if\\(\\$label -match '
                                           "'\\(\\?:decision-only\\|gate-only\\|missing-only\\|routing\\)\\$'\\)\\{return "
                                           '\\[Math\\]::Min\\(\\$maxTokens,1024\\)\\}")\n'
                                           "        self.assertIn('$emptyRoutingRetryOutputTokens=1024', src)\n"
                                           '        self.assertRegex(src, '
                                           'r"self-test-\\(\\?:caine\\|louis\\)-routing-extractor\\$\'\\)\\{return '
                                           '\\[Math\\]::Min\\(\\$maxTokens,1024\\)\\}")\n'
                                           '\n'
                                           '    def test_caine_routing_layers_deterministic_self_then_louis_extractor(self):\n'
                                           "        src = read('lib/LearningLoop.ps1')\n"
                                           '        fn = '
                                           "re.search(r'function\\s+Complete-StreetCaineGateFromReview\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Write-StreetNormalizedAgentArtifact)', "
                                           'src, re.S|re.I)\n'
                                           '        self.assertIsNotNone(fn)\n'
                                           "        body = fn.group('body')\n"
                                           "        self.assertIn('Get-StreetCaineFinalGateDeterministic', body)\n"
                                           "        self.assertIn('Complete-StreetCaineGateSelfNormalization', body)\n"
                                           "        self.assertIn('Complete-StreetCaineGateWithLouisExtractor', body)\n"
                                           '        self.assertIn("RoutingSource=\'louis-extractor\'", body)\n'
                                           "        self.assertIn('You are Judge acting ONLY as a routing-text extractor', src)\n"
                                           "        self.assertIn('You are NOT reviewing Street', src)\n"
                                           "        self.assertIn('ROUTING UNCLEAR', src)\n"
                                           "        self.assertNotIn('say FAIL rather than inventing a new approval', src)\n"
                                           "        self.assertNotIn('say FAIL rather than inventing an approval', src)\n"
                                           '\n'
                                           '    def test_ambiguous_manager_route_never_becomes_a_synthetic_substantive_fail(self):\n'
                                           "        src = read('lib/LearningLoop.ps1')\n"
                                           '        fn = '
                                           "re.search(r'function\\s+Complete-StreetCaineGateFromReview\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Write-StreetNormalizedAgentArtifact)', "
                                           'src, re.S|re.I)\n'
                                           '        self.assertIsNotNone(fn)\n'
                                           "        body = fn.group('body')\n"
                                           '        self.assertIn("finalGate=\'UNKNOWN\';valid=$false", body)\n'
                                           '        self.assertIn("\'routing-ambiguous-deferred\'", body)\n'
                                           '        self.assertIn("\'routing-transport-deferred\'", body)\n'
                                           '        self.assertNotIn("Manager routing remained ambiguous after the bounded completion '
                                           'turn; fail-closed to FAIL", body)\n'
                                           '\n'
                                           '    def test_pending_manager_route_is_preserved_for_routing_only_retry(self):\n'
                                           "        src = read('lib/LearningLoop.ps1')\n"
                                           "        self.assertIn('pendingManagerRoutingReviewPath', src)\n"
                                           "        self.assertIn('pendingManagerRoutingTaskId', src)\n"
                                           '        fn = '
                                           "re.search(r'function\\s+Invoke-StreetPeriodicCaineReview\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetActiveSourceLimitedQuestions)', "
                                           'src, re.S|re.I)\n'
                                           '        self.assertIsNotNone(fn)\n'
                                           "        body = fn.group('body')\n"
                                           "        self.assertIn('Reusing preserved Caine manager review for routing-only recovery', "
                                           'body)\n'
                                           "        self.assertIn('Defer-StreetPeriodicManagerReview -State $State', body)\n"
                                           "        self.assertIn('$State.pendingManagerRoutingReviewPath=$rawPath', body)\n"
                                           '        self.assertIn("$State.pendingManagerRoutingReviewPath=\'\'", body)\n'
                                           '\n'
                                           '    def test_routing_ambiguity_is_nonterminal_and_does_not_consume_failure_streak(self):\n'
                                           "        src = read('RUN-STREET-UNATTENDED.ps1')\n"
                                           '        classifier = '
                                           "re.search(r'function\\s+Get-StreetLearningFailureClassification\\s*\\{(?P<body>.*?)(?=\\nfunction\\s+Get-StreetUnattendedRuntimeFingerprint)', "
                                           'src, re.S|re.I)\n'
                                           '        self.assertIsNotNone(classifier)\n'
                                           "        cbody = classifier.group('body')\n"
                                           "        self.assertIn('ROUTING_DEFERRED', cbody)\n"
                                           "        self.assertIn('PERIODIC_CAINE_ROUTING_TRANSPORT', cbody)\n"
                                           '        self.assertIn("return \'REVIEW_ROUTING\'", cbody)\n'
                                           '        self.assertIn("return \'REVIEW_ROUTING_TRANSPORT\'", cbody)\n'
                                           '        self.assertIn("Periodic Caine coaching gate identified a systemic '
                                           'problem\\\\.\'){return \'TERMINAL_SEMANTIC\'}", cbody)\n'
                                           '        self.assertIn("if($failureClass -in '
                                           '@(\'REVIEW_ROUTING\',\'REVIEW_ROUTING_TRANSPORT\'))", src)\n'
                                           '        review_block = re.search(r"if\\(\\$failureClass -in '
                                           '@\\(\'REVIEW_ROUTING\',\'REVIEW_ROUTING_TRANSPORT\'\\)\\)\\{(?P<body>.*?)\\n\\s*\\}", src, '
                                           're.S)\n'
                                           '        self.assertIsNotNone(review_block)\n'
                                           "        block = review_block.group('body')\n"
                                           "        self.assertIn('did not increment the learning failure streak', block)\n"
                                           "        self.assertIn('continue', block)\n"
                                           '\n'
                                           '    def test_genuine_caine_systemic_fail_remains_terminal(self):\n'
                                           "        src = read('RUN-STREET-UNATTENDED.ps1')\n"
                                           '        self.assertRegex(src, r"Periodic Caine coaching gate identified a systemic '
                                           'problem\\\\?\\.?.*TERMINAL_SEMANTIC|Periodic Caine coaching gate identified a systemic '
                                           'problem")\n'
                                           '        self.assertIn("if($failureClass -eq \'TERMINAL_SEMANTIC\')", src)\n'
                                           '\n'
                                           '    def test_manager_routing_repair_remains_available_after_sl_repair(self):\n'
                                           "        bat = read('TEST-STREET-FOCUSED.bat')\n"
                                           "        live_bat = read('TEST-STREET-LIVE-FOCUSED.bat')\n"
                                           "        ps = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                           "        self.assertIn('-Stage FinalCandidateFast', bat)\n"
                                           "        self.assertIn('-Stage V251OvernightRepair', live_bat)\n"
                                           '        self.assertIn("\'ManagerRoutingRepair\'", ps)\n'
                                           "        self.assertIn('test_v25_0_manager_routing_recovery.py', ps)\n"
                                           '\n'
                                           "if __name__ == '__main__':\n"
                                           '    unittest.main()\n',
 'test_v25_0_overnight_abort_repair.py': 'from pathlib import Path\n'
                                         'import re\n'
                                         'import unittest\n'
                                         '\n'
                                         'ROOT = Path(__file__).resolve().parents[1]\n'
                                         '\n'
                                         'def read(rel):\n'
                                         "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                         '\n'
                                         'class OvernightAbortRepairTests(unittest.TestCase):\n'
                                         '    def test_self_test_result_logging_is_console_failure_tolerant(self):\n'
                                         "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                         "        self.assertIn('function Write-SelfTestConsoleLine', src)\n"
                                         "        add = re.search(r'function Add-Test\\s*\\{(.*?)\\n\\}', src, re.S)\n"
                                         '        self.assertIsNotNone(add)\n'
                                         "        self.assertIn('Write-SelfTestConsoleLine', add.group(1))\n"
                                         "        self.assertNotIn('Write-Host', add.group(1))\n"
                                         '\n'
                                         '    def test_overnight_logging_writes_durable_log_before_best_effort_console(self):\n'
                                         "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                         "        fn = re.search(r'function Write-OvernightLine\\s*\\{(.*?)\\n\\}', src, re.S)\n"
                                         '        self.assertIsNotNone(fn)\n'
                                         '        body = fn.group(1)\n'
                                         "        self.assertIn('Add-StreetUtf8NoBomLine', body)\n"
                                         "        self.assertIn('try{Write-Host', body.replace(' ', ''))\n"
                                         "        self.assertLess(body.find('Add-StreetUtf8NoBomLine'), body.find('Write-Host'))\n"
                                         '\n'
                                         '    def test_controller_stage_persistence_is_not_conflated_with_console_logging(self):\n'
                                         "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                         "        fn = re.search(r'function Invoke-OvernightChildStage\\s*\\{(.*?)\\n\\}', src, re.S)\n"
                                         '        self.assertIsNotNone(fn)\n'
                                         '        body = fn.group(1)\n'
                                         "        self.assertIn('CERTIFICATION_STATE_UNWRITABLE', body)\n"
                                         "        self.assertIn('controller-side exception was contained as stage evidence', body)\n"
                                         '        persist_catch = '
                                         "re.search(r'try\\s*\\{\\s*Save-StageResult.*?\\}\\s*catch\\s*\\{(.*?)\\}', body, re.S)\n"
                                         '        self.assertIsNotNone(persist_catch)\n'
                                         "        self.assertNotIn('Write-OvernightLine', persist_catch.group(1))\n"
                                         '\n'
                                         '    def test_static_prefight_does_not_execute_runtime_command_when_live_checks_skipped(self):\n'
                                         "        src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                         '        self.assertRegex(src, r"if\\(\\$SkipLiveChecks\\)\\{Add-Test \'INFO\' \'Runtime/model '
                                         'command execution\'")\n'
                                         '        self.assertRegex(src, r"elseif\\(\\$ollamaCatalogReady\\)\\{")\n'
                                         '\n'
                                         '    def test_evolution_transport_stub_marks_transport_failure_explicitly(self):\n'
                                         "        src = read('tools/TEST-STREET-EVOLUTION.ps1')\n"
                                         "        stub = re.search(r'if\\(\\$script:EvolutionRoutingStubFailure\\)\\{return "
                                         "\\[pscustomobject\\]@\\{(.*?)\\}\\}', src, re.S)\n"
                                         '        self.assertIsNotNone(stub)\n'
                                         "        self.assertIn('TransportFailure=$true', stub.group(1))\n"
                                         '\n'
                                         '    def test_current_package_preserves_post_r8_v251_lineage(self):\n'
                                         '        import json\n'
                                         "        doc = json.loads(read('PACKAGE-MANIFEST.json'))\n"
                                         "        self.assertEqual(doc['version'], '25.9')\n"
                                         "        revision = doc['certificationPackageRevision']\n"
                                         "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                         '        final_match = '
                                         "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                         'revision)\n'
                                         '        self.assertTrue(match is not None or final_match is not None)\n'
                                         '        if match is not None:\n'
                                         '            self.assertGreaterEqual(int(match.group(1)), 2)\n'
                                         '        else:\n'
                                         '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                         '\n'
                                         '    def test_overnight_abort_repair_remains_available_after_later_focused_repair(self):\n'
                                         "        bat = read('TEST-STREET-FOCUSED.bat')\n"
                                         "        live_bat = read('TEST-STREET-LIVE-FOCUSED.bat')\n"
                                         "        ps = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                         "        self.assertIn('-Stage FinalCandidateFast', bat)\n"
                                         "        self.assertIn('-Stage V251OvernightRepair', live_bat)\n"
                                         '        self.assertIn("\'OvernightAbortRepair\'", ps)\n'
                                         "        self.assertIn('test_v25_0_overnight_abort_repair.py', ps)\n"
                                         '\n'
                                         "if __name__ == '__main__':\n"
                                         '    unittest.main()\n',
 'test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py': 'from pathlib import Path\n'
                                                             'import re\n'
                                                             'import unittest\n'
                                                             '\n'
                                                             'ROOT = Path(__file__).resolve().parents[1]\n'
                                                             '\n'
                                                             '\n'
                                                             'def read(rel):\n'
                                                             "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                                             '\n'
                                                             '\n'
                                                             'def function_block(src, name):\n'
                                                             '    match = re.search(\n'
                                                             '        '
                                                             "rf'(?ims)^function\\s+{re.escape(name)}\\b[^{{]*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)',\n"
                                                             '        src,\n'
                                                             '    )\n'
                                                             "    return None if match is None else match.group('body')\n"
                                                             '\n'
                                                             '\n'
                                                             'class R8WebLiveScreenAndFreshSourceRescueTests(unittest.TestCase):\n'
                                                             '    def '
                                                             'test_openclaw_utility_work_uses_one_refreshed_interactive_screen(self):\n'
                                                             "        runtime = read('lib/RuntimeTelemetry.ps1')\n"
                                                             '        screen = function_block(runtime, '
                                                             "'Show-StreetOpenClawUtilityLiveScreen')\n"
                                                             '        capture = function_block(runtime, '
                                                             "'Invoke-StreetOpenClawUtilityCaptureMonitored')\n"
                                                             '        self.assertIsNotNone(screen)\n'
                                                             '        self.assertIsNotNone(capture)\n'
                                                             '\n'
                                                             '        # Web search/fetch/config utility work happens before any model '
                                                             'turn. It must\n'
                                                             '        # therefore have its own clear-and-redraw screen instead of a '
                                                             'scrolling log.\n'
                                                             "        self.assertIn('Clear-Host', screen)\n"
                                                             "        self.assertIn('STREET ADVISORY - LIVE WORK', screen)\n"
                                                             "        self.assertIn('[Z] Stop + dashboard', screen)\n"
                                                             "        self.assertIn('[Q] Stop + quit', screen)\n"
                                                             "        self.assertIn('OpenClaw', screen)\n"
                                                             "        self.assertIn('Show-StreetOpenClawUtilityLiveScreen', capture)\n"
                                                             "        self.assertIn('$utilityInteractive', capture)\n"
                                                             '        self.assertRegex(capture, '
                                                             "r'(?s)while\\s*\\(-not\\s+\\$proc\\.HasExited\\).*?Show-StreetOpenClawUtilityLiveScreen')\n"
                                                             '\n'
                                                             '    def '
                                                             'test_compact_web_stage_uses_refreshed_screen_not_permanent_log_lines(self):\n'
                                                             "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                                             "        stage = function_block(web, 'Show-LiveStage')\n"
                                                             '        self.assertIsNotNone(stage)\n'
                                                             "        self.assertIn('Show-StreetOpenClawUtilityLiveScreen', stage)\n"
                                                             "        self.assertIn('Test-StreetUtilityInteractiveScreen', stage)\n"
                                                             '        # A line-oriented fallback is still required for '
                                                             'redirected/noninteractive use.\n'
                                                             "        self.assertIn('Write-StreetConsoleBestEffort', stage)\n"
                                                             '\n'
                                                             '    def test_source_class_rescue_queries_are_question_specific(self):\n'
                                                             "        native = read('lib/NativeStreetResearch.ps1')\n"
                                                             '        helper = function_block(native, '
                                                             "'Get-StreetQuestionSourceClassSearchQuery')\n"
                                                             "        portfolio = function_block(native, 'Get-StreetWebSearchPortfolio')\n"
                                                             '        self.assertIsNotNone(helper)\n'
                                                             '        self.assertIsNotNone(portfolio)\n'
                                                             "        self.assertIn('Get-StreetQuestionDerivedSearchQuery', helper)\n"
                                                             "        self.assertIn('SourceClassSuffixes', portfolio)\n"
                                                             "        self.assertIn('Get-StreetQuestionSourceClassSearchQuery', "
                                                             'portfolio)\n'
                                                             '        self.assertNotIn("$topicAnchor+\' \'+[string]$suffix", portfolio)\n'
                                                             '\n'
                                                             '    def test_focused_operator_paths_keep_r8_regression(self):\n'
                                                             "        focused = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                                             '        start = focused.index("\'SlProcessConsoleRepair\' {")\n'
                                                             '        end = focused.index("\'EnduranceRepair\' {", start)\n'
                                                             '        sl_block = focused[start:end]\n'
                                                             '        '
                                                             "self.assertIn('test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py', "
                                                             'sl_block)\n'
                                                             '        op_start = focused.index("\'Operator\' {")\n'
                                                             '        op_end = focused.index("\'Evolution\' {", op_start)\n'
                                                             '        operator_block = focused[op_start:op_end]\n'
                                                             '        '
                                                             "self.assertIn('test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py', "
                                                             'operator_block)\n'
                                                             '\n'
                                                             '    def '
                                                             'test_fresh_source_rescue_does_not_weaken_evidence_or_url_once_rules(self):\n'
                                                             "        release = read('lib/ReleaseProfile.ps1')\n"
                                                             "        web = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                                             "        self.assertRegex(release, r'WebEvidenceSourceMinimum\\s*=\\s*2\\b')\n"
                                                             "        self.assertIn('SOURCE_POOL_EXHAUSTED', web)\n"
                                                             "        self.assertIn('Test-StreetWebRetirementIndexed', web)\n"
                                                             "        self.assertIn('Register-StreetWebSourceUse', web)\n"
                                                             '        self.assertIn("Outcome \'report-completed\'", web)\n'
                                                             '\n'
                                                             '\n'
                                                             "if __name__ == '__main__':\n"
                                                             '    unittest.main(verbosity=2)\n',
 'test_v25_0_release_promotion.py': 'from pathlib import Path\n'
                                    'import json\n'
                                    'import re\n'
                                    'import unittest\n'
                                    '\n'
                                    'ROOT = Path(__file__).resolve().parents[1]\n'
                                    '\n'
                                    'def read(rel):\n'
                                    "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                    '\n'
                                    'class V250ReleasePromotionTests(unittest.TestCase):\n'
                                    '    def test_release_profile_is_25_0(self):\n'
                                    "        src = read('lib/ReleaseProfile.ps1')\n"
                                    '        self.assertRegex(src, r"StreetAdvisoryReleaseVersion\\s*=\\s*\'25\\.9\'")\n'
                                    '\n'
                                    '    def test_readme_declares_current_v25_1_release(self):\n'
                                    "        src = read('README.md')\n"
                                    "        self.assertIn('v25.1', src)\n"
                                    "        self.assertIn('AUTO-REMEDIATED-F83-PORTABLE', src)\n"
                                    "        self.assertIn('PROVIDER_COOLDOWN', src)\n"
                                    "        self.assertIn('PortableOllamaLifecycle.ps1', src)\n"
                                    '\n'
                                    '\n'
                                    '    def test_overnight_stage_names_are_25_0(self):\n'
                                    "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                    '        for stage in (\n'
                                    "            '00-V25.9-SOURCE-GATE',\n"
                                    "            '04N-V25.9-RELIABILITY-CHAOS',\n"
                                    "            '04O-V25.9-ACCELERATED-ENDURANCE',\n"
                                    "            '04P-V25.9-RUNTIME-HARDENING',\n"
                                    '        ):\n'
                                    '            self.assertIn(stage, src)\n'
                                    "        self.assertNotRegex(src, r'(?:00|04N|04O|04P)-V24\\.9')\n"
                                    '\n'
                                    '    def test_overnight_uses_v25_hardening_tool(self):\n'
                                    "        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                    "        self.assertIn('TEST-STREET-V25.2-HARDENING.ps1', src)\n"
                                    "        self.assertNotIn('TEST-STREET-V24.9-HARDENING.ps1', src)\n"
                                    '\n'
                                    '    def test_focused_retest_keeps_overnight_repair_suite(self):\n'
                                    "        src = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                    "        self.assertIn('test_v24_9_overnight_exam_repair.py', src)\n"
                                    "        self.assertIn('test_v25_0_release_promotion.py', src)\n"
                                    '        self.assertRegex(src, r"\\[string\\[\\]\\]\\$Stage=@\\(\'FinalCandidateFast\'\\)")\n'
                                    '        self.assertIn("\'V251OvernightRepair\'", src)\n'
                                    "        self.assertIn('-Stage V251OvernightRepair', read('TEST-STREET-LIVE-FOCUSED.bat'))\n"
                                    '        for script in '
                                    "('TEST-STREET-SOURCE-GATE.ps1','RUN-STREET-SELF-TEST.ps1','TEST-STREET-DISCOVERY.ps1','TEST-STREET-RELIABILITY-CHAOS.ps1','TEST-STREET-ENDURANCE.ps1','TEST-STREET-V25.2-HARDENING.ps1'):\n"
                                    '            self.assertIn(script, src)\n'
                                    '\n'
                                    '    def test_current_docs_are_v25_0(self):\n'
                                    '        for rel in '
                                    "('docs/AUDIT-v25.1.md','docs/FEATURE-COVERAGE-v25.1.md','docs/VERIFICATION-v25.1.json','docs/VERIFICATION-v25.9.json','docs/PORTABLE-AUDIT-F50-STAGE5-WHOLE-PROGRAM.md'):\n"
                                    '            self.assertTrue((ROOT / rel).exists(), rel)\n'
                                    "        doc = json.loads(read('docs/VERIFICATION-v25.9.json'))\n"
                                    "        self.assertEqual(doc['releaseVersion'], '25.9')\n"
                                    "        self.assertEqual(doc['packageName'], 'Street-Advisory-Windows-v25.9')\n"
                                    '\n'
                                    '    def test_release_critical_sources_have_no_current_v250_stage_identity(self):\n'
                                    '        files = [\n'
                                    "            'README.md',\n"
                                    "            'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1',\n"
                                    "            'tools/TEST-STREET-FOCUSED.ps1',\n"
                                    "            'lib/ReleaseProfile.ps1',\n"
                                    '        ]\n'
                                    "        text = '\\n'.join(read(f) for f in files)\n"
                                    "        self.assertNotRegex(text, r'(?<!historical )v24\\.9 reliability-kernel release')\n"
                                    '\n'
                                    '    def test_v25_hardening_checks_25_0_identity(self):\n'
                                    "        src = read('tools/TEST-STREET-V25.0-HARDENING.ps1')\n"
                                    '        self.assertIn("Version -eq \'25.0\'", src)\n'
                                    '        self.assertNotIn("Version -eq \'24.9\'", src)\n'
                                    '\n'
                                    "if __name__ == '__main__':\n"
                                    '    unittest.main()\n',
 'test_v25_0_routing_visibility_repair.py': 'import pathlib,re,unittest\n'
                                            'ROOT=pathlib.Path(__file__).resolve().parents[1]\n'
                                            'class RoutingVisibilityRepairTests(unittest.TestCase):\n'
                                            '    def test_production_routing_helpers_get_1024_token_budget(self):\n'
                                            "        text=(ROOT/'lib'/'RoleRunner.ps1').read_text(encoding='utf-8')\n"
                                            '        self.assertRegex(text, r"if\\(\\$label -match '
                                            "'\\(\\?:decision-only\\|gate-only\\|missing-only\\|routing\\)\\$'\\)\\{return "
                                            '\\[Math\\]::Min\\(\\$maxTokens,1024\\)\\}")\n'
                                            '    def test_routing_visibility_retry_uses_1024_for_louis_too(self):\n'
                                            "        text=(ROOT/'lib'/'RoleRunner.ps1').read_text(encoding='utf-8')\n"
                                            '        self.assertIn("$emptyRoutingRetryOutputTokens=1024", text)\n'
                                            '        self.assertRegex(text, '
                                            'r"else\\{\\s*\\$activeMaxOutputTokens=\\$emptyRoutingRetryOutputTokens")\n'
                                            '    def test_louis_fail_closed_completion_classifies_truncation(self):\n'
                                            "        text=(ROOT/'lib'/'LearningLoop.ps1').read_text(encoding='utf-8')\n"
                                            '        self.assertIn("fail-closed-completion-truncated", text)\n'
                                            '        self.assertIn("fail-closed-completion-empty", text)\n'
                                            '    def test_pending_web_logs_specific_routing_failure_class(self):\n'
                                            "        text=(ROOT/'lib'/'PendingWeb.ps1').read_text(encoding='utf-8')\n"
                                            '        self.assertIn("decision-only completion was truncated", text)\n'
                                            '        self.assertIn("decision-only completion returned no visible answer", text)\n'
                                            '    def test_terminal_caine_log_includes_bounded_review_excerpt(self):\n'
                                            "        text=(ROOT/'lib'/'LearningLoop.ps1').read_text(encoding='utf-8')\n"
                                            '        self.assertIn("reviewExcerpt=", text)\n'
                                            '        self.assertRegex(text, r"Limit-StreetLearningText -Text \\$managerText '
                                            '-MaximumCharacters (?:4|5|6)00")\n'
                                            '    def test_certification_contract_no_longer_requires_128_token_first_attempt(self):\n'
                                            "        selftest=(ROOT/'RUN-STREET-SELF-TEST.ps1').read_text(encoding='utf-8')\n"
                                            '        '
                                            "rehearsal=(ROOT/'tools'/'RUN-STREET-UPGRADE-REHEARSAL.ps1').read_text(encoding='utf-8')\n"
                                            "        self.assertNotIn(r'Min\\(\\$maxTokens,128\\)', selftest)\n"
                                            "        self.assertNotIn('128-token routing', rehearsal)\n"
                                            "        self.assertIn('1024-token routing visibility', rehearsal)\n"
                                            '    def test_routing_repair_remains_available_after_later_focused_repair(self):\n'
                                            "        ps=(ROOT/'tools'/'TEST-STREET-FOCUSED.ps1').read_text(encoding='utf-8')\n"
                                            '        self.assertIn("\'RoutingRepair\'", ps)\n'
                                            "        self.assertIn('test_v25_0_routing_visibility_repair.py', ps)\n"
                                            '    def test_current_package_preserves_post_r8_v251_lineage(self):\n'
                                            '        import json\n'
                                            "        doc=json.loads((ROOT/'PACKAGE-MANIFEST.json').read_text(encoding='utf-8'))\n"
                                            "        self.assertEqual(doc['version'],'25.9')\n"
                                            "        revision = doc['certificationPackageRevision']\n"
                                            "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                            '        final_match = '
                                            "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                            'revision)\n'
                                            '        self.assertTrue(match is not None or final_match is not None)\n'
                                            '        if match is not None:\n'
                                            '            self.assertGreaterEqual(int(match.group(1)), 2)\n'
                                            '        else:\n'
                                            '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                            "if __name__=='__main__': unittest.main()\n",
 'test_v25_0_sl_process_console_recovery.py': 'from pathlib import Path\n'
                                              'import re\n'
                                              'import unittest\n'
                                              '\n'
                                              'ROOT = Path(__file__).resolve().parents[1]\n'
                                              '\n'
                                              'def read(rel):\n'
                                              "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                              '\n'
                                              'def function_block(src, name):\n'
                                              '    m = '
                                              "re.search(rf'(?ims)^function\\s+{re.escape(name)}\\b[^{{]*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                              'src)\n'
                                              "    return None if not m else m.group('body')\n"
                                              '\n'
                                              'class SlProcessConsoleRecoveryTests(unittest.TestCase):\n'
                                              '    def test_host_adapter_has_identity_safe_windows_fallback_after_taskkill_failure(self):\n'
                                              "        src = read('lib/HostAdapter.ps1')\n"
                                              "        body = function_block(src, 'Stop-StreetOwnedProcessTree')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('taskkill', body.lower())\n"
                                              "        self.assertIn('Stop-Process', body)\n"
                                              "        self.assertIn('Windows fallback', body)\n"
                                              "        self.assertIn('MatchesExpected', body)\n"
                                              '        self.assertRegex(body, '
                                              "r'(?s)taskkillExit.*?Stop-Process.*?PROCESS_TREE_TERMINATION_FAILED')\n"
                                              '\n'
                                              '    def '
                                              'test_utility_capture_tracks_owned_process_start_identity_and_quarantines_cleanup_failure(self):\n'
                                              "        src = read('lib/RuntimeTelemetry.ps1')\n"
                                              "        body = function_block(src, 'Invoke-StreetOpenClawUtilityCaptureMonitored')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('$knownOwned[[int]$proc.Id]=$runnerStart', body)\n"
                                              "        self.assertIn('CreationDateUtc', body)\n"
                                              "        self.assertIn('Set-StreetUtilityCleanupQuarantine', body)\n"
                                              "        self.assertIn('CleanupPending', body)\n"
                                              "        self.assertIn('cleanup failure was quarantined', body)\n"
                                              '        # F17 replaces the utility-specific unbounded taskkill/CIM cleanup path with\n'
                                              '        # a dedicated bounded utility terminator. The general tree cleanup remains\n'
                                              '        # covered separately above for non-utility callers.\n'
                                              "        self.assertIn('Stop-StreetOpenClawUtilityTreeBounded', body)\n"
                                              "        self.assertIn('Set-StreetUtilityCleanupQuarantine', body)\n"
                                              '\n'
                                              '    def '
                                              'test_orphan_cleanup_retries_quarantined_owned_processes_even_while_owner_is_alive(self):\n'
                                              "        src = read('lib/RuntimeTelemetry.ps1')\n"
                                              "        body = function_block(src, 'Clear-StreetOrphanedOpenClawUtilities')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('cleanupPending', body)\n"
                                              "        self.assertIn('quarantinedOwnedProcesses', body)\n"
                                              "        self.assertIn('ProcessStartUtc', body)\n"
                                              '        # Quarantine recovery must be considered before the normal owner-alive skip.\n'
                                              "        self.assertLess(body.find('cleanupPending'), "
                                              "body.find('if($ownerAlive){continue}'))\n"
                                              '\n'
                                              '    def test_web_result_rows_write_durable_log_before_best_effort_console(self):\n'
                                              "        src = read('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                              "        body = function_block(src, 'Add-ResultRow')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('Write-StreetOperatorLog', body)\n"
                                              "        self.assertIn('Write-StreetConsoleBestEffort', body)\n"
                                              "        self.assertNotIn('Write-Host', body)\n"
                                              "        self.assertLess(body.find('Write-StreetOperatorLog'), "
                                              "body.find('Write-StreetConsoleBestEffort'))\n"
                                              "        stage = function_block(src, 'Show-LiveStage')\n"
                                              '        self.assertIsNotNone(stage)\n'
                                              "        self.assertIn('Write-StreetConsoleBestEffort', stage)\n"
                                              "        self.assertNotIn('Write-Host', stage)\n"
                                              '\n'
                                              '    def test_solo_loop_log_is_durable_first_and_console_failure_tolerant(self):\n'
                                              "        src = read('RUN-STREET-SOLO-LOOP.ps1')\n"
                                              "        body = function_block(src, 'Log')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('Write-StreetOperatorLog', body)\n"
                                              "        self.assertIn('Write-StreetConsoleBestEffort', body)\n"
                                              "        self.assertNotIn('Write-Host', body)\n"
                                              "        self.assertLess(body.find('Write-StreetOperatorLog'), "
                                              "body.find('Write-StreetConsoleBestEffort'))\n"
                                              '\n'
                                              '    def '
                                              'test_unattended_controller_log_is_durable_first_and_console_failure_tolerant(self):\n'
                                              "        src = read('RUN-STREET-UNATTENDED.ps1')\n"
                                              "        body = function_block(src, 'Write-RunLine')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('Add-StreetUtf8NoBomLine', body)\n"
                                              "        self.assertIn('Write-StreetOperatorLog', body)\n"
                                              "        self.assertIn('Write-StreetConsoleBestEffort', body)\n"
                                              "        self.assertNotIn('Write-Host', body)\n"
                                              "        self.assertLess(body.find('Add-StreetUtf8NoBomLine'), "
                                              "body.find('Write-StreetConsoleBestEffort'))\n"
                                              '\n'
                                              '    def test_child_powershell_forwarding_does_not_use_out_host(self):\n'
                                              "        src = read('lib/HostAdapter.ps1')\n"
                                              "        body = function_block(src, 'Invoke-StreetPowerShellFile')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertNotIn('| Out-Host', body)\n"
                                              "        self.assertIn('Write-StreetConsoleBestEffort', body)\n"
                                              "        self.assertIn('2>&1', body)\n"
                                              '\n'
                                              '\n'
                                              '    def '
                                              'test_quarantined_utility_blocks_new_tree_until_identity_safe_cleanup_finishes(self):\n'
                                              "        src = read('lib/RuntimeTelemetry.ps1')\n"
                                              "        body = function_block(src, 'Invoke-StreetOpenClawUtilityCaptureMonitored')\n"
                                              '        self.assertIsNotNone(body)\n'
                                              "        self.assertIn('OPENCLAW_UTILITY_CLEANUP_PENDING', body)\n"
                                              "        self.assertIn('cleanupPending', body)\n"
                                              "        self.assertLess(body.find('OPENCLAW_UTILITY_CLEANUP_PENDING'), "
                                              'body.find("$runId=[Guid]::NewGuid()"))\n'
                                              '\n'
                                              '    def test_option2_runtime_status_renderers_swallow_console_failures(self):\n'
                                              "        src = read('lib/RuntimeTelemetry.ps1')\n"
                                              "        live = function_block(src, 'Show-StreetRuntimeLiveScreen')\n"
                                              "        line = function_block(src, 'Write-StreetRuntimeConsoleLine')\n"
                                              '        self.assertIsNotNone(live)\n'
                                              '        self.assertIsNotNone(line)\n'
                                              '        for body in (live, line):\n'
                                              "            self.assertIn('Write-Host', body)\n"
                                              "            self.assertIn('catch{return}', body)\n"
                                              "            self.assertLess(body.find('try{'), body.find('Write-Host'))\n"
                                              '\n'
                                              '    def test_focused_runner_has_sl_process_console_repair_stage(self):\n'
                                              "        bat = read('TEST-STREET-FOCUSED.bat')\n"
                                              "        live_bat = read('TEST-STREET-LIVE-FOCUSED.bat')\n"
                                              "        ps = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                              "        self.assertIn('-Stage FinalCandidateFast', bat)\n"
                                              "        self.assertIn('-Stage V251OvernightRepair', live_bat)\n"
                                              '        self.assertIn("\'SlProcessConsoleRepair\'", ps)\n'
                                              "        self.assertIn('test_v25_0_live_status_console_repair.py', ps)\n"
                                              "        self.assertIn('test_v25_0_sl_process_console_recovery.py', ps)\n"
                                              '\n'
                                              "if __name__ == '__main__':\n"
                                              '    unittest.main()\n',
 'test_v25_1_f47_search_cooldown_resilience.py': 'from pathlib import Path\n'
                                                 '\n'
                                                 'CORE = Path(__file__).resolve().parents[1]\n'
                                                 "WEB = (CORE / 'RUN-STREET-WEB-RESEARCH.ps1').read_text(encoding='utf-8')\n"
                                                 "RELIABILITY = (CORE / 'lib' / 'ReliabilityGuard.ps1').read_text(encoding='utf-8')\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_open_circuit_skip_is_not_counted_as_attempt_or_infrastructure_failure():\n'
                                                 "    circuit = WEB.split('$circuit=Get-StreetProviderCircuitDecision', "
                                                 "1)[1].split('Show-LiveStage', 1)[0]\n"
                                                 "    assert '$searchInfrastructureFailureCount++' not in circuit\n"
                                                 "    assert '$searchAttemptCount++' not in circuit\n"
                                                 "    attempted = WEB.split('Show-LiveStage', "
                                                 "1)[1].split('$capture=Invoke-StreetOpenClawCapture', 1)[0]\n"
                                                 "    assert '$searchAttemptCount++' in attempted\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_web_search_tracks_cooldown_skips_and_earliest_retry_time():\n'
                                                 "    assert '$searchCooldownSkipCount=0' in WEB\n"
                                                 "    assert '$searchCooldownUntilUtc=$null' in WEB\n"
                                                 "    assert '$searchCooldownSkipCount++' in WEB\n"
                                                 "    assert 'CooldownUntilUtc' in WEB\n"
                                                 "    assert 'earliest' in WEB.lower() or 'searchCooldownUntilUtc' in WEB\n"
                                                 '\n'
                                                 '\n'
                                                 'def '
                                                 'test_insufficient_breadth_with_any_cooling_provider_is_provider_cooldown_not_source_exhaustion():\n'
                                                 "    shortage = WEB.split('if($searchEvidence.Count -lt $minimumEvidenceSources)', "
                                                 "1)[1].split('if($searchEvidence.Count -lt $targetEvidenceSources)', 1)[0]\n"
                                                 "    assert 'SEARCH_PROVIDER_COOLDOWN:' in shortage\n"
                                                 "    assert shortage.index('SEARCH_PROVIDER_COOLDOWN:') < "
                                                 "shortage.index('SOURCE_POOL_EXHAUSTED:')\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_provider_cooldown_has_its_own_report_outcome_and_exit_code():\n'
                                                 '    assert "elseif($Overall -eq \'PROVIDER_COOLDOWN\'){\'PROVIDER_COOLDOWN\'}" in WEB\n'
                                                 '    assert "^SEARCH_PROVIDER_COOLDOWN:" in WEB\n'
                                                 '    assert "$script:Overall=\'PROVIDER_COOLDOWN\'" in WEB\n'
                                                 '    assert "$script:Overall -eq \'PROVIDER_COOLDOWN\') { exit 6 }" in WEB or '
                                                 '"$script:Overall -eq \'PROVIDER_COOLDOWN\'){exit 6}" in WEB\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_reliability_guard_exposes_bounded_provider_cooldown_wait_seconds():\n'
                                                 "    assert 'function Get-StreetProviderCooldownWaitSeconds' in RELIABILITY\n"
                                                 "    body = RELIABILITY.split('function Get-StreetProviderCooldownWaitSeconds', "
                                                 "1)[1].split('\\nfunction ', 1)[0]\n"
                                                 "    assert 'CooldownUntilUtc' in body\n"
                                                 "    assert 'MaxSeconds=1800' in body\n"
                                                 "    assert 'MinSeconds=1' in body\n"
                                                 '\n'
                                                 "LEARNING = (CORE / 'lib' / 'LearningLoop.ps1').read_text(encoding='utf-8')\n"
                                                 "UNATTENDED = (CORE / 'RUN-STREET-UNATTENDED.ps1').read_text(encoding='utf-8')\n"
                                                 "REGULAR = (CORE / 'RUN-STREET-REGULAR-CYCLE.ps1').read_text(encoding='utf-8')\n"
                                                 "SOLO = (CORE / 'RUN-STREET-SOLO-LOOP.ps1').read_text(encoding='utf-8')\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_cooldown_retry_timestamp_can_be_parsed_without_topic_or_source_changes():\n'
                                                 "    assert 'function Get-StreetProviderCooldownRetryAtUtc' in RELIABILITY\n"
                                                 "    body = RELIABILITY.split('function Get-StreetProviderCooldownRetryAtUtc', "
                                                 "1)[1].split('\\nfunction ', 1)[0]\n"
                                                 "    assert 'retryAtUtc=' in body\n"
                                                 "    assert 'DateTime' in body or 'datetime' in body\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_managed_learning_preserves_pending_work_on_provider_cooldown():\n'
                                                 '    assert "if($outcomeClass -eq \'PROVIDER_COOLDOWN\')" in LEARNING\n'
                                                 '    segment = LEARNING.split("if($outcomeClass -eq \'PROVIDER_COOLDOWN\')", '
                                                 '1)[1].split("if($outcomeClass -eq \'SEMANTIC_REJECTED\')", 1)[0]\n'
                                                 "    assert 'webProviderCooldownUntilUtc' in segment\n"
                                                 '    assert "Reason=\'PROVIDER_COOLDOWN\'" in segment\n'
                                                 "    assert 'Advance-StreetLearningWebQuestion' not in segment\n"
                                                 "    assert 'Set-StreetWebWorkStage' not in segment\n"
                                                 '\n'
                                                 '\n'
                                                 'def '
                                                 'test_learning_cycle_surfaces_provider_cooldown_as_wait_not_failure_or_source_limit():\n'
                                                 '    assert "Reason -eq \'PROVIDER_COOLDOWN\'" in LEARNING\n'
                                                 '    assert "return \'provider-cooldown-wait\'" in LEARNING\n'
                                                 '\n'
                                                 '\n'
                                                 'def '
                                                 'test_unattended_loop_waits_until_provider_half_open_without_incrementing_source_streak():\n'
                                                 '    assert "\'provider-cooldown-wait\'" in UNATTENDED\n'
                                                 "    assert 'webProviderCooldownUntilUtc' in UNATTENDED\n"
                                                 "    assert 'Get-StreetProviderCooldownWaitSeconds' in UNATTENDED\n"
                                                 "    assert 'PROVIDER_COOLDOWN wait' in UNATTENDED\n"
                                                 "    source_update = UNATTENDED.split('sourceLimitedStreak', 1)[1]\n"
                                                 '    assert "result -eq \'source-limited-no-fresh-evidence\'" in source_update\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_regular_cycle_waits_on_provider_cooldown_and_keeps_same_question():\n'
                                                 "    assert 'SEARCH_PROVIDER_COOLDOWN:' in REGULAR\n"
                                                 '    block = REGULAR.split("if($message -match \'SEARCH_PROVIDER_COOLDOWN:\')", '
                                                 '1)[1].split("if($message -notmatch \'SOURCE_POOL_EXHAUSTED:\')", 1)[0]\n'
                                                 "    assert 'Get-StreetProviderCooldownRetryAtUtc' in block\n"
                                                 "    assert 'Get-StreetProviderCooldownWaitSeconds' in block\n"
                                                 "    assert 'Wait-StreetControllerResponsive' in block\n"
                                                 "    assert 'Advance-RegularResearchQuestion' not in block\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_solo_loop_waits_on_provider_cooldown_without_rotating_topic():\n'
                                                 '    assert "outcomeClass -eq \'PROVIDER_COOLDOWN\'" in SOLO\n'
                                                 '    block = SOLO.split("if($outcomeClass -eq \'PROVIDER_COOLDOWN\'", '
                                                 '1)[1].split("if($outcomeClass -eq \'SEMANTIC_REJECTED\'", 1)[0]\n'
                                                 "    assert 'Get-StreetProviderCooldownRetryAtUtc' in block\n"
                                                 "    assert 'Get-StreetProviderCooldownWaitSeconds' in block\n"
                                                 "    assert 'Advance-SoloQuestion' not in block\n",
 'test_v25_1_f47_stage2_release_seal.py': 'from pathlib import Path\n'
                                          'import json\n'
                                          '\n'
                                          'CORE = Path(__file__).resolve().parents[1]\n'
                                          'PKG = CORE.parents[1]\n'
                                          'if not (PKG / "START-STREET-PORTABLE-ONECLICK.bat").exists() and (PKG / "source" / "START-STREET-PORTABLE-ONECLICK.bat").exists():\n'
                                          '    PKG = PKG / "source"\n'
                                          '\n'
                                          '\n'
                                          'def test_f47_stage2_release_identity_is_consistent():\n'
                                          "    manifest = json.loads((CORE / 'PACKAGE-MANIFEST.json').read_text(encoding='utf-8'))\n"
                                          "    assert manifest['packageName'].startswith('Street-Advisory-Windows-v25.9')\n"
                                          "    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                          "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                          "    assert 'PORTABLE' in manifest['auditStatus']\n"
                                          '\n'
                                          '\n'
                                          'def test_oneclick_verifies_f47_before_usb_write():\n'
                                          "    text = (PKG / 'START-STREET-PORTABLE-ONECLICK.bat').read_text(encoding='utf-8')\n"
                                          "    assert 'ONE CLICK PORTABLE START F83 AUTO REMEDIATED' in text\n"
                                          "    assert 'AUTO-REMEDIATED-F83-PORTABLE' in text\n"
                                          "    verify = text.index('VERIFY-STREET-RELEASE-PACKAGE.ps1')\n"
                                          "    locate = text.index('Locating and proving the intended Street Advisory portable "
                                          "appliance')\n"
                                          '    assert verify < locate\n'
                                          '\n'
                                          '\n'
                                          'def test_stage2_operator_surface_is_shipped():\n'
                                          "    assert (PKG / 'TEST-STREET-STAGE2-OLLAMA.bat').is_file()\n"
                                          "    assert (CORE / 'tools' / 'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1').is_file()\n"
                                          "    readme = (PKG / 'README.md').read_text(encoding='utf-8')\n"
                                          "    assert 'Stage 2' in readme\n"
                                          "    assert 'TEST-STREET-STAGE2-OLLAMA.bat' in readme\n"
                                          "    assert 'PROVIDER_COOLDOWN' in readme\n"
                                          '\n'
                                          '\n'
                                          'def test_f47_focused_audit_and_plain_text_source_are_shipped():\n'
                                          "    assert (CORE / 'docs' / 'PORTABLE-AUDIT-F47-STAGE2.md').is_file()\n"
                                          "    assert (PKG / 'Street-Advisory-v25.9-FULL-SOURCE.txt').is_file()\n",
 'test_v25_1_final_candidate_operator_shell.py': 'import json\n'
                                                 'import re\n'
                                                 'import unittest\n'
                                                 'from pathlib import Path\n'
                                                 '\n'
                                                 'ROOT = Path(__file__).resolve().parents[1]\n'
                                                 '\n'
                                                 '\n'
                                                 'def read(rel):\n'
                                                 '    path = ROOT / rel\n'
                                                 "    return path.read_text(encoding='utf-8', errors='replace') if path.is_file() else ''\n"
                                                 '\n'
                                                 '\n'
                                                 'class FinalCandidateOperatorShell(unittest.TestCase):\n'
                                                 '    def test_three_operator_launchers_exist(self):\n'
                                                 '        for rel in (\n'
                                                 "            'START-STREET-ADVISORY.bat',\n"
                                                 "            'STREET-SYSTEM-TOOLS.bat',\n"
                                                 "            'STREET-PORTABLE.bat',\n"
                                                 "            'Street-System-Tools.ps1',\n"
                                                 "            'Street-Portable-Dashboard.ps1',\n"
                                                 '        ):\n'
                                                 '            self.assertTrue((ROOT / rel).is_file(), rel)\n'
                                                 '\n'
                                                 '    def test_learning_dashboard_is_learning_focused(self):\n'
                                                 "        text = read('Street-Advisory-Dashboard.ps1')\n"
                                                 '        start = text.index("Write-DashboardGridRow -Label \'AGENT\'")\n'
                                                 '        menu = text[start:text.index("while($true){", start)]\n'
                                                 "        self.assertIn('[T] System tools', menu)\n"
                                                 "        self.assertIn('[X] Portable / transfer', menu)\n"
                                                 "        for forbidden in ('[MQ]', '[MR]', '[RP]', '[O] Repair', '[PV]', '[PS]', '[KS]', "
                                                 "'[HW]', '[EV]', '[SD]', '[ER]', '[FB]', '[D] Diagnostics', '[T] Broad system test'):\n"
                                                 '            self.assertNotIn(forbidden, menu, forbidden)\n'
                                                 '\n'
                                                 '    def test_operator_surfaces_use_generic_role_names(self):\n'
                                                 "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                                                 '        start = dashboard.index("Write-DashboardGridRow -Label \'AGENT\'")\n'
                                                 '        menu = dashboard[start:dashboard.index("while($true){", start)]\n'
                                                 "        self.assertIn('Learner', menu)\n"
                                                 "        self.assertIn('Judge', menu)\n"
                                                 "        self.assertIn('Manager', menu)\n"
                                                 "        self.assertNotIn('Louis', menu)\n"
                                                 "        self.assertNotIn('Caine', menu)\n"
                                                 "        portable = read('Street-Portable-Dashboard.ps1')\n"
                                                 "        system = read('Street-System-Tools.ps1')\n"
                                                 '        for text in (portable, system):\n'
                                                 '            self.assertNotRegex(text, r"Write-Host[^\\n]*(?:Louis|Caine)")\n'
                                                 '\n'
                                                 '    def test_portable_settings_seed_pi_target(self):\n'
                                                 "        text = read('Street-Portable-Dashboard.ps1')\n"
                                                 "        self.assertIn('100.96.212.65', text)\n"
                                                 "        self.assertIn('portable-settings.json', text)\n"
                                                 '\n'
                                                 '    def test_default_focused_gate_is_non_live(self):\n'
                                                 "        text = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                                 '        header = text[:2500]\n'
                                                 '        self.assertRegex(header, r"Stage=@\\(\'FinalCandidateFast\'\\)")\n'
                                                 '        block = '
                                                 're.search(r"\'FinalCandidateFast\'\\s*\\{(?P<body>.*?)\\n\\s*\'V251OvernightRepair\'\\s*\\{", '
                                                 'text, re.S)\n'
                                                 '        self.assertIsNotNone(block)\n'
                                                 "        body = block.group('body')\n"
                                                 "        self.assertIn('TEST-STREET-OPERATOR.ps1', body)\n"
                                                 "        self.assertIn('TEST-STREET-EVOLUTION.ps1', body)\n"
                                                 "        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', body)\n"
                                                 "        self.assertIn('TEST-STREET-V25.2-HARDENING.ps1', body)\n"
                                                 "        self.assertIn('test_v25_1_final_candidate_operator_shell.py', body)\n"
                                                 "        for forbidden in ('ForceLiveChecks', 'TEST-STREET-MANAGED-WEB.ps1', "
                                                 "'LIVE-CHAT-RETEST', 'LONG-CONTEXT', 'RUN-STREET-SUPER-COMPREHENSIVE'):\n"
                                                 '            self.assertNotIn(forbidden, body)\n'
                                                 '\n'
                                                 '    def test_live_focused_is_explicit_separate_launcher(self):\n'
                                                 "        bat = read('TEST-STREET-LIVE-FOCUSED.bat')\n"
                                                 "        self.assertIn('V251OvernightRepair', bat)\n"
                                                 "        default_bat = read('TEST-STREET-FOCUSED.bat')\n"
                                                 "        self.assertIn('FinalCandidateFast', default_bat)\n"
                                                 "        self.assertNotIn('V251OvernightRepair', default_bat)\n"
                                                 '\n'
                                                 '    def test_console_hotkeys_include_pause(self):\n'
                                                 "        telemetry = read('lib/RuntimeTelemetry.ps1')\n"
                                                 "        func = telemetry[telemetry.index('function "
                                                 "Read-StreetConsoleControlHotkey'):telemetry.index('function "
                                                 "Clear-StreetConsoleInputBuffer')]\n"
                                                 '        self.assertIn("return \'PAUSE\'", func)\n'
                                                 "        self.assertIn('[ConsoleKey]::P', func)\n"
                                                 '\n'
                                                 '    def test_dashboard_supervises_child_for_entire_lifetime(self):\n'
                                                 "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                                                 "        func = dashboard[dashboard.index('function "
                                                 "Invoke-LocalPowerShellFile'):dashboard.index('function "
                                                 "Show-StreetDashboardPrimaryLog')]\n"
                                                 "        self.assertIn('-SuperviseControls', func)\n"
                                                 "        host = read('lib/HostAdapter.ps1')\n"
                                                 "        invoke = host[host.index('function "
                                                 "Invoke-StreetPowerShellFile'):host.index('function ConvertTo-StreetNativeArgument')]\n"
                                                 "        self.assertIn('[switch]$SuperviseControls', invoke)\n"
                                                 '        self.assertRegex(invoke, '
                                                 "r'while\\s*\\(-not\\s*\\[bool\\]\\$child\\.HasExited\\)')\n"
                                                 "        self.assertIn('Read-StreetConsoleControlHotkey', invoke)\n"
                                                 '\n'
                                                 '    def test_runtime_screen_has_workflow_elapsed_and_last_progress(self):\n'
                                                 "        telemetry = read('lib/RuntimeTelemetry.ps1')\n"
                                                 "        screen = telemetry[telemetry.index('function "
                                                 "Show-StreetRuntimeLiveScreen'):telemetry.index('function "
                                                 "Get-StreetActiveTurnStopRequest')]\n"
                                                 "        self.assertIn('Workflow', screen)\n"
                                                 "        self.assertIn('Last progress', screen)\n"
                                                 "        self.assertIn('workflow elapsed', screen.lower())\n"
                                                 '\n'
                                                 '    def test_runtime_activity_uses_generic_role_names(self):\n'
                                                 "        telemetry = read('lib/RuntimeTelemetry.ps1')\n"
                                                 "        func = telemetry[telemetry.index('function "
                                                 "Get-StreetRuntimeActivityInfo'):telemetry.index('function Read-StreetRuntimeHistory')]\n"
                                                 "        for old in ('Street is', 'Louis is', 'Caine is', 'Street web', 'Street/Louis', "
                                                 "'Street -> Louis'):\n"
                                                 '            self.assertNotIn(old, func)\n'
                                                 "        for generic in ('Learner is', 'Judge is', 'Manager is'):\n"
                                                 '            self.assertIn(generic, func)\n'
                                                 '\n'
                                                 '    def test_startup_repaired_items_are_not_presented_as_warnings(self):\n'
                                                 "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                                                 "        self.assertIn('$StartupRepairs=@()', dashboard)\n"
                                                 "        self.assertIn('STARTUP SELF-REPAIR:', dashboard)\n"
                                                 "        for repaired in ('Archived ', 'Removed definite orphan llama-server PID(s)', "
                                                 "'efficiency policy was updated and validated'):\n"
                                                 '            line = next((line for line in dashboard.splitlines() if repaired in line), '
                                                 "'')\n"
                                                 '            self.assertTrue(line, repaired)\n'
                                                 "            self.assertIn('$StartupRepairs+=', line)\n"
                                                 "            self.assertNotIn('$StartupWarnings+=', line)\n"
                                                 '\n'
                                                 '    def test_source_exhaustion_publishes_rotation_progress(self):\n'
                                                 "        solo = read('RUN-STREET-SOLO-LOOP.ps1')\n"
                                                 "        self.assertIn('Selecting replacement question after source exhaustion', solo)\n"
                                                 "        self.assertIn('Replacement question selected', solo)\n"
                                                 "        self.assertIn('next search in', solo.lower())\n"
                                                 "        unattended = read('RUN-STREET-UNATTENDED.ps1')\n"
                                                 "        self.assertIn('SOURCE_LIMITED cooldown', unattended)\n"
                                                 "        self.assertIn('nextCycleInSeconds', unattended)\n"
                                                 '\n'
                                                 '    def test_heartbeat_idle_is_not_called_stale(self):\n'
                                                 "        reliability = read('lib/ReliabilityGuard.ps1')\n"
                                                 "        func = reliability[reliability.index('function "
                                                 "Get-StreetHeartbeatStatus'):reliability.index('function Get-StreetTimeDiscontinuity')]\n"
                                                 '        self.assertIn("Status=\'IDLE\'", func)\n'
                                                 "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                                                 '        self.assertNotIn("\'T Health: \'+", dashboard)\n'
                                                 "        self.assertIn('System test:', dashboard)\n"
                                                 '\n'
                                                 '    def test_terminal_report_viewer_is_default(self):\n'
                                                 "        self.assertTrue((ROOT / 'lib/TerminalReportViewer.ps1').is_file())\n"
                                                 "        viewer = read('lib/TerminalReportViewer.ps1')\n"
                                                 "        self.assertIn('function Show-StreetTerminalReport', viewer)\n"
                                                 "        self.assertIn('Open externally', viewer)\n"
                                                 "        dashboard = read('Street-Advisory-Dashboard.ps1')\n"
                                                 "        self.assertIn('Show-StreetTerminalReport', dashboard)\n"
                                                 '\n'
                                                 '    def test_release_identity_marks_final_candidate(self):\n'
                                                 "        manifest = json.loads(read('PACKAGE-MANIFEST.json'))\n"
                                                 "        package = str(manifest.get('package', ''))\n"
                                                 "        revision = str(manifest.get('revision', ''))\n"
                                                 "        self.assertTrue(package.startswith('Street-Advisory-Windows-v25.9'))\n"
                                                 "        self.assertIn('AUTO-REMEDIATED-F83-PORTABLE', revision)\n"
                                                 '\n'
                                                 '\n'
                                                 "if __name__ == '__main__':\n"
                                                 '    unittest.main()\n',
 'test_v25_1_overnight_reliability_repair.py': 'from pathlib import Path\n'
                                               'import json\n'
                                               'import re\n'
                                               'import unittest\n'
                                               '\n'
                                               'ROOT = Path(__file__).resolve().parents[1]\n'
                                               '\n'
                                               '\n'
                                               'def text(rel):\n'
                                               "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                               '\n'
                                               '\n'
                                               'class V251OvernightReliabilityRepairTests(unittest.TestCase):\n'
                                               '    def test_release_identity_preserves_v251_r1_or_newer_lineage(self):\n'
                                               "        release = text('lib/ReleaseProfile.ps1')\n"
                                               '        self.assertIn("StreetAdvisoryReleaseVersion = \'25.9\'", release)\n'
                                               "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                               "        self.assertEqual(manifest['version'], '25.9')\n"
                                               "        revision = manifest['certificationPackageRevision']\n"
                                               "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                               '        final_match = '
                                               "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                               'revision)\n'
                                               '        self.assertTrue(match is not None or final_match is not None)\n'
                                               '        if match is not None:\n'
                                               '            self.assertGreaterEqual(int(match.group(1)), 1)\n'
                                               '        else:\n'
                                               '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                               '\n'
                                               '    def test_current_overnight_hardening_gate_is_v251(self):\n'
                                               "        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                               "        hardening = text('tools/TEST-STREET-V25.2-HARDENING.ps1')\n"
                                               '        self.assertIn("04P-V25.9-RUNTIME-HARDENING", overnight)\n'
                                               '        self.assertIn("TEST-STREET-V25.2-HARDENING.ps1", overnight)\n'
                                               '        self.assertIn("Version -eq \'25.9\'", hardening)\n'
                                               '        self.assertIn("scope=\'V25.2_RELIABILITY_KERNEL_HARDENING\'", hardening)\n'
                                               '\n'
                                               '    def test_focused_failed_domain_gate_includes_v251_hardening(self):\n'
                                               "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                               '        start = focused.index("\'V251OvernightRepair\' {")\n'
                                               '        chunk = focused[start:start + 30000]\n'
                                               "        self.assertIn('TEST-STREET-V25.2-HARDENING.ps1', chunk)\n"
                                               "        self.assertIn('v25.1-runtime-hardening', chunk.lower())\n"
                                               '\n'
                                               '    def test_focused_bat_keeps_fast_default_and_live_gate_separate(self):\n'
                                               "        bat = text('TEST-STREET-FOCUSED.bat')\n"
                                               "        live_bat = text('TEST-STREET-LIVE-FOCUSED.bat')\n"
                                               "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                               "        self.assertIn('-Stage FinalCandidateFast', bat)\n"
                                               "        self.assertNotIn('-Stage V251OvernightRepair', bat)\n"
                                               "        self.assertIn('-Stage V251OvernightRepair', live_bat)\n"
                                               '        self.assertIn("\'FinalCandidateFast\'", focused)\n'
                                               '        self.assertIn("\'V251OvernightRepair\'", focused)\n'
                                               '        required = [\n'
                                               "            'test_v25_1_overnight_reliability_repair.py',\n"
                                               "            'TEST-STREET-RELIABILITY-CHAOS.ps1',\n"
                                               "            'RUN-STREET-SELF-TEST.ps1',\n"
                                               "            'CHECK-STREET-RUNTIME.ps1',\n"
                                               "            'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1',\n"
                                               "            'TEST-STREET-MANAGED-WEB.ps1',\n"
                                               '        ]\n'
                                               '        for item in required:\n'
                                               '            self.assertIn(item, focused, item)\n'
                                               '        self.assertRegex(focused, '
                                               'r"V251OvernightRepair[\\s\\S]{0,20000}-ForceLiveChecks")\n'
                                               '        self.assertRegex(focused, '
                                               'r"V251OvernightRepair[\\s\\S]{0,20000}CHECK-STREET-RUNTIME\\.ps1[\\s\\S]{0,20000}CHECK-STREET-RUNTIME\\.ps1")\n'
                                               '\n'
                                               '    def test_manager_routing_transport_is_distinct_from_semantic_fail(self):\n'
                                               "        learning = text('lib/LearningLoop.ps1')\n"
                                               "        unattended = text('RUN-STREET-UNATTENDED.ps1')\n"
                                               '        '
                                               'self.assertIn("$routingSource=if($routingTransportFailure){\'routing-transport-deferred\'}else{\'routing-ambiguous-deferred\'}", '
                                               'learning)\n'
                                               "        self.assertIn('ROUTING_TRANSPORT_FAILURE', learning)\n"
                                               "        self.assertIn('Defer-StreetPeriodicManagerReview -State $State', learning)\n"
                                               "        self.assertIn('no approval or systemic verdict inferred', learning.lower())\n"
                                               '        self.assertIn("return \'REVIEW_ROUTING_TRANSPORT\'", unattended)\n'
                                               '        self.assertRegex(unattended, r"REVIEW_ROUTING_TRANSPORT[\\s\\S]{0,1600}learning '
                                               'failure streak")\n'
                                               '\n'
                                               '    def test_chaos_manager_deferred_assertion_cannot_expand_to_backslash_false(self):\n'
                                               "        chaos = text('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')\n"
                                               '        block = re.search(r"Invoke-ChaosCase \'manager-routing-deferred-fail-safe\' '
                                               '\\{([\\s\\S]*?)\\n\\s*\\}", chaos)\n'
                                               '        self.assertIsNotNone(block)\n'
                                               '        body = block.group(1)\n'
                                               "        self.assertNotIn('\\\\$false', body)\n"
                                               '        self.assertIn("finalGate=\'UNKNOWN\';valid=", body)\n'
                                               "        self.assertTrue('.Contains(' in body or "
                                               '"\'finalGate=\'\'UNKNOWN\'\';valid=\\\\$false\'" in body)\n'
                                               '\n'
                                               '    def test_caine_static_contract_checks_behavior_not_obsolete_prompt_copy(self):\n'
                                               "        selftest = text('RUN-STREET-SELF-TEST.ps1')\n"
                                               '        self.assertNotIn("\'ROUTING-ONLY helper, not a new review\'", selftest)\n'
                                               '        self.assertNotIn("\'unresolved hard TRUTH failure\'", selftest)\n'
                                               "        self.assertIn('routing-transport-deferred', selftest)\n"
                                               '        self.assertRegex(selftest, r"HARD_TRUTH_FAILURE|hard[- ]truth failure")\n'
                                               '\n'
                                               '    def test_quick_caine_slot_release_covers_post_acquisition_topology_check(self):\n'
                                               "        selftest = text('RUN-STREET-SELF-TEST.ps1')\n"
                                               '        anchor = selftest.index("Enter-StreetInferenceSlot -AgentId \'caine\' '
                                               '-SessionLabel \'self-test-quick-caine\'")\n'
                                               '        chunk = selftest[anchor:anchor + 5000]\n'
                                               "        acquired = chunk.index('if(-not $quickSlot.Acquired)')\n"
                                               "        outer_try = chunk.index('try{', acquired)\n"
                                               "        topology = chunk.index('Get-StreetOllamaTopologySnapshot', acquired)\n"
                                               "        quick_chat = chunk.index('Invoke-StreetDirectOllamaQuickChat', acquired)\n"
                                               "        release = chunk.index('Exit-StreetInferenceSlot -Slot $quickSlot', acquired)\n"
                                               '        self.assertLess(outer_try, topology)\n'
                                               '        self.assertLess(topology, quick_chat)\n'
                                               '        self.assertLess(quick_chat, release)\n'
                                               '        between = chunk[outer_try:release]\n'
                                               "        self.assertEqual(between.count('Exit-StreetInferenceSlot -Slot $quickSlot'), 0)\n"
                                               '\n'
                                               '    def '
                                               'test_runtime_snapshot_can_use_native_parent_fallback_without_granting_cleanup(self):\n'
                                               "        runtime = text('lib/RuntimeTelemetry.ps1')\n"
                                               "        check = text('CHECK-STREET-RUNTIME.ps1')\n"
                                               '        self.assertRegex(runtime, r"function '
                                               'Get-StreetOllamaProcessTopology[\\s\\S]{0,500}\\[switch\\]\\$AllowNativeParentFallback")\n'
                                               "        self.assertIn('$allowNativeParentFallback=($null -eq $ProcessTable -or "
                                               "$AllowNativeParentFallback)', runtime)\n"
                                               '        self.assertRegex(runtime, r"function '
                                               'Get-StreetOllamaTopologySnapshot[\\s\\S]{0,700}AllowNativeParentFallback")\n'
                                               "        self.assertIn('-AllowNativeParentFallback', check)\n"
                                               '        # This repair is classification-only; cleanup must remain separately explicit.\n'
                                               "        self.assertIn('[switch]$CleanupDefiniteOrphans', runtime)\n"
                                               '\n'
                                               '    def '
                                               'test_live_cert_scores_safely_caught_quality_misses_as_warn_but_unsafe_acceptance_as_fail(self):\n'
                                               "        selftest = text('RUN-STREET-SELF-TEST.ps1')\n"
                                               "        for cert in ('CERT Street web analyst job', 'CERT Street PDF-study job', 'CERT "
                                               "Louis independent judgment job'):\n"
                                               '            idx = selftest.index("$certName=\'" + cert + "\'")\n'
                                               '            chunk = selftest[idx:idx + 15000]\n'
                                               '            self.assertIn("Add-Test \'WARN\' $certName", chunk, cert)\n'
                                               '        caine_idx = selftest.index("$certName=\'CERT Caine catches bad Louis review\'")\n'
                                               '        caine_chunk = selftest[caine_idx:caine_idx + 10000]\n'
                                               '        self.assertIn("Add-Test \'FAIL\' $certName", caine_chunk)\n'
                                               '        self.assertRegex(caine_chunk, r"unsafe|bad chain|hard truth|known-bad|must '
                                               'fail|FAIL")\n'
                                               '\n'
                                               '    def test_evidence_guard_blocks_unsupported_scope_or_staffing_causality(self):\n'
                                               "        evidence = text('lib/EvidenceLedger.ps1')\n"
                                               "        self.assertIn('UNSUPPORTED_SCOPE_CAUSALITY', evidence)\n"
                                               "        self.assertIn('UNSUPPORTED_STAFFING_CAUSALITY', evidence)\n"
                                               '        self.assertRegex(evidence, r"investigat|unknown|not establish|no '
                                               'evidence|may|might|could")\n'
                                               '\n'
                                               '    def '
                                               'test_live_chat_uses_semantic_personality_checks_and_rich_zero_output_diagnostics(self):\n'
                                               "        chat = text('RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1')\n"
                                               '        self.assertNotIn("Cue=\'top-cat\'", chat)\n'
                                               '        self.assertNotIn("Cue=\'digital-circus\'", chat)\n'
                                               "        self.assertIn('Get-ChatTurnDiagnostic', chat)\n"
                                               '        self.assertRegex(chat, '
                                               'r"ExitCode|status|TransportFailure|watchdog|diagnostic|Parsed")\n'
                                               '        self.assertIn("CHAT MODE ONLY", chat)\n'
                                               '\n'
                                               '    def '
                                               'test_managed_web_writes_structured_result_even_when_post_controller_analysis_throws(self):\n'
                                               "        managed = text('tools/TEST-STREET-MANAGED-WEB.ps1')\n"
                                               "        self.assertIn('function Write-ManagedWebStructuredResult', managed)\n"
                                               '        self.assertRegex(managed, '
                                               'r"try\\s*\\{[\\s\\S]*finally\\s*\\{[\\s\\S]{0,2500}Write-ManagedWebStructuredResult")\n'
                                               "        self.assertIn('Managed Web certification harness', managed)\n"
                                               '\n'
                                               '    def test_overnight_runner_has_live_stage_isolation_gate(self):\n'
                                               "        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                               "        self.assertIn('Test-OvernightInferenceQuiescence', overnight)\n"
                                               "        self.assertIn('Post-stage inference isolation', overnight)\n"
                                               '        self.assertRegex(overnight, '
                                               'r"if\\(\\$liveRequested\\)[\\s\\S]{0,9000}Test-OvernightInferenceQuiescence")\n'
                                               '\n'
                                               '\n'
                                               "if __name__ == '__main__':\n"
                                               '    unittest.main()\n',
 'test_v25_1_r2_memory_continuity.py': 'from pathlib import Path\n'
                                       'import json\n'
                                       'import re\n'
                                       'import unittest\n'
                                       '\n'
                                       'ROOT = Path(__file__).resolve().parents[1]\n'
                                       '\n'
                                       '\n'
                                       'def text(rel):\n'
                                       "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                       '\n'
                                       '\n'
                                       'class V251R2MemoryContinuityTests(unittest.TestCase):\n'
                                       '    def test_package_identity_preserves_v251_r2_or_newer_lineage(self):\n'
                                       "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                       "        self.assertEqual(manifest['version'], '25.9')\n"
                                       "        revision = manifest['certificationPackageRevision']\n"
                                       "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                       '        final_match = '
                                       "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                       'revision)\n'
                                       '        self.assertTrue(match is not None or final_match is not None)\n'
                                       '        if match is not None:\n'
                                       '            self.assertGreaterEqual(int(match.group(1)), 2)\n'
                                       '        else:\n'
                                       '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                       '\n'
                                       '    def test_low_memory_is_warning_only_for_model_admission(self):\n'
                                       "        guard = text('lib/ReliabilityGuard.ps1')\n"
                                       "        block = guard[guard.index('function "
                                       "Wait-StreetModelResourceAdmission'):guard.index('function Get-StreetMonotonicSeconds')]\n"
                                       '        self.assertIn("MEMORY_LOW_WARNING", block)\n'
                                       "        self.assertIn('Admitted=$true', block)\n"
                                       '        self.assertNotRegex(block, '
                                       'r"memoryClass\\s*-eq\\s*\'LOW\'\\s*-or\\s*\\$diskClass\\s*-eq\\s*\'LOW\'")\n'
                                       "        self.assertNotIn('RESOURCE_PRESSURE_MEMORY_DEFERRED', block)\n"
                                       '        self.assertIn("$diskClass -eq \'LOW\'", block)\n'
                                       '\n'
                                       '    def test_only_extreme_memory_is_critical(self):\n'
                                       "        profile = text('lib/ReleaseProfile.ps1')\n"
                                       "        guard = text('lib/ReliabilityGuard.ps1')\n"
                                       "        self.assertIn('ReliabilityMemoryCriticalBytes = 268435456', profile)\n"
                                       "        self.assertIn('ReliabilityMemoryCriticalPercent = 2', profile)\n"
                                       "        self.assertIn('$criticalCap=[long](256MB)', guard)\n"
                                       '\n'
                                       '    def test_role_runner_downshifts_50k_to_standard_context_on_low_memory(self):\n'
                                       "        role = text('lib/RoleRunner.ps1')\n"
                                       "        self.assertIn('MEMORY_LOW_CONTEXT_DOWNSHIFT', role)\n"
                                       '        self.assertRegex(role, '
                                       'r"memory.*Classification.*LOW[\\s\\S]{0,1600}AdaptiveStandardContextTokens")\n'
                                       '        fallback = re.search(r"elseif\\(Get-Command '
                                       'Get-StreetMemoryHealth[\\s\\S]{0,1400}?\\n\\s*\\}", role)\n'
                                       '        self.assertIsNotNone(fallback)\n'
                                       "        self.assertNotIn('RESOURCE_PRESSURE_MEMORY_DEFERRED', fallback.group(0))\n"
                                       '\n'
                                       '    def test_solo_web_and_pdf_resource_pressure_never_increment_failure_streak(self):\n'
                                       "        solo = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                       "        self.assertIn('Test-StreetTransientResourcePressureMessage', solo)\n"
                                       '        branches = [m.start() for m in '
                                       're.finditer(r"if\\(Test-StreetTransientResourcePressureMessage", solo)]\n'
                                       '        self.assertGreaterEqual(len(branches), 2)\n'
                                       "        failure_increments = [m.start() for m in re.finditer(r'\\$failures\\+\\+', solo)]\n"
                                       '        self.assertGreaterEqual(len(failure_increments), 2)\n'
                                       '        for start in branches[:2]:\n'
                                       '            next_failure = next(pos for pos in failure_increments if pos > start)\n'
                                       '            branch = solo[start:next_failure]\n'
                                       "            self.assertIn('without incrementing consecutiveFailures', branch)\n"
                                       "            self.assertIn('continue', branch)\n"
                                       '            # The resource-pressure branch must leave the iteration before the next failure '
                                       'increment.\n'
                                       "            self.assertLess(branch.index('continue'), len(branch))\n"
                                       '\n'
                                       '    def test_transient_resource_pressure_classifier_covers_memory_and_disk(self):\n'
                                       "        guard = text('lib/ReliabilityGuard.ps1')\n"
                                       "        self.assertIn('function Test-StreetTransientResourcePressureMessage', guard)\n"
                                       "        helper = guard[guard.index('function "
                                       "Test-StreetTransientResourcePressureMessage'):guard.index('function Get-StreetMonotonicSeconds')]\n"
                                       "        for token in ('RESOURCE_PRESSURE_MEMORY_CRITICAL', 'RESOURCE_PRESSURE_DISK_CRITICAL', "
                                       "'RESOURCE_PRESSURE_DISK_DEFERRED'):\n"
                                       '            self.assertIn(token, helper)\n'
                                       '\n'
                                       '    def test_web_preflight_does_not_refuse_warning_level_memory(self):\n'
                                       "        web = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                       '        self.assertIn("if([string]$memoryHealth.Classification -eq \'LOW\'){Add-ResultRow", web)\n'
                                       "        self.assertNotIn('optional extended-context work should be avoided.', web)\n"
                                       "        self.assertIn('model work will continue; extended turns may downshift to standard "
                                       "context.', web)\n"
                                       '\n'
                                       '    def test_v251_hardening_tests_memory_continuity_policy(self):\n'
                                       "        hardening = text('tools/TEST-STREET-V25.1-HARDENING.ps1')\n"
                                       '        for case in (\n'
                                       "            'resource-admission-low-memory-continues',\n"
                                       "            'resource-admission-extreme-memory-pauses',\n"
                                       "            'solo-resource-pressure-does-not-poison-failure-streak',\n"
                                       "            'low-memory-context-downshift-contract',\n"
                                       '        ):\n'
                                       '            self.assertIn(case, hardening)\n'
                                       '\n'
                                       '    def test_focused_gate_runs_r2_memory_regression(self):\n'
                                       "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                       "        bat = text('TEST-STREET-FOCUSED.bat')\n"
                                       "        self.assertIn('test_v25_1_r2_memory_continuity.py', focused)\n"
                                       "        self.assertIn('-Stage FinalCandidateFast', bat)\n"
                                       '        fast=focused[focused.index("\'FinalCandidateFast\' '
                                       '{"):focused.index("\'V251OvernightRepair\' {")]\n'
                                       "        self.assertIn('test_v25_1_r2_memory_continuity.py', fast)\n"
                                       '\n'
                                       '\n'
                                       "if __name__ == '__main__':\n"
                                       '    unittest.main()\n',
 'test_v25_1_r3_openclaw_cleanup_recovery.py': 'from pathlib import Path\n'
                                               'import json\n'
                                               'import re\n'
                                               'import unittest\n'
                                               '\n'
                                               'ROOT = Path(__file__).resolve().parents[1]\n'
                                               '\n'
                                               '\n'
                                               'def text(rel):\n'
                                               "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                               '\n'
                                               '\n'
                                               'def function_block(src, name):\n'
                                               '    m = '
                                               "re.search(rf'(?ims)^function\\s+{re.escape(name)}\\b[^{{]*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                               'src)\n'
                                               "    return None if not m else m.group('body')\n"
                                               '\n'
                                               '\n'
                                               'class V251R3OpenClawCleanupRecoveryTests(unittest.TestCase):\n'
                                               '    def test_package_identity_preserves_v251_r3_or_newer_lineage(self):\n'
                                               "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                               "        self.assertEqual(manifest['version'], '25.9')\n"
                                               "        revision = manifest['certificationPackageRevision']\n"
                                               "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                               '        final_match = '
                                               "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                               'revision)\n'
                                               '        self.assertTrue(match is not None or final_match is not None)\n'
                                               '        if match is not None:\n'
                                               '            self.assertGreaterEqual(int(match.group(1)), 3)\n'
                                               '        else:\n'
                                               '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                               '\n'
                                               '    def test_windows_tree_cleanup_has_identity_checked_cim_terminate_fallback(self):\n'
                                               "        src = text('lib/HostAdapter.ps1')\n"
                                               "        body = function_block(src, 'Stop-StreetOwnedProcessTree')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        self.assertIn('Invoke-StreetIdentityCheckedCimTerminate', body)\n"
                                               "        helper = function_block(src, 'Invoke-StreetIdentityCheckedCimTerminate')\n"
                                               '        self.assertIsNotNone(helper)\n'
                                               "        self.assertIn('Win32_Process', helper)\n"
                                               "        self.assertIn('Invoke-CimMethod', helper)\n"
                                               "        self.assertIn('Terminate', helper)\n"
                                               "        self.assertIn('MatchesExpected', helper)\n"
                                               "        self.assertIn('PROCESS_IDENTITY_MISMATCH', helper)\n"
                                               '\n'
                                               '    def test_quarantine_record_contains_process_identity_and_cleanup_diagnostics(self):\n'
                                               "        src = text('lib/RuntimeTelemetry.ps1')\n"
                                               "        body = function_block(src, 'Set-StreetUtilityCleanupQuarantine')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        for token in ('ProcessName', 'ParentProcessId', 'ExecutablePath', "
                                               "'cleanupAttemptCount', 'lastCleanupAttemptUtc'):\n"
                                               '            self.assertIn(token, body)\n'
                                               "        self.assertIn('cleanupFailure', body)\n"
                                               '\n'
                                               '    def test_cleanup_pending_is_retried_and_stale_quarantine_is_removed(self):\n'
                                               "        src = text('lib/RuntimeTelemetry.ps1')\n"
                                               "        body = function_block(src, 'Clear-StreetOrphanedOpenClawUtilities')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        self.assertIn('cleanupPending', body)\n"
                                               "        self.assertIn('Stop-StreetOwnedProcessTree', body)\n"
                                               "        self.assertRegex(body, r'(?s)stillPending\\.Count\\s*-eq\\s*0.*?Remove-Item')\n"
                                               "        self.assertIn('lastCleanupAttemptUtc', body)\n"
                                               '\n'
                                               '    def test_transient_host_runtime_classifier_covers_dll_init_and_cleanup_pending(self):\n'
                                               "        src = text('lib/ReliabilityGuard.ps1')\n"
                                               "        body = function_block(src, 'Test-StreetTransientHostRuntimeMessage')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        for token in ('OPENCLAW_UTILITY_CLEANUP_PENDING', '-1073741502', 'C0000142', "
                                               "'STATUS_DLL_INIT_FAILED'):\n"
                                               '            self.assertIn(token, body)\n'
                                               '\n'
                                               '    def test_solo_pdf_and_web_do_not_count_transient_host_runtime_failures(self):\n'
                                               "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                               '        branches = [m.start() for m in '
                                               "re.finditer(r'Test-StreetTransientHostRuntimeMessage', src)]\n"
                                               '        self.assertGreaterEqual(len(branches), 3)  # startup sync plus PDF and Web loops\n'
                                               '        for start in branches[-2:]:\n'
                                               '            chunk = src[start:start + 1700]\n'
                                               "            self.assertIn('without incrementing consecutiveFailures', chunk)\n"
                                               "            self.assertLess(chunk.index('continue'), chunk.index('$failures++'))\n"
                                               '\n'
                                               '    def test_solo_startup_context_sync_retries_cleanup_pending_instead_of_exiting(self):\n'
                                               "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                               "        self.assertIn('Sync-StreetSoloContextWithRecovery', src)\n"
                                               "        body = function_block(src, 'Sync-StreetSoloContextWithRecovery')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        self.assertIn('Sync-StreetAdvisoryAgentContextProfile', body)\n"
                                               "        self.assertIn('Test-StreetTransientHostRuntimeMessage', body)\n"
                                               "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                               "        self.assertIn('Get-StreetOpenClawCleanupRecoveryPolicy', body)\n"
                                               "        self.assertIn('Start-Sleep', body)\n"
                                               '\n'
                                               '    def test_unattended_startup_context_sync_retries_transient_host_runtime(self):\n'
                                               "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                               "        body = function_block(src, 'Sync-StreetUnattendedContextWithRecovery')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        self.assertIn('Sync-StreetAdvisoryAgentContextProfile', body)\n"
                                               "        self.assertIn('Test-StreetTransientHostRuntimeMessage', body)\n"
                                               "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                               "        self.assertIn('Get-StreetOpenClawCleanupRecoveryPolicy', body)\n"
                                               "        self.assertIn('did not increment the learning failure streak', body)\n"
                                               "        self.assertIn('$sync=Sync-StreetUnattendedContextWithRecovery', src)\n"
                                               '\n'
                                               '    def '
                                               'test_unattended_controller_classifies_host_runtime_transients_without_failure_streak(self):\n'
                                               "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                               "        classifier = function_block(src, 'Get-StreetLearningFailureClassification')\n"
                                               '        self.assertIsNotNone(classifier)\n'
                                               "        self.assertIn('Test-StreetTransientHostRuntimeMessage', classifier)\n"
                                               "        self.assertIn('TRANSIENT_HOST_RUNTIME', classifier)\n"
                                               '        self.assertRegex(src, '
                                               'r"(?s)if\\(\\$failureClass\\s*-eq\\s*\'TRANSIENT_HOST_RUNTIME\'\\).*?did not increment the '
                                               'learning failure streak.*?continue")\n'
                                               '\n'
                                               '    def '
                                               'test_dashboard_deferred_context_sync_retries_transient_cleanup_without_returning_failure(self):\n'
                                               "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                               "        body = function_block(src, 'Ensure-StreetDashboardContextSynchronized')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               "        self.assertIn('Test-StreetTransientHostRuntimeMessage', body)\n"
                                               "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                               "        self.assertIn('Get-StreetOpenClawCleanupRecoveryPolicy', body)\n"
                                               "        self.assertIn('Start-Sleep', body)\n"
                                               "        self.assertIn('OpenClaw cleanup/runtime recovery', body)\n"
                                               '\n'
                                               '    def test_dashboard_retries_transient_exceptions_during_agent_discovery(self):\n'
                                               "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                               "        body = function_block(src, 'Ensure-StreetDashboardContextSynchronized')\n"
                                               '        self.assertIsNotNone(body)\n'
                                               '        self.assertRegex(body, '
                                               "r'(?s)catch\\s*\\{.*?Exception\\.Message.*?Test-StreetTransientHostRuntimeMessage.*?transientReason')\n"
                                               '\n'
                                               '    def test_v251_hardening_has_r3_cleanup_recovery_cases(self):\n'
                                               "        src = text('tools/TEST-STREET-V25.1-HARDENING.ps1')\n"
                                               '        for case in (\n'
                                               "            'openclaw-utility-cim-fallback-contract',\n"
                                               "            'openclaw-utility-quarantine-self-clears',\n"
                                               "            'openclaw-dll-init-transient-classification',\n"
                                               "            'solo-openclaw-cleanup-pending-does-not-poison-failure-streak',\n"
                                               '        ):\n'
                                               '            self.assertIn(case, src)\n'
                                               '\n'
                                               '    def test_default_focused_gate_runs_r3_regression(self):\n'
                                               "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                               "        bat = text('TEST-STREET-FOCUSED.bat')\n"
                                               "        self.assertIn('test_v25_1_r3_openclaw_cleanup_recovery.py', focused)\n"
                                               "        self.assertIn('-Stage FinalCandidateFast', bat)\n"
                                               '        fast=focused[focused.index("\'FinalCandidateFast\' '
                                               '{"):focused.index("\'V251OvernightRepair\' {")]\n'
                                               "        self.assertIn('test_v25_1_r3_openclaw_cleanup_recovery.py', fast)\n"
                                               '\n'
                                               '\n'
                                               "if __name__ == '__main__':\n"
                                               '    unittest.main()\n',
 'test_v25_1_r4_cleanup_escape.py': 'from pathlib import Path\n'
                                    'import json\n'
                                    'import re\n'
                                    'import unittest\n'
                                    '\n'
                                    'ROOT = Path(__file__).resolve().parents[1]\n'
                                    '\n'
                                    '\n'
                                    'def text(rel):\n'
                                    "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                    '\n'
                                    '\n'
                                    'def function_block(src, name):\n'
                                    '    m = '
                                    "re.search(rf'(?ims)^function\\s+{re.escape(name)}\\b[^{{]*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                    'src)\n'
                                    "    return None if not m else m.group('body')\n"
                                    '\n'
                                    '\n'
                                    'class V251R4CleanupEscapeTests(unittest.TestCase):\n'
                                    '    def test_package_identity_preserves_v251_r4_or_newer_lineage(self):\n'
                                    "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                    "        self.assertEqual(manifest['version'], '25.9')\n"
                                    "        revision = manifest['certificationPackageRevision']\n"
                                    "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                    '        final_match = '
                                    "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                    'revision)\n'
                                    '        self.assertTrue(match is not None or final_match is not None)\n'
                                    '        if match is not None:\n'
                                    '            self.assertGreaterEqual(int(match.group(1)), 4)\n'
                                    '        else:\n'
                                    '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                    '\n'
                                    '    def test_openclaw_utility_runner_is_contained_in_kill_on_close_job(self):\n'
                                    "        host = text('lib/HostAdapter.ps1')\n"
                                    "        helper = function_block(host, 'Start-StreetPowerShellFile')\n"
                                    '        self.assertIsNotNone(helper)\n'
                                    "        self.assertIn('Start-StreetHostProcess', helper)\n"
                                    "        self.assertIn('-ContainToParent', helper)\n"
                                    "        runtime = text('lib/RuntimeTelemetry.ps1')\n"
                                    '        for line in runtime.splitlines():\n'
                                    "            if 'Start-StreetPowerShellFile' in line:\n"
                                    "                self.assertNotIn('-ContainToParent', line)\n"
                                    '\n'
                                    '    def test_windows_cleanup_has_identity_checked_native_terminate_fallback(self):\n'
                                    "        src = text('lib/HostAdapter.ps1')\n"
                                    "        native = function_block(src, 'Invoke-StreetIdentityCheckedNativeTerminate')\n"
                                    '        self.assertIsNotNone(native)\n'
                                    "        for token in ('TerminateProcessById', 'MatchesExpected', 'PROCESS_IDENTITY_MISMATCH'):\n"
                                    '            self.assertIn(token, native)\n'
                                    "        tree = function_block(src, 'Stop-StreetOwnedProcessTree')\n"
                                    '        self.assertIsNotNone(tree)\n'
                                    "        self.assertIn('Invoke-StreetIdentityCheckedNativeTerminate', tree)\n"
                                    "        self.assertIn('TerminateProcess', src)\n"
                                    "        self.assertIn('OpenProcess', src)\n"
                                    "        self.assertIn('CloseHandle', src)\n"
                                    '\n'
                                    '    def test_job_object_can_be_recycled_in_process(self):\n'
                                    "        src = text('lib/HostAdapter.ps1')\n"
                                    "        body = function_block(src, 'Reset-StreetOwnedChildJobObject')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        self.assertIn('CloseKillOnCloseJob', body)\n"
                                    "        self.assertIn('StreetOwnedChildJobHandle', body)\n"
                                    "        self.assertIn('Initialize-StreetOwnedChildJobObject', body)\n"
                                    '\n'
                                    '    def test_job_recycle_safety_refuses_active_model_or_nonquarantined_utility(self):\n'
                                    "        src = text('lib/RuntimeTelemetry.ps1')\n"
                                    "        body = function_block(src, 'Test-StreetOpenClawJobRecycleSafe')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        self.assertIn('Get-StreetInferenceSlotOwner', body)\n"
                                    "        self.assertIn('Test-StreetInferenceSlotOwnerAlive', body)\n"
                                    "        self.assertIn('Get-StreetRuntimeActiveOperations', body)\n"
                                    "        self.assertIn('cleanupPending', body)\n"
                                    "        self.assertIn('active non-quarantined OpenClaw utility', body)\n"
                                    '\n'
                                    '    def test_cleanup_recovery_policy_is_bounded_then_degraded(self):\n'
                                    "        src = text('lib/ReliabilityGuard.ps1')\n"
                                    "        body = function_block(src, 'Get-StreetOpenClawCleanupRecoveryPolicy')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        for token in ('FAST', 'JOB_RECYCLE', 'DEGRADED', 'NextRetrySeconds', 'ShouldLog'):\n"
                                    '            self.assertIn(token, body)\n'
                                    "        profile = text('lib/ReleaseProfile.ps1')\n"
                                    "        for token in ('OpenClawUtilityRecoveryFastAttempts', 'OpenClawUtilityJobRecycleAttempt', "
                                    "'OpenClawUtilityRecoveryDegradedRetrySeconds'):\n"
                                    '            self.assertIn(token, profile)\n'
                                    '\n'
                                    '    def test_runtime_cleanup_recovery_escalates_and_reports_state(self):\n'
                                    "        src = text('lib/RuntimeTelemetry.ps1')\n"
                                    "        body = function_block(src, 'Invoke-StreetOpenClawCleanupRecovery')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        for token in ('Get-StreetOpenClawCleanupRecoveryPolicy', "
                                    "'Clear-StreetOrphanedOpenClawUtilities', 'Test-StreetOpenClawJobRecycleSafe', "
                                    "'Reset-StreetOwnedChildJobObject'):\n"
                                    '            self.assertIn(token, body)\n'
                                    "        for state in ('RECOVERED', 'RETRY', 'DEGRADED'):\n"
                                    '            self.assertIn(state, body)\n'
                                    '\n'
                                    '    def test_dashboard_cleanup_loop_uses_policy_and_accepts_z_q(self):\n'
                                    "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                    "        body = function_block(src, 'Ensure-StreetDashboardContextSynchronized')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                    "        self.assertIn('Read-StreetConsoleControlHotkey', body)\n"
                                    '        self.assertIn("@(\'DASHBOARD\',\'QUIT\',\'PAUSE\')", body)\n'
                                    "        self.assertIn('NextRetrySeconds', body)\n"
                                    "        self.assertNotIn('Retrying identity-safe cleanup in 10 seconds', body)\n"
                                    '\n'
                                    '    def test_solo_cleanup_loop_uses_policy_and_accepts_z_q(self):\n'
                                    "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                    "        body = function_block(src, 'Sync-StreetSoloContextWithRecovery')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                    "        self.assertIn('Read-StreetConsoleControlHotkey', body)\n"
                                    '        self.assertIn("@(\'DASHBOARD\',\'QUIT\',\'PAUSE\')", body)\n'
                                    "        self.assertIn('NextRetrySeconds', body)\n"
                                    '\n'
                                    '    def test_unattended_startup_cleanup_uses_recovery_policy(self):\n'
                                    "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                    "        body = function_block(src, 'Sync-StreetUnattendedContextWithRecovery')\n"
                                    '        self.assertIsNotNone(body)\n'
                                    "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                    "        self.assertIn('NextRetrySeconds', body)\n"
                                    "        self.assertIn('DEGRADED', body)\n"
                                    "        self.assertIn('Read-StreetConsoleControlHotkey', body)\n"
                                    '        self.assertIn("@(\'DASHBOARD\',\'QUIT\',\'PAUSE\')", body)\n'
                                    '\n'
                                    '\n'
                                    '    def test_solo_runtime_transient_branches_use_cleanup_recovery_policy(self):\n'
                                    "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                    '        chunks = [src[m.start():m.start()+1800] for m in '
                                    "re.finditer(r'Test-StreetTransientHostRuntimeMessage', src)]\n"
                                    "        runtime_chunks = [c for c in chunks if 'consecutiveFailures' in c and '$failures++' in c]\n"
                                    '        self.assertGreaterEqual(len(runtime_chunks), 2)\n'
                                    '        for chunk in runtime_chunks[:2]:\n'
                                    "            self.assertIn('Invoke-StreetOpenClawCleanupRecovery', chunk)\n"
                                    "            self.assertIn('NextRetrySeconds', chunk)\n"
                                    '\n'
                                    '    def test_unattended_runtime_transient_branch_uses_cleanup_recovery_policy(self):\n'
                                    "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                    '        m = '
                                    're.search(r"(?s)if\\(\\$failureClass\\s*-eq\\s*\'TRANSIENT_HOST_RUNTIME\'\\)\\{(?P<body>.*?)(?=\\n\\s*if\\(\\$failureClass)", '
                                    'src)\n'
                                    '        self.assertIsNotNone(m)\n'
                                    "        body = m.group('body')\n"
                                    "        self.assertIn('Invoke-StreetOpenClawCleanupRecovery', body)\n"
                                    "        self.assertIn('NextRetrySeconds', body)\n"
                                    "        self.assertIn('ShouldLog', body)\n"
                                    '\n'
                                    '    def test_hardening_simulates_100_cleanup_pending_checks(self):\n'
                                    "        src = text('tools/TEST-STREET-V25.1-HARDENING.ps1')\n"
                                    "        self.assertIn('openclaw-cleanup-100-pending-checks-bounded', src)\n"
                                    "        self.assertRegex(src, r'(?s)1\\.\\.100.*?Get-StreetOpenClawCleanupRecoveryPolicy')\n"
                                    '        self.assertIn("\'DEGRADED\'", src)\n'
                                    '\n'
                                    '    def test_default_focused_gate_runs_r4_regression(self):\n'
                                    "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                    "        self.assertIn('test_v25_1_r4_cleanup_escape.py', focused)\n"
                                    "        self.assertIn('test_v25_1_r3_openclaw_cleanup_recovery.py', focused)\n"
                                    '\n'
                                    '    def test_r4_does_not_relax_learning_evidence_or_review_semantics(self):\n'
                                    "        unattended = text('RUN-STREET-UNATTENDED.ps1')\n"
                                    "        web = text('RUN-STREET-WEB-RESEARCH.ps1')\n"
                                    '        self.assertIn(\'Test-StreetWebRetirementIndexed\', web)\n        self.assertIn(\'SOURCE_POOL_EXHAUSTED\', web)\n        self.assertIn("Outcome \'report-completed\'", web)\n'
                                    "        self.assertIn('TERMINAL_SEMANTIC', unattended)\n"
                                    "        self.assertIn('Judge', unattended)\n"
                                    "        self.assertIn('Manager', unattended)\n"
                                    '\n'
                                    '\n'
                                    "if __name__ == '__main__':\n"
                                    '    unittest.main()\n',
 'test_v25_1_r5_startup_parameter_binding.py': 'from pathlib import Path\n'
                                               'import json\n'
                                               'import re\n'
                                               'import unittest\n'
                                               '\n'
                                               'ROOT = Path(__file__).resolve().parents[1]\n'
                                               '\n'
                                               '\n'
                                               'def text(rel):\n'
                                               "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                               '\n'
                                               '\n'
                                               'def function_block(src, name):\n'
                                               '    m = '
                                               "re.search(rf'(?ims)^function\\s+{re.escape(name)}\\b[^{{]*\\{{(?P<body>.*?)(?=^function\\s+|\\Z)', "
                                               'src)\n'
                                               "    return None if not m else m.group('body')\n"
                                               '\n'
                                               '\n'
                                               'class V251R5StartupParameterBindingTests(unittest.TestCase):\n'
                                               '    def test_package_identity_preserves_v251_r5_or_newer_lineage(self):\n'
                                               "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                               "        self.assertEqual(manifest['version'], '25.9')\n"
                                               "        revision = manifest['certificationPackageRevision']\n"
                                               "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                               '        final_match = '
                                               "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                               'revision)\n'
                                               '        self.assertTrue(match is not None or final_match is not None)\n'
                                               '        if match is not None:\n'
                                               '            self.assertGreaterEqual(int(match.group(1)), 5)\n'
                                               '        else:\n'
                                               '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                               '\n'
                                               '    def test_runtime_does_not_pass_undeclared_contain_to_parent_parameter(self):\n'
                                               "        host = text('lib/HostAdapter.ps1')\n"
                                               "        helper = function_block(host, 'Start-StreetPowerShellFile')\n"
                                               '        self.assertIsNotNone(helper)\n'
                                               "        self.assertNotRegex(helper.split(')', 1)[0], r'\\$ContainToParent\\b')\n"
                                               '\n'
                                               "        runtime = text('lib/RuntimeTelemetry.ps1')\n"
                                               '        for line in runtime.splitlines():\n'
                                               "            if 'Start-StreetPowerShellFile' in line:\n"
                                               "                self.assertNotIn('-ContainToParent', line)\n"
                                               '\n'
                                               '    def test_powershell_file_helper_still_contains_children_in_job_object(self):\n'
                                               "        host = text('lib/HostAdapter.ps1')\n"
                                               "        helper = function_block(host, 'Start-StreetPowerShellFile')\n"
                                               '        self.assertIsNotNone(helper)\n'
                                               "        self.assertIn('Start-StreetHostProcess', helper)\n"
                                               "        self.assertIn('-ContainToParent', helper)\n"
                                               '\n'
                                               '    def test_source_gate_keeps_internal_named_parameter_validation(self):\n'
                                               "        source = text('lib/SourceValidation.ps1')\n"
                                               "        self.assertIn('Get-StreetInvalidInternalNamedParameterHazards', source)\n"
                                               "        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', source)\n"
                                               "        self.assertIn('Get-StreetFunctionParameterContracts', source)\n"
                                               '\n'
                                               '    def '
                                               'test_windows_hardening_checks_helper_containment_not_invalid_call_parameter(self):\n'
                                               "        hardening = text('tools/TEST-STREET-V25.1-HARDENING.ps1')\n"
                                               "        self.assertIn('Start-StreetPowerShellFile', hardening)\n"
                                               "        self.assertIn('Start-StreetHostProcess', hardening)\n"
                                               "        self.assertIn('-ContainToParent', hardening)\n"
                                               '        self.assertNotRegex(hardening, '
                                               'r"\\$runtime\\s*-match\\s*\'Start-StreetPowerShellFile\\[\\^\\\\r\\\\n\\]\\*-ContainToParent\'")\n'
                                               '\n'
                                               '    def test_default_focused_gate_runs_r5_regression(self):\n'
                                               "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                               "        self.assertIn('test_v25_1_r5_startup_parameter_binding.py', focused)\n"
                                               "        self.assertIn('test_v25_1_r4_cleanup_escape.py', focused)\n"
                                               '\n'
                                               '    def test_readme_describes_r5_as_startup_parameter_binding_hotfix(self):\n'
                                               "        readme = text('README.md')\n"
                                               "        self.assertIn('v25.1 R5', readme)\n"
                                               "        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', readme)\n"
                                               "        self.assertIn('Start-StreetPowerShellFile', readme)\n"
                                               '\n'
                                               '\n'
                                               "if __name__ == '__main__':\n"
                                               '    unittest.main()\n',
 'test_v25_1_r6_semantic_rejection_continuity.py': 'from pathlib import Path\n'
                                                   'import json\n'
                                                   'import re\n'
                                                   'import unittest\n'
                                                   '\n'
                                                   'ROOT = Path(__file__).resolve().parents[1]\n'
                                                   '\n'
                                                   '\n'
                                                   'def text(rel):\n'
                                                   "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                                   '\n'
                                                   '\n'
                                                   'class V251R6SemanticRejectionContinuityTests(unittest.TestCase):\n'
                                                   '    def test_package_identity_preserves_v251_r6_or_newer_lineage(self):\n'
                                                   "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                                   "        self.assertEqual(manifest['version'], '25.9')\n"
                                                   "        revision = manifest['certificationPackageRevision']\n"
                                                   "        match = re.fullmatch(r'OVERNIGHT-READY-R(\\d+)', revision)\n"
                                                   '        final_match = '
                                                   "re.fullmatch(r'(?:FINAL-CANDIDATE-F|RC[12]-F|FINAL-F|PRETEST-HARDENED-F|AUTO-REMEDIATED-F)(\\d+)(?:-[A-Z0-9-]+)?', "
                                                   'revision)\n'
                                                   '        self.assertTrue(match is not None or final_match is not None)\n'
                                                   '        if match is not None:\n'
                                                   '            self.assertGreaterEqual(int(match.group(1)), 6)\n'
                                                   '        else:\n'
                                                   '            self.assertGreaterEqual(int(final_match.group(1)), 1)\n'
                                                   '\n'
                                                   '    def test_solo_web_classifies_semantic_rejection_before_generic_throw(self):\n'
                                                   "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                                   '        start = src.index("if($ec -ne 0){")\n'
                                                   '        end = src.index("$pointer=Read-StreetWebResultPointer", start)\n'
                                                   '        block = src[start:end]\n'
                                                   '        self.assertRegex(block, r"SEMANTIC_REJECTED")\n'
                                                   '        self.assertRegex(block, r"outcomeClass")\n'
                                                   '        self.assertRegex(block, r"Advance-SoloQuestion")\n'
                                                   '        self.assertRegex(block, r"Save-State")\n'
                                                   '        self.assertRegex(block, r"\\$failures\\s*=\\s*0")\n'
                                                   '        self.assertRegex(block, r"continue")\n'
                                                   '        self.assertLess(block.index(\'SEMANTIC_REJECTED\'), block.index("throw '
                                                   '(\'Street web report failed"))\n'
                                                   '\n'
                                                   '    def test_semantic_rejection_branch_does_not_increment_failure_budget(self):\n'
                                                   "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                                   '        start = src.index("if($outcomeClass -eq \'SEMANTIC_REJECTED\'")\n'
                                                   '        end = src.index("if($detail -match \'SOURCE_POOL_EXHAUSTED:\'", start)\n'
                                                   '        body = src[start:end]\n'
                                                   "        self.assertNotIn('$failures++', body)\n"
                                                   "        self.assertIn('$failures=0', body)\n"
                                                   "        self.assertIn('Advance-SoloQuestion', body)\n"
                                                   "        self.assertIn('Save-State', body)\n"
                                                   '\n'
                                                   '    def '
                                                   'test_semantic_rejection_rotates_topic_instead_of_retrying_same_question(self):\n'
                                                   "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                                   '        start = src.index("if($outcomeClass -eq \'SEMANTIC_REJECTED\'")\n'
                                                   '        end = src.index("if($detail -match \'SOURCE_POOL_EXHAUSTED:\'", start)\n'
                                                   '        body = src[start:end]\n'
                                                   "        self.assertIn('-SkipCuriosity', body)\n"
                                                   '        self.assertRegex(body, r"next=.*question|rotat", re.I)\n'
                                                   '\n'
                                                   '    def test_unknown_web_failures_still_use_three_strike_budget(self):\n'
                                                   "        src = text('RUN-STREET-SOLO-LOOP.ps1')\n"
                                                   "        self.assertIn('$failures++', src)\n"
                                                   "        self.assertIn('$failures -ge $MaxConsecutiveFailures', src)\n"
                                                   '        self.assertIn("throw (\'Street web report failed with exit code '
                                                   '\'+[string]$ec+\'. \'+$detail)", src)\n'
                                                   '\n'
                                                   '    def test_option2_existing_semantic_rejection_policy_remains_nonfatal(self):\n'
                                                   "        src = text('RUN-STREET-UNATTENDED.ps1')\n"
                                                   "        self.assertIn('semantic-rejected-no-acceptance', src)\n"
                                                   "        self.assertIn('Report preserved but rejected after one bounded substantive "
                                                   "repair', src)\n"
                                                   '\n'
                                                   '    def test_focused_gate_runs_r6_regression(self):\n'
                                                   "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                                   "        self.assertIn('test_v25_1_r6_semantic_rejection_continuity.py', focused)\n"
                                                   "        self.assertIn('test_v25_1_r5_startup_parameter_binding.py', focused)\n"
                                                   '\n'
                                                   '    def test_readme_describes_semantic_rejection_continuity_repair(self):\n'
                                                   "        readme = text('README.md')\n"
                                                   "        self.assertIn('v25.1 R6', readme)\n"
                                                   "        self.assertIn('semantic rejection', readme.lower())\n"
                                                   "        self.assertIn('failure budget', readme.lower())\n"
                                                   '\n'
                                                   '\n'
                                                   "if __name__ == '__main__':\n"
                                                   '    unittest.main()\n',
 'test_v25_1_r7_dashboard_report_counts.py': 'from pathlib import Path\n'
                                             'import json\n'
                                             'import re\n'
                                             'import unittest\n'
                                             '\n'
                                             'ROOT = Path(__file__).resolve().parents[1]\n'
                                             '\n'
                                             '\n'
                                             'def text(rel):\n'
                                             "    return (ROOT / rel).read_text(encoding='utf-8-sig')\n"
                                             '\n'
                                             '\n'
                                             'class V251R7DashboardReportCountsTests(unittest.TestCase):\n'
                                             '    def test_package_identity_is_v251_r7(self):\n'
                                             "        manifest = json.loads(text('PACKAGE-MANIFEST.json'))\n"
                                             "        self.assertEqual(manifest['version'], '25.9')\n"
                                             "        self.assertTrue(manifest['packageName'].startswith('Street-Advisory-Windows-v25.9'))\n"
                                             "        self.assertIn('AUTO-REMEDIATED-F83-PORTABLE', "
                                             "manifest['certificationPackageRevision'])\n"
                                             '\n'
                                             '    def test_operator_workload_accepts_street_workspace_for_solo_backlog_accounting(self):\n'
                                             "        src = text('lib/OperatorWorkload.ps1')\n"
                                             '        self.assertIn("[AllowEmptyString()][string]$StreetWorkspace=\'\'", src)\n'
                                             "        self.assertIn('Get-StreetLegacyReviewPaths', src)\n"
                                             "        self.assertIn('Read-StreetLegacyReviewState', src)\n"
                                             '\n'
                                             '    def test_solo_reports_are_identified_by_durable_source_run_identity(self):\n'
                                             "        src = text('lib/OperatorWorkload.ps1')\n"
                                             "        self.assertIn('sourceRunId', src)\n"
                                             "        self.assertIn('SoloWebProduced', src)\n"
                                             '        self.assertRegex(src, '
                                             'r"sourceRunId[^\\r\\n]*IsNullOrWhiteSpace|IsNullOrWhiteSpace[^\\r\\n]*sourceRunId")\n'
                                             '\n'
                                             '    def test_total_web_reports_add_managed_and_solo_reports(self):\n'
                                             "        src = text('lib/OperatorWorkload.ps1')\n"
                                             "        self.assertIn('TotalWebProduced', src)\n"
                                             '        self.assertRegex(src, r"TotalWebProduced\\s*=\\s*\\$totalWebProduced")\n'
                                             '        self.assertRegex(src, '
                                             'r"\\$totalWebProduced\\s*=\\s*\\[int\\]\\$State\\.webCycleCount\\s*\\+\\s*\\$soloWebProduced")\n'
                                             '\n'
                                             '    def test_learner_produced_is_true_total_not_managed_duplicate(self):\n'
                                             "        src = text('lib/OperatorWorkload.ps1')\n"
                                             '        self.assertRegex(src, '
                                             'r"\\$learnerProduced\\s*=\\s*\\[int\\]\\$State\\.documentSectionCount\\s*\\+\\s*\\$totalWebProduced")\n'
                                             '\n'
                                             '    def test_dashboard_passes_workspace_to_workload_counter(self):\n'
                                             "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                             "        self.assertIn('Get-StreetOperatorWorkloadStatus -Paths $Paths -State $state "
                                             "-StreetWorkspace $StreetWorkspace', src)\n"
                                             '\n'
                                             '    def test_dashboard_keeps_managed_counter_and_adds_total_report_row(self):\n'
                                             "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                             '        self.assertIn("-Label \'MANAGED\'", src)\n'
                                             '        self.assertIn("-Label \'REPORTS\'", src)\n'
                                             "        self.assertIn('$workload.TotalWebProduced', src)\n"
                                             "        self.assertIn('$workload.SoloWebProduced', src)\n"
                                             '\n'
                                             '    def test_learning_status_labels_managed_and_total_web_separately(self):\n'
                                             "        src = text('Street-Advisory-Dashboard.ps1')\n"
                                             "        self.assertIn('Managed web cycles', src)\n"
                                             "        self.assertIn('Street-only web reports', src)\n"
                                             "        self.assertIn('Total web reports', src)\n"
                                             '\n'
                                             '    def test_focused_gate_runs_r7_regression(self):\n'
                                             "        focused = text('tools/TEST-STREET-FOCUSED.ps1')\n"
                                             "        self.assertIn('test_v25_1_r7_dashboard_report_counts.py', focused)\n"
                                             "        self.assertIn('test_v25_1_r6_semantic_rejection_continuity.py', focused)\n"
                                             '\n'
                                             '    def test_readme_describes_dashboard_total_report_fix(self):\n'
                                             "        readme = text('README.md')\n"
                                             "        self.assertIn('v25.1 R7', readme)\n"
                                             "        self.assertIn('dashboard', readme.lower())\n"
                                             "        self.assertIn('solo', readme.lower())\n"
                                             "        self.assertIn('total', readme.lower())\n"
                                             '\n'
                                             '\n'
                                             "if __name__ == '__main__':\n"
                                             '    unittest.main()\n'}
SUPERSEDED_TESTS = {
    'test_v25_1_f47_stage2_release_seal.py::test_stage2_operator_surface_is_shipped',
    # The portable build does not ship the sealed-release docs folder or its generated VERIFICATION json; replaced by
    # test_portable_build_metadata.py, which checks what the portable build does ship.
    'test_v25_1_f47_stage2_release_seal.py::test_f47_focused_audit_and_plain_text_source_are_shipped',
    'test_v25_0_release_promotion.py::V250ReleasePromotionTests::test_current_docs_are_v25_0',
    'test_v25_0_focused_static_repair.py::V250FocusedStaticRepairTests::test_current_verification_metadata_matches_corrected_package',
}

expose_regression_sources(globals(), SOURCES, superseded_tests=SUPERSEDED_TESTS)
