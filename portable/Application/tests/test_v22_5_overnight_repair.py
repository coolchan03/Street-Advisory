from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

class OvernightRepairContracts(unittest.TestCase):
    def test_unsafe_prerequisite_is_a_valid_skip_classification(self):
        s = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        m = re.search(r"ValidateSet\(([^)]*)\)\]\[string\]\$ClassificationReason", s)
        self.assertIsNotNone(m)
        self.assertIn("'UNSAFE_PREREQUISITE'", m.group(1))

    def test_web_complexity_does_not_wrap_generic_list_directly(self):
        s = text('RUN-STREET-WEB-RESEARCH.ps1')
        block = s[s.index('function Get-StreetWebResearchComplexityPlan'):s.index('function Get-FetchFailureDetail')]
        self.assertNotIn('Dimensions=@($hits)', block)
        self.assertRegex(block, r'Dimensions=@\(\$hits\s*\|\s*ForEach-Object')

    def test_static_live_screen_guard_accepts_current_same_console_runner(self):
        s = text('RUN-STREET-SELF-TEST.ps1')
        self.assertIn("$dashboardText -match 'Invoke-StreetPowerShellFile'", s)
        self.assertNotIn("$dashboardText -match 'DirectConsole'", s)

    def test_static_logging_guard_allows_operator_only_controllers(self):
        s = text('RUN-STREET-SELF-TEST.ps1')
        self.assertIn("$operatorOnlyControllers=@('RUN-STREET-REGULAR-CYCLE.ps1','RUN-STREET-SOLO-LOOP.ps1')", s)
        self.assertIn("Write-StreetOperatorLog", s)

    def test_python_regressions_run_through_result_file_helper(self):
        parent = text('tools/TEST-STREET-PYTHON.ps1')
        child = text('tools/RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')
        self.assertIn('RUN-STREET-PYTHON-REGRESSION-CHILD.ps1', parent)
        self.assertIn('resultPath', parent)
        self.assertIn('Stop-StreetPortableOwnedProcess', parent)
        self.assertNotIn('$psi.FileName=[string]$python.Path', parent)
        self.assertIn('& $PythonPath @pythonArguments', child)
        self.assertIn('$LASTEXITCODE', child)
        self.assertIn('Write-StreetJsonAtomic', child)

    def test_python_failure_summary_includes_stderr_excerpt(self):
        s = text('tools/TEST-STREET-PYTHON.ps1')
        self.assertIn('stderrExcerpt', s)
        self.assertIn('Interpreter=', s)

    def test_schema_stage_is_read_only_and_has_a_bounded_outer_ceiling(self):
        overnight = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        m = re.search(r"StageName '04C-INSTALLED-SCHEMA-POLICY'.*?-TimeoutMinutes (\d+)", overnight)
        self.assertIsNotNone(m)
        self.assertGreaterEqual(int(m.group(1)), 5)
        self.assertLessEqual(int(m.group(1)), 15)
        block = re.search(r"'Schema'\s*\{(?P<body>.*?)\n\s*\}\s*\n\s*'Portability'", focused, re.S)
        self.assertIsNotNone(block)
        self.assertNotIn('Sync-StreetAdvisoryAgentContextProfile', block.group('body'))
        self.assertIn("@('config','validate')", block.group('body'))

    def test_focused_runner_has_native_overnight_repair_stage(self):
        s = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn("'OvernightRepair'", s)
        self.assertIn("TEST-STREET-PYTHON.ps1", s)
        self.assertIn("v20_4_comprehensive_regressions.py", s)
        self.assertIn("test_v24_9_overnight_exam_repair.py", s)
        self.assertIn("TEST-STREET-SOURCE-GATE.ps1", s)
        self.assertIn("RUN-STREET-SELF-TEST.ps1", s)
        self.assertIn("TEST-STREET-DISCOVERY.ps1", s)
        self.assertIn("TEST-STREET-RELIABILITY-CHAOS.ps1", s)
        self.assertIn("TEST-STREET-ENDURANCE.ps1", s)
        self.assertIn("TEST-STREET-V25.0-HARDENING.ps1", s)
        self.assertIn("OVERNIGHT_REPAIR", s)

    def test_readme_has_exact_current_release_heading(self):
        first = text('README.md').splitlines()[0]
        self.assertEqual(first, '# Street Advisory v25.1')

if __name__ == '__main__':
    unittest.main(verbosity=2)
