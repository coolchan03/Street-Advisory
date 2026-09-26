import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
try: import work_journal as work
except ImportError: work=None

class WorkJournalTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(work,'Work journal is not implemented')
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)/'learning';self.jobs=work.WorkJournal(self.root,'scope-one')
    def new(self):return self.jobs.create('How should a law firm price a scope change?',{'mode':'seed'},'')
    def artifact(self,job,name='street-report.md',text='Source-grounded learner report'):
        path=self.root/job['cycleRelativePath']/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_text(text,encoding='utf-8')
        return path.relative_to(self.root).as_posix()
    def step(self,row,status,files=None,details=None):return self.jobs.transition(row['id'],row['revision'],status,details or {},files or [])
    def test_no_store_created_by_empty_read(self):self.assertEqual(self.jobs.pending(),[]);self.assertFalse(self.root.exists())
    def test_reservation_survives_restart(self):
        row=self.new();self.assertEqual(work.WorkJournal(self.root,'scope-one').pending()[0]['id'],row['id'])
    def test_reservation_has_stable_pointer_and_cycle(self):
        row=self.new();self.assertIn(row['id'],row['pointerRelativePath']);self.assertIn(row['id'],row['cycleRelativePath'])
    def test_no_acceptance_without_reviews(self):
        with self.assertRaises(work.JournalError):self.step(self.new(),'committed')
    def test_artifact_tampering_refused_on_resume(self):
        row=self.new();path=self.artifact(row);row=self.step(row,'learner-complete',[path]);(self.root/path).write_text('tampered')
        with self.assertRaises(work.JournalError):self.jobs.get(row['id'])
    def test_stage_retry_preserves_completed_learner(self):
        row=self.new();path=self.artifact(row);row=self.step(row,'learner-complete',[path]);again=self.jobs.pending()[0]
        self.assertEqual(again['status'],'learner-complete');self.assertEqual(again['artifactHashes'],row['artifactHashes'])
    def test_judge_decision_required(self):
        row=self.new();row=self.step(row,'learner-complete',[self.artifact(row)])
        with self.assertRaises(work.JournalError):self.step(row,'judge-complete')
    def test_normal_commit_chain(self):
        row=self.new();row=self.step(row,'learner-complete',[self.artifact(row)])
        row=self.step(row,'judge-complete',details={'judgeDecision':'ACCEPT'})
        row=self.step(row,'ready-to-commit',details={'capsuleId':'a'*64})
        row=self.step(row,'committed',details={'stateEntry':{'workId':row['id']}})
        self.assertEqual(self.jobs.pending(),[]);self.assertEqual(self.jobs.get(row['id'])['status'],'committed')
    def test_peer_cannot_skip_manager(self):
        row=self.jobs.create('How should a law firm price a scope change?',{'mode':'peer'},'a'*32)
        row=self.step(row,'learner-complete',[self.artifact(row)]);row=self.step(row,'judge-complete',details={'judgeDecision':'ACCEPT'})
        with self.assertRaises(work.JournalError):self.step(row,'ready-to-commit',details={'capsuleId':'a'*64})
    def test_peer_full_chain_requires_manager_gate(self):
        row=self.jobs.create('How should a law firm price a scope change?',{'mode':'peer'},'a'*32)
        row=self.step(row,'learner-complete',[self.artifact(row)]);row=self.step(row,'judge-complete',details={'judgeDecision':'ACCEPT'})
        row=self.step(row,'manager-complete',details={'managerGate':'PASS'})
        row=self.step(row,'ready-to-commit',details={'capsuleId':'b'*64});self.assertEqual(row['status'],'ready-to-commit')
    def test_stale_stage_update_refused(self):
        old=self.new();self.step(old,'learner-complete',[self.artifact(old)])
        with self.assertRaises(work.JournalError):self.step(old,'source-limited')
    def test_artifacts_cannot_escape_learning_root(self):
        row=self.new()
        with self.assertRaises(work.JournalError):self.step(row,'learner-complete',['../../secret'])
    def test_artifact_symlinks_refused(self):
        row=self.new();outside=Path(self.temp.name)/'outside';outside.write_text('secret')
        path=self.root/row['cycleRelativePath']/'street-report.md';path.parent.mkdir(parents=True)
        try:path.symlink_to(outside)
        except OSError:self.skipTest('symlinks unavailable')
        with self.assertRaises((work.JournalError,ValueError)):self.step(row,'learner-complete',[path.relative_to(self.root).as_posix()])
    def test_partial_commit_preserves_pending(self):
        row=self.new();row=self.step(row,'learner-complete',[self.artifact(row)]);row=self.step(row,'judge-complete',details={'judgeDecision':'ACCEPT'})
        row=self.step(row,'ready-to-commit',details={'capsuleId':'a'*64})
        self.assertEqual(self.jobs.pending()[0]['status'],'ready-to-commit')
    def test_rejection_is_never_accepted(self):
        row=self.new();row=self.step(row,'learner-complete',[self.artifact(row)]);row=self.step(row,'rejected',details={'reason':'unfounded'})
        self.assertEqual(self.jobs.pending(),[]);self.assertEqual(row['status'],'rejected')
    def test_semantic_rejection_can_close_reserved_work(self):
        row=self.new();row=self.step(row,'rejected',details={'reason':'SEMANTIC_REJECTED','outcomeClass':'SEMANTIC_REJECTED'})
        self.assertEqual(self.jobs.pending(),[]);self.assertEqual(row['status'],'rejected')
    def test_revision_limited_to_one(self):
        row=self.new();f=self.artifact(row);row=self.step(row,'learner-complete',[f]);row=self.step(row,'revision-needed',details={'judgeDecision':'REVISE'})
        revised=self.artifact(row,'street-report-revision-1.md','revised evidence grounded report');row=self.step(row,'learner-complete',[revised],{'activeLearnerFile':revised})
        with self.assertRaises(work.JournalError):self.step(row,'revision-needed',details={'judgeDecision':'REVISE'})
    def test_source_limited_is_terminal_not_commit(self):
        row=self.step(self.new(),'source-limited');self.assertEqual(self.jobs.pending(),[]);self.assertEqual(row['status'],'source-limited')
    def test_scope_mismatch_refused(self):
        row=self.new()
        with self.assertRaises(work.JournalError):work.WorkJournal(self.root,'other').get(row['id'])
    def test_relocated_root_keeps_relative_artifacts_valid(self):
        row=self.new();row=self.step(row,'learner-complete',[self.artifact(row)])
        dest=Path(self.temp.name)/'relocated';self.root.rename(dest)
        self.assertEqual(work.WorkJournal(dest,'scope-one').get(row['id'])['status'],'learner-complete')
    def test_archive_failure_can_be_recovered(self):
        row=self.new()
        with patch.object(work.os,'replace',side_effect=OSError('interrupted')):
            with self.assertRaises(OSError):self.step(row,'source-limited')
        self.assertEqual(self.jobs.get(row['id'])['status'],'reserved')

    def test_revision_can_replace_judge_output_without_hash_failure(self):
        row=self.new();f=self.artifact(row);row=self.step(row,'learner-complete',[f])
        j=self.artifact(row,'louis-review.md','REVISE: evidence missing')
        row=self.step(row,'revision-needed',[j],{'judgeDecision':'REVISE'})
        revised=self.artifact(row,'street-report-revision-1.md','revised learner report')
        row=self.step(row,'learner-complete',[revised],{'activeLearnerFile':revised})
        (self.root/j).write_text('ACCEPT: correction addresses evidence')
        row=self.step(row,'judge-complete',[j],{'judgeDecision':'ACCEPT'})
        self.assertEqual(row['status'],'judge-complete')

    def test_sync_restoring_old_pending_does_not_repeat_committed_work(self):
        row=self.new();row=self.step(row,'learner-complete',[self.artifact(row)])
        pending=self.jobs._paths(row['id'])[0];old=pending.read_bytes()
        row=self.step(row,'judge-complete',details={'judgeDecision':'ACCEPT'})
        row=self.step(row,'ready-to-commit',details={'capsuleId':'a'*64})
        self.step(row,'committed',details={'stateEntry':{'workId':row['id']}})
        pending.write_bytes(old)
        self.assertEqual(self.jobs.pending(),[])
        self.assertEqual(self.jobs.get(row['id'])['status'],'committed')


    def test_revision_staging_does_not_invalidate_checkpoint(self):
        row=self.new();original=self.artifact(row);row=self.step(row,'learner-complete',[original])
        row=self.step(row,'revision-needed',details={'judgeDecision':'REVISE'})
        revised=self.artifact(row,'street-report-revision-1.md','revised learner report')
        self.assertEqual(self.jobs.get(row['id'])['status'],'revision-needed')
        row=self.step(row,'learner-complete',[revised],{'activeLearnerFile':revised})
        self.assertEqual(row['details']['activeLearnerFile'],revised)
        self.assertIn(original,row['artifactHashes'])
        self.assertIn(revised,row['artifactHashes'])

    def test_revision_may_not_overwrite_original(self):
        row=self.new();original=self.artifact(row);row=self.step(row,'learner-complete',[original])
        row=self.step(row,'revision-needed',details={'judgeDecision':'REVISE'})
        (self.root/original).write_text('changed original')
        with self.assertRaises(work.JournalError):
            self.step(row,'learner-complete',[original])

    def test_revision_requires_explicit_new_artifact(self):
        row=self.new();original=self.artifact(row);row=self.step(row,'learner-complete',[original])
        row=self.step(row,'revision-needed',details={'judgeDecision':'REVISE'})
        with self.assertRaises(work.JournalError):self.step(row,'learner-complete',[original])

    def test_active_revision_path_must_be_hashed_and_expected(self):
        row=self.new();f=self.artifact(row);row=self.step(row,'learner-complete',[f])
        row=self.step(row,'revision-needed',details={'judgeDecision':'REVISE'})
        revised=self.artifact(row,'street-report-revision-1.md','revised')
        with self.assertRaises(work.JournalError):
            self.step(row,'learner-complete',[revised],{'activeLearnerFile':'../../unowned.txt'})

if __name__=='__main__':unittest.main(verbosity=2)
