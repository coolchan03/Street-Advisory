import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

def function_block(src, name):
    m = re.search(rf'(?ims)^\s*function\s+{re.escape(name)}\s*\{{(?P<body>.*?)(?=^function\s+|\Z)', src)
    return None if not m else m.group('body')

class V248WebRetirementConsistencyTests(unittest.TestCase):
    def test_legacy_hot_completed_entries_are_promoted_to_retirement_ledger(self):
        src = read('lib/WebSourceHistory.ps1')
        sync = function_block(src, 'Sync-StreetWebRetirementLedgerFromHotHistory')
        init = function_block(src, 'Initialize-StreetWebSourceHistoryFromArtifacts')
        self.assertIsNotNone(sync)
        self.assertIsNotNone(init)
        self.assertIn('Test-StreetWebHistoryEntryBlocksReuse', sync)
        self.assertIn('Test-StreetWebRetirementIndexed', sync)
        self.assertIn('Append-StreetWebRetirementLedgerRecord', sync)
        self.assertIn('Sync-StreetWebRetirementLedgerFromHotHistory', init)

    def test_source_status_cannot_hide_unindexed_completed_hot_entries(self):
        src = read('lib/WebSourceHistory.ps1')
        status = function_block(src, 'Get-StreetWebSourceHistoryStatus')
        self.assertIsNotNone(status)
        self.assertIn('UnindexedHotBlockedCount', status)
        self.assertIn('HotBlockedUrlCount', status)
        self.assertIn('UrlCount=($blockedUrlCount+$attemptOnly.Count)', status)

    def test_discovery_checks_hot_history_and_fresh_retirement_index(self):
        src = read('RUN-STREET-WEB-RESEARCH.ps1')
        block = function_block(src, 'Add-StreetDiscoveryOutputs')
        self.assertIsNotNone(block)
        self.assertIn('Read-StreetWebSourceHistory', block)
        self.assertIn('Get-StreetWebSourceBlockMap', block)
        self.assertIn('Initialize-StreetWebRetirementIndex', block)
        self.assertIn('legacy/hot completed history', block)

    def test_selected_evidence_is_revalidated_before_model_inference(self):
        src = read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('function Remove-StreetNewlyRetiredEvidenceSources', src)
        block = function_block(src, 'Remove-StreetNewlyRetiredEvidenceSources')
        self.assertIsNotNone(block)
        self.assertIn('Get-StreetWebSourceBlockMap', block)
        self.assertIn('Test-StreetWebRetirementIndexed', block)
        call = src.index('Remove-StreetNewlyRetiredEvidenceSources -Sources $fetchedSources')
        model = src.index('New-StreetResearchPrompt -FetchedSources $fetchedSources')
        self.assertLess(call, model)

    def test_focused_gate_includes_retirement_consistency_regression(self):
        src = read('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v24_8_web_retirement_consistency.py', src)

    def test_runtime_chaos_reproduces_hot_history_without_ledger(self):
        src = read('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')
        self.assertIn("Invoke-ChaosCase 'legacy-hot-history-retirement-migration'", src)
        self.assertIn('Sync-StreetWebRetirementLedgerFromHotHistory', src)
        self.assertIn('UnindexedHotBlockedCount', src)

if __name__ == '__main__':
    unittest.main()
