import json, unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')
class EdgeLite(unittest.TestCase):
    def test_edge_platform_profile_is_bounded_and_separate(self):
        p=ROOT/'data/platform-profiles/edge-lite.json'; self.assertTrue(p.is_file())
        o=json.loads(p.read_text())
        self.assertEqual(o['schemaVersion'],1); self.assertEqual(o['name'],'EDGE-LITE')
        self.assertLessEqual(o['standardContextTokens'],8192)
        self.assertLessEqual(o['extendedContextTokens'],16384)
        self.assertGreater(o['controllerDirectNoFirstChunkSeconds'],300)
        self.assertGreater(o['taskHardLimitMaxSeconds'],1800)
    def test_edge_model_profile_does_not_overwrite_windows_deepseek_default(self):
        default=json.loads((ROOT/'data/model-profile.default.json').read_text())
        edge=json.loads((ROOT/'data/model-profile.edge-lite.json').read_text())
        self.assertEqual(default['alias'],'deepseek'); self.assertEqual(default['runtimeModel'],'deepseek:latest')
        self.assertNotEqual(edge['alias'],'deepseek'); self.assertEqual(edge['sourceModel'],'deepseek-r1:1.5b')
        self.assertLessEqual(edge['contextTokens'],16384)
    def test_release_profile_overlay_is_opt_in(self):
        s=read('lib/ReleaseProfile.ps1')
        self.assertIn('STREET_ADVISORY_PLATFORM_PROFILE',s)
        self.assertIn('Get-StreetAdvisoryPlatformProfile',s)
        self.assertIn("'EDGE-LITE'",s)
        self.assertIn('AdaptiveStandardContextTokens',s)
        self.assertIn('AdaptiveExtendedContextTokens',s)
    def test_edge_launcher_requires_pwsh_and_uses_isolated_home(self):
        s=read('tools/START-STREET-EDGE-LITE.ps1')
        self.assertIn('$PSVersionTable.PSEdition',s)
        self.assertIn('STREET_ADVISORY_PLATFORM_PROFILE',s)
        self.assertIn('STREET_ADVISORY_HOME',s)
        self.assertIn('model-profile.edge-lite.json',s)
        self.assertIn('model-profile-r3.json',s)
        self.assertIn('if(-not(Test-Path -LiteralPath $modelConfig',s)
        sh=read('START-STREET-EDGE-LITE.sh')
        self.assertIn('exec pwsh',sh)
    def test_pi_detection_recommends_edge_lite_and_reports_acceleration_class(self):
        s=read('lib/HostProfile.ps1')
        self.assertIn("if($isPi){$tier='EDGE-LITE'",s)
        self.assertIn('AccelerationClass',s)
        self.assertIn('RuntimeClass',s)
if __name__=='__main__': unittest.main(verbosity=2)
