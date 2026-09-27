import csv, json, subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
TOOL=ROOT/'tools/structured_finance.py'

class StructuredFinance(unittest.TestCase):
    def run_tool(self, rows, headers=None, expect=0):
        td=tempfile.TemporaryDirectory(); root=Path(td.name)
        csv_path=root/'matters.csv'; out=root/'out'
        if headers is None: headers=list(rows[0].keys())
        with csv_path.open('w',newline='',encoding='utf-8') as f:
            w=csv.DictWriter(f,fieldnames=headers); w.writeheader(); w.writerows(rows)
        p=subprocess.run([sys.executable,str(TOOL),'--input',str(csv_path),'--output-dir',str(out)],text=True,capture_output=True)
        self.assertEqual(p.returncode,expect,msg=p.stdout+'\n'+p.stderr)
        return td,out,p

    def test_controller_calculates_waterfall_and_rates_deterministically(self):
        td,out,p=self.run_tool([{
            'matter_id':'M-1','source':'billing export 2026-08','hours':'10','standard_rate':'500','worked_rate':'450',
            'billed_value':'4200','cash_collected':'4000','direct_labor_cost':'1800','other_direct_costs':'200'
        }])
        try:
            data=json.loads((out/'structured-finance.json').read_text())
            row=data['rows'][0]
            self.assertEqual(row['values']['standard_value'],'5000')
            self.assertEqual(row['values']['worked_value'],'4500')
            self.assertEqual(row['metrics']['billing_realization'],'0.9333333333333333333333333333')
            self.assertEqual(row['metrics']['collection_rate'],'0.9523809523809523809523809524')
            self.assertEqual(row['metrics']['worked_to_cash'],'0.8888888888888888888888888889')
            self.assertEqual(row['metrics']['effective_collected_rate'],'400')
            self.assertEqual(row['metrics']['write_down'],'300')
            self.assertEqual(row['metrics']['contribution'],'2000')
            self.assertEqual(row['metrics']['contribution_margin'],'0.5')
            self.assertEqual(data['aggregate']['waterfall']['standard_value'],'5000')
            self.assertEqual(data['aggregate']['waterfall']['cash_collected'],'4000')
        finally: td.cleanup()

    def test_missing_cost_data_stays_unknown_not_invented(self):
        td,out,p=self.run_tool([{'matter_id':'M-2','source':'sanitized export','hours':'8','worked_rate':'400','billed_value':'3000','cash_collected':'2500'}])
        try:
            row=json.loads((out/'structured-finance.json').read_text())['rows'][0]
            self.assertIsNone(row['metrics']['contribution'])
            self.assertIsNone(row['metrics']['contribution_margin'])
            self.assertIn('direct_labor_cost',row['unknowns'])
        finally: td.cleanup()

    def test_aggregate_is_unknown_when_any_included_row_lacks_stage_value(self):
        td,out,p=self.run_tool([
            {'matter_id':'M-A','hours':'2','worked_rate':'500','billed_value':'900','cash_collected':'850'},
            {'matter_id':'M-B','hours':'3','worked_rate':'400','billed_value':'','cash_collected':''},
        ])
        try:
            agg=json.loads((out/'structured-finance.json').read_text())['aggregate']
            self.assertIsNone(agg['waterfall']['billed_value'])
            self.assertIsNone(agg['waterfall']['cash_collected'])
            self.assertIsNone(agg['metrics']['billing_realization'])
            self.assertEqual(agg['completeness']['billed_value'],{'knownRows':1,'requiredRows':2,'complete':False})
        finally: td.cleanup()

    def test_markdown_table_cells_escape_user_supplied_separators_and_newlines(self):
        td,out,p=self.run_tool([{'matter_id':'M|5','source':'ERP|export\nline','as_of':'2026-08-31|close','hours':'2','worked_rate':'500'}])
        try:
            md=(out/'structured-finance.md').read_text()
            self.assertIn('M\\|5',md)
            self.assertIn('ERP\\|export line',md)
            self.assertNotIn('ERP|export\nline',md)
        finally: td.cleanup()

    def test_invalid_decimal_fails_closed(self):
        td,out,p=self.run_tool([{'matter_id':'M-3','hours':'ten','billed_value':'100'}],expect=2)
        try:
            self.assertIn('invalid decimal',p.stderr.lower())
            self.assertFalse((out/'structured-finance.json').exists())
        finally: td.cleanup()

    def test_duplicate_normalized_headers_are_rejected(self):
        td=tempfile.TemporaryDirectory(); root=Path(td.name); path=root/'bad.csv'; out=root/'out'
        path.write_text('matter id,matter_id\nA,B\n',encoding='utf-8')
        p=subprocess.run([sys.executable,str(TOOL),'--input',str(path),'--output-dir',str(out)],text=True,capture_output=True)
        try:
            self.assertEqual(p.returncode,2)
            self.assertIn('duplicate normalized header',p.stderr.lower())
        finally: td.cleanup()

    def test_provenance_matrix_and_markdown_are_emitted(self):
        td,out,p=self.run_tool([{'matter_id':'M-4','source':'ERP export','as_of':'2026-08-31','hours':'2','standard_rate':'600','worked_rate':'550','billed_value':'1000','cash_collected':'900'}])
        try:
            data=json.loads((out/'structured-finance.json').read_text())
            prov=data['rows'][0]['provenance']
            self.assertEqual(prov['csvRow'],2)
            self.assertIn('hours',prov['suppliedFields'])
            self.assertIn('worked_value',prov['derivedFields'])
            md=(out/'structured-finance.md').read_text()
            self.assertIn('Revenue Waterfall',md)
            self.assertIn('Evidence Matrix',md)
            self.assertIn('No external benchmark is inferred from these rows.',md)
        finally: td.cleanup()

    def test_synthetic_practice_id_is_internal_only(self):
        td,out,p=self.run_tool([{'matter_id':'SA-P081','source':'Street School synthetic practice','hours':'2','worked_rate':'500','billed_value':'900','cash_collected':'850','synthetic':'true'}])
        try:
            data=json.loads((out/'structured-finance.json').read_text())
            self.assertTrue(data['rows'][0]['provenance']['synthetic'])
            md=(out/'structured-finance.md').read_text()
            self.assertNotIn('SA-P081',md)
            self.assertIn('synthetic practice case',md.lower())
        finally: td.cleanup()

if __name__=='__main__': unittest.main(verbosity=2)
