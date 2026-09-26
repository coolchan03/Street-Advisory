from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def function_block(src, name):
    match = re.search(
        rf'(?ims)^function\s+{re.escape(name)}\b[^{{]*\{{(?P<body>.*?)(?=^function\s+|\Z)',
        src,
    )
    return None if match is None else match.group('body')


class LiveStatusConsoleRepairTests(unittest.TestCase):
    def test_interactive_dashboard_child_inherits_console_without_stdout_pipeline(self):
        src = read('lib/HostAdapter.ps1')
        body = function_block(src, 'Invoke-StreetPowerShellFile')
        self.assertIsNotNone(body)

        # Normal interactive dashboard children must not be launched through the
        # PowerShell object pipeline: that makes Console.IsOutputRedirected true
        # in the child and forces RuntimeTelemetry into the scrolling AI STATUS
        # fallback instead of the single refreshed live screen.
        self.assertIn('[Console]::IsOutputRedirected', body)
        self.assertIn('[Console]::IsInputRedirected', body)
        self.assertIn('System.Diagnostics.ProcessStartInfo', body)
        self.assertIn('System.Diagnostics.Process', body)
        self.assertIn('$psi.UseShellExecute=$false', body)
        self.assertIn('$psi.CreateNoWindow=$false', body)
        self.assertIn('$psi.RedirectStandardInput=$false', body)
        self.assertIn('$psi.RedirectStandardOutput=$false', body)
        self.assertIn('$psi.RedirectStandardError=$false', body)
        self.assertIn('$child.WaitForExit()', body)
        self.assertIn('$child.ExitCode', body)

        # The old best-effort pipeline remains allowed only as the noninteractive
        # fallback. The interactive branch must appear before it.
        interactive_start = body.find('System.Diagnostics.ProcessStartInfo')
        fallback_pipe = body.find('2>&1 | ForEach-Object')
        self.assertGreaterEqual(fallback_pipe, 0)
        self.assertLess(interactive_start, fallback_pipe)

    def test_runtime_screen_still_redraws_and_line_mode_is_redirect_only_fallback(self):
        src = read('lib/RuntimeTelemetry.ps1')
        predicate = function_block(src, 'Test-StreetRuntimeInteractiveScreen')
        screen = function_block(src, 'Show-StreetRuntimeLiveScreen')
        line = function_block(src, 'Write-StreetRuntimeConsoleLine')
        self.assertIsNotNone(predicate)
        self.assertIsNotNone(screen)
        self.assertIsNotNone(line)
        self.assertIn('[Console]::IsOutputRedirected', predicate)
        self.assertIn('Clear-Host', screen)
        self.assertIn('Show-StreetRuntimeLiveScreen -Record $Record -Prefix $Prefix;return', line)
        self.assertIn("$Prefix='AI STATUS'", line)

    def test_focused_console_repair_runs_live_status_regression(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn("'SlProcessConsoleRepair'", src)
        self.assertIn('test_v25_0_live_status_console_repair.py', src)

    def test_full_operator_regression_set_keeps_live_status_repair(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        start = src.index("'Operator' {")
        end = src.index("'Evolution' {", start)
        operator_block = src[start:end]
        self.assertIn('test_v25_0_live_status_console_repair.py', operator_block)


if __name__ == '__main__':
    unittest.main(verbosity=2)
