# SPDX-License-Identifier: GPL-3.0-only
import importlib.util, json, os, subprocess,tempfile, unittest
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location("local_update",Path(__file__).parents[1]/"scripts/local-update.py")
u=importlib.util.module_from_spec(spec);spec.loader.exec_module(u)
from test_update import files, makezip

def runopenssl(*args):
 return subprocess.run(["/usr/bin/openssl",*args],check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,env={"PATH":"/usr/bin:/bin","LC_ALL":"C","OPENSSL_CONF":"/dev/null"},timeout=5).stdout

class RemoteTests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.base=Path(self.tmp.name)
  self.root=self.base/"data";self.root.mkdir()
  self.dest=self.root/"plasma"/"plasmoids"/u.ID;self.dest.mkdir(parents=True)
  u.write_stage(self.dest,files("1.0.0"))
  self.config=self.base/"config";(self.config/"smooth-plasma").mkdir(parents=True)
  self.env=patch.dict(os.environ,{"XDG_CONFIG_HOME":str(self.config),"XDG_DATA_HOME":str(self.root)});self.env.start()
  self.keyfile=self.base/"synthetic-private.pem"
  runopenssl("genpkey","-algorithm","ED25519","-out",str(self.keyfile))
  d=runopenssl("pkey","-in",str(self.keyfile),"-pubout","-outform","DER")
  self.key=d[-32:].hex()
  self.url="https://updates.example.invalid/stable/release.json"
  self.remote=(self.url,self.key)
  self.body=makezip("1.1.0")
  import hashlib
  self.m={"schema":"smooth-kde-release-v1","channel":"stable","id":u.ID,"version":"1.1.0","package":"Smooth-Shell-1.1.0.plasmoid","size":len(self.body),"sha256":hashlib.sha256(self.body).hexdigest()}
  self.calls=[]
  self.sign()
 def sign(self):
  self.raw=json.dumps(self.m,separators=(",",":")).encode()
  f=self.base/"manifest";f.write_bytes(self.raw)
  self.sig=runopenssl("pkeyutl","-sign","-inkey",str(self.keyfile),"-rawin","-in",str(f))
 def tearDown(self):
  self.env.stop();self.tmp.cleanup()
 def fake(self,url,cap,seconds):
  self.calls.append((url,cap,seconds))
  if url==self.url:return self.raw
  if url==self.url+".sig":return self.sig
  if url==self.url.rsplit("/",1)[0]+"/"+self.m["package"]:return self.body
  raise AssertionError("unexpected URL")
 def test_good_signed_check_no_write(self):
  before=set(self.root.rglob("*"))
  result=u.remote_check(self.remote,self.root,self.fake)
  self.assertTrue(result["signature_verified"]);self.assertFalse(result["checksum_verified"]);self.assertTrue(result["update_available"])
  self.assertEqual(len(self.calls),2);self.assertEqual(before,set(self.root.rglob("*")))
 def test_good_prepare_no_apply_and_reverify(self):
  with patch.object(u,"apply",side_effect=AssertionError("automatic apply prohibited")):
   result=u.remote_prepare(self.remote,self.root,self.fake)
  self.assertTrue(result["checksum_verified"]);self.assertFalse(result["applied"])
  token=result["inbox_release"];self.assertEqual(u.installed(self.dest),"1.0.0")
  self.assertEqual(u.prepared_release(self.remote,self.root,token)[0],"1.1.0")
  f=self.root/"smooth-plasma-release-inbox"/token/"release.json"
  f.write_bytes(f.read_bytes()+b" ")
  with self.assertRaisesRegex(u.UpdateError,"signature_verification"):u.prepared_release(self.remote,self.root,token)
 def test_candidate_changed_requires_recheck(self):
  with self.assertRaisesRegex(u.UpdateError,"candidate_changed_recheck"):
   u.remote_prepare(self.remote,self.root,self.fake,expected=("1.2.0",self.m["sha256"]))
  self.assertEqual(len(self.calls),2)
  self.assertFalse((self.root/"smooth-plasma-release-inbox").exists())
 def test_bad_signature_no_download_or_write(self):
  self.sig=bytes([self.sig[0]^1])+self.sig[1:]
  with self.assertRaisesRegex(u.UpdateError,"signature_verification"):u.remote_prepare(self.remote,self.root,self.fake)
  self.assertEqual(len(self.calls),2);self.assertFalse((self.root/"smooth-plasma-release-inbox").exists())
 def test_bad_size_and_hash(self):
  self.body+=b"bad"
  with self.assertRaisesRegex(u.UpdateError,"checksum_mismatch"):u.remote_prepare(self.remote,self.root,self.fake)
  self.assertFalse((self.root/"smooth-plasma-release-inbox").exists())
  self.m["size"]=u.MAX_ARCHIVE+1;self.sign();self.calls=[]
  with self.assertRaisesRegex(u.UpdateError,"invalid_archive_size"):u.remote_prepare(self.remote,self.root,self.fake)
  self.assertEqual(len(self.calls),2)
 def test_signed_manifest_bad_identity_and_redirect_field(self):
  self.m["url"]="https://else.invalid/payload";self.sign()
  with self.assertRaisesRegex(u.UpdateError,"invalid_signed_manifest_fields"):u.remote_check(self.remote,self.root,self.fake)
  self.m.pop("url");self.m["id"]="wrong";self.sign()
  with self.assertRaisesRegex(u.UpdateError,"invalid_manifest"):u.remote_check(self.remote,self.root,self.fake)
 def test_invalid_urls(self):
  for url in ["http://a.test/release.json","https://user:pass@a.test/release.json","https://a.test/release.json?secret=x","https://a.test/release.json#x","https://a.test/a/../release.json","https://a.test/%2e%2e/release.json","https://a.test//release.json","https://a.test:0/release.json","https://a.test\\x/release.json","https://a.test/other.json","https://a.test:4430x/release.json"]:
   with self.subTest(url=url),self.assertRaises(u.UpdateError):u.manifest_url(url)
  self.assertEqual(u.manifest_url(self.url),self.url)
 def test_remote_opt_in(self):
  self.assertIsNone(u.remote_config())
  p=self.config/"smooth-plasma"/"update.json"
  p.write_text(json.dumps({"remote_enabled":False,"remote_manifest_url":self.url,"pinned_ed25519_public_key":self.key}))
  self.assertIsNone(u.remote_config())
  p.write_text(json.dumps({"remote_enabled":True,"remote_manifest_url":self.url,"pinned_ed25519_public_key":self.key}))
  self.assertEqual(u.remote_config(),self.remote)
 def test_explicit_apply_prepared_only_temp(self):
  token=u.remote_prepare(self.remote,self.root,self.fake)["inbox_release"]
  with self.assertRaisesRegex(u.UpdateError,"explicit_inactive"):u.apply_prepared(self.remote,self.root,token,False)
  (self.config/"plasma-org.kde.plasma.desktop-appletsrc").write_text("plugin="+u.ID)
  with self.assertRaisesRegex(u.UpdateError,"shell_configured"):u.apply_prepared(self.remote,self.root,token,True)
  self.assertEqual(u.installed(self.dest),"1.0.0")
  (self.config/"plasma-org.kde.plasma.desktop-appletsrc").unlink()
  r=u.apply_prepared(self.remote,self.root,token,True)
  self.assertEqual(u.installed(self.dest),"1.1.0")
  u.rollback(self.root,r["backup"],True)
  self.assertEqual(u.installed(self.dest),"1.0.0")
 def test_wrong_key_and_manifest_limit(self):
  with self.assertRaisesRegex(u.UpdateError,"signature_verification"):u.signed_fields(self.raw,self.sig,"00"*32)
  with self.assertRaisesRegex(u.UpdateError,"invalid_signature_length"):u.signed_fields(self.raw,self.sig+b"x",self.key)
  self.raw=b"x"*(u.REMOTE_MANIFEST_MAX+1)
  with self.assertRaisesRegex(u.UpdateError,"manifest_size_limit"):u.remote_check(self.remote,self.root,self.fake)
  self.assertEqual(len(self.calls),1)
 def test_atomic_publish_failure_no_partial_release(self):
  with patch.object(u,"rename_noreplace",side_effect=u.UpdateError("atomic_publish_failed")):
   with self.assertRaises(u.UpdateError):u.remote_prepare(self.remote,self.root,self.fake)
  self.assertEqual(list((self.root/"smooth-plasma-release-inbox").iterdir()),[])
 def test_network_command_no_redirect_or_credentials(self):
  # Mock curl subprocess: validates exact argv/env and rejects non-200.
  from io import BytesIO
  class Proc:
   pid=1
   def __init__(self,out):self.stdout=BytesIO(out)
   def wait(self,timeout=None):return 0
   def poll(self):return 0
  with patch.object(u.subprocess,"Popen",return_value=Proc(b"abc\n200")) as p:
   self.assertEqual(u.fetch(self.url,3,10),b"abc")
   args=p.call_args.args[0];kwargs=p.call_args.kwargs
   self.assertEqual(args[0],"/usr/bin/timeout");self.assertIn("--disable",args);self.assertIn("--noproxy",args);self.assertIn("--max-redirs",args);self.assertNotIn("--location",args);self.assertNotIn("-L",args)
   self.assertEqual(kwargs["env"],{"PATH":"/usr/bin:/bin","LC_ALL":"C"})
  with patch.object(u.subprocess,"Popen",return_value=Proc(b"\n302")):
   with self.assertRaisesRegex(u.UpdateError,"http_failure"):u.fetch(self.url,3,10)

if __name__=="__main__":unittest.main()
