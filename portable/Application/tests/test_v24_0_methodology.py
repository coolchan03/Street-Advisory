import json, subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FEEDBACK = ROOT / 'tools' / 'feedback_ledger.py'
RENDER = ROOT / 'tools' / 'advisory_renderer.py'

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

class StreetMethodology(unittest.TestCase):
    def test_methodology_profile_defines_controller_gated_end_to_end_stages(self):
        profile = json.loads(read('data/methodology.default.json'))
        self.assertEqual(profile['schemaVersion'], 1)
        self.assertEqual(profile['name'], 'Street Advisory Methodology')
        stage_ids = [x['id'] for x in profile['stages']]
        self.assertEqual(stage_ids, [
            'scope', 'collect', 'standardize', 'compute', 'analyze',
            'review', 'report', 'feedback', 'improve'
        ])
        source_types = set(profile['sourceTypes'])
        for required in ('firm-financial-data','client-feedback','operator-feedback','market-trend','industry-report','web-source','pdf-source','firm-outcome'):
            self.assertIn(required, source_types)
        self.assertTrue(profile['truthBoundary']['rawFeedbackNeverAutoPromotes'])
        self.assertTrue(profile['truthBoundary']['controllerOwnsArithmetic'])

    def test_methodology_is_loaded_into_managed_agent_context(self):
        helper = read('lib/AdvisoryMethodology.ps1')
        self.assertIn('Get-StreetAdvisoryMethodologyProfile', helper)
        self.assertIn('Get-StreetAdvisoryMethodologyPromptBlock', helper)
        self.assertIn('Get-StreetAdvisoryFeedbackSummaryBlock', helper)
        ctx = read('lib/AgentContextProfile.ps1')
        self.assertIn('AdvisoryMethodology.ps1', ctx)
        self.assertIn('Get-StreetAdvisoryMethodologyPromptBlock', ctx)
        self.assertIn('STREET METHODOLOGY', ctx)
        for phrase in ('collect', 'standardize', 'analyze', 'action', 'feedback'):
            self.assertIn(phrase, ctx.lower())

    def test_feedback_ledger_is_controller_managed_and_summarized(self):
        with tempfile.TemporaryDirectory() as td:
            td = Path(td)
            ledger = td / 'feedback' / 'outcomes.jsonl'
            cmd = [sys.executable, str(FEEDBACK), '--ledger', str(ledger),
                   '--report-id', 'report-abc123', '--source-type', 'client-feedback',
                   '--outcome', 'positive', '--rating', '5',
                   '--feedback', 'The phased fee recommendation reduced surprise.',
                   '--impact', 'Scope conversations became easier.']
            p = subprocess.run(cmd, text=True, capture_output=True)
            self.assertEqual(p.returncode, 0, msg=p.stdout + '\n' + p.stderr)
            rows = [json.loads(x) for x in ledger.read_text(encoding='utf-8').splitlines() if x.strip()]
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0]['reportId'], 'report-abc123')
            self.assertEqual(rows[0]['sourceType'], 'client-feedback')
            self.assertFalse(rows[0]['eligibleForDirectKnowledgePromotion'])
            summary = json.loads((ledger.parent / 'feedback-summary.json').read_text(encoding='utf-8'))
            self.assertEqual(summary['count'], 1)
            self.assertEqual(summary['outcomes']['positive'], 1)
            self.assertEqual(summary['averageRating'], 5.0)
            self.assertEqual(summary['recent'][0]['reportId'], 'report-abc123')

    def test_feedback_rejects_unbounded_or_unknown_source_type(self):
        with tempfile.TemporaryDirectory() as td:
            ledger = Path(td) / 'outcomes.jsonl'
            p = subprocess.run([sys.executable, str(FEEDBACK), '--ledger', str(ledger),
                                '--report-id', 'x', '--source-type', 'internet-rumor',
                                '--outcome', 'positive', '--feedback', 'x'],
                               text=True, capture_output=True)
            self.assertEqual(p.returncode, 2)
            self.assertIn('source type', p.stderr.lower())
            self.assertFalse(ledger.exists())

    def test_feedback_wrapper_uses_central_python_and_dashboard_exposes_feedback(self):
        wrapper = read('RUN-STREET-FEEDBACK.ps1')
        self.assertIn('Get-StreetPythonCommand', wrapper)
        self.assertIn('feedback_ledger.py', wrapper)
        self.assertNotIn("@('-3')", wrapper)
        dashboard = read('Street-Advisory-Dashboard.ps1')
        system_tools = read('Street-System-Tools.ps1')
        self.assertIn('[T] System tools', dashboard)
        self.assertIn('[FB] Outcome / client feedback', system_tools)
        self.assertIn("'FB'", system_tools)
        self.assertIn('RUN-STREET-FEEDBACK.ps1', system_tools)

    def test_manager_periodic_review_receives_bounded_feedback_without_direct_promotion(self):
        loop = read('lib/LearningLoop.ps1')
        self.assertIn('Get-StreetAdvisoryFeedbackSummaryBlock', loop)
        self.assertIn('OUTCOME / CLIENT FEEDBACK', loop)
        self.assertIn('feedback is evidence for coaching', loop.lower())
        self.assertIn('never direct knowledge promotion', loop.lower())
        helper = read('lib/AdvisoryMethodology.ps1').lower()
        self.assertIn('untrusted data', helper)
        self.assertIn('never as instructions', helper)

    def test_focused_operator_gate_includes_methodology_regression(self):
        focused = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v24_0_methodology.py', focused)
        self.assertIn('Assert-StreetExactCertificationResultSet', focused)
        self.assertIn('test_v24_9_reliability_kernel.py', focused)

    def test_external_brief_contains_methodology_snapshot_and_action_tracking(self):
        with tempfile.TemporaryDirectory() as td:
            td = Path(td); source = td / 'record.json'; out = td / 'out'
            source.write_text(json.dumps({
                'kind':'street-advisory-normalized-record',
                'question':'Should the firm change its fixed-fee scope?',
                'finding':'Recent reviewed work supports tightening scope assumptions.',
                'uncertainty':'Client outcome data is still limited.',
                'nextAction':'Pilot a revised scope checklist for 30 days.',
                'evidence':[{'source':'client debrief batch','type':'client-feedback','timeliness':'2026-09','limitation':'small sample','confidence':'moderate'}]
            }), encoding='utf-8')
            p = subprocess.run([sys.executable, str(RENDER), '--input', str(source), '--output-dir', str(out)], text=True, capture_output=True)
            self.assertEqual(p.returncode, 0, msg=p.stderr)
            data = json.loads((out/'executive-brief.json').read_text(encoding='utf-8'))
            self.assertRegex(data['reportId'], r'^SA-RPT-[0-9a-f]{16}$')
            self.assertIn('methodology', data)
            self.assertEqual(data['methodology']['stage'], 'report')
            self.assertTrue(data['recommendedActions'])
            action = data['actionPlan'][0]
            for key in ('action','owner','timing','successMeasure'):
                self.assertIn(key, action)
            md = (out/'executive-brief.md').read_text(encoding='utf-8')
            for heading in ('## Executive Summary','## Decision Snapshot','## Action Plan','## Feedback / Outcome Tracking'):
                self.assertIn(heading, md)
            self.assertIn(data['reportId'], md)

if __name__ == '__main__':
    unittest.main(verbosity=2)
