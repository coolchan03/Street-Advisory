import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')

def function_block(src, name):
    m = re.search(rf'(?ims)^function\s+{re.escape(name)}\s*\{{(?P<body>.*?)(?=^function\s+|\Z)', src)
    return None if not m else m.group('body')

def scoped_generic_list_hazards(src):
    lines = src.splitlines()
    func_start = re.compile(r'^\s*function\s+([A-Za-z0-9_-]+)')
    decl = re.compile(r'\$(\w+)\s*=\s*(?:New-Object\s+[\'\"]System\.Collections\.Generic\.List\[[^\]]+\][\'\"]|\[System\.Collections\.Generic\.List\[[^\]]+\]\]::new\()', re.I)
    current = '<script>'
    depth = 0
    start_depth = None
    scoped = []
    for line_no, line in enumerate(lines, 1):
        m = func_start.match(line)
        if m:
            current = m.group(1)
            start_depth = depth
        scoped.append((line_no, current, line))
        depth += line.count('{') - line.count('}')
        if start_depth is not None and depth <= start_depth:
            current = '<script>'
            start_depth = None
    defs = {}
    for _, scope, line in scoped:
        for m in decl.finditer(line):
            defs.setdefault(scope, set()).add(m.group(1))
    hazards = []
    for line_no, scope, line in scoped:
        for var in defs.get(scope, set()):
            if re.search(r'@\(\s*\$' + re.escape(var) + r'\s*\)', line, re.I):
                hazards.append((line_no, scope, var, line.strip()))
    return hazards

class V248DlrReliabilityTests(unittest.TestCase):
    def test_release_identity_is_248(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", text('lib/ReleaseProfile.ps1'))

    def test_no_scoped_generic_list_is_wrapped_directly_in_array_subexpression(self):
        hazards = []
        for path in sorted(ROOT.rglob('*.ps1')):
            for hit in scoped_generic_list_hazards(path.read_text(encoding='utf-8-sig')):
                hazards.append((str(path.relative_to(ROOT)),) + hit)
        self.assertEqual([], hazards, hazards)

    def test_source_gate_detects_dlr_generic_list_array_subexpressions(self):
        src = text('lib/SourceValidation.ps1')
        self.assertIn('Get-StreetGenericListArraySubexpressionHazards', src)
        self.assertIn('DLR_GENERIC_LIST_ARRAY_SUBEXPRESSION', src)
        self.assertIn('.ToArray()', src)

    def test_controller_lock_mutex_is_lifecycle_owned(self):
        src = text('lib/ControllerLock.ps1')
        enter = function_block(src, 'Enter-StreetControllerLock')
        leave = function_block(src, 'Exit-StreetControllerLock')
        self.assertIsNotNone(enter)
        self.assertIsNotNone(leave)
        self.assertIn('Mutex=$guard', enter.replace(' ', ''))
        self.assertIn('ReleaseMutex()', leave)
        self.assertIn('.Dispose()', leave)

    def test_learning_native_child_is_cleaned_in_outer_finally(self):
        src = text('lib/LearningLoop.ps1')
        block = function_block(src, 'Invoke-StreetLearningNative')
        self.assertIsNotNone(block)
        self.assertRegex(block, r'(?s)\$child\s*=\s*\$null.*?finally\s*\{.*?Stop-StreetOwnedProcessTree.*?\$child\.Dispose\(\)')

    def test_retirement_ledger_recovery_is_streamed(self):
        src = text('lib/WebSourceHistory.ps1')
        self.assertIn('function Invoke-StreetWebRetirementLedgerScan', src)
        scan = function_block(src, 'Invoke-StreetWebRetirementLedgerScan')
        self.assertIsNotNone(scan)
        self.assertIn('StreamReader', scan)
        init = function_block(src, 'Initialize-StreetWebRetirementIndex')
        self.assertIsNotNone(init)
        self.assertNotIn('Read-StreetWebRetirementLedger -HistoryPath', init)

    def test_web_history_is_bounded_hot_cache(self):
        src = text('lib/WebSourceHistory.ps1')
        self.assertIn('function Get-StreetWebSourceHotHistoryLimit', src)
        self.assertIn('function Limit-StreetWebSourceHotHistory', src)
        read = function_block(src, 'Read-StreetWebSourceHistory')
        self.assertIsNotNone(read)
        self.assertIn('Limit-StreetWebSourceHotHistory', read)

    def test_prompt_telemetry_is_non_silent_and_reports_tps(self):
        src = text('lib/RoleRunner.ps1')
        block = function_block(src, 'Write-StreetPromptEfficiencyRecord')
        self.assertIsNotNone(block)
        self.assertIn('generationTokensPerSecond', block)
        self.assertIn('PROMPT_TELEMETRY_WRITE_FAILED', block)
        self.assertNotRegex(block, r'(?is)catch\s*\{\s*\}')

if __name__ == '__main__':
    unittest.main()
