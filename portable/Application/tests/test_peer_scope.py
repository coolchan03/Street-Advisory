"""Behavioral regressions for the learner-bound knowledge transport."""
from pathlib import Path
import importlib.util
import sys
sys.dont_write_bytecode = True
import tempfile
import unittest
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('bridge_scope_test',ROOT/'tools/street_knowledge_bridge.py')
bridge=importlib.util.module_from_spec(spec);spec.loader.exec_module(bridge)
class ScopeTests(unittest.TestCase):
    def test_scope_validator_is_available(self):
        self.assertTrue(callable(getattr(bridge,'validate_learner_scope',None)))
    def test_scope_match_is_allowed(self):
        fn=getattr(bridge,'validate_learner_scope',None)
        self.assertIsNotNone(fn,'scope validator missing')
        self.assertIsNone(fn({'learnerScope':'learner-a--pricing--0123456789abcdef'},'learner-a--pricing--0123456789abcdef'))
    def test_different_scope_is_rejected(self):
        fn=getattr(bridge,'validate_learner_scope',None)
        self.assertIsNotNone(fn,'scope validator missing')
        with self.assertRaises(bridge.BridgeError): fn({'learnerScope':'other'},'current')
    def test_unbound_legacy_config_requires_explicit_binding(self):
        fn=getattr(bridge,'validate_learner_scope',None)
        self.assertIsNotNone(fn,'scope validator missing')
        with self.assertRaises(bridge.BridgeError):fn({},'current')
    def test_direct_legacy_cli_is_still_usable_for_fixtures(self):
        fn=getattr(bridge,'validate_learner_scope',None)
        self.assertIsNotNone(fn,'scope validator missing')
        self.assertIsNone(fn({},None))
    def test_parent_traversal_scope_rejected(self):
        fn=getattr(bridge,'validate_learner_scope',None)
        self.assertIsNotNone(fn,'scope validator missing')
        with self.assertRaises(bridge.BridgeError):fn({'learnerScope':'../outside'},'../outside')
    def test_inbound_receipt_records_scope(self):
        import inspect
        self.assertIn('learner_scope',inspect.signature(bridge.receive_response).parameters)
        with tempfile.TemporaryDirectory() as t:
            root=Path(t); ws=root/'remote';ws.mkdir(); out=ws/'street-advisory-outbox';out.mkdir()
            (out/'note.md').write_bytes(b'Pricing evidence requires review.\n')
            response=bridge.serve_request(bridge.make_request(str(ws),'pc-test','Reference',True))
            inbox=root/'inbox'
            bridge.receive_response(response,'pc-test',str(inbox),True,learner_scope='current')
            rows=list(inbox.glob('*.json'));self.assertEqual(len(rows),1)
            import json
            meta=json.loads(rows[0].read_bytes());self.assertEqual(meta['learnerScope'],'current');self.assertEqual(meta['status'],'unreviewed')
    def test_existing_note_from_other_scope_is_not_reused(self):
        import inspect
        self.assertIn('learner_scope',inspect.signature(bridge.receive_response).parameters)
        with tempfile.TemporaryDirectory() as t:
            root=Path(t);ws=root/'remote';ws.mkdir();out=ws/'street-advisory-outbox';out.mkdir();(out/'note.md').write_bytes(b'Claim\n')
            response=bridge.serve_request(bridge.make_request(str(ws),'pc-test','Reference',True));inbox=root/'inbox'
            bridge.receive_response(response,'pc-test',str(inbox),True,learner_scope='old')
            with self.assertRaises(bridge.BridgeError):bridge.receive_response(response,'pc-test',str(inbox),True,learner_scope='new')
if __name__=='__main__':unittest.main(verbosity=2)
