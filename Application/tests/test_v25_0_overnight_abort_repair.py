from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class OvernightAbortRepairTests(unittest.TestCase):
    def test_self_test_result_logging_is_console_failure_tolerant(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('function Write-SelfTestConsoleLine', src)
        add = re.search(r'function Add-Test\s*\{(.*?)\n\}', src, re.S)
        self.assertIsNotNone(add)
        self.assertIn('Write-SelfTestConsoleLine', add.group(1))
        self.assertNotIn('Write-Host', add.group(1))

    def test_overnight_logging_writes_durable_log_before_best_effort_console(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        fn = re.search(r'function Write-OvernightLine\s*\{(.*?)\n\}', src, re.S)
        self.assertIsNotNone(fn)
        body = fn.group(1)
        self.assertIn('Add-StreetUtf8NoBomLine', body)
        self.assertIn('try{Write-Host', body.replace(' ', ''))
        self.assertLess(body.find('Add-StreetUtf8NoBomLine'), body.find('Write-Host'))

    def test_controller_stage_persistence_is_not_conflated_with_console_logging(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        fn = re.search(r'function Invoke-OvernightChildStage\s*\{(.*?)\n\}', src, re.S)
        self.assertIsNotNone(fn)
        body = fn.group(1)
        self.assertIn('CERTIFICATION_STATE_UNWRITABLE', body)
        self.assertIn('controller-side exception was contained as stage evidence', body)
        persist_catch = re.search(r'try\s*\{\s*Save-StageResult.*?\}\s*catch\s*\{(.*?)\}', body, re.S)
        self.assertIsNotNone(persist_catch)
        self.assertNotIn('Write-OvernightLine', persist_catch.group(1))

    def test_static_prefight_does_not_execute_runtime_command_when_live_checks_skipped(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertRegex(src, r"if\(\$SkipLiveChecks\)\{Add-Test 'INFO' 'Runtime/model command execution'")
        self.assertRegex(src, r"elseif\(\$ollamaCatalogReady\)\{")

    def test_evolution_transport_stub_marks_transport_failure_explicitly(self):
        src = read('tools/TEST-STREET-EVOLUTION.ps1')
        stub = re.search(r'if\(\$script:EvolutionRoutingStubFailure\)\{return \[pscustomobject\]@\{(.*?)\}\}', src, re.S)
        self.assertIsNotNone(stub)
        self.assertIn('TransportFailure=$true', stub.group(1))

    def test_current_package_preserves_post_r8_v251_lineage(self):
        import json
        doc = json.loads(read('PACKAGE-MANIFEST.json'))
        self.assertEqual(doc['version'], '25.1')
        revision = doc['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 2)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_overnight_abort_repair_remains_available_after_later_focused_repair(self):
        bat = read('TEST-STREET-FOCUSED.bat')
        live_bat = read('TEST-STREET-LIVE-FOCUSED.bat')
        ps = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('-Stage FinalCandidateFast', bat)
        self.assertIn('-Stage V251OvernightRepair', live_bat)
        self.assertIn("'OvernightAbortRepair'", ps)
        self.assertIn('test_v25_0_overnight_abort_repair.py', ps)

if __name__ == '__main__':
    unittest.main()
