import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V244WebLoopRepairTests(unittest.TestCase):
    def test_judge_completion_transport_failure_fails_closed_to_revise(self):
        src = text('lib/LearningLoop.ps1')
        block = re.search(r'function\s+Complete-StreetLouisDecisionFromReview\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertRegex(body, r'if\s*\(\s*-not\s+\$turn\.Success\s*\)[\s\S]*?\$FailClosed', 'Judge transport failure must branch on FailClosed')
        self.assertRegex(body, r"decision='REVISE'", 'Judge fail-closed transport path must route REVISE')
        self.assertIn('fail-closed-completion-transport', body)

    def test_manager_completion_failure_fails_closed_to_promotion_without_fabricating_fail(self):
        src = text('lib/LearningLoop.ps1')
        block = re.search(r'function\s+Complete-StreetCaineGateFromReview\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn("finalGate='UNKNOWN';valid=$false", body)
        self.assertIn("'routing-ambiguous-deferred'", body)
        self.assertIn("'routing-transport-deferred'", body)
        self.assertIn('No approval and no substantive FAIL were inferred', body)
        self.assertRegex(body, r"controller-hard-truth-failure[\s\S]*?finalGate='FAIL'|finalGate='FAIL'[\s\S]*?controller-hard-truth-failure")

    def test_web_pointer_exports_structured_outcome_class(self):
        src = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertRegex(src, r'outcomeClass\s*=')
        self.assertIn('TRANSIENT_INFRASTRUCTURE', src)
        self.assertIn('SEMANTIC_REJECTED', src)
        self.assertIn('SOURCE_LIMITED', src)

    def test_semantic_rejection_is_explicit_after_one_bounded_repair(self):
        src = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertRegex(src, r"SEMANTIC_REJECTED:.*one bounded repair", 'Post-repair validator failure must be explicitly classified')

    def test_parent_handles_semantic_rejection_without_throwing_outer_failure(self):
        src = text('lib/LearningLoop.ps1')
        block = re.search(r'function\s+Invoke-StreetWebLearningCycle\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('SEMANTIC_REJECTED', body)
        self.assertRegex(body, r"Status\s+'rejected'|Status\s+rejected")
        self.assertRegex(body, r"Reason='SEMANTIC_REJECTED'")
        self.assertIn('Advance-StreetLearningWebQuestion', body)

    def test_transient_infrastructure_is_bounded_per_question_without_failure_streak(self):
        src = text('lib/LearningLoop.ps1')
        block = re.search(r'function\s+Invoke-StreetWebLearningCycle\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('TRANSIENT_INFRASTRUCTURE', body)
        self.assertRegex(body, r'webInfrastructureRetryCount')
        self.assertRegex(body, r"Reason='TRANSIENT_INFRASTRUCTURE_RETRY'")
        self.assertRegex(body, r"Reason='TRANSIENT_INFRASTRUCTURE_ROTATED'")

    def test_transient_retry_fields_are_initialized_in_persistent_state(self):
        src = text('lib/LearningLoop.ps1')
        state_block = re.search(r'function\s+Read-StreetLearningState\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(state_block)
        body = state_block.group('body')
        self.assertIn('webInfrastructureRetryQuestion', body)
        self.assertIn('webInfrastructureRetryCount', body)

    def test_managed_web_certifier_treats_safe_noncommit_outcomes_as_inconclusive_warn(self):
        src = text('tools/TEST-STREET-MANAGED-WEB.ps1')
        self.assertIn('semanticRejected', src)
        self.assertIn('transientInfrastructure', src)
        self.assertRegex(src, r"\$sourceLimited\s*-or\s*\$semanticRejected\s*-or\s*\$transientInfrastructure")
        self.assertIn('inconclusive certification evidence', src)

    def test_unattended_cycle_treats_new_web_outcomes_as_non_failure_results(self):
        src = text('lib/LearningLoop.ps1')
        self.assertIn("semantic-rejected-no-acceptance", src)
        self.assertIn("transient-infrastructure-retry", src)
        self.assertIn("transient-infrastructure-rotated", src)
        controller = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('semantic-rejected-no-acceptance', controller)
        self.assertIn('transient-infrastructure-retry', controller)
        self.assertIn('transient-infrastructure-rotated', controller)

if __name__ == '__main__':
    unittest.main()
