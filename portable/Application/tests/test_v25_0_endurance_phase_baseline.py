from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def text(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


class V250EndurancePhaseBaselineTests(unittest.TestCase):
    def test_runtime_artifacts_are_primed_before_first_endurance_sample(self):
        src = text("tools/TEST-STREET-ENDURANCE.ps1")
        prime = src.find("ENDURANCE-PRIME")
        first_snapshot = src.find("$startSnapshot=Get-StreetProcessScalarSnapshot")
        first_loop = src.find("for($i=1;$i -le $Iterations;$i++)")
        self.assertGreaterEqual(prime, 0, "endurance must explicitly prime bounded runtime artifacts")
        self.assertGreater(first_snapshot, prime, "runtime priming must precede the baseline process snapshot")
        self.assertGreater(first_loop, prime, "runtime priming must precede the first sampled workload loop")
        prefix = src[:first_snapshot]
        self.assertIn("Write-StreetControllerHeartbeat", prefix)
        self.assertIn("Get-StreetHeartbeatStatus", prefix)

    def test_endurance_repair_stage_remains_narrow_and_available(self):
        ps = text("tools/TEST-STREET-FOCUSED.ps1")
        self.assertIn("'EnduranceRepair'", ps)
        block = ps[ps.find("'EnduranceRepair' {"):ps.find("'OvernightRepair' {")]
        self.assertIn("TEST-STREET-SOURCE-GATE.ps1", block)
        self.assertIn("TEST-STREET-ENDURANCE.ps1", block)
        for forbidden in (
            "RUN-STREET-SELF-TEST.ps1",
            "TEST-STREET-RELIABILITY-CHAOS.ps1",
            "TEST-STREET-DISCOVERY.ps1",
            "TEST-STREET-V25.0-HARDENING.ps1",
        ):
            self.assertNotIn(forbidden, block)


if __name__ == "__main__":
    unittest.main()
