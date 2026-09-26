"""v24.2 release-blocking guards for fail-closed reviewer routing."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

def func(rel, name):
    text = read(rel)
    start = text.index('function ' + name + ' {')
    end = text.find('\nfunction ', start + 1)
    return text[start:] if end < 0 else text[start:end]

class V240ReviewRouting(unittest.TestCase):
    def test_louis_bounded_completion_can_fail_closed_only_to_revise(self):
        body = func('lib/LearningLoop.ps1', 'Complete-StreetLouisDecisionFromReview')
        self.assertIn('[switch]$FailClosed', body)
        self.assertIn("decision='REVISE'", body)
        self.assertIn('AMBIGUOUS_ROUTING', body)
        self.assertIn('fail-closed', body.lower())
        self.assertNotIn("decision='ACCEPT'", body)
        self.assertNotIn("decision='ACCEPT_WITH_CAUTION'", body)

    def test_manager_bounded_completion_blocks_promotion_without_synthetic_fail(self):
        body = func('lib/LearningLoop.ps1', 'Complete-StreetCaineGateFromReview')
        self.assertIn('[switch]$FailClosed', body)
        self.assertIn("finalGate='UNKNOWN';valid=$false", body)
        self.assertIn('AMBIGUOUS_ROUTING', body)
        self.assertIn('Fail closed to promotion without fabricating a substantive Manager FAIL', body)
        self.assertIn("'routing-ambiguous-deferred'", body)
        self.assertIn("'routing-transport-deferred'", body)
        self.assertIn("RoutingSource='controller-hard-truth-failure'", body)

    def test_managed_web_opts_into_fail_closed_judge_and_manager_routing(self):
        body = func('lib/PendingWeb.ps1', 'Complete-StreetPendingWebReview')
        self.assertIn("-SessionLabel 'unattended-web-louis-decision-only' -FailClosed", body)
        self.assertIn("-SessionLabel 'peer-manager-gate-only' -EnforceHardTruthFailureConsistency -FailClosed", body)
        self.assertNotIn("throw 'Judge decision ambiguous; preserved learner remains awaiting Judge.'", body)
        self.assertIn('FailClosedDefaulted', body)
        self.assertIn('fail-closed to REVISE', body)
        self.assertNotIn('fail-closed to FAIL', body)
        self.assertIn('Peer Manager decision is ambiguous; no promotion.', body)

    def test_native_evolution_executes_fail_closed_routing_cases(self):
        native = read('tools/TEST-STREET-EVOLUTION.ps1')
        self.assertIn('Ambiguous Judge completion fails closed to REVISE', native)
        self.assertIn('Ambiguous Manager completion blocks promotion without synthetic FAIL', native)
        self.assertIn('Manager completion transport failure blocks promotion without synthetic FAIL', native)
        focused = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('[int]$result.passCount -ne 31', focused)

    def test_fail_closed_covers_ambiguous_and_failed_completion_transport_without_approval(self):
        louis = func('lib/LearningLoop.ps1', 'Complete-StreetLouisDecisionFromReview')
        self.assertIn('fail-closed-completion-transport', louis)
        self.assertIn('ROUTING_TRANSPORT_FAILURE', louis)
        self.assertIn("decision='REVISE'", louis)
        self.assertNotIn("decision='ACCEPT'", louis)
        manager = func('lib/LearningLoop.ps1', 'Complete-StreetCaineGateFromReview')
        self.assertIn("finalGate='UNKNOWN';valid=$false", manager)
        self.assertIn('AMBIGUOUS_ROUTING', manager)
        self.assertIn("'routing-ambiguous-deferred'", manager)
        self.assertIn("'routing-transport-deferred'", manager)
        self.assertIn('No approval and no substantive FAIL were inferred', manager)

    def test_all_production_managed_review_routes_fail_closed_after_bounded_completion(self):
        learning = read('lib/LearningLoop.ps1')
        for label in (
            "unattended-pdf-louis-decision-only",
            "unattended-pdf-louis-recheck-decision-only",
            "book-final-louis-decision-only",
            "book-final-louis-recheck-decision-only",
            "book-final-caine-gate-only",
            "periodic-caine-gate-only",
        ):
            line = next(x for x in learning.splitlines() if label in x and 'Complete-Street' in x)
            self.assertIn('-FailClosed', line, msg=label)
        regular = read('RUN-STREET-REGULAR-CYCLE.ps1')
        line = next(x for x in regular.splitlines() if "regular-caine-gate-only" in x)
        self.assertIn('-FailClosed', line)
        dashboard = read('Street-Advisory-Dashboard.ps1')
        for label in ('manual-louis-decision-only','manual-caine-gate-only'):
            line = next(x for x in dashboard.splitlines() if label in x and 'Complete-Street' in x)
            self.assertIn('-FailClosed', line, msg=label)

if __name__ == '__main__':
    unittest.main(verbosity=2)
