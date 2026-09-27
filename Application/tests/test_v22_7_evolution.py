"""Integration source guards. Behavioral store tests live in the three companion suites.

These checks assert wiring only, not PowerShell execution or model correctness.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import unittest

ROOT = Path(os.environ.get('STREET_AUDIT_SOURCE_ROOT', Path(__file__).resolve().parents[1]))
def source(relative):
    return (ROOT / relative).read_text(encoding='utf-8-sig')
def function(relative, name):
    text = source(relative)
    start = text.index('function ' + name + ' {')
    end = text.find('\nfunction ', start + 1)
    return text[start:] if end < 0 else text[start:end]

class EvolutionConnections(unittest.TestCase):
    def test_builtin_bank_stays_1080_and_not_generated_by_reviewers(self):
        raw = json.loads(source('data/objectives/law-firm-pricing-profitability/objective.json'))
        questions = raw['researchQuestionBank']
        self.assertEqual(len(questions), 1080)
        self.assertEqual(len(set(questions)), 1080)
        body = function('lib/NativeStreetResearch.ps1', 'Get-StreetMissionResearchQuestionBank')
        self.assertIn('Get-StreetApprovedQuestionTexts', body)
        self.assertNotIn('WriteAllText', body)

    def test_stable_helpers_and_pdf_queue_survive_web_extraction(self):
        text = source('lib/LearningLoop.ps1')
        for name in ('Get-NextStreetPendingSection','Test-StreetPeriodicManagerReviewDue','Invoke-StreetWebLearningCycle','Invoke-StreetLearningCycle'):
            self.assertEqual(len(re.findall(r'(?m)^function '+name+r'\s*\{', text)), 1)
        self.assertIn("'PendingWeb.ps1'", text)

    def test_checkpoint_dispatch_precedes_discovery(self):
        body = function('lib/LearningLoop.ps1','Invoke-StreetWebLearningCycle')
        self.assertLess(body.index('return Complete-StreetPendingWebReview'), body.index('$questionBank='))
        self.assertLess(body.index('-Action create'),body.index('$run=Invoke-StreetLearningNative'))
        self.assertIn("$PeerNoteId=[string]$work.peerNoteId",body)
        self.assertIn('sourceManifest.researchQuestion -cne $question',body)

    def test_rejection_not_counted_as_web_success(self):
        body = function('lib/LearningLoop.ps1','Invoke-StreetLearningCycle')
        self.assertLess(body.index('$webOutcome=Invoke-StreetWebLearningCycle'),body.index("'REVIEW_REJECTED'"))
        controller=source('RUN-STREET-UNATTENDED.ps1')
        self.assertIn('review-rejected-no-acceptance',controller)
        self.assertIn('Report preserved but not accepted',controller)

    def test_revision_stages_new_file_before_pointer_advance(self):
        text=source('lib/PendingWeb.ps1')
        self.assertIn('street-report-revision-1.md',text)
        self.assertIn('activeLearnerFile=$revisionRelative',text)
        self.assertLess(text.index('Write-StreetPreservedText -Path $streetPath'),text.index('-Status \'learner-complete\''))
        self.assertIn("'ready-to-commit'",text)
        self.assertIn('workId -ceq [string]$Work.id',text)

    def test_pending_peer_work_requires_both_local_gates(self):
        text=source('lib/PendingWeb.ps1')
        self.assertIn("-SessionLabel 'peer-manager-final-review'",text)
        self.assertIn('-EnforceHardTruthFailureConsistency',text)
        self.assertIn('Write-StreetAcceptedKnowledgeCapsule',text)
        self.assertIn('managerGate=[string]$Work.details.managerGate',text)
        self.assertIn('evidenceHosts=[int]$distinctSourceHostCount',text)

    def test_solo_modes_never_schedule_new_reviewers(self):
        solo=source('RUN-STREET-SOLO-LOOP.ps1')
        self.assertNotIn('Invoke-StreetLearningEvolutionIfDue',solo)
        self.assertNotIn('Invoke-StreetQuestionReviewBatch',solo)
        maintenance=function('lib/LearningEvolution.ps1','Invoke-StreetLearningEvolutionIfDue')
        self.assertIn('interval_hours=24',maintenance)
        self.assertIn('interval_hours=6',maintenance)
        self.assertIn('STREET_ADVISORY_GOVERNED_LEARNING',maintenance)

    def test_peer_external_query_uses_preexisting_candidate_only(self):
        body=function('lib/LearningEvolution.ps1','Invoke-StreetNextPeerResearch')
        self.assertIn('Resolve-StreetPeerQuestionSelection',body)
        self.assertIn('.ResearchQuestionBank',body)
        self.assertIn('-QuestionOverride ([string]$question)',body)
        self.assertNotIn('-QuestionOverride $lead',body)
        selection=function('lib/LearningEvolution.ps1','Resolve-StreetPeerQuestionSelection')
        self.assertIn('return [string]$Candidates[$indices[0]-1]',selection)

    def test_replica_governance_is_not_blind_file_overwrite(self):
        text=source('lib/PortableSync.ps1')
        self.assertIn('learning/evolution',text)
        self.assertIn('merge_from',text)
        self.assertIn('EvolutionConflicts=',text)
        self.assertIn('(?:work-journal|evolution)',text)

    def test_overlapping_review_approvals_keep_expected_version_and_hash(self):
        text=function('lib/LearningEvolution.ps1','Invoke-StreetQuestionReviewBatch')
        for fragment in ('expected_version=[int]$entry.version','expected_hash=[string]$entry.payloadHash',"foreach($role in @('judge','manager'))"):
            self.assertIn(fragment,text)
        self.assertIn('proposal remains pending',source('lib/LearningEvolution.ps1'))

    def test_native_coverage_is_required_by_focused_and_overnight(self):
        native=source('tools/TEST-STREET-EVOLUTION.ps1')
        self.assertEqual(len(re.findall(r"(?m)^    Test-Evolution '",native)),31)
        focused=source('tools/TEST-STREET-FOCUSED.ps1')
        self.assertIn("$Stage=@('FinalCandidateFast')",focused)
        self.assertIn("'Evolution'",focused)
        self.assertIn("TEST-STREET-EVOLUTION.ps1",focused)
        self.assertIn('[int]$evolutionObj.passCount -ne 31',focused)
        for relative in ('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1','lib/OvernightHandoff.ps1'):
            self.assertIn('04L-EVOLUTION-RESUME',source(relative))

    def test_native_ci_declares_both_windows_shells(self):
        ci=source('.github/workflows/native-release-gate.yml')
        self.assertIn('shell: [powershell, pwsh]',ci)
        self.assertIn('TEST-STREET-EVOLUTION.ps1',ci)
        self.assertIn('TEST-STREET-PYTHON.ps1',ci)

    def test_log_retention_is_restricted_to_generated_logs(self):
        text=source('lib/LogRetention.ps1')
        self.assertIn("@('.txt','.jsonl')",text)
        self.assertIn('$_.Name -cmatch $pattern',text)
        self.assertNotIn('-Recurse',text)
        self.assertIn('[IO.File]::Move($Path,$destination)',text)

    def test_measurements_are_scoped_and_not_called_exact_tokenization(self):
        text=source('lib/RoleRunner.ps1')
        for field in ('learnerScope=','contextEstimateMethod=','exactTokenCountAvailable=$false'):
            self.assertIn(field,text)
        self.assertIn('SOURCE-COVERAGE.json',source('RUN-STREET-WEB-RESEARCH.ps1'))
        self.assertIn('upstreamCompleteness=',source('lib/EvidenceCoverage.ps1'))

    def test_assessment_expected_answers_never_go_to_model(self):
        text=source('tools/TEST-STREET-EXPERTISE.ps1')
        self.assertIn('-Prompt ([string]$case.prompt)',text)
        self.assertNotIn('$case.expectedNumbers',text)
        self.assertNotIn('Write-StreetAcceptedKnowledgeCapsule',text)
        self.assertIn("'dashboard/evaluations'",text)

if __name__=='__main__': unittest.main(verbosity=2)
