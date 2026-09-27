import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class FinalCandidateF5PortableTransactionTests(unittest.TestCase):
    def test_01_f5_transaction_lineage_is_retained_in_f6(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest.get('revision'), 'FINAL-CANDIDATE-F6-PORTABLE')

    def test_02_u1_is_explicitly_create_or_refresh_and_passes_refresh_switch(self):
        s = text('Street-Portable-Dashboard.ps1')
        self.assertIn('[U1] Create / refresh fully portable Street Advisory', s)
        u1 = s[s.index("'U1'{"):s.index("'U2'{")]
        self.assertIn("'-RefreshExisting'", u1)
        self.assertNotIn('NEW empty destination folder', u1)

    def test_03_exporter_declares_refresh_and_uses_sibling_stage(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('[switch]$RefreshExisting', s)
        self.assertIn('$requestedDest=', s)
        self.assertIn('$stageDest=', s)
        self.assertIn('StreetPortableBuild-', s)
        self.assertIn('Split-Path -Parent $requestedDest', s)
        self.assertIn('$dest=$stageDest', s)

    def test_04_old_destination_is_not_destroyed_before_stage_verifies(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        verify = s.index('Exported portable payload failed immediate integrity verification')
        self.assertIn('Promote-StreetPortableStagedExport', s)
        promote = s.index('Promote-StreetPortableStagedExport', verify)
        self.assertLess(verify, promote)
        preverify = s[:verify]
        self.assertNotIn('Remove-Item -LiteralPath $requestedDest -Recurse -Force', preverify)

    def test_05_refresh_rejects_unrecognized_nonportable_directory(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('Test-StreetPortableExistingDestination', s)
        self.assertIn('REFRESH_DESTINATION_NOT_PORTABLE', s)
        self.assertIn('Refusing to replace an unrelated non-empty directory', s)

    def test_06_failed_build_cleans_only_unique_stage(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        finally_block = s[s.rindex('}finally{'):]
        self.assertIn('Remove-Item -LiteralPath $stageDest -Recurse -Force', finally_block)
        self.assertNotIn('Remove-Item -LiteralPath $requestedDest -Recurse -Force', finally_block)

    def test_07_refresh_promotion_has_rollback_restore(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn('function Promote-StreetPortableStagedExport', s)
        block = s[s.index('function Promote-StreetPortableStagedExport'):s.index('function Test-PortablePathOverlap')]
        for token in [
            'StreetPortablePrevious-',
            '[System.IO.Directory]::Move($RequestedDestination,$rollbackPath)',
            '[System.IO.Directory]::Move($StageDestination,$RequestedDestination)',
            '[System.IO.Directory]::Move($rollbackPath,$RequestedDestination)',
        ]:
            self.assertIn(token, block)

    def test_08_manifest_records_requested_final_root_not_stage_root(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        manifest = s[s.index('$manifest=[pscustomobject]'):s.index('$manifestPath=')]
        self.assertIn('exportedPortableRoot=$requestedDest', manifest)
        self.assertNotIn('exportedPortableRoot=$dest', manifest)

    def test_09_u3_distinguishes_incomplete_export_from_wrong_folder(self):
        s = text('tools/VERIFY-STREET-PORTABLE.ps1')
        self.assertIn('INCOMPLETE_PORTABLE_EXPORT', s)
        self.assertIn('NOT_A_STREET_PORTABLE_ROOT', s)
        self.assertIn('Rerun U1 using this same portable root', s)

    def test_10_staged_payload_is_rebased_to_requested_final_root(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertIn("-DestinationRoot (Join-Path $requestedDest 'StreetAdvisoryData') -Scope street", s)
        self.assertIn("-DestinationRoot (Join-Path $requestedDest 'OpenClawState') -Scope openclaw", s)
        self.assertIn("-PortableStateRoot (Join-Path $requestedDest 'OpenClawState')", s)
        self.assertIn("-PortableStreetRoot (Join-Path $requestedDest 'StreetAdvisoryData')", s)

    def test_11_no_old_empty_destination_contract_remains(self):
        s = text('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
        self.assertNotIn('Destination must be empty or absent.', s)
        self.assertNotIn('Retry to a new empty destination.', s)

if __name__ == '__main__':
    unittest.main(verbosity=2)
