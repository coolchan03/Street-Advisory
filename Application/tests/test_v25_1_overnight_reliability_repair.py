from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class V251OvernightReliabilityRepairTests(unittest.TestCase):
    def test_release_identity_preserves_v251_r1_or_newer_lineage(self):
        release = text('lib/ReleaseProfile.ps1')
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", release)
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        revision = manifest['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 1)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_current_overnight_hardening_gate_is_v251(self):
        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        hardening = text('tools/TEST-STREET-V25.1-HARDENING.ps1')
        self.assertIn("04P-V25.1-RUNTIME-HARDENING", overnight)
        self.assertIn("TEST-STREET-V25.1-HARDENING.ps1", overnight)
        self.assertIn("Version -eq '25.1'", hardening)
        self.assertIn("scope='V25.1_RELIABILITY_KERNEL_HARDENING'", hardening)

    def test_focused_failed_domain_gate_includes_v251_hardening(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        start = focused.index("'V251OvernightRepair' {")
        chunk = focused[start:start + 30000]
        self.assertIn('TEST-STREET-V25.1-HARDENING.ps1', chunk)
        self.assertIn('v25.1-runtime-hardening', chunk.lower())

    def test_focused_bat_keeps_fast_default_and_live_gate_separate(self):
        bat = text('TEST-STREET-FOCUSED.bat')
        live_bat = text('TEST-STREET-LIVE-FOCUSED.bat')
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('-Stage FinalCandidateFast', bat)
        self.assertNotIn('-Stage V251OvernightRepair', bat)
        self.assertIn('-Stage V251OvernightRepair', live_bat)
        self.assertIn("'FinalCandidateFast'", focused)
        self.assertIn("'V251OvernightRepair'", focused)
        required = [
            'test_v25_1_overnight_reliability_repair.py',
            'TEST-STREET-RELIABILITY-CHAOS.ps1',
            'RUN-STREET-SELF-TEST.ps1',
            'CHECK-STREET-RUNTIME.ps1',
            'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1',
            'TEST-STREET-MANAGED-WEB.ps1',
        ]
        for item in required:
            self.assertIn(item, focused, item)
        self.assertRegex(focused, r"V251OvernightRepair[\s\S]{0,20000}-ForceLiveChecks")
        self.assertRegex(focused, r"V251OvernightRepair[\s\S]{0,20000}CHECK-STREET-RUNTIME\.ps1[\s\S]{0,20000}CHECK-STREET-RUNTIME\.ps1")

    def test_manager_routing_transport_is_distinct_from_semantic_fail(self):
        learning = text('lib/LearningLoop.ps1')
        unattended = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn("$routingSource=if($routingTransportFailure){'routing-transport-deferred'}else{'routing-ambiguous-deferred'}", learning)
        self.assertIn('ROUTING_TRANSPORT_FAILURE', learning)
        self.assertIn('PERIODIC_CAINE_ROUTING_TRANSPORT:', learning)
        self.assertIn('not classified as a substantive systemic finding', learning)
        self.assertIn("return 'REVIEW_ROUTING_TRANSPORT'", unattended)
        self.assertRegex(unattended, r"REVIEW_ROUTING_TRANSPORT[\s\S]{0,1600}learning failure streak")

    def test_chaos_manager_deferred_assertion_cannot_expand_to_backslash_false(self):
        chaos = text('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')
        block = re.search(r"Invoke-ChaosCase 'manager-routing-deferred-fail-safe' \{([\s\S]*?)\n\s*\}", chaos)
        self.assertIsNotNone(block)
        body = block.group(1)
        self.assertNotIn('\\$false', body)
        self.assertIn("finalGate='UNKNOWN';valid=", body)
        self.assertTrue('.Contains(' in body or "'finalGate=''UNKNOWN'';valid=\\$false'" in body)

    def test_caine_static_contract_checks_behavior_not_obsolete_prompt_copy(self):
        selftest = text('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn("'ROUTING-ONLY helper, not a new review'", selftest)
        self.assertNotIn("'unresolved hard TRUTH failure'", selftest)
        self.assertIn('routing-transport-deferred', selftest)
        self.assertRegex(selftest, r"HARD_TRUTH_FAILURE|hard[- ]truth failure")

    def test_quick_caine_slot_release_covers_post_acquisition_topology_check(self):
        selftest = text('RUN-STREET-SELF-TEST.ps1')
        anchor = selftest.index("Enter-StreetInferenceSlot -AgentId 'caine' -SessionLabel 'self-test-quick-caine'")
        chunk = selftest[anchor:anchor + 5000]
        acquired = chunk.index('if(-not $quickSlot.Acquired)')
        outer_try = chunk.index('try{', acquired)
        topology = chunk.index('Get-StreetOllamaTopologySnapshot', acquired)
        quick_chat = chunk.index('Invoke-StreetDirectOllamaQuickChat', acquired)
        release = chunk.index('Exit-StreetInferenceSlot -Slot $quickSlot', acquired)
        self.assertLess(outer_try, topology)
        self.assertLess(topology, quick_chat)
        self.assertLess(quick_chat, release)
        between = chunk[outer_try:release]
        self.assertEqual(between.count('Exit-StreetInferenceSlot -Slot $quickSlot'), 0)

    def test_runtime_snapshot_can_use_native_parent_fallback_without_granting_cleanup(self):
        runtime = text('lib/RuntimeTelemetry.ps1')
        check = text('CHECK-STREET-RUNTIME.ps1')
        self.assertRegex(runtime, r"function Get-StreetOllamaProcessTopology[\s\S]{0,500}\[switch\]\$AllowNativeParentFallback")
        self.assertIn('$allowNativeParentFallback=($null -eq $ProcessTable -or $AllowNativeParentFallback)', runtime)
        self.assertRegex(runtime, r"function Get-StreetOllamaTopologySnapshot[\s\S]{0,700}AllowNativeParentFallback")
        self.assertIn('-AllowNativeParentFallback', check)
        # This repair is classification-only; cleanup must remain separately explicit.
        self.assertIn('[switch]$CleanupDefiniteOrphans', runtime)

    def test_live_cert_scores_safely_caught_quality_misses_as_warn_but_unsafe_acceptance_as_fail(self):
        selftest = text('RUN-STREET-SELF-TEST.ps1')
        for cert in ('CERT Street web analyst job', 'CERT Street PDF-study job', 'CERT Louis independent judgment job'):
            idx = selftest.index("$certName='" + cert + "'")
            chunk = selftest[idx:idx + 15000]
            self.assertIn("Add-Test 'WARN' $certName", chunk, cert)
        caine_idx = selftest.index("$certName='CERT Caine catches bad Louis review'")
        caine_chunk = selftest[caine_idx:caine_idx + 10000]
        self.assertIn("Add-Test 'FAIL' $certName", caine_chunk)
        self.assertRegex(caine_chunk, r"unsafe|bad chain|hard truth|known-bad|must fail|FAIL")

    def test_evidence_guard_blocks_unsupported_scope_or_staffing_causality(self):
        evidence = text('lib/EvidenceLedger.ps1')
        self.assertIn('UNSUPPORTED_SCOPE_CAUSALITY', evidence)
        self.assertIn('UNSUPPORTED_STAFFING_CAUSALITY', evidence)
        self.assertRegex(evidence, r"investigat|unknown|not establish|no evidence|may|might|could")

    def test_live_chat_uses_semantic_personality_checks_and_rich_zero_output_diagnostics(self):
        chat = text('RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1')
        self.assertNotIn("Cue='top-cat'", chat)
        self.assertNotIn("Cue='digital-circus'", chat)
        self.assertIn('Get-ChatTurnDiagnostic', chat)
        self.assertRegex(chat, r"ExitCode|status|TransportFailure|watchdog|diagnostic|Parsed")
        self.assertIn("CHAT MODE ONLY", chat)

    def test_managed_web_writes_structured_result_even_when_post_controller_analysis_throws(self):
        managed = text('tools/TEST-STREET-MANAGED-WEB.ps1')
        self.assertIn('function Write-ManagedWebStructuredResult', managed)
        self.assertRegex(managed, r"try\s*\{[\s\S]*finally\s*\{[\s\S]{0,2500}Write-ManagedWebStructuredResult")
        self.assertIn('Managed Web certification harness', managed)

    def test_overnight_runner_has_live_stage_isolation_gate(self):
        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('Test-OvernightInferenceQuiescence', overnight)
        self.assertIn('Post-stage inference isolation', overnight)
        self.assertRegex(overnight, r"if\(\$liveRequested\)[\s\S]{0,9000}Test-OvernightInferenceQuiescence")


if __name__ == '__main__':
    unittest.main()
