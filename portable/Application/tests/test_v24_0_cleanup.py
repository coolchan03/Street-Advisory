"""v24.2 cleanup safety/resilience guards."""
from pathlib import Path
import json, unittest
ROOT=Path(__file__).resolve().parents[1]
def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')
class Cleanup(unittest.TestCase):
    def test_policy_exists_and_retains_active_plus_n_minus_1(self):
        p=ROOT/'data/cleanup-policy.json'; self.assertTrue(p.is_file())
        o=json.loads(p.read_text(encoding='utf-8'))
        self.assertEqual(o['schemaVersion'],1)
        self.assertEqual(o['retainNewestMatchingVersions'],2)
        self.assertIn('dashboard-v',o['streetVersionDirectoryRegex'])
        self.assertIn('street-advisory-v',o['openClawVersionDirectoryRegex'])
    def test_dynamic_version_discovery_replaces_hardcoded_dashboard_versions(self):
        s=read('CLEAN-STREET-OLD-JUNK.ps1')
        self.assertIn('Get-StreetDynamicLegacyDirectories',s)
        self.assertIn('cleanup-policy.json',s)
        self.assertNotIn("'dashboard-v45.5.1','dashboard-v45.5.2','dashboard-v45.5.3'",s)
    def test_path_byte_foreach_is_preserved(self):
        s=read('CLEAN-STREET-OLD-JUNK.ps1')
        start=s.index('function Get-PathBytes'); end=s.index('function Format-Bytes',start)
        b=s[start:end]
        self.assertIn('foreach ($file in @(',b)
        self.assertNotIn('Measure-Object',b)
    def test_locked_delete_is_logged_and_loop_continues(self):
        s=read('CLEAN-STREET-OLD-JUNK.ps1')
        self.assertIn('$deleteFailures',s)
        self.assertIn('Remove failed (locked/in use or access denied); continuing',s)
        self.assertIn('PASS_WITH_WARNINGS',s)
    def test_safety_failures_still_throw(self):
        s=read('CLEAN-STREET-OLD-JUNK.ps1')
        self.assertIn('Refusing deletion outside protected roots',s)
        self.assertIn('Refusing deletion after reparse-point recheck',s)
    def test_cleanup_writes_json_and_markdown(self):
        s=read('CLEAN-STREET-OLD-JUNK.ps1')
        self.assertIn("'Cleanup-' + $reportStamp + '.json'",s)
        self.assertIn("'Cleanup-' + $reportStamp + '.md'",s)
if __name__=='__main__': unittest.main(verbosity=2)
