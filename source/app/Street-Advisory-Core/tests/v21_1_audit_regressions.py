"""Source guards only; native behavior is covered by tools/TEST-STREET-NATIVE.ps1."""
from pathlib import Path
import os
import re
import unittest

ROOT = Path(os.environ.get('STREET_AUDIT_ROOT', Path(__file__).resolve().parents[1]))

def text(name):
    return (ROOT / name).read_text(encoding='utf-8-sig')

class AuditSourceGuards(unittest.TestCase):
    def test_no_home_assignment_in_host_or_state_fallback(self):
        for name in ('lib/HostAdapter.ps1', 'lib/ReleaseProfile.ps1'):
            self.assertIsNone(re.search(r'(?im)^\s*\$home\s*=', text(name)), name)
    def test_edition_uses_hashtable_key(self):
        self.assertIn("$PSVersionTable.ContainsKey('PSEdition')", text('lib/HostAdapter.ps1'))
    def test_host_argument_quoting(self):
        self.assertIn('ConvertTo-StreetNativeArgument', text('lib/HostAdapter.ps1'))
    def test_os_specific_path_comparison(self):
        self.assertIn('Get-StreetPathComparison', text('lib/PathCompat.ps1'))
        self.assertIn('[System.StringComparison]::Ordinal', text('lib/PathCompat.ps1'))
    def test_empty_singleton_arrays_preserved(self):
        self.assertNotIn('.ToArray()', text('lib/PortableSync.ps1'))
        self.assertIn('$list.CopyTo($array)', text('lib/PortableSync.ps1'))
        self.assertIn('ConvertTo-Json -InputObject $converted', text('lib/PortableSync.ps1'))
    def test_cross_host_source_root_not_native_normalized(self):
        src = text('lib/PortableSync.ps1').split('function Convert-StreetPortableSyncObjectPaths',1)[1].split('function Convert-StreetPortableSyncFileForDestination',1)[0]
        self.assertNotIn('GetFullPath($SourceRoot)', src)
    def test_sticky_conflict_marker(self):
        self.assertGreaterEqual(text('lib/PortableSync.ps1').count('unresolvedConflict'), 3)
    def test_missing_side_before_change_comparison(self):
        src = text('lib/PortableSync.ps1').split('function Compare-StreetPortableSyncSides',1)[1].split('function Convert-StreetPortableSyncObjectPaths',1)[0]
        self.assertLess(src.index('# Missing sides never propagate deletion'), src.index('$hostChanged='))
    def test_sync_profiles_and_secrets_protected(self):
        src = text('lib/PortableSync.ps1')
        for name in ('model-profile-r3.json','learner-profile.json','auth-profiles.json','credentials'):
            self.assertIn(name, src)
    def test_sync_workflow_locks(self):
        self.assertIn('Enter-StreetControllerLock', text('lib/PortableSync.ps1'))
        self.assertIn('Exit-StreetControllerLock', text('lib/PortableSync.ps1'))
    def test_sync_case_collision_guard(self):
        self.assertIn('case-colliding', text('lib/PortableSync.ps1'))
    def test_sync_stale_copy_guard(self):
        self.assertIn('ExpectedSourceHash', text('lib/PortableSync.ps1'))
        self.assertIn('ExpectedDestinationHash', text('lib/PortableSync.ps1'))
    def test_qualification_real_lock_and_context(self):
        src = text('tools/QUALIFY-STREET-MODEL.ps1')
        self.assertIn('Enter-StreetWorkflowLock', src)
        self.assertIn('Exit-StreetWorkflowLock', src)
        self.assertIn('must match the active production context', src)
        self.assertNotIn('[System.IO.File]::WriteAllText($cfg', src)
    def test_dashboard_propagates_model_failure(self):
        self.assertIn('Model qualification exited with code', text('Street-Advisory-Dashboard.ps1'))
    def test_agent_entries_relocation(self):
        self.assertIn("Properties['entries']", text('lib/PortableRuntime.ps1'))
    def test_portable_mount_relocation(self):
        self.assertIn('Update-StreetPortableLocation', text('tools/START-STREET-PORTABLE.ps1'))
        self.assertIn('exportedPortableRoot', text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1'))
    def test_sync_error_status(self):
        src=text('tools/SYNC-STREET-PORTABLE.ps1')
        self.assertIn('-not $result.Success', src)
    def test_child_output_not_returned_as_exit_code(self):
        src=text('lib/HostAdapter.ps1')
        self.assertIn('& $exe @processArgs 2>&1 | ForEach-Object', src)
        self.assertIn('Write-StreetConsoleBestEffort', src)
        self.assertNotIn('| Out-Host', src)
        self.assertIn('return $exitCode', src)
    def test_compact_model_export_is_connected(self):
        self.assertIn('ollama_store_subset.py', text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1'))
        self.assertIn('ActiveModelsOnly', text('Street-Advisory-Dashboard.ps1'))
    def test_sync_uses_callers_audited_libraries(self):
        self.assertIn('$appRoot=$PackRoot',text('tools/SYNC-STREET-PORTABLE.ps1'))
    def test_baseline_refresh_preserves_unresolved_by_default(self):
        self.assertIn("$PSBoundParameters.ContainsKey('UnresolvedEntries')",text('lib/PortableSync.ps1'))
    def test_snapshot_read_budget(self):
        self.assertIn('$sourceBytes',text('lib/RemoteKnowledge.ps1'))
    def test_cleanup_is_workflow_locked(self):
        self.assertIn('Enter-StreetWorkflowLock',text('CLEAN-STREET-OLD-JUNK.ps1'))
        self.assertIn('Exit-StreetWorkflowLock',text('CLEAN-STREET-OLD-JUNK.ps1'))
    def test_portable_host_state_is_never_implicitly_used(self):
        s=text('tools/START-STREET-PORTABLE.ps1')
        self.assertNotIn('AllowHostOpenClawState',s)
        self.assertIn('host-state fallback is no longer permitted',s)
        self.assertIn('$env:OPENCLAW_CONFIG_PATH=$baseOpenClawConfig',s)
    def test_cloned_config_rejects_external_workspaces(self):
        self.assertIn('-RequireContainedPaths',text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1'))
    def test_knowledge_bridge_is_separate(self):
        self.assertTrue((ROOT/'tools/street_knowledge_bridge.py').is_file())
        self.assertIn("'KS'{",text('Street-Advisory-Dashboard.ps1'))

if __name__ == '__main__':
    unittest.main(verbosity=2)
