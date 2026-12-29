"""Synthetic public inventory tests; no installed Toolkit or network access."""
import hashlib,importlib.util,json,os,stat,tempfile,unittest
from types import SimpleNamespace
from unittest.mock import patch
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('public_source_verifier',ROOT/'tools/release/verify-source.py')
verifier=importlib.util.module_from_spec(spec);spec.loader.exec_module(verifier)
def write(p,x):p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes((json.dumps(x,indent=2)+'\n').encode())
def row(root,n):
 raw=(root/n).read_bytes();return dict(path=n,sha256=hashlib.sha256(raw).hexdigest(),byteLength=len(raw))
class InventoryTests(unittest.TestCase):
 def fixture(self):
  root=Path(tempfile.mkdtemp(prefix='toolkit-inventory-'));(root/'VERSION').write_bytes(b'1.1.0\n')
  write(root/'package.json',dict(packageVersion='1.1.0',files=[]))
  ci=root/'.github/workflows/check.yml';ci.parent.mkdir(parents=True);ci.write_bytes(b'name: synthetic\n')
  rights=dict(files=[row(root,'VERSION'),row(root,'.github/workflows/check.yml')],thirdPartyNotices=[],generatedMetadata=['licenses/original-files.json','package.json','tools/release/build-inputs.json'])
  write(root/'licenses/original-files.json',rights)
  control=dict(schemaVersion=2,version='1.1.0',files=[row(root,n) for n in ['VERSION','package.json','licenses/original-files.json']],developmentFiles=[row(root,'.github/workflows/check.yml')])
  write(root/'tools/release/build-inputs.json',control);return root,control
 def test_source_and_distribution_are_distinct(self):
  r,c=self.fixture();self.assertEqual(verifier.verify(r)['developmentFiles'],1)
  (r/'.github/workflows/check.yml').unlink() # Exact owned synthetic fixture only.
  self.assertEqual(verifier.verify(r,True)['developmentFiles'],0)
  with self.assertRaises(ValueError):verifier.verify(r)
 def test_distribution_rejects_development_files(self):
  r,c=self.fixture()
  with self.assertRaisesRegex(ValueError,'unexpectedInventory'):verifier.verify(r,True)
 def test_unknown_file(self):
  r,c=self.fixture();(r/'secret.txt').write_bytes(b'synthetic-not-a-secret')
  with self.assertRaisesRegex(ValueError,'unexpectedInventory'):verifier.verify(r)
 def test_raw_byte_change(self):
  r,c=self.fixture();(r/'VERSION').write_bytes(b'1.1.0\r\n')
  with self.assertRaisesRegex(ValueError,'digestMismatch'):verifier.verify(r)
 def test_duplicate_and_overlap(self):
  r,c=self.fixture();c['files'].append(c['files'][0]);write(r/'tools/release/build-inputs.json',c)
  with self.assertRaisesRegex(ValueError,'duplicatePath'):verifier.verify(r)
  r,c=self.fixture();c['files'].append(c['developmentFiles'][0]);write(r/'tools/release/build-inputs.json',c)
  with self.assertRaisesRegex(ValueError,'overlappingInventory'):verifier.verify(r)
 def test_path_escape(self):
  r,c=self.fixture();c['files'][0]['path']='../outside';write(r/'tools/release/build-inputs.json',c)
  with self.assertRaisesRegex(ValueError,'invalidPath'):verifier.verify(r)
 def test_version_disagreement(self):
  r,c=self.fixture();c['version']='1.1.1';write(r/'tools/release/build-inputs.json',c)
  with self.assertRaisesRegex(ValueError,'versionMismatch'):verifier.verify(r)
 def payload(self,r,c,name,raw):
  write(r/'package.json',dict(packageVersion='1.1.0',files=[dict(source=name,byteLength=len(raw),sha256=hashlib.sha256(raw).hexdigest())]))
  c['files']=[row(r,x['path']) for x in c['files']];write(r/'tools/release/build-inputs.json',c)
 def test_payload_escape_rejected_before_read(self):
  r,c=self.fixture();self.payload(r,c,'../absent-synthetic-outside',b'')
  with self.assertRaisesRegex(ValueError,'invalidPath'):verifier.verify(r)
 def test_payload_development_file_rejected(self):
  r,c=self.fixture();n='.github/workflows/check.yml';self.payload(r,c,n,(r/n).read_bytes())
  with self.assertRaisesRegex(ValueError,'payloadOutsideDistribution'):verifier.verify(r)
 def test_payload_unlisted_file_rejected_before_read(self):
  r,c=self.fixture();self.payload(r,c,'absent-synthetic-outside',b'')
  with self.assertRaisesRegex(ValueError,'payloadOutsideDistribution'):verifier.verify(r)
 def test_reparse_metadata_on_leaf_parent_and_root(self):
  # Simulated Windows metadata; does not create junctions or change any ACL.
  for kind in ('leaf','parent','root','ancestor','walk-directory'):
   with self.subTest(kind=kind):
    r,c=self.fixture();target={'leaf':r/'package.json','parent':r/'tools','root':r,'ancestor':r.parent,'walk-directory':r/'unused'}[kind]
    if kind=='walk-directory':target.mkdir()
    real=os.lstat
    def observe(path,*args,**kw):
     seen=real(path,*args,**kw)
     if Path(path)==target:return SimpleNamespace(st_mode=seen.st_mode,st_file_attributes=stat.FILE_ATTRIBUTE_REPARSE_POINT)
     return seen
    with patch.object(verifier.os,'lstat',side_effect=observe):
     with self.assertRaisesRegex(ValueError,'linkedPath'):verifier.verify(r)
if __name__=='__main__':unittest.main()
