from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class V251R7DashboardReportCountsTests(unittest.TestCase):
    def test_package_identity_is_v251_r7(self):
        manifest = json.loads(text('PACKAGE-MANIFEST.json'))
        self.assertEqual(manifest['version'], '25.1')
        self.assertIn('FINAL-CANDIDATE', manifest['packageName'])
        self.assertIn('FINAL-CANDIDATE', manifest['certificationPackageRevision'])

    def test_operator_workload_accepts_street_workspace_for_solo_backlog_accounting(self):
        src = text('lib/OperatorWorkload.ps1')
        self.assertIn("[AllowEmptyString()][string]$StreetWorkspace=''", src)
        self.assertIn('Get-StreetLegacyReviewPaths', src)
        self.assertIn('Read-StreetLegacyReviewState', src)

    def test_solo_reports_are_identified_by_durable_source_run_identity(self):
        src = text('lib/OperatorWorkload.ps1')
        self.assertIn('sourceRunId', src)
        self.assertIn('SoloWebProduced', src)
        self.assertRegex(src, r"sourceRunId[^\r\n]*IsNullOrWhiteSpace|IsNullOrWhiteSpace[^\r\n]*sourceRunId")

    def test_total_web_reports_add_managed_and_solo_reports(self):
        src = text('lib/OperatorWorkload.ps1')
        self.assertIn('TotalWebProduced', src)
        self.assertRegex(src, r"TotalWebProduced\s*=\s*\$totalWebProduced")
        self.assertRegex(src, r"\$totalWebProduced\s*=\s*\[int\]\$State\.webCycleCount\s*\+\s*\$soloWebProduced")

    def test_learner_produced_is_true_total_not_managed_duplicate(self):
        src = text('lib/OperatorWorkload.ps1')
        self.assertRegex(src, r"\$learnerProduced\s*=\s*\[int\]\$State\.documentSectionCount\s*\+\s*\$totalWebProduced")

    def test_dashboard_passes_workspace_to_workload_counter(self):
        src = text('Street-Advisory-Dashboard.ps1')
        self.assertIn('Get-StreetOperatorWorkloadStatus -Paths $Paths -State $state -StreetWorkspace $StreetWorkspace', src)

    def test_dashboard_keeps_managed_counter_and_adds_total_report_row(self):
        src = text('Street-Advisory-Dashboard.ps1')
        self.assertIn("-Label 'MANAGED'", src)
        self.assertIn("-Label 'REPORTS'", src)
        self.assertIn('$workload.TotalWebProduced', src)
        self.assertIn('$workload.SoloWebProduced', src)

    def test_learning_status_labels_managed_and_total_web_separately(self):
        src = text('Street-Advisory-Dashboard.ps1')
        self.assertIn('Managed web cycles', src)
        self.assertIn('Street-only web reports', src)
        self.assertIn('Total web reports', src)

    def test_focused_gate_runs_r7_regression(self):
        focused = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v25_1_r7_dashboard_report_counts.py', focused)
        self.assertIn('test_v25_1_r6_semantic_rejection_continuity.py', focused)

    def test_readme_describes_dashboard_total_report_fix(self):
        readme = text('README.md')
        self.assertIn('v25.1 R7', readme)
        self.assertIn('dashboard', readme.lower())
        self.assertIn('solo', readme.lower())
        self.assertIn('total', readme.lower())


if __name__ == '__main__':
    unittest.main()
