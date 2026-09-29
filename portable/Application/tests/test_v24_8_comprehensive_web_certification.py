import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

class V248ComprehensiveWebCertificationTests(unittest.TestCase):
    def test_overnight_coverage_ledger_uses_current_release_stage_names(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        release = read('lib/ReleaseProfile.ps1')
        match = re.search(r"\$script:StreetAdvisoryReleaseVersion\s*=\s*'([^']+)'", release)
        self.assertIsNotNone(match)
        escaped = match.group(1).replace('.', r'\.')
        block = src[src.index('function Get-OvernightCoverageRequirements'):src.index('function Get-OvernightCoverageLedger')]
        for suffix in ('SOURCE-GATE','RELIABILITY-CHAOS','ACCELERATED-ENDURANCE','RUNTIME-HARDENING'):
            prefix = '00' if suffix == 'SOURCE-GATE' else {'RELIABILITY-CHAOS':'04N','ACCELERATED-ENDURANCE':'04O','RUNTIME-HARDENING':'04P'}[suffix]
            self.assertIn(f'{prefix}-V{escaped}-{suffix}', block)

    def test_managed_web_certification_validates_full_accepted_artifact_chain(self):
        src = read('tools/TEST-STREET-MANAGED-WEB.ps1')
        required_tokens = (
            'Accepted report artifact chain',
            'Exact source provenance chain',
            'Judge artifact and decision',
            'Accepted knowledge durability',
            'Manager artifact when due',
            'Get-StreetWebSourceAuditUrls',
            'streetRecordPath',
            'louisRecordPath',
            'sourceManifestPath',
            'sourceUrlsPath',
            'capsuleId',
            'accepted-work',
            'catalog/web',
            'CAINE-MANAGER-',
        )
        for token in required_tokens:
            self.assertIn(token, src)

    def test_managed_web_certification_emits_diagnostic_evidence_bundle(self):
        src = read('tools/TEST-STREET-MANAGED-WEB.ps1')
        self.assertIn('EVIDENCE-BUNDLE', src)
        self.assertIn('evidenceBundlePath', src)
        self.assertIn('FINAL-STREET-WEB-REPORT', src)
        self.assertIn('louis-review', src)
        self.assertIn('manager-review', src)

    def test_overnight_support_bundle_includes_managed_web_evidence(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        block = src[src.index('function Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]
        self.assertIn('managed-web-evidence', block)
        self.assertIn('EVIDENCE-BUNDLE', block)
        self.assertIn('managed-web-certification', block)

    def test_support_bundle_prioritizes_certifying_managed_web_pass_evidence(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        block = src[src.index('function Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]
        self.assertIn('structuredResultPath', block)
        self.assertIn('evidenceBundlePath', block)
        self.assertIn("status -eq 'PASS'", block)
        self.assertIn('ManagedWebPriority', block)

    def test_coverage_ledger_requires_web_report_artifact_and_acceptance_durability(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        block = src[src.index('function Get-OvernightCoverageRequirements'):src.index('function Get-OvernightCoverageLedger')]
        self.assertIn("id='web-report-artifact-chain'", block)
        self.assertIn("id='web-acceptance-durability'", block)
        self.assertGreaterEqual(block.count("^05B-MANAGED-WEBONLY-END-TO-END$"), 3)

    def test_support_zip_is_single_upload_handoff_with_summaries(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        block = src[src.index('function Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]
        self.assertIn("@('SUMMARY.txt','SUMMARY.json')", block)
        self.assertIn('$summarySource=Join-Path $script:RunRoot $summaryName', block)
        self.assertIn('Copy-Item -LiteralPath $summarySource', block)
        self.assertIn('Upload only SUPPORT-BUNDLE.zip', block)

    def test_final_and_aborted_summaries_exist_before_final_support_bundle_build(self):
        src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        final = src[src.index('function Write-OvernightFinalSummary'):src.index('function Show-OvernightExamReport')]
        self.assertIn('[switch]$FinalizeSupportBundle', final)
        self.assertLess(final.index("Join-Path $script:RunRoot 'SUMMARY.txt';Write-StreetUtf8NoBom"),
                        final.index('if($FinalizeSupportBundle)'))
        self.assertIn('Write-OvernightFinalSummary -FinalizeSupportBundle', src)
        aborted = src[src.index('function Complete-OvernightAbortedRun'):src.index('if($HarnessLibraryMode){return}')]
        self.assertLess(aborted.index("Join-Path $script:RunRoot 'SUMMARY.txt'"),
                        aborted.rindex('Write-OvernightSupportBundle'))

if __name__ == '__main__':
    unittest.main()
