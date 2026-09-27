import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class V250ReliabilityKernel(unittest.TestCase):
    def test_release_identity_is_24_9(self):
        text = read('lib/ReleaseProfile.ps1')
        self.assertIn("$script:StreetAdvisoryReleaseVersion = '25.1'", text)

    def test_role_runner_uses_real_memory_contract_and_admission_gate(self):
        text = read('lib/RoleRunner.ps1')
        self.assertNotIn('Get-StreetMemoryHealth -StateBase', text)
        self.assertNotRegex(text, r'\$memoryHealth\.Status\b')
        self.assertIn('Wait-StreetModelResourceAdmission', text)
        self.assertIn('ResourceAdmission', text)

    def test_reliability_guard_has_bounded_resource_admission_with_hysteresis(self):
        text = read('lib/ReliabilityGuard.ps1')
        self.assertIn('function Wait-StreetModelResourceAdmission', text)
        self.assertIn('MEMORY_LOW_WARNING', text)
        self.assertIn('RESOURCE_PRESSURE_MEMORY_CRITICAL', text)
        self.assertIn('RESOURCE_PRESSURE_DISK_DEFERRED', text)
        self.assertIn('HealthySamplesRequired', text)
        self.assertIn('ReliabilityModelAdmissionWaitSeconds', text)

    def test_model_admission_covers_disk_pressure_as_well_as_memory(self):
        guard = read('lib/ReliabilityGuard.ps1')
        profile = read('lib/ReleaseProfile.ps1')
        self.assertIn('RESOURCE_PRESSURE_DISK_DEFERRED', guard)
        self.assertIn('RESOURCE_PRESSURE_DISK_CRITICAL', guard)
        self.assertIn('StorageProbe', guard)
        self.assertIn('ReliabilityDiskResumeMarginBytes', profile)

    def test_unattended_controller_treats_resource_pressure_and_state_corruption_separately(self):
        text = read('RUN-STREET-UNATTENDED.ps1')
        self.assertIn("return 'RESOURCE_PRESSURE'", text)
        self.assertIn("return 'STATE_CORRUPTION'", text)
        self.assertIn("$failureClass -eq 'RESOURCE_PRESSURE'", text)
        self.assertIn("$failureClass -eq 'STATE_CORRUPTION'", text)
        self.assertIn('resource pressure did not increment the learning failure streak', text)

    def test_focused_operator_validates_exact_python_result_identity_not_magic_count(self):
        text = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertNotIn('[int]$py.passCount -ne 19', text)
        self.assertIn('Assert-StreetExactCertificationResultSet', text)
        self.assertIn('test_v24_9_reliability_kernel.py', text)

    def test_source_gate_checks_internal_named_parameter_contracts(self):
        text = read('lib/SourceValidation.ps1')
        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', text)
        self.assertIn('Get-StreetFunctionParameterContracts', text)
        self.assertIn('Get-StreetInvalidInternalNamedParameterHazards', text)

    def test_retirement_store_can_recover_from_complete_markers_and_fails_closed(self):
        text = read('lib/WebSourceHistory.ps1')
        self.assertIn('function Get-StreetWebRetirementMarkerRecords', text)
        self.assertIn('function Restore-StreetWebRetirementLedgerFromMarkers', text)
        self.assertIn('function Get-StreetWebRetirementStatusSnapshot', text)
        self.assertIn('RETIREMENT_LEDGER_LOSS', text)
        self.assertIn('complete marker chain', text)

    def test_retirement_chaos_covers_loss_recovery_and_clean_empty_state(self):
        chaos = read('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')
        for case in (
            'retirement-missing-ledger-marker-recovery',
            'retirement-missing-middle-marker-fails-closed',
            'retirement-corrupt-marker-fails-closed',
            'retirement-valid-prefix-restores-complete-chain',
            'retirement-readable-zero-head-is-clean-empty-state',
        ):
            self.assertIn(case, chaos)

    def test_host_adapter_contains_owned_powershell_children_and_returns_scalar_process_snapshots(self):
        text = read('lib/HostAdapter.ps1')
        self.assertIn('function Get-StreetProcessScalarSnapshot', text)
        self.assertIn('function Register-StreetOwnedChildWithJobObject', text)
        self.assertIn('JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE', text)
        self.assertRegex(text, r'Start-StreetPowerShellFile[\s\S]{0,900}-ContainToParent')

    def test_high_frequency_resource_paths_do_not_directly_dereference_get_process(self):
        for rel in ('lib/ReliabilityGuard.ps1', 'lib/ControllerLock.ps1', 'Street-Advisory-Dashboard.ps1'):
            text = read(rel)
            self.assertNotRegex(text, r'\(Get-Process\s+-Id[^\r\n\)]*\)\.(?:StartTime|CPU|Path|HandleCount)', rel)

    def test_overnight_has_v24_9_hardening_and_resource_evidence(self):
        overnight = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        handoff = read('lib/OvernightHandoff.ps1')
        self.assertIn('00-V25.1-SOURCE-GATE', overnight)
        self.assertIn('04N-V25.1-RELIABILITY-CHAOS', overnight)
        self.assertIn('04P-V25.1-RUNTIME-HARDENING', overnight)
        self.assertIn('TEST-STREET-V25.1-HARDENING.ps1', overnight)
        self.assertIn('00-V25.1-SOURCE-GATE', handoff)
        self.assertIn('RESOURCE-ADMISSION', handoff)

    def test_release_profile_defines_resource_admission_policy(self):
        text = read('lib/ReleaseProfile.ps1')
        for name in (
            'ReliabilityModelAdmissionWaitSeconds',
            'ReliabilityModelAdmissionSampleSeconds',
            'ReliabilityMemoryResumeMarginBytes',
            'ReliabilityResourcePressureRetrySeconds',
        ):
            self.assertIn(name, text)

    def test_web_provider_failures_are_classified_before_circuit_registration(self):
        text = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('function Get-StreetProviderFailureClass', text)
        for token in ('RATE_LIMITED', 'TIMEOUT', 'UNAVAILABLE', 'TRANSPORT_FAILURE'):
            self.assertIn(token, text)
        self.assertRegex(text, r'Register-StreetProviderResult[\s\S]{0,240}-FailureClass \$searchFailureClass')
        self.assertRegex(text, r'Register-StreetProviderResult[\s\S]{0,240}-FailureClass \$fetchFailureClass')

    def test_workflow_status_uses_kernel_mutex_when_metadata_is_missing(self):
        text = read('lib/ControllerLock.ps1')
        self.assertIn('function Get-StreetControllerMutexProbe', text)
        self.assertIn("OwnershipSource='kernel-mutex'", text)
        self.assertIn("Mode='UNKNOWN-MUTEX-OWNER'", text)
        owner = text[text.find('function Get-StreetWorkflowLockOwner'):]
        self.assertIn('Get-StreetControllerMutexProbe -LockPath $path', owner)
        self.assertIn('[bool]$probe.Busy', owner)

    def test_support_bundle_records_runtime_versions_and_active_model_identity(self):
        text = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        for token in ('ollamaVersion', 'openClawVersion', 'activeModelProfile', 'ollamaBaseUri'):
            self.assertIn(token, text)
        self.assertIn('/api/version', text)
        self.assertIn('Get-StreetAdvisoryActiveModelProfile', text)

    def test_support_bundle_contains_live_resource_and_retirement_snapshot(self):
        text = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn(r"lib\ReliabilityGuard.ps1", text)
        self.assertIn(r"lib\WebSourceHistory.ps1", text)
        self.assertIn("RESOURCE-ADMISSION.json", text)
        self.assertIn('Get-StreetMemoryHealth', text)
        self.assertIn('Get-StreetStorageHealth', text)
        self.assertIn('Get-StreetProcessScalarSnapshot -ProcessId $PID', text)
        self.assertIn('Get-StreetWebSourceHistoryStatus', text)
        self.assertIn('resource/admission snapshot', text.lower())

    def test_endurance_exercises_real_health_paths_and_fresh_handle_samples(self):
        text = read('tools/TEST-STREET-ENDURANCE.ps1')
        self.assertIn('HealthProbeIterations', text)
        self.assertIn('Write-StreetControllerHeartbeat', text)
        self.assertIn('Get-StreetHeartbeatStatus', text)
        self.assertIn('Get-StreetWebSourceHistoryStatus', text)
        self.assertGreaterEqual(text.count('Get-StreetProcessScalarSnapshot -ProcessId $PID'), 2)
        self.assertIn('healthProbeIterations=$HealthProbeIterations', text)

    def test_readme_identifies_v24_9_web_loop_first_release(self):
        text = read('README.md')
        self.assertIn('# Street Advisory v25.1', text)
        self.assertIn('WebOnly learning loop', text)
        self.assertIn('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat', text)


    def test_source_gate_collects_inline_and_param_block_function_parameters(self):
        text = read('lib/SourceValidation.ps1')
        self.assertIn('$functionAst.Parameters', text)
        self.assertIn('$functionAst.Body.ParamBlock.Parameters', text)
        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', text)

    def test_known_v24_9_named_parameter_call_sites_match_real_contracts(self):
        lifecycle = read('lib/KnowledgeLifecycle.ps1')
        web = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertNotRegex(lifecycle, r'ConvertTo-StreetKnowledgePortableReference\s+-Value\b')
        self.assertNotRegex(web, r'Get-StreetOllamaGpuRuntimeAssessment\s+-Model\s+\$expectedModel\s+-MinimumContext\b')
        self.assertNotIn('$gpuAssessment.Detail', web)

    def test_managed_web_acceptance_property_guard_is_syntactically_closed(self):
        text = read('tools/TEST-STREET-MANAGED-WEB.ps1')
        self.assertIn(
            "[string]::IsNullOrWhiteSpace([string]$acceptedEntry.$propertyName)){throw ('Accepted web record is missing '+$propertyName+'.')}",
            text,
        )


    def test_native_hardening_proves_named_parameter_gate_accepts_inline_and_rejects_bad_calls(self):
        text = read('tools/TEST-STREET-V25.0-HARDENING.ps1')
        self.assertIn("Invoke-V250Case 'source-contract-inline-parameter-fixture'", text)
        self.assertIn('SOURCE_INVALID_NAMED_PARAMETER', text)
        self.assertIn('InlineParameterFixture', text)


    def test_ps51_source_contract_does_not_treat_progressaction_as_universal_common_parameter(self):
        text = read('lib/SourceValidation.ps1')
        common_line = next(line for line in text.splitlines() if '$commonParameters=' in line)
        self.assertNotIn("'ProgressAction'", common_line)


if __name__ == '__main__':
    unittest.main(verbosity=2)
