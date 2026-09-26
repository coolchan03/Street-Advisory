import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V245WebStabilityTests(unittest.TestCase):
    def test_release_identity_is_245(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", text('lib/ReleaseProfile.ps1'))

    def test_single_provider_blip_does_not_define_global_infrastructure_outage(self):
        src = text('lib/NativeStreetResearch.ps1')
        block = re.search(r'function\s+Test-StreetWebSearchInfrastructureImpaired\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(block, 'Dedicated infrastructure-impairment classifier is required')
        body = block.group('body')
        self.assertIn('HealthyResponses', body)
        self.assertIn('InfrastructureFailures', body)
        self.assertRegex(body, r'InfrastructureFailures\s*-ge\s*\$HealthyResponses')

    def test_zero_host_initial_discovery_gets_reduced_rescue_budget(self):
        src = text('lib/NativeStreetResearch.ps1')
        block = re.search(r'function\s+Get-StreetWebSearchRescueQueryBudget\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(block, 'Rescue-budget helper is required')
        body = block.group('body')
        self.assertRegex(body, r'DistinctHostCount\s*-le\s*0[\s\S]*?return\s+1')
        self.assertRegex(body, r'DistinctHostCount\s*-lt\s*\$MinimumSources[\s\S]*?return\s+3')

    def test_web_runner_uses_impairment_classifier_and_warns_on_minor_provider_failure(self):
        src = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('Test-StreetWebSearchInfrastructureImpaired', src)
        self.assertIn('Search provider warning', src)
        self.assertRegex(src, r'if\s*\(\s*Test-StreetWebSearchInfrastructureImpaired')
        self.assertRegex(src, r"Search provider warning[\s\S]*?SOURCE_POOL_EXHAUSTED")

    def test_web_runner_uses_bounded_rescue_budget(self):
        src = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('Get-StreetWebSearchRescueQueryBudget', src)
        self.assertIn('rescueQueryBudget', src)
        self.assertIn('reduced rescue budget', src)

    def test_diversity_log_distinguishes_urls_from_hosts(self):
        src = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('freshCanonicalUrls=', src)
        self.assertIn('freshDistinctHosts=', src)

    def test_current_operator_copy_uses_judge_and_manager(self):
        unattended = text('RUN-STREET-UNATTENDED.ps1')
        learning = text('lib/LearningLoop.ps1')
        web = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('Judge review', learning)
        self.assertIn('Manager periodic/final review', learning)
        self.assertNotIn('Louis review, Caine periodic/final review', learning)
        self.assertIn('Learner/Judge/Manager managed work-context', unattended)
        self.assertIn('Learner/Judge/Manager managed work-context', web)
        self.assertNotIn("+' | Caine '+", unattended)
        self.assertNotIn('Periodic Caine semantic manager result', unattended)

    def test_focused_and_overnight_gates_include_v245_suite(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('test_v24_5_web_stability.py', focused)
        self.assertIn('Assert-StreetExactCertificationResultSet', focused)
        self.assertIn('test_v24_9_reliability_kernel.py', focused)
        self.assertIn('04M-V24.5-WEB-STABILITY', overnight)
        self.assertIn('test_v24_5_web_stability.py', overnight)

if __name__ == '__main__':
    unittest.main()
