import hashlib
import importlib.util
import json
import sys
from pathlib import Path, PureWindowsPath
import tempfile
import unittest

# Tests must not add unmanifested __pycache__ files to a release package.
sys.dont_write_bytecode = True

MODULE=Path(__file__).resolve().parents[1]/'tools/ollama_store_subset.py'
subset=None
if MODULE.exists():
    spec=importlib.util.spec_from_file_location('ollama_store_subset',MODULE)
    subset=importlib.util.module_from_spec(spec);spec.loader.exec_module(subset)

class Exists(unittest.TestCase):
    def test_subset_export_implemented(self):self.assertTrue(MODULE.exists())

@unittest.skipIf(subset is None,'implementation not yet present')
class SubsetTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name)
        self.source=self.root/'source';self.destination=self.root/'destination'
        (self.source/'blobs').mkdir(parents=True)
        self.content=b'model weights fixture';self.digest=hashlib.sha256(self.content).hexdigest()
        self.blob=self.source/'blobs'/('sha256-'+self.digest);self.blob.write_bytes(self.content)
        self.manifest={'schemaVersion':2,'config':{'digest':'sha256:'+self.digest},'layers':[{'digest':'sha256:'+self.digest}]}
        self.tag('deepseek/latest');self.tag('deepseek-q5/latest')
    def make_link(self, link, target, directory=False):
        try:
            link.symlink_to(target, target_is_directory=directory)
        except (OSError, NotImplementedError) as exc:
            self.skipTest('Host cannot create a test symlink (permissions/filesystem): '+str(exc))
    def tearDown(self):self.temp.cleanup()
    def tag(self,suffix,registry='registry.ollama.ai',namespace='library'):
        path=self.source/'manifests'/registry/namespace/suffix;path.parent.mkdir(parents=True,exist_ok=True)
        path.write_text(json.dumps(self.manifest));return path
    def test_different_windows_drives_are_disjoint(self):
        self.assertFalse(subset.paths_overlap(PureWindowsPath('C:/models'),PureWindowsPath('E:/portable/OllamaModels')))
        self.assertTrue(subset.paths_overlap(PureWindowsPath('C:/models'),PureWindowsPath('C:/models/copy')))
    def test_capacity_preview_includes_largest_selected_file(self):
        report=subset.copy_subset(self.source,self.destination,['deepseek:latest'],preview=True)
        selected=list((self.source/'manifests').rglob('latest'))[:1]+[self.blob]
        self.assertEqual(report['largestFileBytes'],max(p.stat().st_size for p in selected))
        self.assertFalse(self.destination.exists())
    def test_shared_blobs_copied_only_once(self):
        result=subset.copy_subset(self.source,self.destination,['deepseek:latest','deepseek-q5:latest'])
        self.assertEqual(result['blobCount'],1);self.assertEqual(result['manifestCount'],2)
        self.assertEqual(len(list((self.destination/'blobs').iterdir())),1)
        self.assertEqual(self.blob.read_bytes(),self.content)
    def test_unreferenced_weights_and_aliases_excluded(self):
        unused=self.source/'blobs'/('sha256-'+'f'*64);unused.write_bytes(b'old unused model')
        self.tag('old-model/latest')
        subset.copy_subset(self.source,self.destination,['deepseek:latest'])
        self.assertFalse((self.destination/'blobs'/unused.name).exists())
        self.assertFalse((self.destination/'manifests/registry.ollama.ai/library/old-model').exists())
        self.assertTrue(unused.exists())
    def test_bare_name_normalizes_latest(self):
        result=subset.copy_subset(self.source,self.destination,['deepseek'])
        self.assertEqual(result['manifestCount'],1)
    def test_namespace_supported(self):
        self.tag('special/tag',namespace='publisher')
        result=subset.copy_subset(self.source,self.destination,['publisher/special:tag'])
        self.assertEqual(result['manifestCount'],1)
    def test_missing_manifest_rejected(self):
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,['missing:latest'])
        self.assertFalse(self.destination.exists())
    def test_corrupt_blob_rejected(self):
        self.blob.write_bytes(b'corrupt')
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,['deepseek'])
        self.assertFalse((self.destination/'blobs'/self.blob.name).exists())
    def test_missing_blob_rejected_before_copy(self):
        self.blob.unlink()
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,['deepseek'])
        self.assertFalse(self.destination.exists())
    def test_invalid_digest_rejected(self):
        self.manifest['config']['digest']='sha256:../../outside';self.tag('deepseek/latest')
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,['deepseek'])
    def test_traversal_model_rejected(self):
        for name in ('../secret','deepseek:../../x','/absolute','a//b','-flag','model;echo'):
            with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,[name])
    def test_source_destination_overlap_rejected(self):
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.source/'copy',['deepseek'])
    def test_nonempty_destination_rejected(self):
        self.destination.mkdir();(self.destination/'keep').write_text('keep')
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,['deepseek'])
        self.assertEqual((self.destination/'keep').read_text(),'keep')
    def test_symlink_blob_rejected(self):
        external=self.root/'external';external.write_bytes(self.content);self.blob.unlink();self.make_link(self.blob,external)
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,['deepseek'])
    def test_symlink_destination_ancestor_rejected(self):
        link=self.root/'link';self.make_link(link,self.source,True)
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,link/'copy',['deepseek'])
    def test_duplicate_requested_tags_deduplicated(self):
        result=subset.copy_subset(self.source,self.destination,['deepseek','deepseek:latest'])
        self.assertEqual(result['manifestCount'],1)
    def test_empty_selection_rejected(self):
        with self.assertRaises(subset.SubsetError):subset.copy_subset(self.source,self.destination,[])
    def test_preview_does_not_write_destination(self):
        result=subset.copy_subset(self.source,self.destination,['deepseek'],preview=True)
        self.assertTrue(result['preview']);self.assertFalse(self.destination.exists())
    def test_blob_bytes_exact(self):
        subset.copy_subset(self.source,self.destination,['deepseek'])
        result=(self.destination/'blobs'/self.blob.name).read_bytes()
        self.assertEqual(hashlib.sha256(result).hexdigest(),self.digest)

if __name__=='__main__':unittest.main(verbosity=2)
