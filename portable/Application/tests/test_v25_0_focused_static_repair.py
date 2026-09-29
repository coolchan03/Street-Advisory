from pathlib import Path
import unittest
import json

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class V250FocusedStaticRepairTests(unittest.TestCase):
    def test_learning_lock_fixture_recovers_corrupt_metadata_without_leaking_lock(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('$corruptRecovered=$false', src)
        self.assertIn("Enter-StreetLearningLock -Paths $testPaths -Mode 'SelfTestCorruptRecovery'", src)
        self.assertIn('Exit-StreetLearningLock -Paths $testPaths -LockRecord $corruptLock', src)
        self.assertNotIn('$corruptRejected=$false', src)
        self.assertIn('$lockOk=($normalLockReleased -and $corruptRecovered', src)

    def test_url_once_fixture_uses_unique_directory_for_all_sidecars(self):
        src = read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn("('street-history-selftest-'+[guid]::NewGuid().ToString('N'))", src)
        self.assertIn("$historyTemp=Join-Path $historyTempRoot 'web-source-history.json'", src)
        self.assertIn('Remove-Item -LiteralPath $historyTempRoot -Recurse -Force', src)

    def test_focused_overnight_repair_collects_all_substage_failures(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('$overnightRepairFailures=New-Object', src)
        self.assertIn('OVERNIGHT_REPAIR failed domain(s):', src)
        self.assertIn('$overnightRepairFailures.ToArray()', src)

    def test_current_verification_metadata_matches_corrected_package(self):
        doc = json.loads(read('docs/VERIFICATION-v25.1.json'))
        self.assertEqual(doc['packageName'], 'Street-Advisory-Windows-v25.1-FINAL-CANDIDATE-F6-PORTABLE')
        self.assertEqual(doc['offlineVerification']['packagedRegressionPythonFiles'], 76)
        self.assertEqual(doc['offlineVerification']['directPythonUnittestCases'], 775)
        self.assertEqual(doc['offlineVerification']['v250FocusedStaticRepairTests'], 4)


if __name__ == '__main__':
    unittest.main()
