from pathlib import Path
import re, unittest
ROOT=Path(__file__).resolve().parents[1]
def read(p): return (ROOT/p).read_text(encoding='utf-8')
class V216FailedItems(unittest.TestCase):
    def test_release_is_21_6(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read('lib/ReleaseProfile.ps1'))
    def test_gateway_reload_recovers_when_safe_restart_cannot_reach_gateway(self):
        s=read('lib/OpenClawMemory.ps1')
        self.assertIn('function Invoke-StreetOpenClawGatewayReload',s)
        self.assertIn("@('gateway','status','--json','--require-rpc')",s)
        self.assertIn("@('gateway','restart','--json')",s)
        self.assertIn("@('gateway','start','--json')",s)
        self.assertIn('ECONNREFUSED',s)
        a=read('lib/AgentContextProfile.ps1')
        self.assertIn('Invoke-StreetOpenClawGatewayReload',a)
        self.assertIn('$RestartGateway -and -not $changed',a)
        self.assertIn("@('gateway','status','--json','--require-rpc')",a)
    def test_python_regressions_require_valid_exit_and_execution_evidence(self):
        s=read('tools/TEST-STREET-PYTHON.ps1')
        self.assertNotIn("throw 'Regression returned no recognizable executed-test summary.'",s)
        self.assertIn("if($exitCode -ne 0)",s)
        self.assertIn('Python regression helper exited without structured result',s)
        self.assertIn('Assert-StreetPythonChildResult',s)
        self.assertIn('Get-StreetPythonExecutedEvidence',s)
        self.assertNotIn('$exitCode=[int]$child.exitCode',s)
        self.assertIn('$LASTEXITCODE',read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1'))
        self.assertIn('observedChecks=$cases',s)
    def test_automatic_variable_names_are_not_assigned(self):
        bad=[]
        rx=re.compile(r'^\s*\$(home|host|pid|profile|pshome|pwd|matches)\s*=',re.I|re.M)
        for p in ROOT.rglob('*.ps1'):
            if rx.search(read(p.relative_to(ROOT))): bad.append(str(p.relative_to(ROOT)))
        self.assertEqual(bad,[])
    def test_selftest_current_contracts_not_stale(self):
        s=read('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn('ResearchQuestionBank).Count -eq 25',s)
        routing=s[s.find('$routeNeedles=@('):s.find('$missingRoutes=',s.find('$routeNeedles=@('))]
        self.assertNotIn('RUN-STREET-LEGACY-REVIEW.ps1',routing)
        self.assertNotIn("Version -eq '24.2'",s)
        self.assertIn("'INFO'",read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'))
    def test_portable_sync_avoids_toarray_and_stale_portable_assertions(self):
        self.assertNotIn('.ToArray()',read('lib/PortableSync.ps1'))
        s=read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('$portableStart=',s)
        self.assertIn('$portableSession=',s)
    def test_redundant_timeout_stages_are_not_scheduled_overnight(self):
        s=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertNotIn("-StageName '04D-NATIVE-CUMULATIVE'",s)
        self.assertNotIn("-StageName '04E-STATE-CUMULATIVE'",s)
    def test_runtime_policy_reasserts_active_model_route_and_focused_test_checks_current_provider(self):
        s=read('lib/AgentContextProfile.ps1')
        start=s.index('function Sync-StreetAdvisoryLocalModelEfficiencyPolicy')
        end=s.index('function Sync-StreetAdvisoryAgentContextProfile',start)
        block=s[start:end]
        self.assertIn('Get-StreetAdvisoryActiveModelProfile',block)
        self.assertIn('Set-StreetOpenClawModelRoute',block)
        self.assertNotIn('$modelProfile.Reasoning',block)
        self.assertIn('-Reasoning $true',block)
    def test_python_transport_contract_is_in_reusable_wrapper(self):
        wrapper=read('tools/TEST-STREET-PYTHON.ps1')
        self.assertIn("[string]$FileNamesCsv=''",wrapper)
        self.assertIn("$FileNamesCsv -split ';'",wrapper)
        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())

    def test_general_focused_launcher_remains_and_hotfix_launcher_is_gone(self):
        self.assertTrue((ROOT/'TEST-STREET-FOCUSED.bat').is_file())
        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())

if __name__=='__main__': unittest.main(verbosity=2)
