from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class V251R2MemoryContinuityTests(unittest.TestCase):
    def test_package_identity_preserves_v251_r2_or_newer_lineage(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        revision = manifest['certificationPackageRevision']
        match = re.fullmatch(r'OVERNIGHT-READY-R(\d+)', revision)
        final_match = re.fullmatch(r'FINAL-CANDIDATE-F(\d+)(?:-[A-Z0-9-]+)?', revision)
        self.assertTrue(match is not None or final_match is not None)
        if match is not None:
            self.assertGreaterEqual(int(match.group(1)), 2)
        else:
            self.assertGreaterEqual(int(final_match.group(1)), 1)

    def test_low_memory_is_warning_only_for_model_admission(self):
        guard = text('lib/ReliabilityGuard.ps1')
        block = guard[guard.index('function Wait-StreetModelResourceAdmission'):guard.index('function Get-StreetMonotonicSeconds')]
        self.assertIn("MEMORY_LOW_WARNING", block)
        self.assertIn('Admitted=$true', block)
        self.assertNotRegex(block, r"memoryClass\s*-eq\s*'LOW'\s*-or\s*\$diskClass\s*-eq\s*'LOW'")
        self.assertNotIn('RESOURCE_PRESSURE_MEMORY_DEFERRED', block)
        self.assertIn("$diskClass -eq 'LOW'", block)

    def test_only_extreme_memory_is_critical(self):
        profile = text('lib/ReleaseProfile.ps1')
        guard = text('lib/ReliabilityGuard.ps1')
        self.assertIn('ReliabilityMemoryCriticalBytes = 268435456', profile)
        self.assertIn('ReliabilityMemoryCriticalPercent = 2', profile)
        self.assertIn('$criticalCap=[long](256MB)', guard)

    def test_role_runner_downshifts_50k_to_standard_context_on_low_memory(self):
        role = text('lib/RoleRunner.ps1')
        self.assertIn('MEMORY_LOW_CONTEXT_DOWNSHIFT', role)
        self.assertRegex(role, r"memory.*Classification.*LOW[\s\S]{0,1600}AdaptiveStandardContextTokens")
        fallback = re.search(r"elseif\(Get-Command Get-StreetMemoryHealth[\s\S]{0,1400}?\n\s*\}", role)
        self.assertIsNotNone(fallback)
        self.assertNotIn('RESOURCE_PRESSURE_MEMORY_DEFERRED', fallback.group(0))

    def test_solo_web_and_pdf_resource_pressure_never_increment_failure_streak(self):
        solo = text('RUN-STREET-SOLO-LOOP.ps1')
        self.assertIn('Test-StreetTransientResourcePressureMessage', solo)
        branches = [m.start() for m in re.finditer(r"if\(Test-StreetTransientResourcePressureMessage", solo)]
        self.assertGreaterEqual(len(branches), 2)
        failure_increments = [m.start() for m in re.finditer(r'\$failures\+\+', solo)]
        self.assertGreaterEqual(len(failure_increments), 2)
        for start in branches[:2]:
            next_failure = next(pos for pos in failure_increments if pos > start)
            branch = solo[start:next_failure]
            self.assertIn('without incrementing consecutiveFailures', branch)
            self.assertIn('continue', branch)
            # The resource-pressure branch must leave the iteration before the next failure increment.
            self.assertLess(branch.index('continue'), len(branch))

    def test_transient_resource_pressure_classifier_covers_memory_and_disk(self):
        guard = text('lib/ReliabilityGuard.ps1')
        self.assertIn('function Test-StreetTransientResourcePressureMessage', guard)
        helper = guard[guard.index('function Test-StreetTransientResourcePressureMessage'):guard.index('function Get-StreetMonotonicSeconds')]
        for token in ('RESOURCE_PRESSURE_MEMORY_CRITICAL', 'RESOURCE_PRESSURE_DISK_CRITICAL', 'RESOURCE_PRESSURE_DISK_DEFERRED'):
            self.assertIn(token, helper)

    def test_web_preflight_does_not_refuse_warning_level_memory(self):
        web = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn("if([string]$memoryHealth.Classification -eq 'LOW'){Add-ResultRow", web)
        self.assertNotIn('optional extended-context work should be avoided.', web)
        self.assertIn('model work will continue; extended turns may downshift to standard context.', web)

    def test_v251_hardening_tests_memory_continuity_policy(self):
        hardening = text('tools/TEST-STREET-V25.1-HARDENING.ps1')
        for case in (
            'resource-admission-low-memory-continues',
            'resource-admission-extreme-memory-pauses',
            'solo-resource-pressure-does-not-poison-failure-streak',
            'low-memory-context-downshift-contract',
        ):
            self.assertIn(case, hardening)

    def test_focused_gate_runs_r2_memory_regression(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        bat = text('TEST-STREET-FOCUSED.bat')
        self.assertIn('test_v25_1_r2_memory_continuity.py', focused)
        self.assertIn('-Stage FinalCandidateFast', bat)
        fast=focused[focused.index("'FinalCandidateFast' {"):focused.index("'V251OvernightRepair' {")]
        self.assertIn('test_v25_1_r2_memory_continuity.py', fast)


if __name__ == '__main__':
    unittest.main()
