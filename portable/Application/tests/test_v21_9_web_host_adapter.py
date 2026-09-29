import pathlib, unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
def read(rel): return (ROOT/rel).read_text(encoding='utf-8')

class WebHostAdapterRegression(unittest.TestCase):
    def test_release_and_overnight_include_web_dependency_guard(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read('lib/ReleaseProfile.ps1'))
        o=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn("'04H-WEB-SEARCH-DEPENDENCY'",o)
        self.assertIn("tools/TEST-STREET-WEB-DEPENDENCY.ps1",o)

    def test_search_infrastructure_failures_are_not_mislabeled_as_source_exhaustion(self):
        t=read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('$searchInfrastructureFailureCount',t)
        self.assertIn('$searchHealthyResponseCount',t)
        self.assertIn('WEB_SEARCH_INFRASTRUCTURE:',t)
        self.assertLess(t.index('WEB_SEARCH_INFRASTRUCTURE:'), t.index('SOURCE_POOL_EXHAUSTED: Dual-engine discovery'))

    def test_runtime_telemetry_owns_host_adapter_dependency(self):
        t=read('lib/RuntimeTelemetry.ps1')
        marker="Get-Command Start-StreetPowerShellFile"
        self.assertIn(marker,t)
        self.assertIn("Join-Path $PSScriptRoot 'HostAdapter.ps1'",t)
        self.assertLess(t.index(marker), t.index('function Get-StreetStableControllerTaskId'))

    def test_openclaw_memory_fallback_owns_host_adapter_dependency(self):
        t=read('lib/OpenClawMemory.ps1')
        self.assertIn("Get-Command Start-StreetPowerShellFile",t)
        self.assertIn("Join-Path $PSScriptRoot 'HostAdapter.ps1'",t)
        self.assertLess(t.index("Get-Command Start-StreetPowerShellFile"), t.index('function Invoke-StreetOpenClawCapture'))

    def test_web_research_declares_host_adapter_explicitly(self):
        t=read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn("'lib\\HostAdapter.ps1'",t)
        load=t[t.index("foreach ($relative in @('lib\\ReleaseProfile.ps1'"):]
        self.assertLess(load.index("'lib\\HostAdapter.ps1'"), load.index("'lib\\RuntimeTelemetry.ps1'"))
        self.assertIn("'Start-StreetPowerShellFile'",t)

if __name__=='__main__': unittest.main(verbosity=2)
