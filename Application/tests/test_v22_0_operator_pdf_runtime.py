import pathlib, re, unittest
ROOT = pathlib.Path(__file__).resolve().parents[1]
def read(rel): return (ROOT/rel).read_text(encoding='utf-8')

class V220OperatorPdfRuntime(unittest.TestCase):
    def test_release_is_22_0(self):
        self.assertIn("StreetAdvisoryReleaseVersion = '25.1'", read('lib/ReleaseProfile.ps1'))

    def test_single_primary_operator_log_contract(self):
        rt=read('lib/RuntimeTelemetry.ps1')
        self.assertIn('function Get-StreetOperatorLogPath', rt)
        self.assertIn("Join-Path $homePath 'logs'", rt)
        self.assertIn("Join-Path $root 'LATEST.txt'", rt)
        self.assertIn('function Start-StreetOperatorLogSession', rt)
        self.assertIn('function Write-StreetOperatorLog', rt)
        for rel in ['RUN-STREET-UNATTENDED.ps1','RUN-STREET-WEB-RESEARCH.ps1','RUN-STREET-SOLO-LOOP.ps1']:
            t=read(rel)
            self.assertIn('Get-StreetOperatorLogPath', t, rel)

    def test_normal_pdf_and_solo_workflows_do_not_point_to_old_latest_logs(self):
        solo=read('RUN-STREET-SOLO-LOOP.ps1')
        prep=read('PREPARE-STREET-TEXTBOOKS.ps1')
        self.assertNotIn("Join-Path $webRoot 'LATEST.txt'", solo)
        self.assertIn('Get-StreetOperatorLogPath', prep)
        self.assertIn("Write-StreetOperatorLog -Component 'PDF'", prep)
        self.assertNotIn("Join-Path $preparationRoot 'LATEST.txt'", prep)

    def test_dashboard_child_execution_is_same_console_process(self):
        t=read('Street-Advisory-Dashboard.ps1')
        start=t.index('function Invoke-LocalPowerShellFile')
        end=t.index('function Show-StreetDashboardPrimaryLog', start)
        body=t[start:end]
        self.assertIn('Invoke-StreetPowerShellFile', body)
        self.assertNotIn('Start-StreetPowerShellFile', body)
        self.assertNotIn('Start-Process', body)
        self.assertNotIn('DirectConsole', body)
        self.assertIn('Get-StreetOperatorLogPath', body)
        self.assertNotIn('diagnostic file above', body)
        self.assertIn('Primary log', t)
        self.assertIn('[O] Open log', t)
        self.assertIn('Write-StreetOperatorPath', t)

    def test_pdf_learner_only_loop_is_exposed_and_deferred(self):
        dash=read('Street-Advisory-Dashboard.ps1')
        self.assertIn('[PL] Learner-only PDF loop', dash)
        self.assertRegex(dash, r"'PL'\s*\{[^}]*RUN-STREET-SOLO-LOOP\.ps1[^}]*'-Mode','Pdf'", re.S)
        solo=read('RUN-STREET-SOLO-LOOP.ps1')
        self.assertIn("[ValidateSet('Web','Pdf')][string]$Mode='Web'", solo)
        self.assertIn("'StreetOnlyPdf'", solo)
        self.assertIn('Get-NextStreetPendingSection', solo)
        self.assertIn('-LearnerOnly', solo)
        loop=read('lib/LearningLoop.ps1')
        self.assertRegex(loop, r'function Invoke-StreetSectionStudy\s*\{[\s\S]*?\[switch\]\$LearnerOnly')
        self.assertIn("$Section.status='awaiting-louis'", loop)
        self.assertIn("$Section.reviewStatus='awaiting-louis'", loop)
        self.assertIn("Status 'awaiting-louis'", loop)
        self.assertIn('Street checkpoint reused; Louis will review', loop)

    def test_pdf_learner_only_semantic_planning_uses_street_not_caine(self):
        solo=read('RUN-STREET-SOLO-LOOP.ps1')
        pdf_start=solo.index("if($Mode -eq 'Pdf')")
        pdf_end=solo.index("try{\n    $WorkflowLock=Enter-StreetWorkflowLock -Mode 'StreetOnlyWeb'", pdf_start)
        pdf_body=solo[pdf_start:pdf_end]
        self.assertRegex(pdf_body, r"Add-StreetIncomingDocuments[\s\S]{0,500}-ManagerAgentId \$StreetAgentId")
        self.assertNotRegex(pdf_body, r"Add-StreetIncomingDocuments[^\r\n]*-ManagerAgentId 'caine'")
        loop=read('lib/LearningLoop.ps1')
        planner_start=loop.index('function Invoke-StreetSemanticPlan')
        planner_end=loop.index('function Add-StreetIncomingDocuments', planner_start)
        planner=loop[planner_start:planner_end]
        self.assertNotIn('You are Caine.', planner)
        self.assertIn('semantic planning failed', planner.lower())
        ingest_start=loop.index('function Add-StreetIncomingDocuments')
        ingest_end=loop.index('function ', ingest_start+10)
        ingest=loop[ingest_start:ingest_end]
        self.assertNotIn('[switch]$LearnerOnly', ingest)
        self.assertNotIn('fixed-range-learner-only', ingest)
        self.assertIn('semantic-headings', ingest)


    def test_pdf_learner_only_does_not_promote_or_repeat_checkpoint(self):
        loop=read('lib/LearningLoop.ps1')
        self.assertIn('function Get-NextStreetPendingSection', loop)
        self.assertIn('[switch]$LearnerOnly', loop)
        self.assertRegex(loop, r"LearnerOnly[\s\S]{0,700}status[^\r\n]*-eq 'pending'", re.S)
        section_start=loop.index('function Invoke-StreetSectionStudy')
        section_end=loop.index('function Test-StreetWholeDocumentSynthesis', section_start)
        body=loop[section_start:section_end]
        marker=body.index("$Section.status='awaiting-louis'")
        louis=body.index('Invoke-StreetLouisReviewWithReasoningGuard')
        promote=body.index('Write-StreetAcceptedKnowledgeCapsule')
        self.assertLess(marker,louis)
        self.assertLess(marker,promote)
        self.assertRegex(body[:louis], r"if\(\$LearnerOnly\)[\s\S]*?return")

    def test_api_healthy_unproven_server_is_safe_without_broad_restart(self):
        rt=read('lib/RuntimeTelemetry.ps1')
        safe_start=rt.index('function Test-StreetOllamaTopologySafeForNewTurn')
        safe_end=rt.index('function Test-StreetMonitoredRunnerProcessRow', safe_start)
        safe=rt[safe_start:safe_end]
        self.assertIn('ApiHealthy', safe)
        self.assertIn('ServerCount -eq 0', safe)
        self.assertIn('API_HEALTHY_UNPROVEN_PROCESS', rt)
        reset_start=rt.index('function Reset-StreetOllamaModelRunner')
        reset_end=rt.index('function Repair-StreetOllamaAfterOwnedTurnFailure',reset_start)
        reset=rt[reset_start:reset_end]
        self.assertIn('Test-StreetOllamaApiHealth', reset)
        self.assertIn('ollama stop', reset)
        service_start=rt.index('function Reset-StreetOllamaService')
        self.assertIn('healthy unproven Ollama endpoint', rt[service_start:service_start+9000])

    def test_ollama_parent_pid_falls_back_to_get_process_before_orphan_classification(self):
        runtime = read('lib/RuntimeTelemetry.ps1')
        self.assertIn('Get-StreetProcessScalarSnapshot -ProcessId $ppid', runtime)
        self.assertIn('API_HEALTHY_UNPROVEN_PROCESS', runtime)
        self.assertIn("$fallbackParentName -match '(?i)^ollama(?:\\.exe)?$'", runtime)
        self.assertIn('API_ATTACHED_UNPROVEN_SERVER', runtime)

    def test_live_ollama_parent_name_can_downgrade_false_foreign_runner_without_kill_authority(self):
        runtime=read('lib/RuntimeTelemetry.ps1')
        start=runtime.index('function Get-StreetOllamaProcessTopology')
        end=runtime.index('function Clear-StreetOrphanedOllamaModelRunners', start)
        body=runtime[start:end]
        self.assertIn('if($allowNativeParentFallback -and $ppid -gt 0)', body)
        self.assertIn("if($parentName -match '(?i)^ollama(?:\\.exe)?$')", body)
        self.assertNotIn('if($allowNativeParentFallback -and $ollamaBundled -and $ppid -gt 0)', body)
        self.assertNotIn("if($ollamaBundled -and $parentName -match '(?i)^ollama", body)

    def test_deferred_reviewer_flags_do_not_imply_louis_ran(self):
        web=read('RUN-STREET-WEB-RESEARCH.ps1')
        self.assertNotIn("Add-ResultRow -Stage 'Street report review warnings' -Status 'WARN'", web)
        self.assertIn("Add-ResultRow -Stage 'Review queue' -Status 'INFO'", web)
        native=read('lib/NativeStreetResearch.ps1')
        self.assertIn('queued for Louis verification before promotion', native)

    def test_superseded_hotfix_launchers_are_removed(self):
        self.assertFalse((ROOT/'TEST-STREET-PYTHON-TRANSPORT.bat').exists())
        self.assertFalse((ROOT/'TEST-STREET-WEB-DEPENDENCY.bat').exists())
        self.assertFalse((ROOT/'tools/TEST-STREET-PYTHON-TRANSPORT.ps1').exists())
        self.assertTrue((ROOT/'TEST-STREET-FOCUSED.bat').is_file())
        self.assertTrue((ROOT/'tools/TEST-STREET-WEB-DEPENDENCY.ps1').is_file())

    def test_overnight_checks_new_contracts(self):
        t=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
        self.assertIn('V22-OPERATOR-PDF-RUNTIME', t)
        self.assertIn('test_v22_0_operator_pdf_runtime.py', t)

if __name__=='__main__': unittest.main(verbosity=2)
