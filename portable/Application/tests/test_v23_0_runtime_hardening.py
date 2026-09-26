"""Release-blocking guards for v23.0 Python/runtime and package hardening."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

def func(rel, name):
    text = read(rel)
    start = text.index('function ' + name + ' {')
    end = text.find('\nfunction ', start + 1)
    return text[start:] if end < 0 else text[start:end]

class V230RuntimeHardening(unittest.TestCase):
    def test_release_identity_is_v23_0(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read('lib/ReleaseProfile.ps1'))

    def test_python_resolution_is_runtime_proven_not_filename_guessed(self):
        body = func('lib/HostAdapter.ps1', 'Get-StreetPythonCommand')
        self.assertIn('Invoke-StreetPythonCandidateProbe', body)
        self.assertNotIn('GetFileNameWithoutExtension', body)
        self.assertNotRegex(body, r"-ieq\s*'py'")
        probe = func('lib/HostAdapter.ps1', 'Invoke-StreetPythonCandidateProbe')
        self.assertIn('Diagnostics.ProcessStartInfo', probe)
        self.assertIn('STREET_PY_EXECUTABLE=', probe)
        self.assertNotIn("@(@(),@('-3'))", body.replace(' ', ''))
        self.assertIn("foreach($probeMode in @('plain','py3'))", body)
        self.assertIn("if($probeMode -eq 'py3')", body)
        self.assertIn('WaitForExit', probe)

    def test_learning_python_discovery_delegates_to_host_adapter(self):
        body = func('lib/LearningLoop.ps1', 'Get-StreetLearningPython')
        self.assertIn('Get-StreetPythonCommand', body)
        self.assertNotIn("@('python','python3','py')", body.replace(' ', ''))

    def test_governed_learning_has_real_transport_preflight(self):
        body = func('lib/LearningEvolution.ps1', 'Test-StreetEvolutionTransport')
        self.assertIn('Invoke-StreetEvolutionRequest', body)
        self.assertIn("-Action 'snapshot'", body)
        self.assertIn('GOVERNED_LEARNING_TRANSPORT:', body)

    def test_unattended_preflights_before_first_learning_cycle(self):
        text = read('RUN-STREET-UNATTENDED.ps1')
        preflight = text.index('Test-StreetEvolutionTransport')
        cycle = text.index('Invoke-StreetLearningCycle')
        self.assertLess(preflight, cycle)
        self.assertIn('Test-StreetNonRetryableLearningFailure', text)
        self.assertIn('Stopping immediately; retry sleep is not useful', text)

    def test_deterministic_python_transport_failures_are_non_retryable(self):
        body = func('RUN-STREET-UNATTENDED.ps1', 'Test-StreetNonRetryableLearningFailure')
        for marker in ('PYTHON_PREREQUISITE:', 'GOVERNED_LEARNING_TRANSPORT:', 'Unknown option: -3'):
            self.assertIn(marker, body)

    def test_python_is_documented_as_core_managed_learning_dependency(self):
        self.assertIn('core managed-learning dependency', read('README.md'))
        host = func('lib/HostAdapter.ps1', 'Get-StreetPythonCommand')
        self.assertNotIn('No Python is needed for the existing learning loop', host)
        selftest = read('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('managed learning and PDF/textbook helpers require Python 3.10+', selftest)

    def test_user_facing_stale_v22_5_labels_removed(self):
        for rel in (
            'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat',
            'lib/PortableRuntime.ps1',
            'tools/TEST-STREET-DISCOVERY.ps1',
            'tools/TEST-STREET-NATIVE.ps1',
            'tools/TEST-STREET-WEB-DEPENDENCY.ps1',
        ):
            self.assertNotIn('v22.5', read(rel), rel)

    def test_release_package_excludes_mutable_bytecode_and_development_plan(self):
        self.assertFalse(any(ROOT.rglob('*.pyc')))
        self.assertFalse((ROOT / 'docs' / 'superpowers' / 'plans').exists())

    def test_native_evolution_test_proves_python_executable_rejects_launcher_switch(self):
        text = read('tools/TEST-STREET-EVOLUTION.ps1')
        self.assertIn('Ordinary python executable never receives launcher-only -3', text)
        self.assertIn('Invoke-StreetPythonCandidateProbe', text)
        self.assertIn("@('-3')", text)

    def test_default_operator_gate_includes_v23_runtime_hardening(self):
        text = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v23_0_runtime_hardening.py', text)
        self.assertIn('Assert-StreetExactCertificationResultSet', text)
        self.assertIn('test_v24_9_reliability_kernel.py', text)

    def test_upgrade_rehearsal_uses_central_python_resolver(self):
        body = func('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1', 'Get-CertPython')
        self.assertIn('Get-StreetPythonCommand', body)
        self.assertNotIn('resolvedBase', body)
        self.assertNotRegex(body, r"-ieq\s*'py'")

if __name__ == '__main__':
    unittest.main(verbosity=2)
