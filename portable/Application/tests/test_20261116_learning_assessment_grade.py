"""Regression for closed-book assessment grading format tolerance."""
import importlib.util
from pathlib import Path
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "tools" / "street_learning_assessment.py"
spec = importlib.util.spec_from_file_location("street_learning_assessment", SCRIPT)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class GradeRoutingRegression(unittest.TestCase):
    def test_plain_pass(self):
        raw = "VERDICT: PASS\nSCORE: 85\nFEEDBACK: Correct applied reasoning and limits are explicit.\nMISCONCEPTION: none"
        self.assertEqual(mod.parse_grade(raw)[:2], (True, 85))

    def test_markdown_pass(self):
        raw = "- **VERDICT:** PASS\n- **SCORE:** 85/100\n- **FEEDBACK:** Accurate reasoning; exceptions and uncertainty were both addressed.\n- **MISCONCEPTION:** none"
        self.assertEqual(mod.parse_grade(raw)[:2], (True, 85))

    def test_real_fail(self):
        raw = "VERDICT: FAIL\nSCORE: 40/100\nFEEDBACK: Omits a necessary exception and invents supporting evidence.\nMISCONCEPTION: unsupported certainty"
        self.assertEqual(mod.parse_grade(raw)[:2], (False, 40))

    def test_inconsistent_and_missing_not_passed(self):
        for raw in ("VERDICT: PASS\nSCORE: 40\nFEEDBACK: Material facts and scope were not established.\nMISCONCEPTION: none", "SCORE: 90\nFEEDBACK: No verdict is provided and this must not be accepted."):
            with self.subTest(raw=raw):
                with self.assertRaises(mod.AssessmentError):
                    mod.parse_grade(raw)

    def test_duplicate_verdict_not_accepted(self):
        raw = "VERDICT: PASS\nVERDICT: FAIL\nSCORE: 85\nFEEDBACK: Contradictory routing means the grade must be deferred.\nMISCONCEPTION: none"
        with self.assertRaises(mod.AssessmentError):
            mod.parse_grade(raw)

if __name__ == "__main__":
    unittest.main()
