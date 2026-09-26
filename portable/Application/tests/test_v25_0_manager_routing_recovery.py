from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class ManagerRoutingRecoveryTests(unittest.TestCase):
    def test_routing_helpers_have_1024_visible_token_budget(self):
        src = read('lib/RoleRunner.ps1')
        self.assertRegex(src, r"if\(\$label -match '\(\?:decision-only\|gate-only\|missing-only\|routing\)\$'\)\{return \[Math\]::Min\(\$maxTokens,1024\)\}")
        self.assertIn('$emptyRoutingRetryOutputTokens=1024', src)
        self.assertRegex(src, r"self-test-\(\?:caine\|louis\)-routing-extractor\$'\)\{return \[Math\]::Min\(\$maxTokens,1024\)\}")

    def test_caine_routing_layers_deterministic_self_then_louis_extractor(self):
        src = read('lib/LearningLoop.ps1')
        fn = re.search(r'function\s+Complete-StreetCaineGateFromReview\s*\{(?P<body>.*?)(?=\nfunction\s+Write-StreetNormalizedAgentArtifact)', src, re.S|re.I)
        self.assertIsNotNone(fn)
        body = fn.group('body')
        self.assertIn('Get-StreetCaineFinalGateDeterministic', body)
        self.assertIn('Complete-StreetCaineGateSelfNormalization', body)
        self.assertIn('Complete-StreetCaineGateWithLouisExtractor', body)
        self.assertIn("RoutingSource='louis-extractor'", body)
        self.assertIn('You are Judge acting ONLY as a routing-text extractor', src)
        self.assertIn('You are NOT reviewing Street', src)
        self.assertIn('ROUTING UNCLEAR', src)
        self.assertNotIn('say FAIL rather than inventing a new approval', src)
        self.assertNotIn('say FAIL rather than inventing an approval', src)

    def test_ambiguous_manager_route_never_becomes_a_synthetic_substantive_fail(self):
        src = read('lib/LearningLoop.ps1')
        fn = re.search(r'function\s+Complete-StreetCaineGateFromReview\s*\{(?P<body>.*?)(?=\nfunction\s+Write-StreetNormalizedAgentArtifact)', src, re.S|re.I)
        self.assertIsNotNone(fn)
        body = fn.group('body')
        self.assertIn("finalGate='UNKNOWN';valid=$false", body)
        self.assertIn("'routing-ambiguous-deferred'", body)
        self.assertIn("'routing-transport-deferred'", body)
        self.assertNotIn("Manager routing remained ambiguous after the bounded completion turn; fail-closed to FAIL", body)

    def test_pending_manager_route_is_preserved_for_routing_only_retry(self):
        src = read('lib/LearningLoop.ps1')
        self.assertIn('pendingManagerRoutingReviewPath', src)
        self.assertIn('pendingManagerRoutingTaskId', src)
        fn = re.search(r'function\s+Invoke-StreetPeriodicCaineReview\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetActiveSourceLimitedQuestions)', src, re.S|re.I)
        self.assertIsNotNone(fn)
        body = fn.group('body')
        self.assertIn('Reusing preserved Caine manager review for routing-only recovery', body)
        self.assertIn('PERIODIC_CAINE_ROUTING_DEFERRED', body)
        self.assertIn('$State.pendingManagerRoutingReviewPath=$rawPath', body)
        self.assertIn("$State.pendingManagerRoutingReviewPath=''", body)

    def test_routing_ambiguity_is_nonterminal_and_does_not_consume_failure_streak(self):
        src = read('RUN-STREET-UNATTENDED.ps1')
        classifier = re.search(r'function\s+Get-StreetLearningFailureClassification\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetUnattendedRuntimeFingerprint)', src, re.S|re.I)
        self.assertIsNotNone(classifier)
        cbody = classifier.group('body')
        self.assertIn('ROUTING_DEFERRED', cbody)
        self.assertIn('PERIODIC_CAINE_ROUTING_TRANSPORT', cbody)
        self.assertIn("return 'REVIEW_ROUTING'", cbody)
        self.assertIn("return 'REVIEW_ROUTING_TRANSPORT'", cbody)
        self.assertIn("Periodic Caine coaching gate identified a systemic problem\\.'){return 'TERMINAL_SEMANTIC'}", cbody)
        self.assertIn("if($failureClass -in @('REVIEW_ROUTING','REVIEW_ROUTING_TRANSPORT'))", src)
        review_block = re.search(r"if\(\$failureClass -in @\('REVIEW_ROUTING','REVIEW_ROUTING_TRANSPORT'\)\)\{(?P<body>.*?)\n\s*\}", src, re.S)
        self.assertIsNotNone(review_block)
        block = review_block.group('body')
        self.assertIn('did not increment the learning failure streak', block)
        self.assertIn('continue', block)

    def test_genuine_caine_systemic_fail_remains_terminal(self):
        src = read('RUN-STREET-UNATTENDED.ps1')
        self.assertRegex(src, r"Periodic Caine coaching gate identified a systemic problem\\?\.?.*TERMINAL_SEMANTIC|Periodic Caine coaching gate identified a systemic problem")
        self.assertIn("if($failureClass -eq 'TERMINAL_SEMANTIC')", src)

    def test_manager_routing_repair_remains_available_after_sl_repair(self):
        bat = read('TEST-STREET-FOCUSED.bat')
        live_bat = read('TEST-STREET-LIVE-FOCUSED.bat')
        ps = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('-Stage FinalCandidateFast', bat)
        self.assertIn('-Stage V251OvernightRepair', live_bat)
        self.assertIn("'ManagerRoutingRepair'", ps)
        self.assertIn('test_v25_0_manager_routing_recovery.py', ps)

if __name__ == '__main__':
    unittest.main()
