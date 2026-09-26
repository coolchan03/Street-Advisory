import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class V246ReliabilityKernelTests(unittest.TestCase):
    def test_release_identity_is_246(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", text('lib/ReleaseProfile.ps1'))

    def test_reliability_guard_exists_with_core_contracts(self):
        src = text('lib/ReliabilityGuard.ps1')
        for fn in (
            'Read-StreetRecoverableJson','Get-StreetStorageHealth','Get-StreetMemoryHealth',
            'Write-StreetControllerHeartbeat','Get-StreetHeartbeatStatus','Get-StreetTimeDiscontinuity',
            'Get-StreetProviderCircuitDecision','Register-StreetProviderResult',
            'Get-StreetSourceLimitedDelaySeconds','Get-StreetRuntimeFingerprint',
            'Get-StreetFailureFingerprint','Register-StreetFailureFingerprint',
            'Get-StreetDeterministicCommitId','Register-StreetCommittedWorkId',
            'Invoke-StreetReliabilityPreflight'):
            self.assertRegex(src, rf'function\s+{re.escape(fn)}\s*\{{')
        self.assertIn("reliability-state.json", src)
        self.assertIn("controller-heartbeat.json", src)

    def test_recoverable_json_quarantines_invalid_primary_and_revalidates_backup(self):
        src = text('lib/ReliabilityGuard.ps1')
        block = re.search(r'function\s+Read-StreetRecoverableJson\s*\{(?P<body>.*?)\n\}', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('BackupPath', body)
        self.assertIn('Validator', body)
        self.assertRegex(body, r'corrupt-')
        self.assertRegex(body, r'Recovered')
        self.assertRegex(body, r'STATE_UNRECOVERABLE')

    def test_durable_atomic_write_flushes_and_readback_verifies(self):
        src = text('lib/AtomicFiles.ps1')
        self.assertRegex(src, r'function\s+Write-StreetUtf8NoBomDurable\s*\{')
        self.assertIn('FileOptions]::WriteThrough', src)
        self.assertRegex(src, r'Flush\(\$true\)')
        self.assertIn('Durable', src)
        self.assertRegex(src, r'ReadAllText')

    def test_learning_state_uses_recovery_generation_and_durable_backup(self):
        src = text('lib/LearningLoop.ps1')
        self.assertIn('Read-StreetRecoverableJson', src)
        self.assertIn('generation', src)
        self.assertRegex(src, r'function\s+Save-StreetLearningState[\s\S]*?generation')
        self.assertRegex(src, r'Write-StreetLearningJsonAtomic[\s\S]*?Durable')

    def test_web_history_has_chained_retirement_ledger_and_backup_replay(self):
        src = text('lib/WebSourceHistory.ps1')
        for token in ('Get-StreetWebRetirementLedgerPath','Append-StreetWebRetirementLedgerRecord',
                      'Read-StreetWebRetirementLedger','Verify-StreetWebRetirementLedger','ledgerSequence',
                      'previousHash','recordHash'):
            self.assertIn(token, src)
        self.assertIn('Read-StreetRecoverableJson', src)
        self.assertRegex(src, r'Write-StreetJsonAtomic[\s\S]*?BackupPath')
        self.assertRegex(src, r'report-completed|historical-success-import')

    def test_retirement_ledger_is_physically_append_only_and_tolerates_only_partial_final_tail(self):
        src = text('lib/WebSourceHistory.ps1')
        self.assertIn('FileMode]::Append', src)
        self.assertRegex(src, r'Flush\(\$true\)')
        self.assertIn('PARTIAL_FINAL_RECORD', src)
        self.assertIn('SetLength', src)
        self.assertNotRegex(src, r'Append-StreetWebRetirementLedgerRecord[\s\S]{0,2500}Write-StreetUtf8NoBomDurable -Path \$ledgerPath')

    def test_url_once_recovery_uses_streaming_authoritative_index(self):
        src = text('lib/WebSourceHistory.ps1')
        block = re.search(r'function\s+Read-StreetWebSourceHistory\s*\{(?P<body>.*?)\n\}', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('Initialize-StreetWebRetirementIndex', body)
        self.assertIn('Limit-StreetWebSourceHotHistory', body)
        self.assertRegex(body, r'ledgerSequence')
        self.assertNotIn('Read-StreetWebRetirementLedger', body)
        self.assertIn('Invoke-StreetWebRetirementLedgerScan', src)

    def test_release_profile_contains_resource_circuit_and_quarantine_limits(self):
        src = text('lib/ReleaseProfile.ps1')
        for token in ('ReliabilityDiskLowBytes','ReliabilityDiskCriticalBytes',
                      'ReliabilityMemoryLowBytes','ReliabilityMemoryCriticalBytes',
                      'ReliabilityHeartbeatStaleSeconds','ReliabilityProviderFailureThreshold',
                      'ReliabilityProviderCooldownSeconds','ReliabilityProviderCooldownMaxSeconds',
                      'ReliabilityFailureFingerprintLimit','ReliabilitySourceLimitedDelayMaxSeconds'):
            self.assertIn(token, src)

    def test_controller_loads_guard_runs_preflight_and_writes_heartbeat(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('lib\\ReliabilityGuard.ps1', src)
        self.assertIn('Invoke-StreetReliabilityPreflight', src)
        self.assertIn('Write-StreetControllerHeartbeat', src)
        self.assertIn('Get-StreetTimeDiscontinuity', src)
        self.assertIn('WAKE_REVALIDATION', src)
        self.assertIn('WORK_QUARANTINED', src)
        self.assertIn('Get-StreetRuntimeFingerprint', src)

    def test_web_runner_uses_provider_circuits_and_resource_preflight(self):
        src = text('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertIn('lib\\ReliabilityGuard.ps1', src)
        self.assertIn('Get-StreetProviderCircuitDecision', src)
        self.assertIn('Register-StreetProviderResult', src)
        self.assertIn('Get-StreetStorageHealth', src)
        self.assertIn('Get-StreetMemoryHealth', src)
        self.assertIn('PROVIDER_CIRCUIT_OPEN', src)
        self.assertIn('DISK_CRITICAL', src)

    def test_source_limited_backoff_is_separate_from_failure_streak(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('sourceLimitedStreak', src)
        self.assertIn('Get-StreetSourceLimitedDelaySeconds', src)
        self.assertRegex(src, r'SOURCE_LIMITED[\s\S]*?sourceLimitedStreak')
        self.assertRegex(src, r'web[\s\S]*?sourceLimitedStreak\s*=\s*0')

    def test_failure_fingerprint_quarantine_excludes_safe_routing_outcomes(self):
        src = text('lib/ReliabilityGuard.ps1')
        block = re.search(r'function\s+Register-StreetFailureFingerprint\s*\{(?P<body>.*?)\n\}', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        for token in ('SOURCE_LIMITED','REVISE','FAIL'):
            self.assertIn(token, body)
        self.assertIn('WORK_QUARANTINED', body)

    def test_work_quarantine_never_swallows_global_configuration_or_terminal_manager_failures(self):
        src = text('lib/ReliabilityGuard.ps1')
        block = re.search(r'function\s+Register-StreetFailureFingerprint\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetDeterministicCommitId)', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('DETERMINISTIC_CONFIGURATION', body)
        self.assertIn('TERMINAL_SEMANTIC', body)
        self.assertIn("Classification='EXCLUDED'", body)

    def test_dashboard_has_controller_liveness_status(self):
        src = text('Street-Advisory-Dashboard.ps1')
        self.assertIn('Get-StreetHeartbeatStatus', src)
        for token in ('ACTIVE','SLOW/BUSY','SUSPENDED/RECOVERING','STALE','UNKNOWN'):
            self.assertIn(token, src)

    def test_busy_heartbeat_does_not_look_stale_during_bounded_model_turn(self):
        src = text('lib/ReliabilityGuard.ps1')
        block = re.search(r'function\s+Get-StreetHeartbeatStatus\s*\{(?P<body>.*?)\n\}', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn("'BUSY'", body)
        self.assertIn('AgentTimeoutSeconds', body)

    def test_runtime_fingerprint_covers_dependency_identity(self):
        src = text('lib/ReliabilityGuard.ps1')
        block = re.search(r'function\s+Get-StreetRuntimeFingerprint\s*\{(?P<body>.*?)\n\}', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        for token in ('Python','OpenClaw','Ollama','ModelProfile','Learner','Objective','Release'):
            self.assertIn(token, body)

    def test_commit_ids_are_deterministic_and_persisted(self):
        src = text('lib/ReliabilityGuard.ps1')
        self.assertIn('SHA256', src)
        self.assertIn('recentCommittedIds', src)
        learning = text('lib/LearningLoop.ps1')
        self.assertIn('Get-StreetDeterministicCommitId', learning)
        self.assertIn('Register-StreetCommittedWorkId', learning)

    def test_native_chaos_certification_covers_required_failures(self):
        src = text('tools/TEST-STREET-RELIABILITY-CHAOS.ps1')
        for token in ('corrupt-primary-valid-backup','newer-backup-generation-wins','both-state-copies-corrupt','retirement-ledger-replay',
                      'retirement-ledger-tamper','atomic-write-interruption','disk-critical','memory-critical',
                      'sleep-forward-gap','clock-backward-jump','stale-lock-pid-reuse','provider-circuit-open',
                      'provider-circuit-recovery','source-limited-cooldown','runtime-fingerprint-drift',
                      'heartbeat-write-failure','heartbeat-stale-detection','commit-replay-idempotent','work-quarantine',
                      'provider-single-failure-does-not-open','source-limited-reset-on-success',
                      'web-history-corrupt-primary-ledger-replay','semantic-rejected-reserved-transition',
                      'manager-routing-deferred-fail-safe','manager-routing-transport-distinction',
                      'manager-substantive-fail-remains-terminal','cross-file-reconciliation-mid-commit',
                      'judge-routing-fail-closed','support-bundle-redaction'):
            self.assertIn(token, src)
        self.assertIn('STREET_ADVISORY_HOME', src)
        self.assertIn('TEMP', src.upper())

    def test_focused_gate_includes_v246_static_suite_and_native_chaos(self):
        src = text('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn('test_v24_6_reliability_kernel.py', src)
        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', src)
        self.assertIn('Assert-StreetExactCertificationResultSet', src)
        self.assertIn('test_v24_9_reliability_kernel.py', src)

    def test_periodic_manager_distinguishes_routing_failure_from_substantive_fail(self):
        learning = text('lib/LearningLoop.ps1')
        block = re.search(r'function\s+Invoke-StreetPeriodicCaineReview\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetActiveSourceLimitedQuestions)', learning, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        self.assertIn('PERIODIC_CAINE_ROUTING_DEFERRED', body)
        self.assertIn('No approval and no substantive systemic FAIL were inferred', body)
        unattended = text('RUN-STREET-UNATTENDED.ps1')
        classifier = re.search(r'function\s+Get-StreetLearningFailureClassification\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetUnattendedRuntimeFingerprint)', unattended, re.S|re.I)
        self.assertIsNotNone(classifier)
        cbody = classifier.group('body')
        self.assertIn("^PERIODIC_CAINE_ROUTING_TRANSPORT:", cbody)
        self.assertIn("return 'REVIEW_ROUTING_TRANSPORT'", cbody)
        self.assertRegex(cbody, r'ROUTING_EXHAUSTED\|ROUTING_AMBIGUOUS\|ROUTING_DEFERRED.*?REVIEW_ROUTING')
        self.assertIn("if($failureClass -in @('REVIEW_ROUTING','REVIEW_ROUTING_TRANSPORT'))", unattended)
        self.assertIn('did not increment the learning failure streak', unattended)
        self.assertIn('Periodic Caine coaching gate identified a systemic problem', cbody)
        self.assertIn("return 'TERMINAL_SEMANTIC'", cbody)

    def test_methodology_loader_uses_one_consistent_profile_variable(self):
        src = text('lib/AdvisoryMethodology.ps1')
        block = re.search(r'function\s+Get-StreetAdvisoryMethodologyProfile\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetAdvisoryMethodologyPromptBlock)', src, re.S|re.I)
        self.assertIsNotNone(block)
        body = block.group('body')
        assigned = re.findall(r'try\{\$(\w+)\s*=.*?ConvertFrom-Json', body, re.S|re.I)
        self.assertEqual(len(assigned), 1)
        name = assigned[0]
        self.assertIn(f'${name}.schemaVersion', body)
        self.assertIn(f'return ${name}', body)

    def test_reconciliation_signature_matches_unattended_call(self):
        learning = text('lib/LearningLoop.ps1')
        block = re.search(r'function\s+Repair-StreetDerivedLearningState\s*\{(?P<body>.*?)(?=\nfunction\s+Get-StreetLearningLockOwner)', learning, re.S|re.I)
        self.assertIsNotNone(block)
        self.assertIn('ReleaseVersion', block.group('body')[:400])
        unattended = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('Repair-StreetDerivedLearningState -Paths $Paths -State $State -ReleaseVersion', unattended)

    def test_overnight_requires_v246_reliability_chaos_coverage(self):
        src = text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('04N-V25.1-RELIABILITY-CHAOS', src)
        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', src)
        self.assertIn('reliability-chaos', src)
        handoff = text('lib/OvernightHandoff.ps1')
        self.assertIn('04N-V25.1-RELIABILITY-CHAOS', handoff)

    def test_diagnostics_collects_bounded_reliability_status(self):
        src = text('COLLECT-STREET-DIAGNOSTICS.ps1')
        self.assertIn('reliability-state.json', src)
        self.assertIn('controller-heartbeat.json', src)
        self.assertIn('retirement-ledger', src)
        self.assertIn('Redact', src)

    def test_portable_sync_does_not_merge_machine_local_reliability_state(self):
        src = text('lib/PortableSync.ps1')
        self.assertRegex(src, r'runtime|reliability')

    def test_openclaw_session_cleanup_is_not_mixed_into_reliability_kernel(self):
        src = text('lib/ReliabilityGuard.ps1')
        self.assertNotIn('sessions delete', src.lower())
        self.assertNotIn('sessions cleanup --enforce', src.lower())

    def test_self_test_exercises_v246_reliability_chaos_contract(self):
        src = text('RUN-STREET-SELF-TEST.ps1')
        self.assertIn('TEST-STREET-RELIABILITY-CHAOS.ps1', src)
        self.assertIn('v25.0 reliability chaos', src.lower())

    def test_quarantined_web_work_rotates_topic(self):
        src = text('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('WORK_QUARANTINED', src)
        self.assertIn('Advance-StreetLearningWebQuestion', src)
        self.assertIn('-SkipCuriosity', src)

    def test_role_runner_degrades_or_defers_extended_context_under_memory_pressure(self):
        src = text('lib/RoleRunner.ps1')
        self.assertIn('Get-StreetMemoryHealth', src)
        self.assertIn('Wait-StreetModelResourceAdmission', src)
        self.assertIn('MEMORY_LOW_CONTEXT_DOWNSHIFT', src)
        self.assertNotIn('RESOURCE_PRESSURE_MEMORY_DEFERRED: refusing new model turn while memory is below the reliability threshold', src)

    def test_cleanup_retention_never_targets_authoritative_reliability_or_learning_state(self):
        src = text('CLEAN-STREET-OLD-JUNK.ps1')
        self.assertIn('older disposable learning run log', src)
        self.assertIn('older disposable diagnostics report', src)
        for protected in ('reliability-state.json','web-source-history.json','web-retirement-ledger.jsonl','learning-state.json'):
            self.assertNotRegex(src, r"Add-CleanupCandidate[^\n]*" + protected.replace('.', r'\.'))


    def test_upgrade_rehearsal_uses_current_v246_certification_labels(self):
        s=text('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')
        self.assertIn('v25.1 could not normalize', s)
        self.assertIn("test-learner-v251-cert", s)
        self.assertIn("v251-cert-", s)
        self.assertNotIn("test-learner-v245-cert", s)

if __name__ == '__main__':
    unittest.main()
