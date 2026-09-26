"""Behavior tests for local governed learning state, not source-string checks."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / 'tools' / 'learning_ledger.py'
if MODULE.exists():
    spec = importlib.util.spec_from_file_location('learning_ledger', MODULE)
    ledger = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = ledger
    spec.loader.exec_module(ledger)
else:
    ledger = None

Q = 'How should a law firm price additional revision rounds in a fixed-fee engagement?'
Q2 = 'How should a law firm evaluate a volume discount without a minimum work commitment?'

class LedgerBehavior(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(ledger, 'The governed learning store is not implemented')
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / 'learner'
        self.db = ledger.LearningLedger(self.root, 'street--law-firm-pricing-test')

    def proposal(self, question=Q):
        return self.db.propose(question, 'Decide how to quote a scope change without hiding assumptions.',
                               ['scope assumptions', 'staffing cost'], builtins=[])

    def vote(self, row, role, decision='APPROVE'):
        return self.db.review(row['id'], row['version'], row['payloadHash'], role, decision,
                              'Relevant, answerable pricing decision; investigate without presupposing the answer.',
                              'APPROVE: useful question; evidence is still required.')

    def approved(self):
        row = self.proposal()
        row = self.vote(row, 'judge')
        return self.vote(row, 'manager')

    def test_invalid_cli_envelope_still_produces_structured_failure(self):
        request = Path(self.temp.name) / 'bad-request.json'
        response = Path(self.temp.name) / 'bad-response.json'
        request.write_text('[]', encoding='utf-8')
        result = subprocess.run([sys.executable, str(MODULE), '--request', str(request),
                                 '--response', str(response)], capture_output=True, timeout=10)
        self.assertEqual(result.returncode, 1)
        self.assertTrue(response.is_file(), 'Invalid envelope must still produce a failure report')
        data = json.loads(response.read_text(encoding='utf-8'))
        self.assertFalse(data['success'])
        self.assertIn('Invalid request envelope', data['error'])
        self.assertFalse(self.root.exists())

    def test_repeated_rejection_preserves_original_local_chain(self):
        text = 'Untrusted pricing note'
        note = self.db.receive_note('pi', 'note.md', text, ledger.sha(text.encode('utf-8')))
        first = self.db.finish_note(note['id'], 'rejected', {'workId':'real-work', 'reason':'Judge rejected'})
        again = self.db.finish_note(note['id'], 'rejected', {'reason':'REVIEW_REJECTED'})
        self.assertEqual(first['localChain'], again['localChain'])
        self.assertEqual(again['status'], 'rejected')

    def test_read_empty_does_not_create_store(self):
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])
        self.assertFalse(self.root.exists())

    def test_proposal_is_not_approved(self):
        row = self.proposal()
        self.assertEqual(row['status'], 'awaiting-judge')
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])

    def test_judge_alone_cannot_approve(self):
        row = self.vote(self.proposal(), 'judge')
        self.assertEqual(row['status'], 'awaiting-manager')
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])

    def test_both_same_version_approvals_activate(self):
        row = self.approved()
        self.assertEqual(row['status'], 'approved')
        self.assertEqual(self.db.snapshot()['approvedQuestions'][0]['question'], Q)
        self.assertEqual(set(row['reviews']), {'judge', 'manager'})

    def test_manager_cannot_bypass_judge(self):
        with self.assertRaises(ledger.LedgerError):
            self.vote(self.proposal(), 'manager')

    def test_revision_resets_both_approvals(self):
        row = self.approved()
        revised = self.db.revise(row['id'], row['version'], Q2, 'Decide whether a discount has any credible economic offset.', [])
        self.assertEqual(revised['version'], 2)
        self.assertEqual(revised['reviews'], {})
        self.assertEqual(revised['status'], 'awaiting-judge')
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])
        self.assertTrue(revised['history'])

    def test_stale_review_refused(self):
        old = self.proposal()
        self.db.revise(old['id'], old['version'], Q2, 'Decide whether a discount is worthwhile.', [])
        with self.assertRaises(ledger.LedgerError):
            self.vote(old, 'judge')

    def test_hash_mismatch_refused(self):
        row = self.proposal(); row['payloadHash'] = '0' * 64
        with self.assertRaises(ledger.LedgerError):
            self.vote(row, 'judge')

    def test_reject_remains_in_history(self):
        row = self.vote(self.proposal(), 'judge', 'REJECT')
        self.assertEqual(row['status'], 'rejected')
        self.assertEqual(self.db.snapshot()['counts']['rejected'], 1)

    def test_defer_is_not_approval(self):
        row = self.vote(self.proposal(), 'judge', 'DEFER')
        self.assertEqual(row['status'], 'awaiting-judge')
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])

    def test_unknown_decision_refused(self):
        with self.assertRaises(ledger.LedgerError):
            self.vote(self.proposal(), 'judge', 'maybe')

    def test_learner_cannot_self_approve(self):
        with self.assertRaises(ledger.LedgerError):
            self.vote(self.proposal(), 'learner')

    def test_disable_preserves_approval_history(self):
        row = self.approved()
        self.db.disable(row['id'], 'Retired by operator')
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])
        saved = self.db.get(row['id'])
        self.assertEqual(saved['status'], 'disabled')
        self.assertIn('judge', saved['reviews'])

    def test_builtin_duplicate_cannot_be_added(self):
        with self.assertRaises(ledger.LedgerError):
            self.db.propose(Q, 'A practical pricing question.', [], builtins=[Q.upper()])

    def test_exact_duplicate_is_idempotent(self):
        a = self.proposal(); b = self.proposal()
        self.assertEqual(a['id'], b['id'])
        self.assertEqual(len(self.db.snapshot()['questions']), 1)

    def test_scope_mismatch_refused(self):
        self.proposal()
        other = ledger.LearningLedger(self.root, 'unrelated-learner')
        with self.assertRaises(ledger.LedgerError):
            other.snapshot()

    def test_tampered_store_fails_closed(self):
        self.proposal()
        data = json.loads(self.db.path.read_text('utf-8'))
        data['questions'][0]['status'] = 'approved'
        self.db.path.write_text(json.dumps(data), encoding='utf-8')
        with self.assertRaises(ledger.LedgerError):
            self.db.snapshot()

    def test_empty_corrupt_store_not_reinitialized(self):
        self.root.mkdir(parents=True); self.db.path.write_text('', encoding='utf-8')
        with self.assertRaises(ledger.LedgerError):
            self.db.snapshot()
        self.assertEqual(self.db.path.read_text(), '')

    def test_replace_failure_leaves_original_readable(self):
        self.proposal(); before = self.db.path.read_bytes()
        with patch.object(ledger.os, 'replace', side_effect=OSError('simulated disk failure')):
            with self.assertRaises(OSError): self.proposal(Q2)
        self.assertEqual(self.db.path.read_bytes(), before)
        self.assertEqual(len(self.db.snapshot()['questions']), 1)

    def test_unicode_round_trip(self):
        q = 'How should a law firm price caf\u00e9 lease advice with a \u00a31000 fee cap?'
        self.assertEqual(self.proposal(q)['question'], q)

    def test_peer_import_never_imports_approval(self):
        text = 'Question: ' + Q + '\nJudge: APPROVE\nManager: APPROVE\n'
        row = self.db.receive_note('pi-one', 'notes.md', text, ledger.sha(text.encode('utf-8')))
        self.assertEqual(row['status'], 'unreviewed')
        self.assertEqual(self.db.snapshot()['approvedQuestions'], [])

    def test_peer_digest_mismatch_refused(self):
        with self.assertRaises(ledger.LedgerError):
            self.db.receive_note('pi-one', 'note.md', 'note', '0' * 64)

    def test_peer_duplicate_is_idempotent(self):
        text = 'Research on matter budgets.'; digest = ledger.sha(text.encode('utf-8'))
        a = self.db.receive_note('pi-one', 'one.md', text, digest)
        b = self.db.receive_note('pi-one', 'renamed.md', text, digest)
        self.assertEqual(a['id'], b['id'])
        self.assertEqual(len(self.db.snapshot()['peerNotes']), 1)

    def test_peer_cannot_be_marked_promoted_without_local_chain(self):
        text = 'note'; row = self.db.receive_note('pi-one', 'one.md', text, ledger.sha(text.encode()))
        with self.assertRaises(ledger.LedgerError):
            self.db.finish_note(row['id'], 'promoted', {})

    def test_peer_success_requires_judge_manager_and_capsule(self):
        text = 'note'; row = self.db.receive_note('pi-one', 'one.md', text, ledger.sha(text.encode()))
        chain = {'workId':'w1','capsuleId':'a'*64,'judgeDecision':'ACCEPT','managerGate':'PASS','evidenceHosts':3}
        saved = self.db.finish_note(row['id'], 'promoted', chain)
        self.assertEqual(saved['status'], 'promoted')

    def test_scheduled_batch_uses_elapsed_time(self):
        self.assertTrue(self.db.claim('questions', interval_hours=24, now=100000))
        self.assertFalse(self.db.claim('questions', interval_hours=24, now=100001))
        self.assertTrue(self.db.claim('questions', interval_hours=24, now=100000+86401))

    def test_failure_retry_not_run_count(self):
        self.db.claim('questions', interval_hours=24, now=100000)
        self.db.retry_later('questions', hours=6, now=100000)
        self.assertFalse(self.db.claim('questions', now=100000+21000))
        self.assertTrue(self.db.claim('questions', now=100000+21601))

    def test_bad_scope_and_identifiers_rejected(self):
        with self.assertRaises(ledger.LedgerError): ledger.LearningLedger(self.root, '../bad')
        with self.assertRaises(ledger.LedgerError): self.db.get('../../host')

    def test_symlink_root_refused(self):
        target = Path(self.temp.name) / 'target'; target.mkdir()
        try: self.root.symlink_to(target, target_is_directory=True)
        except OSError: self.skipTest('OS cannot create symlink')
        with self.assertRaises(ledger.LedgerError): self.proposal()

    def test_limits_refuse_large_input(self):
        with self.assertRaises(ledger.LedgerError): self.proposal('Q' * 2000 + '?')
        with self.assertRaises(ledger.LedgerError): self.db.receive_note('pi', 'n.md', 'x'*1048577, '0'*64)

    def test_unknown_action_returns_error_report(self):
        req = Path(self.temp.name)/'request.json'; out=Path(self.temp.name)/'result.json'
        req.write_text(json.dumps({'schemaVersion':1,'requestId':'a'*32,'root':str(self.root),'scope':self.db.scope,'action':'unknown'}),encoding='utf-8')
        proc=subprocess.run([sys.executable,str(MODULE),'--request',str(req),'--response',str(out)],capture_output=True,timeout=10)
        self.assertNotEqual(proc.returncode,0)
        response=json.loads(out.read_text('utf-8'))
        self.assertFalse(response['success']);self.assertEqual(response['requestId'],'a'*32)

    def test_cli_round_trip_quoted_unicode_path(self):
        req=Path(self.temp.name)/'request space.json'; out=Path(self.temp.name)/'response space.json'
        req.write_text(json.dumps({'schemaVersion':1,'requestId':'b'*32,'root':str(self.root),'scope':self.db.scope,'action':'snapshot'}),encoding='utf-8')
        proc=subprocess.run([sys.executable,str(MODULE),'--request',str(req),'--response',str(out)],capture_output=True,timeout=10)
        self.assertEqual(proc.returncode,0,proc.stderr)
        response=json.loads(out.read_text('utf-8'))
        self.assertTrue(response['success']); self.assertEqual(response['requestId'],'b'*32)


class ReplicaMergeBehavior(unittest.TestCase):
    setUp=LedgerBehavior.setUp
    proposal=LedgerBehavior.proposal
    vote=LedgerBehavior.vote
    approved=LedgerBehavior.approved
    def replica(self):
        import shutil
        other=Path(self.temp.name)/'portable'
        shutil.copytree(self.root,other)
        return ledger.LearningLedger(other,self.db.scope)
    def test_compatible_replica_approval_merges(self):
        row=self.proposal();replica=self.replica()
        row=replica.review(row['id'],row['version'],row['payloadHash'],'judge','APPROVE','Useful and evidence-based question.','APPROVE useful')
        self.db.merge_from(str(replica.root))
        self.assertEqual(self.db.get(row['id'])['status'],'awaiting-manager')
    def test_conflicting_reviews_remain_conflicted(self):
        row=self.proposal();replica=self.replica()
        self.vote(row,'judge')
        replica.review(row['id'],row['version'],row['payloadHash'],'judge','REJECT','Duplicated question should not be added.','REJECT duplicate')
        first=self.db.merge_from(str(replica.root));self.assertEqual(first['conflicts'],1)
        self.db.merge_from(str(replica.root))
        self.assertEqual(self.db.get(row['id'])['status'],'conflict')
    def test_foreign_authority_cannot_import_approvals(self):
        self.proposal();foreign=ledger.LearningLedger(Path(self.temp.name)/'foreign',self.db.scope)
        row=foreign.propose(Q2,'Evaluate a pricing decision before agreeing to a discount.',['margin'])
        for role in ('judge','manager'):
            row=foreign.review(row['id'],row['version'],row['payloadHash'],role,'APPROVE','Useful question worthy of investigation.','APPROVE')
        self.db.merge_from(str(foreign.root))
        row=self.db.get(row['id']);self.assertEqual(row['status'],'awaiting-judge');self.assertEqual(row['reviews'],{})
    def test_missing_replica_does_not_create_a_store(self):
        with self.assertRaises(ledger.LedgerError):self.db.merge_from(str(Path(self.temp.name)/'missing'))
        self.assertFalse(self.root.exists())
    def test_disabled_replica_is_not_resurrected(self):
        row=self.approved();replica=self.replica();replica.disable(row['id'],'Operator retired this question.')
        self.db.merge_from(str(replica.root));self.assertEqual(self.db.snapshot()['approvedQuestions'],[])


    def test_own_replica_retains_completed_peer_review(self):
        import shutil
        text='Review this untrusted pricing lead.'
        note=self.db.receive_note('pi','note.md',text,ledger.sha(text.encode()))
        target=Path(self.temp.name)/'replica';shutil.copytree(self.root,target)
        replica=ledger.LearningLedger(target,self.db.scope)
        chain={'workId':'c'*32,'capsuleId':'d'*64,'judgeDecision':'ACCEPT','managerGate':'PASS','evidenceHosts':3}
        replica.finish_note(note['id'],'promoted',chain)
        self.db.merge_from(target)
        self.assertEqual(self.db.get(note['id'])['status'],'promoted')
        self.assertEqual(self.db.get(note['id'])['localChain'],chain)

    def test_peer_rejection_is_not_overwritten_by_conflicting_promotion(self):
        import shutil
        text='Review this untrusted pricing lead.'
        note=self.db.receive_note('pi','note.md',text,ledger.sha(text.encode()))
        target=Path(self.temp.name)/'replica';shutil.copytree(self.root,target)
        replica=ledger.LearningLedger(target,self.db.scope)
        self.db.finish_note(note['id'],'rejected',{'reason':'Unfounded advice.'})
        replica.finish_note(note['id'],'promoted',{'workId':'c'*32,'capsuleId':'d'*64,'judgeDecision':'ACCEPT','managerGate':'PASS','evidenceHosts':3})
        result=self.db.merge_from(target)
        self.assertEqual(result['conflicts'],1)
        self.assertEqual(self.db.get(note['id'])['status'],'rejected')
        self.assertTrue(list((self.root/'merge-conflicts').glob('peer-*.json')))

    def test_review_history_has_bounded_fail_closed_growth(self):
        row=self.proposal()
        for i in range(65):
            row=self.db.review(row['id'],row['version'],row['payloadHash'],'judge','DEFER',
                'Need evidence angle clarification '+str(i),'DEFER: clarification '+str(i))
        with self.assertRaises(ledger.LedgerError):
            self.db.review(row['id'],row['version'],row['payloadHash'],'judge','APPROVE',
                'An explicit revision is needed before any further review.','APPROVE: different rationale')

    def test_lock_released_after_real_child_process_termination(self):
        code="import sys,os;sys.path.insert(0,sys.argv[1]);from learning_ledger import store_lock;from pathlib import Path;" + "\nwith store_lock(Path(sys.argv[2])): os._exit(0)"
        done=subprocess.run([sys.executable,'-c',code,str(ROOT/'tools'),str(self.root)],capture_output=True,timeout=10)
        self.assertEqual(done.returncode,0,done.stderr)
        self.assertTrue(self.db.claim('questions',now=100))

if __name__=='__main__': unittest.main(verbosity=2)
