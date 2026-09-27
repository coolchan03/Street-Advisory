from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class V250OvernightRepairTests(unittest.TestCase):
    def test_linux_meminfo_read_is_explicit_utf8(self):
        src = read('lib/ReliabilityGuard.ps1')
        self.assertNotRegex(src, r"Get-Content\s+-LiteralPath\s+'/proc/meminfo'(?![^\r\n]*-Encoding)")
        self.assertRegex(src, r"/proc/meminfo")

    def test_process_descendant_generic_list_is_not_array_subexpression(self):
        src = read('lib/HostAdapter.ps1')
        self.assertNotIn('@($children[[int]$current.Pid])', src)
        self.assertIn('$children[[int]$current.Pid].ToArray()', src)

    def test_endurance_uses_python_command_path_and_prefix(self):
        src = read('tools/TEST-STREET-ENDURANCE.ps1')
        self.assertNotIn('$python.Source', src)
        self.assertIn('$python.Path', src)
        self.assertIn('$python.Prefix', src)

    def test_chaos_retirement_marker_is_explicit_boolean(self):
        src = read('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')
        self.assertNotRegex(src, r"Assert-Chaos\s+\(Test-StreetWebRetirementIndexed")
        self.assertRegex(src, r"\$null\s+-ne\s+\$marker")

    def test_controller_lock_rejects_live_same_process_metadata(self):
        src = read('lib/ControllerLock.ps1')
        self.assertNotIn("[int]$existing.pid -ne $PID -and -not(Test-StreetControllerOwnerDefinitelyStale", src)
        self.assertRegex(src, r"\$null\s+-ne\s+\$existing\s+-and\s+-not\(Test-StreetControllerOwnerDefinitelyStale")

    def test_self_test_does_not_ban_safe_toarray(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn("if($sourceText -match '\\.ToArray\\(\\)')", src)
        self.assertIn('Get-StreetGenericListArraySubexpressionHazards', src)

    def test_search_portfolio_uses_current_two_layer_url_guards(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn("sourceHistoryMap\\.ContainsKey", src)
        self.assertIn('currentSourceBlockMap', src)
        self.assertIn('Test-StreetWebRetirementIndexed', src)

    def test_discovery_test_uses_current_url_guard(self):
        src = read('tools/TEST-STREET-DISCOVERY.ps1')
        self.assertNotIn('$sourceHistoryMap.ContainsKey($canonicalUrl)', src)
        self.assertIn('$currentSourceBlockMap.ContainsKey($canonicalUrl)', src)
        self.assertIn('Test-StreetWebRetirementIndexed', src)

    def test_url_once_self_test_accepts_retirement_index_message(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn("-match 'Strict URL-once policy'", src)
        self.assertRegex(src, r"-match '\^Strict URL-once'")

    def test_report_review_contract_accepts_role_generalized_judge(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertRegex(src, r"Judge.*independent")

    def test_readme_current_check_not_brittle_40k(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn('$readmeText.Length -lt 40000', src)

    def test_windows_tree_termination_contract_points_to_host_adapter(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertRegex(src, r"Name='windows-tree-termination';Text=\$hostAdapterText;Pattern='taskkill\\\.exe'")

    def test_periodic_caine_contract_accepts_deferred_routing(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('ROUTING_DEFERRED', src)
        self.assertIn('REVIEW_ROUTING', src)

    def test_v20_4_regression_uses_current_release(self):
        src = read('tests/v20_4_comprehensive_regressions.py')
        self.assertNotRegex(src, r"current cumulative release.*v24\\\.8")
        self.assertIn("lib/ReleaseProfile.ps1", src)

    def test_readme_operator_suite_count_matches_24(self):
        src = read('README.md')
        self.assertIn('35 Python regression suites', src)
        self.assertNotIn('23 Operator Python regression suites', src)

    def test_focused_operator_gate_includes_overnight_repair_suite(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn("test_v24_9_overnight_exam_repair.py", src)

    def test_native_hardening_covers_overnight_windows_failures(self):
        src = read('tools/TEST-STREET-V25.0-HARDENING.ps1')
        for case in ('source-contract-indexed-generic-list-fixture','process-descendant-indexed-list-enumeration','controller-lock-nonreentrant'):
            self.assertIn(case, src)
        self.assertIn("'ControllerLock'", src)

    def test_overnight_coverage_ledger_uses_v250_stage_names(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertNotRegex(src, r"(?:00|04N|04O|04P)-V24\\\.8")
        for stage in ('00-V25.1-SOURCE-GATE','04N-V25.1-RELIABILITY-CHAOS','04O-V25.1-ACCELERATED-ENDURANCE','04P-V25.1-RUNTIME-HARDENING'):
            self.assertIn(stage, src)

    def test_optional_schema_probe_has_shorter_bound(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertRegex(src, r"schemaTimeout\s*=\s*\[Math\]::Min\(45,\$timeout\)")
        self.assertRegex(src, r"Get-StreetOpenClawRuntimeCapabilities\s+-TimeoutSeconds\s+\$schemaTimeout")


if __name__ == '__main__':
    unittest.main()
