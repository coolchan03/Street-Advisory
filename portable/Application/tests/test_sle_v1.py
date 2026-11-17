"""SLE v1 export, integrity and opt-in regression tests."""
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

sys.dont_write_bytecode = True
TOOL = Path(__file__).resolve().parents[1] / "tools" / "street_sle_v1.py"
spec = importlib.util.spec_from_file_location("street_sle_v1", TOOL)
sle = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sle)


class ExchangeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.source = self.root / "source.zip"
        self.output = self.root / "out.zip"
        self.cid = "a" * 64
        self.second = "b" * 64
        self.write_source()

    def tearDown(self):
        self.temp.cleanup()

    def write_source(self, record=None, wrong_hash=False):
        record = record or {"capsuleId": self.cid, "core": {"question": "Test question"}}
        raw = json.dumps(record, sort_keys=True).encode("utf-8")
        row = {"path": "records/" + self.cid + ".json",
               "capsuleId": self.cid,
               "sha256": "f" * 64 if wrong_hash else sle.sha(raw)}
        metadata = {"schemaVersion": 2, "bundleType": "street-advisory-knowledge-bundle",
                    "records": [row]}
        with zipfile.ZipFile(self.source, "w") as z:
            z.writestr("manifest.json", json.dumps(metadata))
            z.writestr(row["path"], raw)

    def test_explicit_export_is_one_way_quarantined_and_no_docs(self):
        result = sle.export(self.source, self.output, [self.cid])
        self.assertTrue(result["ok"])
        self.assertEqual(sle.verify(self.output)["recordCount"], 1)
        with zipfile.ZipFile(self.output) as z:
            self.assertEqual(set(z.namelist()), {"manifest.json", "records/" + self.cid + ".json"})
            m = json.loads(z.read("manifest.json"))
        self.assertEqual(m["direction"], "client-to-pi")
        self.assertEqual(m["reviewPolicy"], "quarantine-imported-candidates")
        self.assertFalse(m["evidenceIncluded"])

    def test_reject_hash_mismatch(self):
        self.write_source(wrong_hash=True)
        with self.assertRaises(sle.ExchangeError):
            sle.export(self.source, self.output, [self.cid])
        self.assertFalse(self.output.exists())

    def test_reject_missing_id_without_partial_output(self):
        with self.assertRaises(sle.ExchangeError):
            sle.export(self.source, self.output, [self.second])
        self.assertFalse(self.output.exists())

    def test_reject_duplicate_ids(self):
        with self.assertRaises(sle.ExchangeError):
            sle.export(self.source, self.output, [self.cid, self.cid])

    def test_reject_overwrite(self):
        sle.export(self.source, self.output, [self.cid])
        with self.assertRaises(sle.ExchangeError):
            sle.export(self.source, self.output, [self.cid])

    def test_detect_tampering(self):
        sle.export(self.source, self.output, [self.cid])
        tampered = self.root / "tampered.zip"
        with zipfile.ZipFile(self.output) as original:
            with zipfile.ZipFile(tampered, "w") as changed:
                for name in original.namelist():
                    content = original.read(name)
                    changed.writestr(name, b"corrupted" if name.endswith(".json") and name != "manifest.json" else content)
        with self.assertRaises(sle.ExchangeError):
            sle.verify(tampered)

    def test_cli_requires_explicit_authorization(self):
        p = subprocess.run([sys.executable, "-B", str(TOOL), "export",
                            "--source-bundle", str(self.source), "--destination", str(self.output),
                            "--capsule-id", self.cid], capture_output=True, text=True)
        self.assertNotEqual(p.returncode, 0)
        self.assertFalse(self.output.exists())

    def test_reject_unsafe_zip_entry(self):
        with zipfile.ZipFile(self.source, "a") as z:
            z.writestr("../outside.txt", "no")
        with self.assertRaises(sle.ExchangeError):
            sle.export(self.source, self.output, [self.cid])


if __name__ == "__main__":
    unittest.main()
