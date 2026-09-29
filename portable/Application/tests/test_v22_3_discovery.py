"""Source/fixture guards for v22.8; native behavior lives in TEST-STREET-DISCOVERY.ps1."""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')

class DiscoveryGuards(unittest.TestCase):
    def test_rescue_is_connected_to_real_web_path(self):
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertNotIn('Get-StreetWebSearchPortfolio -Question $ResearchQuestion -CustomQuery $SearchQuery | Select-Object -First 3', web)
        self.assertIn('Get-StreetWebSearchRescueQueryBudget', web)
        self.assertIn('Get-StreetFreshDiscoveryHostCount', web)
        self.assertIn('Search rescue', web)

    def test_same_host_candidates_survive_until_freshness_filter(self):
        extract = read('RUN-STREET-WEB-RESEARCH.ps1').split('function Get-WebSearchEvidenceSources {',1)[1].split('function Get-StreetWebSourceQualityRank',1)[0]
        self.assertNotIn('$seenHosts', extract)
        self.assertNotIn('Select-DistinctHostUrls', extract)
        self.assertIn('$seenUrls', extract)

    def test_rescue_and_normalization_helpers_exist(self):
        lib = read('lib/NativeStreetResearch.ps1')
        for name in ('Test-StreetWebSearchRescueNeeded', 'Get-StreetFreshDiscoveryHostCount',
                     'Get-StreetSearchRelevanceTerms', 'Test-StreetSearchCandidateRelevance'):
            self.assertIn('function '+name, lib)
        self.assertIn('Test-StreetSearchCandidateRelevance', read('RUN-STREET-WEB-RESEARCH.ps1'))

    def test_selector_is_operation_local_not_a_stale_global_cache(self):
        lib = read('lib/NativeStreetResearch.ps1')
        selector = lib.split('function Select-StreetCuriositySeedQuestion', 1)[1].split('function Get-StreetMissionTopicAreas', 1)[0]
        self.assertIn('-ObjectivePack $objective', selector)
        self.assertIn('New-StreetQuestionNoveltyReference', selector)
        self.assertIn('Test-StreetQuestionNoveltyReference', selector)
        self.assertNotIn('$script:StreetCachedObjective', lib)

    def test_preserved_evidence_and_model_boundaries(self):
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        release = read('lib/ReleaseProfile.ps1')
        self.assertRegex(release, r'WebEvidenceSourceMinimum\s*=\s*3\b')
        self.assertIn('Test-StreetWebRetirementIndexed', web)
        self.assertIn('WEB_SEARCH_INFRASTRUCTURE', web)
        self.assertIn('SOURCE_POOL_EXHAUSTED', web)
        self.assertRegex(release, r'AdaptiveStandardContextTokens\s*=\s*32000')
        self.assertRegex(release, r'AdaptiveExtendedContextTokens\s*=\s*50000')

    def test_large_bank_is_bounded_unique_and_mission_scoped(self):
        d = json.loads(read('data/objectives/law-firm-pricing-profitability/objective.json'))
        q = d['researchQuestionBank']
        self.assertEqual(len(q), 1080)
        self.assertEqual(len({x.strip().casefold() for x in q}), len(q))
        self.assertTrue(all(12 <= len(x) <= 600 and '\n' not in x for x in q))
        self.assertTrue(all(re.search(d['domainRegex'], x) and re.search(d['leverRegex'], x) for x in q))
        self.assertIn('6-1500', read('lib/ReleaseProfile.ps1'))

    def test_original_bank_retained_at_front(self):
        d = json.loads(read('data/objectives/law-firm-pricing-profitability/objective.json'))
        self.assertTrue(d['researchQuestionBank'][0].startswith('How'))
        # Old indices stay stable; new module marker is at the additive boundary.
        self.assertGreater(len(d['researchQuestionBank']), 180)
        self.assertTrue(d['researchQuestionBank'][180].startswith('For law-firm pricing,'))

    def test_focused_and_overnight_native_coverage_wired(self):
        self.assertIn("'Discovery'", read('tools/TEST-STREET-FOCUSED.ps1'))
        self.assertIn('TEST-STREET-DISCOVERY.ps1', read('tools/TEST-STREET-FOCUSED.ps1'))
        self.assertIn('TEST-STREET-DISCOVERY.ps1', read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))
        self.assertTrue((ROOT/'tools/TEST-STREET-DISCOVERY.ps1').exists())

    def test_no_report_is_not_claimed_as_a_report_commit(self):
        self.assertIn('No report produced; topic rotation saved.', read('RUN-STREET-UNATTENDED.ps1'))

if __name__ == '__main__':
    unittest.main(verbosity=2)
