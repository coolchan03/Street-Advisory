"""Regression contracts for v23.0 operator workload and OpenClaw chat UI."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
def read(rel): return (ROOT / rel).read_text(encoding='utf-8-sig')
def func(rel, name):
    text=read(rel)
    start=text.index('function '+name+' {')
    end=text.find('\nfunction ', start+1)
    return text[start:] if end < 0 else text[start:end]

class OperatorChatWorkload(unittest.TestCase):
    def test_operator_workload_library_exists_and_is_read_only(self):
        self.assertTrue((ROOT/'lib/OperatorWorkload.ps1').is_file())
        body=func('lib/OperatorWorkload.ps1','Get-StreetOperatorWorkloadStatus')
        self.assertIn('Get-StreetPendingWebWork',body)
        self.assertIn('Get-StreetEvolutionSnapshot',body)
        self.assertIn("'learner-complete'",body)
        self.assertIn("'awaiting-louis'",body)
        self.assertIn("'awaiting-louis-recheck'",body)
        self.assertIn("'awaiting-judge'",body)
        self.assertIn("'awaiting-manager'",body)
        self.assertNotIn('Save-StreetLearningState',body)
        self.assertNotIn('Invoke-StreetAdvisoryAgentTurn',body)

    def test_manager_waiting_is_not_reports_minus_manager_reviews(self):
        body=func('lib/OperatorWorkload.ps1','Get-StreetOperatorWorkloadStatus')
        self.assertNotRegex(body,r'LearnerProduced\s*-\s*ManagerReviewed')
        self.assertNotRegex(body,r'webCycleCount\s*-\s*managerReviewCount')
        self.assertIn('ManagerWaiting',body)
        self.assertIn('peerNoteId',body)

    def test_dashboard_shows_workload_and_chat_entries(self):
        dash=read('Street-Advisory-Dashboard.ps1')
        self.assertIn("-Label 'WORKLOAD'",dash)
        self.assertIn("-Label 'Q BANK'",dash)
        self.assertIn('[AC] Agent chat',dash)
        self.assertIn('[OC] Open OpenClaw',dash)
        self.assertIn("'AC'{",dash)
        self.assertIn("'OC'{",dash)
        self.assertIn('Show-StreetAgentChatMenu',dash)
        self.assertIn('Open-StreetOpenClawDashboard',dash)

    def test_openclaw_dashboard_uses_json_machine_interface(self):
        body=func('lib/HostAdapter.ps1','Get-StreetOpenClawDashboardConnection')
        self.assertIn("'dashboard'",body)
        self.assertIn("'--json'",body)
        self.assertIn('browserUrl',body)
        self.assertIn('ConvertFrom-Json',body)
        self.assertIn('WaitForExit',body)
        self.assertIn('ExitCode',body)
        self.assertIn("'^https?$'",body)
        self.assertNotIn('18789',body)

    def test_openclaw_web_handoff_can_target_agent_chat_without_hardcoded_origin(self):
        body=func('lib/HostAdapter.ps1','Open-StreetOpenClawDashboard')
        self.assertIn('[string]$AgentId',body)
        self.assertIn('/chat/',body)
        self.assertIn('EscapeDataString',body)
        self.assertIn('browserUrl',body)
        self.assertNotIn('127.0.0.1:18789',body)

    def test_openclaw_web_handoff_does_not_log_browser_secret(self):
        body=func('lib/HostAdapter.ps1','Open-StreetOpenClawDashboard')
        self.assertIn('Open-StreetHostUri',body)
        self.assertNotIn('Write-StreetOperatorLog',body)
        self.assertNotIn('browserUrl)',body.replace('[string]$connection.browserUrl',''))

    def test_chat_menu_preserves_existing_terminal_personality_path(self):
        body=func('Street-Advisory-Dashboard.ps1','Show-StreetAgentChatMenu')
        self.assertIn('Invoke-Chat',body)
        self.assertIn('Open-StreetOpenClawDashboard',body)
        for role in ('Learner','Judge','Manager'):
            self.assertIn(role,body)

    def test_release_identity_is_v22_9(self):
        release=read('lib/ReleaseProfile.ps1')
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'",release)

    def test_focused_operator_stage_is_offline_and_wired(self):
        self.assertTrue((ROOT/'tools/TEST-STREET-OPERATOR.ps1').is_file())
        focused=read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn("'Operator'",focused)
        self.assertIn("[string[]]$Stage=@('FinalCandidateFast')",focused)
        self.assertIn('TEST-STREET-OPERATOR.ps1',focused)
        self.assertIn('test_v22_9_operator_chat_workload.py',focused)

    def test_context_and_model_defaults_unchanged(self):
        release=read('lib/ReleaseProfile.ps1')
        for key,val in [('AdaptiveStandardContextTokens',32000),('PreferredContextTokens',50000)]:
            self.assertRegex(release,rf'\b{key}\s*=\s*{val}\b')
        model=read('data/model-profile.default.json')
        self.assertNotIn('temperature',model.lower())
        self.assertNotIn('top_p',model.lower())

    def test_changed_runtime_paths_avoid_args_automatic_variable_assignments(self):
        for rel in ('Street-Advisory-Dashboard.ps1','RUN-STREET-WEB-RESEARCH.ps1','tools/RUN-STREET-UPGRADE-REHEARSAL.ps1'):
            self.assertNotRegex(read(rel), r'(?im)^\s*\$args\s*=', rel)

    def test_upgrade_rehearsal_uses_central_runtime_proven_python_resolver(self):
        body=func('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1','Get-CertPython')
        self.assertIn('Get-StreetPythonCommand', body)
        self.assertNotIn('resolvedBase', body)
        self.assertNotRegex(body, r"-ieq\s*'py'")

    def test_dashboard_manual_review_wording_uses_neutral_role_names(self):
        text=read('Street-Advisory-Dashboard.ps1')
        for phrase in ('Louis review failed','Caine review failed','Caine may independently review','-> Louis chain','/Louis chain'):
            self.assertNotIn(phrase, text)

    def test_public_openclaw_handoff_result_does_not_return_bootstrap_url(self):
        body=func('lib/HostAdapter.ps1','Open-StreetOpenClawDashboard')
        self.assertNotIn('Connection=$connection', body)
        self.assertNotRegex(body, r'return[^\n]*browserUrl')

    def test_openclaw_discovery_errors_do_not_echo_cli_stderr_urls_or_tokens(self):
        body=func('lib/HostAdapter.ps1','Get-StreetOpenClawDashboardConnection')
        self.assertNotIn("+$stderr.Trim()", body.replace(' ',''))
        self.assertIn('OpenClaw dashboard exited', body)

if __name__=='__main__': unittest.main(verbosity=2)
