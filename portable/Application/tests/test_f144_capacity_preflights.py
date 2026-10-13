"""F144 resource preflights must fail closed without touching durable state."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
UPGRADE = (ROOT / "tools" / "RUN-STREET-UPGRADE-REHEARSAL.ps1").read_text(encoding="utf-8")
CONTEXT = (ROOT / "RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1").read_text(encoding="utf-8")
PROFILE = (ROOT / "lib" / "ReleaseProfile.ps1").read_text(encoding="utf-8")


class F144CapacityPreflightTests(unittest.TestCase):
    def test_build_version_preserves_legacy_schema_identity(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.9'", PROFILE)
        self.assertIn("BuildRevision = 'F144'", PROFILE)
        self.assertIn("DisplayVersion = 'v25.9-F144'", PROFILE)

    def test_upgrade_disk_gate_precedes_scratch_creation(self):
        self.assertIn("[switch]$ReadinessOnly", UPGRADE)
        self.assertIn("[ValidateRange(8,2048)][int]$MinimumScratchFreeGB=20", UPGRADE)
        guard = UPGRADE.index("if($ReadinessOnly -or -not $spaceReady)")
        clone = UPGRADE.index("New-Item -ItemType Directory -Path $ScratchRoot")
        self.assertLess(guard, clone)
        self.assertIn("if(-not $spaceReady){exit 2}", UPGRADE[guard:clone])
        self.assertIn("if($ReadinessOnly){exit 0}", UPGRADE[guard:clone])

    def test_upgrade_receipt_does_not_claim_certification(self):
        section = UPGRADE.split("if($ReadinessOnly -or -not $spaceReady)", 1)[1].split("$ExitCode=1", 1)[0]
        self.assertIn("fullUpgradeCertified=$false", section)
        self.assertIn("sourceOriginalStateUntouched=$true", section)
        self.assertIn("scratchCreated=$false", section)
        self.assertNotIn("Clone-UpgradeDurableTree -Source", section)
        self.assertNotIn("EXPORT-STREET-PORTABLE-RUNTIME.ps1", section)

    def test_long_context_preflight_is_non_generating(self):
        self.assertIn("[switch]$ReadinessOnly", CONTEXT)
        section = CONTEXT.split("if($ReadinessOnly){", 1)[1].split("\ntry{\n    foreach($m", 1)[0]
        self.assertIn("Get-StreetDirectOllamaProcessorState", section)
        self.assertIn("actualPromptTokensVerified=0", section)
        self.assertIn("full50KCertified=$false", section)
        self.assertIn("exit 2", section)
        self.assertNotIn("Invoke-StreetAdvisoryAgentTurn", section)
        self.assertNotIn("Reset-StreetOllamaModelRunner", section)

    def test_full_certification_paths_remain_available(self):
        self.assertIn("Clone-UpgradeDurableTree -Source", UPGRADE)
        self.assertIn("EXPORT-STREET-PORTABLE-RUNTIME.ps1", UPGRADE)
        self.assertIn("Invoke-LongContextTier -Learner", CONTEXT)
        self.assertIn("practical-substantial", CONTEXT)


if __name__ == "__main__":
    unittest.main()
