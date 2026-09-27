import pathlib,re,unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
class RoutingVisibilityRepairTests(unittest.TestCase):
    def test_production_routing_helpers_get_1024_token_budget(self):
        text=(ROOT/'lib'/'RoleRunner.ps1').read_text(encoding='utf-8')
        self.assertRegex(text, r"if\(\$label -match '\(\?:decision-only\|gate-only\|missing-only\|routing\)\$'\)\{return \[Math\]::Min\(\$maxTokens,1024\)\}")
    def test_routing_visibility_retry_uses_1024_for_louis_too(self):
        text=(ROOT/'lib'/'RoleRunner.ps1').read_text(encoding='utf-8')
        self.assertIn("$emptyRoutingRetryOutputTokens=1024", text)
        self.assertRegex(text, r"else\{\s*\$activeMaxOutputTokens=\$emptyRoutingRetryOutputTokens")
    def test_louis_fail_closed_completion_classifies_truncation(self):
        text=(ROOT/'lib'/'LearningLoop.ps1').read_text(encoding='utf-8')
        self.assertIn("fail-closed-completion-truncated", text)
        self.assertIn("fail-closed-completion-empty", text)
    def test_pending_web_logs_specific_routing_failure_class(self):
        text=(ROOT/'lib'/'PendingWeb.ps1').read_text(encoding='utf-8')
        self.assertIn("decision-only completion was truncated", text)
        self.assertIn("decision-only completion returned no visible answer", text)
    def test_terminal_caine_log_includes_bounded_review_excerpt(self):
        text=(ROOT/'lib'/'LearningLoop.ps1').read_text(encoding='utf-8')
        self.assertIn("reviewExcerpt=", text)
        self.assertRegex(text, r"Limit-StreetLearningText -Text \$managerText -MaximumCharacters (?:4|5|6)00")
    def test_certification_contract_no_longer_requires_128_token_first_attempt(self):
        selftest=(ROOT/'RUN-STREET-SELF-TEST.ps1').read_text(encoding='utf-8')
        rehearsal=(ROOT/'tools'/'RUN-STREET-UPGRADE-REHEARSAL.ps1').read_text(encoding='utf-8')
        self.assertNotIn(r'Min\(\$maxTokens,128\)', selftest)
        self.assertNotIn('128-token routing', rehearsal)
        self.assertIn('1024-token routing visibility', rehearsal)
    def test_routing_repair_remains_available_after_later_focused_repair(self):
        ps=(ROOT/'tools'/'TEST-STREET-FOCUSED.ps1').read_text(encoding='utf-8')
        self.assertIn("'RoutingRepair'", ps)
        self.assertIn('test_v25_0_routing_visibility_repair.py', ps)
    def test_current_package_preserves_post_r8_v251_lineage(self):
        import json
        doc=json.loads((ROOT/'PACKAGE-MANIFEST.json').read_text(encoding='utf-8'))
        self.assertEqual(doc['version'],'25.1')
        revision = doc['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 2)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)
if __name__=='__main__': unittest.main()
