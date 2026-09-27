from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]

class OvernightExportHardeningTests(unittest.TestCase):
    def test_agent_turn_uses_gateway_http(self):
        text = (ROOT / "Application" / "RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1").read_text(encoding="utf-8")
        block = re.search(r"function Invoke-ExamAgentTurn.*?(?=\nfunction Invoke-ExamSyncPreview)", text, re.S)
        self.assertIsNotNone(block)
        self.assertIn("/v1/chat/completions", block.group(0))
        self.assertIn("x-openclaw-session-key", block.group(0))
        self.assertNotIn("Invoke-ExamOpenClaw -Arguments @('agent'", block.group(0))

    def test_optional_plugins_cover_brave_and_tavily(self):
        text = (ROOT / "Application" / "RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1").read_text(encoding="utf-8")
        self.assertIn("@('exa','brave','tavily','firecrawl')", text)

    def test_manager_detour_still_requires_web_commit(self):
        text = (ROOT / "Application" / "RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1").read_text(encoding="utf-8")
        self.assertIn("a due Manager review completed first", text)
        self.assertIn("$afterWeb -gt $beforeWeb", text)

    def test_focused_quarantine_lists_new_plugins(self):
        for rel in ("START-STREET-PORTABLE.ps1", "Application/tools/START-STREET-PORTABLE.ps1"):
            text = (ROOT / rel).read_text(encoding="utf-8")
            self.assertIn("'brave','tavily'", text)

    def test_stop_detector_uses_entrypoint_patterns(self):
        text = (ROOT / "ENSURE-STREET-STOPPED.ps1").read_text(encoding="utf-8")
        self.assertIn("function Test-StreetPowerShellCommandLine", text)
        self.assertIn("Street-Advisory-Dashboard", text)
        self.assertIn("INVOKE-STREET-", text)

if __name__ == "__main__":
    unittest.main()
