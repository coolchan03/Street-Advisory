from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V217PythonTransport(unittest.TestCase):
    def test_release_is_21_7(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read('lib/ReleaseProfile.ps1'))

    def test_python_wrapper_uses_scalar_subset_argument(self):
        text = read('tools/TEST-STREET-PYTHON.ps1')
        self.assertIn("[string]$FileNamesCsv=''", text)
        self.assertNotIn('[string[]]$FileNames', text)
        self.assertIn("$FileNamesCsv -split ';'", text)
        self.assertIn('Python regression subset contains duplicate file names.', text)
        self.assertIn('Invalid Python regression file name:', text)
        self.assertIn('Requested Python regression file(s) are not packaged:', text)

    def test_superseded_transport_retest_is_not_packaged(self):
        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())
        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())

    def test_reusable_wrapper_emits_structured_json(self):
        text=read('tools/TEST-STREET-PYTHON.ps1')
        self.assertIn('JsonReportPath', text)
        self.assertIn('exitCode', text)
        self.assertIn('failCount', text)

    def test_selftest_package_launcher_contract_drops_hotfix_launcher(self):
        text=read('RUN-STREET-SELF-TEST.ps1')
        self.assertNotIn("'TEST-STREET-PYTHON-TRANSPORT.bat'", text)
        self.assertIn("'TEST-STREET-FOCUSED.bat'", text)

if __name__ == '__main__':
    unittest.main()
