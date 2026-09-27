from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V218PythonProcess(unittest.TestCase):
    def test_release_is_21_8(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read('lib/ReleaseProfile.ps1'))

    def test_python_wrapper_uses_result_file_helper_not_direct_process_exit(self):
        parent = read('tools/TEST-STREET-PYTHON.ps1')
        child = read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')
        self.assertIn('Start-StreetPowerShellFile', parent)
        self.assertIn('Stop-StreetPortableOwnedProcess', parent)
        self.assertIn('Assert-StreetPythonChildResult', parent)
        self.assertIn('ExpectedRequestId', parent)
        self.assertNotIn('$psi.FileName=[string]$python.Path', parent)
        self.assertIn('& $PythonPath @pythonArguments', child)
        self.assertIn('$LASTEXITCODE', child)

    def test_python_wrapper_preserves_both_streams_and_bounded_wait(self):
        parent = read('tools/TEST-STREET-PYTHON.ps1')
        child = read('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')
        self.assertIn('$proc.WaitForExit(120000)', parent)
        self.assertIn('stdoutPath', parent)
        self.assertIn('stderrPath', parent)
        self.assertIn('1> $nativeStdout 2> $nativeStderr', child)
        self.assertIn('Write-StreetUtf8NoBom -Path $stdoutPath', child)
        self.assertIn('Write-StreetUtf8NoBom -Path $stderrPath', child)

    def test_one_time_transport_retest_is_removed_after_fix(self):
        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())
        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())

if __name__ == '__main__':
    unittest.main()
