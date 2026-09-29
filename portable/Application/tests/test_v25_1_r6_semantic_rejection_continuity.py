from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class V251R6SemanticRejectionContinuityTests(unittest.TestCase):
    def test_package_identity_preserves_v251_r6_or_newer_lineage(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        revision = manifest['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 6)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_solo_web_classifies_semantic_rejection_before_generic_throw(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        start = src.index("if($ec -ne 0){")
        end = src.index("$pointer=Read-StreetWebResultPointer", start)
        block = src[start:end]
        self.assertRegex(block, r"SEMANTIC_REJECTED")
        self.assertRegex(block, r"outcomeClass")
        self.assertRegex(block, r"Advance-SoloQuestion")
        self.assertRegex(block, r"Save-State")
        self.assertRegex(block, r"\$failures\s*=\s*0")
        self.assertRegex(block, r"continue")
        self.assertLess(block.index('SEMANTIC_REJECTED'), block.index("throw ('Street web report failed"))

    def test_semantic_rejection_branch_does_not_increment_failure_budget(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        start = src.index("if($outcomeClass -eq 'SEMANTIC_REJECTED'")
        end = src.index("if($detail -match 'SOURCE_POOL_EXHAUSTED:'", start)
        body = src[start:end]
        self.assertNotIn('$failures++', body)
        self.assertIn('$failures=0', body)
        self.assertIn('Advance-SoloQuestion', body)
        self.assertIn('Save-State', body)

    def test_semantic_rejection_rotates_topic_instead_of_retrying_same_question(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        start = src.index("if($outcomeClass -eq 'SEMANTIC_REJECTED'")
        end = src.index("if($detail -match 'SOURCE_POOL_EXHAUSTED:'", start)
        body = src[start:end]
        self.assertIn('-SkipCuriosity', body)
        self.assertRegex(body, r"next=.*question|rotat", re.I)

    def test_unknown_web_failures_still_use_three_strike_budget(self):
        src = text('RUN-STREET-SOLO-LOOP.ps1')
        self.assertIn('$failures++', src)
        self.assertIn('$failures -ge $MaxConsecutiveFailures', src)
        self.assertIn("throw ('Street web report failed with exit code '+[string]$ec+'. '+$detail)", src)

    def test_option2_existing_semantic_rejection_policy_remains_nonfatal(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('semantic-rejected-no-acceptance', src)
        self.assertIn('Report preserved but rejected after one bounded substantive repair', src)

    def test_focused_gate_runs_r6_regression(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v25_1_r6_semantic_rejection_continuity.py', focused)
        self.assertIn('test_v25_1_r5_startup_parameter_binding.py', focused)

    def test_readme_describes_semantic_rejection_continuity_repair(self):
        readme = text('README.md')
        self.assertIn('v25.1 R6', readme)
        self.assertIn('semantic rejection', readme.lower())
        self.assertIn('failure budget', readme.lower())


if __name__ == '__main__':
    unittest.main()
