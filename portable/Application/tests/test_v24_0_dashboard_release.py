import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def read(rel): return (ROOT/rel).read_text(encoding='utf-8-sig')
class DashboardRelease(unittest.TestCase):
    def test_release_identity_is_v24(self):
        self.assertIn("$script:StreetAdvisoryReleaseVersion = '25.1'",read('lib/ReleaseProfile.ps1'))
    def test_dashboard_exposes_structured_data_and_executive_report(self):
        s=read('Street-System-Tools.ps1')
        self.assertIn('[SD] Structured financial CSV',s)
        self.assertIn('[ER] Executive brief',s)
        self.assertIn("'SD'{",s); self.assertIn('RUN-STREET-STRUCTURED-DATA.ps1',s)
        self.assertIn("'ER'{",s); self.assertIn('RUN-STREET-ADVISORY-REPORT.ps1',s)
        self.assertIn('[T] System tools',read('Street-Advisory-Dashboard.ps1'))
    def test_focused_operator_includes_v24_guards(self):
        s=read('tools/TEST-STREET-FOCUSED.ps1')
        for name in ('test_v24_0_review_routing.py','test_v24_0_runtime_diagnostics.py','test_v24_0_cleanup.py','test_v24_0_structured_finance.py','test_v24_0_advisory_reports.py','test_v24_0_methodology.py','test_v24_0_edge_lite.py','test_v24_0_dashboard_release.py','test_v24_1_audit_hardening.py','test_v24_6_reliability_kernel.py','test_v24_7_reliability_hardening.py','test_v24_8_dlr_reliability.py','test_v24_8_web_retirement_consistency.py'):
            self.assertIn(name,s)
        self.assertIn('v25.0 reliability kernel/chaos guards',s)
    def test_unattended_logs_release_identity_and_package_root(self):
        s=read('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('Controller release identity :: v',s)
        self.assertIn("' | package='",s)
    def test_overnight_title_uses_current_release(self):
        s=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')
        self.assertIn('Street Advisory v25.1',s)
    def test_upgrade_rehearsal_targets_v24(self):
        s=read('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')
        self.assertIn('v20.7 -> v25.1 UPGRADE CERTIFICATION',s)
        self.assertIn("toVersion='25.1'",s)
        self.assertIn("$release.Version -ne '25.1'",s)
if __name__=='__main__': unittest.main(verbosity=2)
