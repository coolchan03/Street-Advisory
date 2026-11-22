"""F149: accept clear small-model grade formats, never infer contradictory grading."""
import pathlib
import sys
import unittest

TOOLS = pathlib.Path(__file__).resolve().parents[1] / "tools"
sys.path.insert(0, str(TOOLS))
from street_learning_assessment import AssessmentError, parse_grade

FEEDBACK = "The case calculation is supported by the provided study rubric, and the answer considers the evidence limitations."


class F149AssessmentGradeTests(unittest.TestCase):
    def test_case_insensitive_explicit_pass(self):
        passed, score, feedback, _ = parse_grade(
            "Verdict: Pass\nScore: 85 /100\nFeedback: " + FEEDBACK)
        self.assertTrue(passed)
        self.assertEqual(score, 85)
        self.assertEqual(feedback, FEEDBACK)

    def test_case_insensitive_explicit_fail(self):
        passed, score, _, _ = parse_grade(
            "Verdict: fail\nScore: 59\nFeedback: " + FEEDBACK)
        self.assertFalse(passed)
        self.assertEqual(score, 59)

    def test_clear_inline_labels(self):
        passed, score, feedback, _ = parse_grade(
            "VERDICT: PASS | SCORE: 91/100 | EXPLANATION: " + FEEDBACK)
        self.assertTrue(passed)
        self.assertEqual(score, 91)
        self.assertEqual(feedback, FEEDBACK)

    def test_inconsistent_score_is_still_rejected(self):
        with self.assertRaises(AssessmentError):
            parse_grade("Verdict: FAIL\nScore: 91\nFeedback: " + FEEDBACK)

    def test_duplicate_verdicts_are_still_rejected(self):
        with self.assertRaises(AssessmentError):
            parse_grade("Verdict: PASS\nVerdict: FAIL\nScore: 75\nFeedback: " + FEEDBACK)

    def test_unlabeled_guess_is_never_accepted(self):
        with self.assertRaises(AssessmentError):
            parse_grade("The answer is excellent; I would give it 90 points. " + FEEDBACK)

    def test_short_feedback_is_rejected(self):
        with self.assertRaises(AssessmentError):
            parse_grade("VERDICT: PASS\nSCORE: 85\nFEEDBACK: good.")


if __name__ == "__main__":
    unittest.main()
