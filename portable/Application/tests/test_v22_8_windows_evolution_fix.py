"""Regression guards for Windows governed-learning transport and neutral role display."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
def read(rel): return (ROOT / rel).read_text(encoding='utf-8-sig')
def func(rel, name):
    text = read(rel)
    start = text.index('function ' + name + ' {')
    end = text.find('\nfunction ', start + 1)
    return text[start:] if end < 0 else text[start:end]

class V228WindowsEvolutionFix(unittest.TestCase):
    def test_python_launcher_resolution_is_runtime_proven(self):
        body = func('lib/HostAdapter.ps1','Get-StreetPythonCommand')
        self.assertIn('Invoke-StreetPythonCandidateProbe', body)
        self.assertNotIn('GetFileNameWithoutExtension', body)
        self.assertNotIn("if($name -eq 'py'){$prefix=@('-3')}", body)

    def test_bare_price_is_a_valid_law_firm_pricing_lever(self):
        body = func('lib/NativeStreetResearch.ps1','Test-StreetDirectPricingEconomicsText')
        self.assertRegex(body, r"pric\(\?:e\|ed\|ing\)")

    def test_pending_review_normalizes_minimum_state_shape(self):
        body = func('lib/PendingWeb.ps1','Complete-StreetPendingWebReview')
        for prop in ('nextWebQuestion','webReports','webCycleCount','recentWebQuestions'):
            self.assertIn(prop, body)
        self.assertIn('Add-Member', body)

    def test_operator_runtime_uses_neutral_display_names(self):
        dash = read('Street-Advisory-Dashboard.ps1')
        self.assertNotIn("idle - no monitored learner/Louis/Caine model turn is active", dash)
        history = re.search(r"\$avgText=.*?\n\s*Write-Host \('History : '", dash, re.S)
        self.assertIsNotNone(history)
        self.assertIn('Get-StreetAdvisoryAgentDisplayName', history.group(0))

if __name__ == '__main__': unittest.main(verbosity=2)
