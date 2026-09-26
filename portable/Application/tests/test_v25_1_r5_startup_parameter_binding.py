from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


def function_block(src, name):
    m = re.search(rf'(?ims)^function\s+{re.escape(name)}\b[^{{]*\{{(?P<body>.*?)(?=^function\s+|\Z)', src)
    return None if not m else m.group('body')


class V251R5StartupParameterBindingTests(unittest.TestCase):
    def test_package_identity_preserves_v251_r5_or_newer_lineage(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        revision = manifest['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 5)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_runtime_does_not_pass_undeclared_contain_to_parent_parameter(self):
        host = text('lib/HostAdapter.ps1')
        helper = function_block(host, 'Start-StreetPowerShellFile')
        self.assertIsNotNone(helper)
        self.assertNotRegex(helper.split(')', 1)[0], r'\$ContainToParent\b')

        runtime = text('lib/RuntimeTelemetry.ps1')
        for line in runtime.splitlines():
            if 'Start-StreetPowerShellFile' in line:
                self.assertNotIn('-ContainToParent', line)

    def test_powershell_file_helper_still_contains_children_in_job_object(self):
        host = text('lib/HostAdapter.ps1')
        helper = function_block(host, 'Start-StreetPowerShellFile')
        self.assertIsNotNone(helper)
        self.assertIn('Start-StreetHostProcess', helper)
        self.assertIn('-ContainToParent', helper)

    def test_source_gate_keeps_internal_named_parameter_validation(self):
        source = text('lib/SourceValidation.ps1')
        self.assertIn('Get-StreetInvalidInternalNamedParameterHazards', source)
        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', source)
        self.assertIn('Get-StreetFunctionParameterContracts', source)

    def test_windows_hardening_checks_helper_containment_not_invalid_call_parameter(self):
        hardening = text('tools/TEST-STREET-V25.1-HARDENING.ps1')
        self.assertIn('Start-StreetPowerShellFile', hardening)
        self.assertIn('Start-StreetHostProcess', hardening)
        self.assertIn('-ContainToParent', hardening)
        self.assertNotRegex(hardening, r"\$runtime\s*-match\s*'Start-StreetPowerShellFile\[\^\\r\\n\]\*-ContainToParent'")

    def test_default_focused_gate_runs_r5_regression(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v25_1_r5_startup_parameter_binding.py', focused)
        self.assertIn('test_v25_1_r4_cleanup_escape.py', focused)

    def test_readme_describes_r5_as_startup_parameter_binding_hotfix(self):
        readme = text('README.md')
        self.assertIn('v25.1 R5', readme)
        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', readme)
        self.assertIn('Start-StreetPowerShellFile', readme)


if __name__ == '__main__':
    unittest.main()
