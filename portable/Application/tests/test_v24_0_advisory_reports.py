import json, subprocess, sys, tempfile, unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
RENDER=ROOT/'tools/advisory_renderer.py'
def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')

class AdvisoryReports(unittest.TestCase):
    def test_structured_finance_wrapper_uses_central_python_resolver(self):
        s=read('RUN-STREET-STRUCTURED-DATA.ps1')
        self.assertIn('Get-StreetPythonCommand',s)
        self.assertIn('structured_finance.py',s)
        self.assertNotIn("@('-3')",s)
        self.assertIn('structured-data',s)

    def test_advisory_wrapper_uses_central_python_resolver(self):
        s=read('RUN-STREET-ADVISORY-REPORT.ps1')
        self.assertIn('Get-StreetPythonCommand',s)
        self.assertIn('advisory_renderer.py',s)
        self.assertNotIn("@('-3')",s)

    def test_structured_data_guide_sets_truth_boundaries(self):
        s=read('agent-guides/STREET-STRUCTURED-DATA.md')
        for phrase in ('controller owns arithmetic','missing inputs remain unknown','row provenance','external benchmark','SA-P'):
            self.assertIn(phrase.lower(),s.lower())

    def test_managed_context_explicitly_protects_sa_p_ids(self):
        s=read('lib/AgentContextProfile.ps1')
        self.assertIn('SA-P',s)
        self.assertIn('internal practice',s.lower())
        self.assertIn('external benchmark',s.lower())

    def test_renderer_builds_executive_brief_waterfall_and_evidence_matrix(self):
        with tempfile.TemporaryDirectory() as td:
            td=Path(td); source=td/'in.json'; out=td/'out'
            source.write_text(json.dumps({
                'schemaVersion':1,'kind':'street-advisory-structured-finance','rowCount':1,
                'rows':[{'matterId':'M-9','source':'ERP export','asOf':'2026-08-31','unknowns':['direct_labor_cost'],
                         'provenance':{'synthetic':False,'benchmarkStatus':'not-an-external-benchmark'},
                         'metrics':{'billing_realization':'0.9','collection_rate':'0.8','worked_to_cash':'0.72','contribution':None},
                         'values':{'standard_value':'10000','worked_value':'9000','billed_value':'8100','cash_collected':'6480'}}],
                'aggregate':{'includedRows':1,'excludedSyntheticRows':0,
                             'waterfall':{'standard_value':'10000','worked_value':'9000','billed_value':'8100','cash_collected':'6480'},
                             'metrics':{'billing_realization':'0.9','collection_rate':'0.8','worked_to_cash':'0.72','contribution':None}}
            }),encoding='utf-8')
            p=subprocess.run([sys.executable,str(RENDER),'--input',str(source),'--output-dir',str(out)],text=True,capture_output=True)
            self.assertEqual(p.returncode,0,msg=p.stdout+'\n'+p.stderr)
            md=(out/'executive-brief.md').read_text()
            for heading in ('# Executive Decision Brief','## Financial Impact','## Revenue Waterfall','## Evidence Matrix','## Recommended Actions','## Uncertainty / Limits'):
                self.assertIn(heading,md)
            self.assertIn('direct_labor_cost',md)
            data=json.loads((out/'executive-brief.json').read_text())
            self.assertEqual(data['schemaVersion'],1)
            self.assertEqual(data['kind'],'street-advisory-executive-brief')

    def test_renderer_sanitizes_evidence_matrix_cells(self):
        with tempfile.TemporaryDirectory() as td:
            td=Path(td); source=td/'in.json'; out=td/'out'
            source.write_text(json.dumps({
                'kind':'street-advisory-normalized-record','question':'Pricing decision','finding':'Bounded finding',
                'uncertainty':'Input-dependent','nextAction':'Validate inputs',
                'evidence':[{'source':'ERP|export\nline','type':'firm|data','timeliness':'2026-08-31\nclose','limitation':'sanitized|input','confidence':'input|dependent'}]
            }),encoding='utf-8')
            p=subprocess.run([sys.executable,str(RENDER),'--input',str(source),'--output-dir',str(out)],text=True,capture_output=True)
            self.assertEqual(p.returncode,0,msg=p.stderr)
            md=(out/'executive-brief.md').read_text()
            self.assertIn('ERP\\|export line',md)
            self.assertNotIn('ERP|export\nline',md)

    def test_renderer_strips_synthetic_practice_ids_from_external_output(self):
        with tempfile.TemporaryDirectory() as td:
            td=Path(td); source=td/'in.json'; out=td/'out'
            source.write_text(json.dumps({
                'schemaVersion':1,'kind':'street-advisory-normalized-record','question':'What did SA-P081 teach?',
                'finding':'SA-P081 implies the example margin moved.','uncertainty':'Synthetic only.',
                'nextAction':'Use real firm data before applying.','evidence':[{'source':'SA-P081 Street School','type':'synthetic','confidence':'practice-only'}]
            }),encoding='utf-8')
            p=subprocess.run([sys.executable,str(RENDER),'--input',str(source),'--output-dir',str(out)],text=True,capture_output=True)
            self.assertEqual(p.returncode,0,msg=p.stderr)
            md=(out/'executive-brief.md').read_text()
            self.assertNotRegex(md,r'(?i)SA-P\d{3,}')
            self.assertIn('synthetic practice case',md.lower())

if __name__=='__main__': unittest.main(verbosity=2)
