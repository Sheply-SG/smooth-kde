# SPDX-License-Identifier: GPL-3.0-only
import hashlib, importlib.util, io, json, os, struct, tempfile, unittest, zipfile
from pathlib import Path
from unittest.mock import patch
from test_remote_update import runopenssl
from test_update import files as package_files
spec=importlib.util.spec_from_file_location("managed",Path(__file__).parents[1]/"scripts/managed-update.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);u=m.local

def catalogs(version):
    domain="smooth_kde_ui_v"+"".join(version.split(".")[:2]) if version.endswith(".0") and version.startswith("0.") else "smooth_kde_ui_v"+"_".join(version.split("."))
    # Empty GNU MO is valid, fixture only (never use as real UI catalog).
    raw=struct.pack("<7I",0x950412de,0,0,28,28,0,0)
    out={};entries={}
    for i in range(40):
        lang=f"qa{i:02}"
        out[m.CATROOT+f"locale/{lang}/LC_MESSAGES/{domain}.mo"]=raw
        entries[lang]=hashlib.sha256(raw).hexdigest()
    out[m.CATROOT+"catalog-manifest.json"]=json.dumps({"format":1,"version":version,"domain":domain,"catalogs":entries}).encode()
    return out

class Service:
    def __init__(self,dest,fail_new=False):self.dest=dest;self.running=True;self.fail_new=fail_new;self.operations=[]
    def active(self):return self.running
    def stopped(self):return not self.running
    def health(self,seconds=25):
        self.operations.append(("health",u.installed(self.dest)))
        return self.running and not(self.fail_new and u.installed(self.dest)=="1.1.0")
    def stop(self):self.operations.append(("stop",u.installed(self.dest)));self.running=False
    def start(self):self.operations.append(("start",u.installed(self.dest)));self.running=True

class Managed(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.base=Path(self.temp.name);self.root=self.base/"data";self.root.mkdir()
        self.dest=self.root/"plasma/plasmoids"/u.ID;self.dest.mkdir(parents=True)
        self.config=self.base/"config";(self.config/"smooth-plasma").mkdir(parents=True)
        self.panel=self.config/"plasma-org.kde.plasma.desktop-appletsrc";self.panel.write_text("plugin="+u.ID+"\n[Unrelated]\nkeep=1\n")
        self.before=self.panel.read_bytes()
        self.env=patch.dict(os.environ,{"XDG_DATA_HOME":str(self.root),"XDG_CONFIG_HOME":str(self.config)});self.env.start();self.addCleanup(self.env.stop)
        u.write_stage(self.dest,package_files("1.0.0"))
        self.files=package_files("1.1.0")|catalogs("1.1.0")
        self.files["contents/bin/smooth-kwallet-helper"]=b"\x7fELF synthetic"
        self.files["contents/tools/managed-update.py"]=b"# synthetic"
        self.files["contents/tools/local-update.py"]=b"# synthetic"
        self.key=self.base/"fixture.pem";runopenssl("genpkey","-algorithm","ED25519","-out",str(self.key))
        pub=runopenssl("pkey","-in",str(self.key),"-pubout","-outform","DER")[-32:].hex()
        self.remote=("https://updates.example.invalid/stable/release.json",pub)
    def signed(self,files=None):
        output=io.BytesIO()
        with zipfile.ZipFile(output,"w",zipfile.ZIP_DEFLATED) as z:
            for path,raw in (files or self.files).items():z.writestr(path,raw)
        body=output.getvalue()
        meta={"schema":"smooth-kde-release-v1","channel":"stable","id":u.ID,"version":"1.1.0","package":"Smooth-Shell-1.1.0.plasmoid","size":len(body),"sha256":hashlib.sha256(body).hexdigest()}
        manifest=json.dumps(meta,separators=(",",":")).encode()
        p=self.base/"manifest";p.write_bytes(manifest)
        sig=runopenssl("pkeyutl","-sign","-inkey",str(self.key),"-rawin","-in",str(p))
        def get(url,cap,seconds):
            if url==self.remote[0]:return manifest
            if url==self.remote[0]+".sig":return sig
            if url==self.remote[0].rsplit("/",1)[0]+"/"+meta["package"]:return body
            raise AssertionError("unexpected URL")
        ready=u.remote_prepare(self.remote,self.root,get,expected=("1.1.0",meta["sha256"]))
        return u.prepared_release(self.remote,self.root,ready["inbox_release"])
    def test_signed_upgrade_and_backup(self):
        v,f=self.signed();s=Service(self.dest);result=m.atomic_managed(self.root,v,f,s)
        self.assertTrue(result["ok"]);self.assertEqual(u.installed(self.dest),"1.1.0")
        self.assertEqual(u.installed(self.root/"smooth-plasma-backups"/result["backup"]),"1.0.0")
        self.assertEqual(s.operations,[("health","1.0.0"),("stop","1.0.0"),("start","1.1.0"),("health","1.1.0")])
        self.assertEqual(self.panel.read_bytes(),self.before)
        self.assertEqual(len(list((self.root/"locale").rglob("*.mo"))),40)
        self.assertTrue(os.access(self.dest/"contents/bin/smooth-kwallet-helper",os.X_OK))
        self.assertEqual(m.read_status(self.root)["state"],"installed")
    def test_native_health_failure_restores_old(self):
        v,f=self.signed();s=Service(self.dest,True);result=m.atomic_managed(self.root,v,f,s)
        self.assertTrue(result["rolled_back"]);self.assertEqual(u.installed(self.dest),"1.0.0")
        self.assertEqual(s.operations[-3:],[("stop","1.1.0"),("start","1.0.0"),("health","1.0.0")])
        self.assertEqual(self.panel.read_bytes(),self.before)
        self.assertEqual(m.read_status(self.root)["state"],"rolled_back")
    def test_missing_signed_catalogs_refuses_before_service(self):
        v,f=self.signed(package_files("1.1.0"));s=Service(self.dest)
        with self.assertRaisesRegex(u.UpdateError,"signed_catalogs_missing"):m.atomic_managed(self.root,v,f,s)
        self.assertEqual(s.operations,[])
        self.assertEqual(u.installed(self.dest),"1.0.0")
    def test_bad_catalog_hash_refuses(self):
        bad=dict(self.files);key=next(k for k in bad if k.endswith(".mo"));bad[key]+=b"x"
        v,f=self.signed(bad);s=Service(self.dest)
        with self.assertRaisesRegex(u.UpdateError,"signed_catalog_digest_mismatch"):m.atomic_managed(self.root,v,f,s)
        self.assertEqual(s.operations,[])
    def test_catalog_conflict_refuses_before_stop(self):
        v,f=self.signed();plan=m.catalog_plan(f,v);p=self.root/next(iter(plan));p.parent.mkdir(parents=True);p.write_bytes(b"untouched")
        s=Service(self.dest)
        with self.assertRaisesRegex(u.UpdateError,"immutable_catalog_conflict"):m.atomic_managed(self.root,v,f,s)
        self.assertEqual(p.read_bytes(),b"untouched");self.assertFalse(any(x[0]=="stop" for x in s.operations))
    def test_preview_not_target(self):
        self.panel.write_text("plugin="+u.ID+".preview031\n");v,f=self.signed();s=Service(self.dest)
        self.assertFalse(m.stable_configured())
        with self.assertRaisesRegex(u.UpdateError,"stable_panel_not_healthy"):m.atomic_managed(self.root,v,f,s)
        self.assertEqual(s.operations,[])
    def test_failed_start_rolls_back(self):
        v,f=self.signed()
        class Failing(Service):
            def start(self):
                if u.installed(self.dest)=="1.1.0":raise u.UpdateError("plasma_start_failed")
                return super().start()
        s=Failing(self.dest);result=m.atomic_managed(self.root,v,f,s)
        self.assertTrue(result["rolled_back"]);self.assertTrue(s.active());self.assertEqual(u.installed(self.dest),"1.0.0")
    def test_publisher_pack_embedding(self):
        spec=importlib.util.spec_from_file_location("pack",Path(__file__).parents[1]/"scripts/package-managed-release.py")
        pack=importlib.util.module_from_spec(spec);spec.loader.exec_module(pack)
        source=self.base/"base.plasmoid";out=self.base/"managed.plasmoid";cats=self.base/"generated";cats.mkdir()
        with zipfile.ZipFile(source,"w",zipfile.ZIP_DEFLATED) as z:
            for name,raw in self.files.items():
                if name.startswith(m.CATROOT):
                    f=cats/name[len(m.CATROOT):];f.parent.mkdir(parents=True,exist_ok=True);f.write_bytes(raw)
                else:z.writestr(name,raw)
        before=source.read_bytes();pack.package(source,cats,out,"1.1.0")
        self.assertEqual(source.read_bytes(),before)
        self.assertEqual(len(m.catalog_plan(u.archive(out.read_bytes(),"1.1.0"),"1.1.0")),40)
        with self.assertRaises(pack.u.UpdateError):pack.package(source,cats,out,"1.1.0")
    def test_enqueue_fixed_unit_mock(self):
        from types import SimpleNamespace
        helper=self.dest/"contents/tools/managed-update.py";helper.parent.mkdir(parents=True);helper.write_text("# fixture")
        with patch.object(m,"__file__",str(helper)),patch.object(u,"remote_config",return_value=self.remote),patch.object(m,"Plasma",return_value=SimpleNamespace(health=lambda _:True)),patch.object(m.subprocess,"run",return_value=SimpleNamespace(returncode=0)) as run:
            result=m.enqueue(self.root,"1.1.0","ab"*32)
            self.assertTrue(result["queued"]);argv=run.call_args.args[0]
            self.assertIn("--unit="+m.UNIT,argv);self.assertEqual(argv[-5:],["--expect-version","1.1.0","--expect-sha256","ab"*32,"--confirm-restart"])
            self.assertNotIn("--force",argv);self.assertNotIn("sudo",argv)
    def test_no_confirm_cli_never_runs(self):
        with patch.object(m,"worker",side_effect=AssertionError("unexpected")),patch.object(m,"enqueue",side_effect=AssertionError("unexpected")),patch("sys.argv",["managed","enqueue","--expect-version","1.1.0","--expect-sha256","00"*32]):
            self.assertEqual(m.main(),2)
if __name__=="__main__":unittest.main()
