import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    path = ROOT / rel
    return path.read_text(encoding='utf-8', errors='replace') if path.is_file() else ''


class FinalCandidateOperatorShell(unittest.TestCase):
    def test_three_operator_launchers_exist(self):
        for rel in (
            'START-STREET-ADVISORY.bat',
            'STREET-SYSTEM-TOOLS.bat',
            'STREET-PORTABLE.bat',
            'Street-System-Tools.ps1',
            'Street-Portable-Dashboard.ps1',
        ):
            self.assertTrue((ROOT / rel).is_file(), rel)

    def test_learning_dashboard_is_learning_focused(self):
        text = read('Street-Advisory-Dashboard.ps1')
        start = text.index("Write-DashboardGridRow -Label 'AGENT'")
        menu = text[start:text.index("while($true){", start)]
        self.assertIn('[T] System tools', menu)
        self.assertIn('[X] Portable / transfer', menu)
        for forbidden in ('[MQ]', '[MR]', '[RP]', '[O] Repair', '[PV]', '[PS]', '[KS]', '[HW]', '[EV]', '[SD]', '[ER]', '[FB]', '[D] Diagnostics', '[T] Broad system test'):
            self.assertNotIn(forbidden, menu, forbidden)

    def test_operator_surfaces_use_generic_role_names(self):
        dashboard = read('Street-Advisory-Dashboard.ps1')
        start = dashboard.index("Write-DashboardGridRow -Label 'AGENT'")
        menu = dashboard[start:dashboard.index("while($true){", start)]
        self.assertIn('Learner', menu)
        self.assertIn('Judge', menu)
        self.assertIn('Manager', menu)
        self.assertNotIn('Louis', menu)
        self.assertNotIn('Caine', menu)
        portable = read('Street-Portable-Dashboard.ps1')
        system = read('Street-System-Tools.ps1')
        for text in (portable, system):
            self.assertNotRegex(text, r"Write-Host[^\n]*(?:Louis|Caine)")

    def test_portable_settings_seed_pi_target(self):
        text = read('Street-Portable-Dashboard.ps1')
        self.assertIn('100.96.212.65', text)
        self.assertIn('portable-settings.json', text)

    def test_default_focused_gate_is_non_live(self):
        text = read('tools/TEST-STREET-FOCUSED.ps1')
        header = text[:2500]
        self.assertRegex(header, r"Stage=@\('FinalCandidateFast'\)")
        block = re.search(r"'FinalCandidateFast'\s*\{(?P<body>.*?)\n\s*'V251OvernightRepair'\s*\{", text, re.S)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('TEST-STREET-OPERATOR.ps1', body)
        self.assertIn('TEST-STREET-EVOLUTION.ps1', body)
        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', body)
        self.assertIn('TEST-STREET-V25.1-HARDENING.ps1', body)
        self.assertIn('test_v25_1_final_candidate_operator_shell.py', body)
        for forbidden in ('ForceLiveChecks', 'TEST-STREET-MANAGED-WEB.ps1', 'LIVE-CHAT-RETEST', 'LONG-CONTEXT', 'RUN-STREET-SUPER-COMPREHENSIVE'):
            self.assertNotIn(forbidden, body)

    def test_live_focused_is_explicit_separate_launcher(self):
        bat = read('TEST-STREET-LIVE-FOCUSED.bat')
        self.assertIn('V251OvernightRepair', bat)
        default_bat = read('TEST-STREET-FOCUSED.bat')
        self.assertIn('FinalCandidateFast', default_bat)
        self.assertNotIn('V251OvernightRepair', default_bat)

    def test_console_hotkeys_include_pause(self):
        telemetry = read('lib/RuntimeTelemetry.ps1')
        func = telemetry[telemetry.index('function Read-StreetConsoleControlHotkey'):telemetry.index('function Clear-StreetConsoleInputBuffer')]
        self.assertIn("return 'PAUSE'", func)
        self.assertIn('[ConsoleKey]::P', func)

    def test_dashboard_supervises_child_for_entire_lifetime(self):
        dashboard = read('Street-Advisory-Dashboard.ps1')
        func = dashboard[dashboard.index('function Invoke-LocalPowerShellFile'):dashboard.index('function Show-StreetDashboardPrimaryLog')]
        self.assertIn('-SuperviseControls', func)
        host = read('lib/HostAdapter.ps1')
        invoke = host[host.index('function Invoke-StreetPowerShellFile'):host.index('function ConvertTo-StreetNativeArgument')]
        self.assertIn('[switch]$SuperviseControls', invoke)
        self.assertRegex(invoke, r'while\s*\(-not\s*\[bool\]\$child\.HasExited\)')
        self.assertIn('Read-StreetConsoleControlHotkey', invoke)

    def test_runtime_screen_has_workflow_elapsed_and_last_progress(self):
        telemetry = read('lib/RuntimeTelemetry.ps1')
        screen = telemetry[telemetry.index('function Show-StreetRuntimeLiveScreen'):telemetry.index('function Get-StreetActiveTurnStopRequest')]
        self.assertIn('Workflow', screen)
        self.assertIn('Last progress', screen)
        self.assertIn('workflow elapsed', screen.lower())

    def test_runtime_activity_uses_generic_role_names(self):
        telemetry = read('lib/RuntimeTelemetry.ps1')
        func = telemetry[telemetry.index('function Get-StreetRuntimeActivityInfo'):telemetry.index('function Read-StreetRuntimeHistory')]
        for old in ('Street is', 'Louis is', 'Caine is', 'Street web', 'Street/Louis', 'Street -> Louis'):
            self.assertNotIn(old, func)
        for generic in ('Learner is', 'Judge is', 'Manager is'):
            self.assertIn(generic, func)

    def test_startup_repaired_items_are_not_presented_as_warnings(self):
        dashboard = read('Street-Advisory-Dashboard.ps1')
        self.assertIn('$StartupRepairs=@()', dashboard)
        self.assertIn('STARTUP SELF-REPAIR:', dashboard)
        for repaired in ('Archived ', 'Removed definite orphan llama-server PID(s)', 'efficiency policy was updated and validated'):
            line = next((line for line in dashboard.splitlines() if repaired in line), '')
            self.assertTrue(line, repaired)
            self.assertIn('$StartupRepairs+=', line)
            self.assertNotIn('$StartupWarnings+=', line)

    def test_source_exhaustion_publishes_rotation_progress(self):
        solo = read('RUN-STREET-SOLO-LOOP.ps1')
        self.assertIn('Selecting replacement question after source exhaustion', solo)
        self.assertIn('Replacement question selected', solo)
        self.assertIn('next search in', solo.lower())
        unattended = read('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('SOURCE_LIMITED cooldown', unattended)
        self.assertIn('nextCycleInSeconds', unattended)

    def test_heartbeat_idle_is_not_called_stale(self):
        reliability = read('lib/ReliabilityGuard.ps1')
        func = reliability[reliability.index('function Get-StreetHeartbeatStatus'):reliability.index('function Get-StreetTimeDiscontinuity')]
        self.assertIn("Status='IDLE'", func)
        dashboard = read('Street-Advisory-Dashboard.ps1')
        self.assertNotIn("'T Health: '+", dashboard)
        self.assertIn('System test:', dashboard)

    def test_terminal_report_viewer_is_default(self):
        self.assertTrue((ROOT / 'lib/TerminalReportViewer.ps1').is_file())
        viewer = read('lib/TerminalReportViewer.ps1')
        self.assertIn('function Show-StreetTerminalReport', viewer)
        self.assertIn('Open externally', viewer)
        dashboard = read('Street-Advisory-Dashboard.ps1')
        self.assertIn('Show-StreetTerminalReport', dashboard)

    def test_release_identity_marks_final_candidate(self):
        manifest = json.loads(read('PACKAGE-MANIFEST.json'))
        package = str(manifest.get('package', ''))
        revision = str(manifest.get('revision', ''))
        self.assertIn('FINAL-CANDIDATE', package)
        self.assertIn('FINAL-CANDIDATE', revision)


if __name__ == '__main__':
    unittest.main()
