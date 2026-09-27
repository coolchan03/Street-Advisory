import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V244OvernightWindowsRepairTests(unittest.TestCase):
    def test_generic_lists_are_not_wrapped_directly_in_array_subexpressions(self):
        checks = {
            'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1': [r'return\s+@\(\$ledger\)'],
            'lib/DiagnosticReports.ps1': [r'return\s+@\(\$summary\)'],
            'lib/HostAdapter.ps1': [r'@\(\$attempts\)'],
            'CLEAN-STREET-OLD-JUNK.ps1': [r'@\(\$Candidates\)', r'@\(\$deleteFailures\)', r'@\(\$affected\)'],
        }
        for rel, patterns in checks.items():
            src = text(rel)
            for pattern in patterns:
                self.assertIsNone(re.search(pattern, src, re.I), f'{rel} still contains binder-risk pattern {pattern}')

    def test_atomic_json_has_explicit_empty_root_collection_preservation(self):
        src = text('lib/AtomicFiles.ps1')
        body = re.search(r'function\s+Write-StreetJsonAtomic\s*\{(?P<body>.*?)\n\}', src, re.S | re.I)
        self.assertIsNotNone(body)
        b = body.group('body')
        self.assertRegex(b, r'(?i)IList|Array')
        self.assertRegex(b, r'(?i)Count\s*-eq\s*0|Length\s*-eq\s*0')
        self.assertIn("'[]'", b)

    def test_schema_focused_stage_is_read_only_and_bounded(self):
        src = text('tools/TEST-STREET-FOCUSED.ps1')
        block = re.search(r"'Schema'\s*\{(?P<body>.*?)\n\s*\}\s*\n\s*'Portability'", src, re.S)
        self.assertIsNotNone(block)
        b = block.group('body')
        self.assertNotIn('Sync-StreetAdvisoryAgentContextProfile', b)
        self.assertRegex(b, r'config.*validate|Test-StreetAdvisoryInstalledRuntimePolicy')
        self.assertRegex(b, r'TimeoutSeconds')

    def test_process_table_query_has_cim_operation_timeout(self):
        runtime = text('lib/RuntimeTelemetry.ps1')
        block = re.search(r'function\s+Get-StreetProcessTable\s*\{(?P<body>.*?)\n\}', runtime, re.S | re.I)
        self.assertIsNotNone(block)
        self.assertIn('Get-StreetProcessSnapshot', block.group('body'))
        host = text('lib/HostAdapter.ps1')
        provider = re.search(r'function\s+Get-StreetProcessSnapshot\s*\{(?P<body>.*?)(?=\nfunction\s+|\Z)', host, re.S | re.I)
        self.assertIsNotNone(provider)
        self.assertIn('-OperationTimeoutSec', provider.group('body'))

    def test_self_test_targets_current_neutral_dashboard_and_current_python_resolver(self):
        src = text('RUN-STREET-SELF-TEST.ps1')
        self.assertIn("-Label 'JUDGE'", src)
        self.assertIn("-Label 'MANAGER'", src)
        self.assertIn("lib\\HostAdapter.ps1", src)
        self.assertIn('[QUICK MANAGER]', src)
        self.assertNotIn("-Label 'LOUIS'", src[src.find("$gridOk="):src.find("$classicUiOk=")])
        self.assertNotIn("-Label 'CAINE'", src[src.find("$gridOk="):src.find("$classicUiOk=")])

    def test_dashboard_routing_check_scopes_to_main_choice_switch(self):
        src = text('RUN-STREET-SELF-TEST.ps1')
        section = src[src.find('$dashboardPath='):src.find('$resilientStartupOk=')]
        self.assertRegex(section, r'(?i)mainSwitch|switch\(\$choice\)')
        self.assertNotRegex(section, r'handlerChoices=@\(\[regex\]::Matches\(\$dashboardText')

if __name__ == '__main__':
    unittest.main()
