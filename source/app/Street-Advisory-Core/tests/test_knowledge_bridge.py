"""Behavioral tests use real temporary files and the actual remote subprocess."""
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

# Tests must not add unmanifested __pycache__ files to a release package.
sys.dont_write_bytecode = True

MODULE = Path(__file__).resolve().parents[1] / 'tools/street_knowledge_bridge.py'
bridge = None
if MODULE.exists():
    spec = importlib.util.spec_from_file_location('street_knowledge_bridge', MODULE)
    bridge = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(bridge)

class ImplementationExists(unittest.TestCase):
    def test_transport_is_implemented(self):
        self.assertTrue(MODULE.is_file(), 'No independent knowledge-only transport exists')

@unittest.skipIf(bridge is None, 'implementation not yet present')
class BridgeBehavior(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.workspace = self.root / 'Pi Workspace'
        self.workspace.mkdir()
        self.inbox = self.root / 'Street Inbox'
        self.peer = 'pc-test'
    def make_link(self, link, target, directory=False):
        try:
            link.symlink_to(target, target_is_directory=directory)
        except (OSError, NotImplementedError) as exc:
            self.skipTest('Host cannot create a test symlink (permissions/filesystem): '+str(exc))
    def tearDown(self):
        self.temp.cleanup()
    def request(self, text='Reviewed finding, with uncertainty.\n', apply=False):
        return bridge.make_request(str(self.workspace), self.peer, text, apply)
    def snapshot(self):
        return self.workspace / 'memory/street-advisory' / self.peer / 'snapshot.md'
    def outbox(self, name='finding.md', text='A remote claim needs review.\n'):
        outbox = self.workspace / 'street-advisory-outbox'
        outbox.mkdir(exist_ok=True)
        (outbox / name).write_text(text, encoding='utf-8')
    def test_preview_makes_no_remote_files(self):
        result=bridge.serve_request(self.request())
        self.assertEqual(result['snapshotStatus'], 'create')
        self.assertEqual(list(self.workspace.iterdir()), [])
    def test_apply_creates_snapshot_and_preserves_configuration(self):
        sentinel=self.workspace/'AGENTS.md';sentinel.write_text('Original personality')
        config=self.workspace/'openclaw.json';config.write_text('{"model":"chatgpt","secret":"stay-local"}')
        result=bridge.serve_request(self.request(apply=True))
        self.assertTrue(result['success'])
        self.assertEqual(self.snapshot().read_text(), 'Reviewed finding, with uncertainty.\n')
        self.assertEqual(sentinel.read_text(),'Original personality')
        self.assertIn('stay-local',config.read_text())
    def test_idempotent_snapshot_does_not_rewrite(self):
        bridge.serve_request(self.request(apply=True));before=self.snapshot().stat().st_mtime_ns
        result=bridge.serve_request(self.request(apply=True))
        self.assertEqual(result['snapshotStatus'],'unchanged')
        self.assertEqual(before,self.snapshot().stat().st_mtime_ns)
    def test_update_archives_previous_snapshot_outside_memory(self):
        bridge.serve_request(self.request('old fact',True))
        result=bridge.serve_request(self.request('new fact',True))
        self.assertEqual(result['snapshotStatus'],'update')
        self.assertEqual(self.snapshot().read_text(),'new fact')
        archives=list((self.workspace/'.street-advisory-bridge'/self.peer/'archive').glob('*.md'))
        self.assertEqual([p.read_text() for p in archives],['old fact'])
    def test_unknown_existing_snapshot_is_not_overwritten(self):
        self.snapshot().parent.mkdir(parents=True);self.snapshot().write_text('Independent edit')
        result=bridge.serve_request(self.request(apply=True))
        self.assertFalse(result['success']);self.assertEqual(result['snapshotStatus'],'conflict')
        self.assertEqual(self.snapshot().read_text(),'Independent edit')
    def test_conflict_stays_conflict_on_repeated_sync(self):
        bridge.serve_request(self.request('old fact',True));self.snapshot().write_text('Pi edit')
        for content in ('PC change one','PC change two'):
            result=bridge.serve_request(self.request(content,True))
            self.assertEqual(result['snapshotStatus'],'conflict')
            self.assertEqual(self.snapshot().read_text(),'Pi edit')
    def test_only_explicit_outbox_is_exported(self):
        self.outbox();(self.workspace/'MEMORY.md').write_text('Private user memory')
        result=bridge.serve_request(self.request())
        self.assertEqual([r['name'] for r in result['incoming']],['finding.md'])
        self.assertNotIn('Private user memory',json.dumps(result))
    def test_receive_is_content_addressed_and_unreviewed(self):
        self.outbox();response=bridge.serve_request(self.request(apply=True))
        result=bridge.receive_response(response,self.peer,str(self.inbox),apply=True)
        self.assertEqual(result['added'],1)
        metadata=list(self.inbox.glob('*.json'))
        self.assertEqual(len(metadata),1)
        self.assertEqual(json.loads(metadata[0].read_text())['status'],'unreviewed')
        self.assertEqual(len(list(self.inbox.glob('*.md'))),1)
    def test_receive_preview_makes_no_local_files(self):
        self.outbox();response=bridge.serve_request(self.request())
        bridge.receive_response(response,self.peer,str(self.inbox),apply=False)
        self.assertFalse(self.inbox.exists())
    def test_receive_deduplicates(self):
        self.outbox();response=bridge.serve_request(self.request(apply=True))
        bridge.receive_response(response,self.peer,str(self.inbox),apply=True)
        result=bridge.receive_response(response,self.peer,str(self.inbox),apply=True)
        self.assertEqual(result['added'],0);self.assertEqual(result['duplicates'],1)
    def test_removing_remote_outbox_does_not_delete_local_history(self):
        self.outbox();bridge.receive_response(bridge.serve_request(self.request(apply=True)),self.peer,str(self.inbox),True)
        (self.workspace/'street-advisory-outbox/finding.md').unlink()
        bridge.receive_response(bridge.serve_request(self.request(apply=True)),self.peer,str(self.inbox),True)
        self.assertEqual(len(list(self.inbox.glob('*.md'))),1)
    def test_peer_traversal_rejected(self):
        with self.assertRaises(bridge.BridgeError):bridge.make_request(str(self.workspace),'../escape','text',True)
    def test_relative_workspace_rejected(self):
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(bridge.make_request('relative','pc-test','text',True))
    def test_snapshot_digest_tampering_rejected(self):
        request=self.request();request['snapshot']['sha256']='0'*64
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(request)
    def test_response_digest_tampering_rejected(self):
        self.outbox();response=bridge.serve_request(self.request());response['incoming'][0]['text']='tampered'
        with self.assertRaises(bridge.BridgeError):bridge.receive_response(response,self.peer,str(self.inbox),True)
        self.assertFalse(self.inbox.exists())
    def test_response_receipt_matches_requested_snapshot(self):
        request=self.request();response=bridge.serve_request(request)
        bridge.check_response_receipt(response,request)
        response['snapshotSha256']='0'*64
        with self.assertRaises(bridge.BridgeError):bridge.check_response_receipt(response,request)
    def test_response_receipt_matches_requested_apply_mode(self):
        request=self.request();response=bridge.serve_request(request)
        response['applied']=True
        with self.assertRaises(bridge.BridgeError):bridge.check_response_receipt(response,request)
    def test_response_peer_mismatch_rejected(self):
        response=bridge.serve_request(self.request());response['peerId']='another-pc'
        with self.assertRaises(bridge.BridgeError):bridge.receive_response(response,self.peer,str(self.inbox),True)
    def test_duplicate_response_names_rejected(self):
        self.outbox();response=bridge.serve_request(self.request());response['incoming']*=2
        with self.assertRaises(bridge.BridgeError):bridge.receive_response(response,self.peer,str(self.inbox),True)
    def test_symlink_workspace_rejected(self):
        link=self.root/'linked';self.make_link(link,self.workspace,True)
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(bridge.make_request(str(link),self.peer,'x',True))
    def test_symlink_ancestor_rejected(self):
        child=self.workspace/'child';child.mkdir();link=self.root/'ancestor';self.make_link(link,self.workspace,True)
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(bridge.make_request(str(link/'child'),self.peer,'x',True))
    def test_symlink_memory_directory_rejected(self):
        elsewhere=self.root/'elsewhere';elsewhere.mkdir();self.make_link(self.workspace/'memory',elsewhere,True)
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(self.request(apply=True))
        self.assertEqual(list(elsewhere.iterdir()),[])
    def test_symlink_outbox_file_rejected(self):
        self.outbox();private=self.root/'private.md';private.write_text('Private')
        self.make_link(self.workspace/'street-advisory-outbox/leak.md',private)
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(self.request(apply=True))
        self.assertFalse(self.snapshot().exists())
    def test_symlink_metadata_rejected(self):
        elsewhere=self.root/'meta';elsewhere.mkdir();self.make_link(self.workspace/'.street-advisory-bridge',elsewhere,True)
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(self.request(apply=True))
    def test_symlink_local_inbox_rejected(self):
        self.make_link(self.inbox,self.workspace,True);response=bridge.serve_request(self.request())
        with self.assertRaises(bridge.BridgeError):bridge.receive_response(response,self.peer,str(self.inbox),True)
    def test_oversize_snapshot_rejected(self):
        with self.assertRaises(bridge.BridgeError):bridge.make_request(str(self.workspace),self.peer,'x'*(bridge.MAX_SNAPSHOT+1),True)
    def test_oversize_outbox_rejected_before_snapshot_commit(self):
        self.outbox(text='x'*(bridge.MAX_DOCUMENT+1))
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(self.request(apply=True))
        self.assertFalse(self.snapshot().exists())
    def test_non_markdown_files_never_exported(self):
        self.outbox();(self.workspace/'street-advisory-outbox/credentials.json').write_text('secret')
        result=bridge.serve_request(self.request());self.assertEqual(len(result['incoming']),1)
    def test_unicode_text_survives(self):
        self.outbox(text='Evidence caf\u00e9, cost \u00a3100.\n')
        response=bridge.serve_request(self.request('R\u00e9sum\u00e9',True))
        self.assertEqual(self.snapshot().read_text(encoding='utf-8'),'R\u00e9sum\u00e9')
        self.assertEqual(response['incoming'][0]['text'],'Evidence caf\u00e9, cost \u00a3100.\n')
    def test_ssh_arguments_are_not_shell_input(self):
        command=bridge.ssh_command('pi@raspberrypi.local')
        self.assertIn('StrictHostKeyChecking=yes',command);self.assertIn('BatchMode=yes',command)
        for bad in ('-oProxyCommand=evil','pi@host;touch /tmp/x','pi@host$(id)','pi@host\nfoo'):
            with self.assertRaises(bridge.BridgeError):bridge.ssh_command(bad)
    def test_remote_bootstrap_runs_real_helper(self):
        envelope=bridge.remote_envelope(self.request(apply=True),MODULE)
        output=bridge.run_bounded([sys.executable,'-c',bridge.BOOTSTRAP],envelope,timeout=10)
        response=json.loads(output);self.assertTrue(response['success']);self.assertTrue(self.snapshot().exists())
    def test_subprocess_deadline(self):
        with self.assertRaises(bridge.BridgeError):bridge.run_bounded([sys.executable,'-c','import time;time.sleep(5)'],b'',timeout=0.1)
    def test_subprocess_output_bound(self):
        with self.assertRaises(bridge.BridgeError):bridge.run_bounded([sys.executable,'-c','print("x"*100000)'],b'',timeout=10,max_output=1000)
    def test_cli_local_preview_and_apply(self):
        config=self.root/'bridge.json';snapshot=self.root/'source.md';snapshot.write_text('CLI reference')
        config.write_text(json.dumps({'schemaVersion':1,'peerId':self.peer,'transport':'local','workspace':str(self.workspace),'inbox':str(self.inbox)}))
        for flags in ([],['--apply']):
            proc=subprocess.run([sys.executable,str(MODULE),'--config',str(config),'--snapshot',str(snapshot),*flags],capture_output=True,text=True)
            self.assertEqual(proc.returncode,0,proc.stderr)
            result=json.loads(proc.stdout);self.assertEqual(result['applied'],bool(flags))
        self.assertEqual(self.snapshot().read_text(),'CLI reference')
    def test_retirement_refresh_replaces_active_snapshot_not_history(self):
        bridge.serve_request(self.request('accepted A\naccepted B',True))
        bridge.serve_request(self.request('accepted B',True))
        self.assertNotIn('accepted A',self.snapshot().read_text())
        self.assertEqual(len(list((self.workspace/'memory').rglob('*.md'))),1)
    def test_corrupt_state_fails_closed(self):
        bridge.serve_request(self.request('known',True))
        state=self.workspace/'.street-advisory-bridge'/self.peer/'state.json';state.write_text('{')
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(self.request('new',True))
        self.assertEqual(self.snapshot().read_text(),'known')
    def test_existing_lock_is_not_stolen(self):
        root=self.workspace/'.street-advisory-bridge'/self.peer;root.mkdir(parents=True)
        (root/'exchange.lock').write_text('inspect owner before removing')
        with self.assertRaises(bridge.BridgeError):bridge.serve_request(self.request(apply=True))
        self.assertTrue((root/'exchange.lock').exists())

if __name__=='__main__':unittest.main(verbosity=2)
