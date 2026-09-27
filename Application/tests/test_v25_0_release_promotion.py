from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V250ReleasePromotionTests(unittest.TestCase):
    def test_release_profile_is_25_0(self):
        src = read('lib/ReleaseProfile.ps1')
        self.assertRegex(src, r"StreetAdvisoryReleaseVersion\s*=\s*'25\.1'")

    def test_readme_declares_25_0_overnight_ready(self):
        src = read('README.md')
        self.assertTrue(src.startswith('# Street Advisory v25.1'))
        self.assertIn('FINAL-CANDIDATE-F3', src)
        self.assertIn('35 Python regression suites', src)

    def test_overnight_stage_names_are_25_0(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        for stage in (
            '00-V25.1-SOURCE-GATE',
            '04N-V25.1-RELIABILITY-CHAOS',
            '04O-V25.1-ACCELERATED-ENDURANCE',
            '04P-V25.1-RUNTIME-HARDENING',
        ):
            self.assertIn(stage, src)
        self.assertNotRegex(src, r'(?:00|04N|04O|04P)-V24\.9')

    def test_overnight_uses_v25_hardening_tool(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('TEST-STREET-V25.1-HARDENING.ps1', src)
        self.assertNotIn('TEST-STREET-V24.9-HARDENING.ps1', src)

    def test_focused_retest_keeps_overnight_repair_suite(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v24_9_overnight_exam_repair.py', src)
        self.assertIn('test_v25_0_release_promotion.py', src)
        self.assertRegex(src, r"\[string\[\]\]\$Stage=@\('FinalCandidateFast'\)")
        self.assertIn("'V251OvernightRepair'", src)
        self.assertIn('-Stage V251OvernightRepair', read('TEST-STREET-LIVE-FOCUSED.bat'))
        for script in ('TEST-STREET-SOURCE-GATE.ps1','RUN-STREET-SELF-TEST.ps1','TEST-STREET-DISCOVERY.ps1','TEST-STREET-RELIABILITY-CHAOS.ps1','TEST-STREET-ENDURANCE.ps1','TEST-STREET-V25.1-HARDENING.ps1'):
            self.assertIn(script, src)

    def test_current_docs_are_v25_0(self):
        for rel in ('docs/AUDIT-v25.1.md','docs/FEATURE-COVERAGE-v25.1.md','docs/VERIFICATION-v25.1.json'):
            self.assertTrue((ROOT / rel).exists(), rel)
        doc = json.loads(read('docs/VERIFICATION-v25.1.json'))
        self.assertEqual(doc['releaseVersion'], '25.1')
        self.assertEqual(doc['packageName'], 'Street-Advisory-Windows-v25.1-FINAL-CANDIDATE-F6-PORTABLE')

    def test_release_critical_sources_have_no_current_v250_stage_identity(self):
        files = [
            'README.md',
            'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1',
            'tools/TEST-STREET-FOCUSED.ps1',
            'lib/ReleaseProfile.ps1',
        ]
        text = '\n'.join(read(f) for f in files)
        self.assertNotRegex(text, r'(?<!historical )v24\.9 reliability-kernel release')

    def test_v25_hardening_checks_25_0_identity(self):
        src = read('tools/TEST-STREET-V25.0-HARDENING.ps1')
        self.assertIn("Version -eq '25.0'", src)
        self.assertNotIn("Version -eq '24.9'", src)

if __name__ == '__main__':
    unittest.main()
