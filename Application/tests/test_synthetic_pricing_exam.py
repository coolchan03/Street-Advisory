import importlib.util
from pathlib import Path
import unittest
P=Path(__file__).resolve().parents[1]/'tools/synthetic_pricing_exam.py'
spec=importlib.util.spec_from_file_location('exam',P);exam=importlib.util.module_from_spec(spec);spec.loader.exec_module(exam)
class SyntheticExamTests(unittest.TestCase):
    def test_cases_explicitly_synthetic(self):self.assertTrue(all('SYNTHETIC' in c['prompt'] for c in exam.build(1)['cases']))
    def test_eight_case_domains(self):self.assertEqual(len(exam.build(1)['cases']),8)
    def test_different_seed_changes_numbers(self):self.assertNotEqual(exam.build(1)['cases'][0],exam.build(2)['cases'][0])
    def test_repeatable_seed(self):self.assertEqual(exam.build(5),exam.build(5))
    def test_no_answer_is_not_success(self):self.assertEqual(exam.score(exam.build(1),{})['passCount'],0)
    def test_known_numeric_truth(self):
        row=exam.build(1)['cases'][1];self.assertEqual(row['expectedNumbers'],['85.00','90.00','76.50'])
    def test_numerical_score_is_not_professional_certification(self):self.assertFalse(exam.score(exam.build(1),{})['professionalExpertiseCertified'])
    def test_wrong_denominator_detectable(self):
        result=exam.score(exam.build(1),{'realization':'85%, 90%, 70%.'})
        self.assertEqual(result['results'][1]['status'],'REVIEW_NEEDED')
    def test_answer_text_preserved_for_human_review(self):self.assertEqual(exam.score(exam.build(1),{'comparability':'cannot compare different measures'})['results'][5]['answer'],'cannot compare different measures')
if __name__=='__main__':unittest.main(verbosity=2)
