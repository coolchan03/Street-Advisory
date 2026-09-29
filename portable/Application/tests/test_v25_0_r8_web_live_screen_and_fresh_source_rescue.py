from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


def function_block(src, name):
    match = re.search(
        rf'(?ims)^function\s+{re.escape(name)}\b[^{{]*\{{(?P<body>.*?)(?=^function\s+|\Z)',
        src,
    )
    return None if match is None else match.group('body')


class R8WebLiveScreenAndFreshSourceRescueTests(unittest.TestCase):
    def test_openclaw_utility_work_uses_one_refreshed_interactive_screen(self):
        runtime = read('lib/RuntimeTelemetry.ps1')
        screen = function_block(runtime, 'Show-StreetOpenClawUtilityLiveScreen')
        capture = function_block(runtime, 'Invoke-StreetOpenClawUtilityCaptureMonitored')
        self.assertIsNotNone(screen)
        self.assertIsNotNone(capture)

        # Web search/fetch/config utility work happens before any model turn. It must
        # therefore have its own clear-and-redraw screen instead of a scrolling log.
        self.assertIn('Clear-Host', screen)
        self.assertIn('STREET ADVISORY - LIVE WORK', screen)
        self.assertIn('[Z] Stop + dashboard', screen)
        self.assertIn('[Q] Stop + quit', screen)
        self.assertIn('OpenClaw', screen)
        self.assertIn('Show-StreetOpenClawUtilityLiveScreen', capture)
        self.assertIn('$utilityInteractive', capture)
        self.assertRegex(capture, r'(?s)while\s*\(-not\s+\$proc\.HasExited\).*?Show-StreetOpenClawUtilityLiveScreen')

    def test_compact_web_stage_uses_refreshed_screen_not_permanent_log_lines(self):
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        stage = function_block(web, 'Show-LiveStage')
        self.assertIsNotNone(stage)
        self.assertIn('Show-StreetOpenClawUtilityLiveScreen', stage)
        self.assertIn('Test-StreetUtilityInteractiveScreen', stage)
        # A line-oriented fallback is still required for redirected/noninteractive use.
        self.assertIn('Write-StreetConsoleBestEffort', stage)

    def test_source_class_rescue_queries_are_question_specific(self):
        native = read('lib/NativeStreetResearch.ps1')
        helper = function_block(native, 'Get-StreetQuestionSourceClassSearchQuery')
        portfolio = function_block(native, 'Get-StreetWebSearchPortfolio')
        self.assertIsNotNone(helper)
        self.assertIsNotNone(portfolio)
        self.assertIn('Get-StreetQuestionDerivedSearchQuery', helper)
        self.assertIn('SourceClassSuffixes', portfolio)
        self.assertIn('Get-StreetQuestionSourceClassSearchQuery', portfolio)
        self.assertNotIn("$topicAnchor+' '+[string]$suffix", portfolio)

    def test_focused_operator_paths_keep_r8_regression(self):
        focused = read('tools/TEST-STREET-FOCUSED.ps1')
        start = focused.index("'SlProcessConsoleRepair' {")
        end = focused.index("'EnduranceRepair' {", start)
        sl_block = focused[start:end]
        self.assertIn('test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py', sl_block)
        op_start = focused.index("'Operator' {")
        op_end = focused.index("'Evolution' {", op_start)
        operator_block = focused[op_start:op_end]
        self.assertIn('test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py', operator_block)

    def test_fresh_source_rescue_does_not_weaken_evidence_or_url_once_rules(self):
        release = read('lib/ReleaseProfile.ps1')
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertRegex(release, r'WebEvidenceSourceMinimum\s*=\s*3\b')
        self.assertIn('SOURCE_POOL_EXHAUSTED', web)
        self.assertIn('Test-StreetWebRetirementIndexed', web)
        self.assertIn('Register-StreetWebSourceUse', web)
        self.assertIn("Outcome 'report-completed'", web)


if __name__ == '__main__':
    unittest.main(verbosity=2)
