import importlib.util, io,json,os,stat,tempfile,unittest,zipfile
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location("local_update",Path(__file__).parents[1]/"scripts/local-update.py")
u=importlib.util.module_from_spec(spec);spec.loader.exec_module(u)

def files(v,ident=u.ID):
    return {"metadata.json":json.dumps({"KPlugin":{"Id":ident,"Version":v},"KPackageStructure":"Plasma/Applet"}).encode(),"contents/ui/main.qml":b"// fixture","contents/bin/smooth-kde-core":b"\x7fELF synthetic"}

def makezip(v,extra=None,ident=u.ID):
    data=io.BytesIO()
    with zipfile.ZipFile(data,"w",zipfile.ZIP_DEFLATED) as z:
        for name,b in files(v,ident).items():z.writestr(name,b)
        if extra:z.writestr(*extra)
    return data.getvalue()

class UpdateTest(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.base=Path(self.temp.name)
        self.root=self.base/"data";self.root.mkdir()
        (self.root/"plasma"/"plasmoids").mkdir(parents=True)
        self.dest=self.root/"plasma"/"plasmoids"/u.ID;self.dest.mkdir()
        u.write_stage(self.dest,files("1.0.0"))
        self.release=self.base/"release";self.release.mkdir()
        self.pkg=self.release/"Smooth-Shell-1.1.0.plasmoid";self.pkg.write_bytes(makezip("1.1.0"))
        self.m=u.make_manifest(self.release,"1.1.0")
        (self.release/u.MANIFEST).write_text(json.dumps(self.m))
        self.config=self.base/"config";self.config.mkdir()
        self.env=patch.dict(os.environ,{"XDG_CONFIG_HOME":str(self.config),"XDG_DATA_HOME":str(self.root)});self.env.start()
    def tearDown(self):
        self.env.stop();self.temp.cleanup()
    def test_check_readonly(self):
        before=set(self.root.rglob("*"))
        result=u.snapshot(self.release,self.root)
        self.assertTrue(result["update_available"]);self.assertEqual(result["authenticity"],"not_verified")
        self.assertEqual(before,set(self.root.rglob("*")))
    def test_swap_and_rollback(self):
        result=u.apply(self.release,self.root,True)
        self.assertEqual(u.installed(self.dest),"1.1.0")
        self.assertEqual(u.installed(self.root/"smooth-plasma-backups"/result["backup"]),"1.0.0")
        self.assertEqual(stat.S_IMODE((self.dest/"contents/bin/smooth-kde-core").stat().st_mode),0o755)
        result=u.rollback(self.root,result["backup"],True)
        self.assertEqual(u.installed(self.dest),"1.0.0")
        self.assertEqual(u.installed(self.root/"smooth-plasma-backups"/result["backup"]),"1.1.0")
    def test_checksum_and_symlink(self):
        self.pkg.write_bytes(self.pkg.read_bytes()+b"x")
        with self.assertRaisesRegex(u.UpdateError,"checksum_mismatch"):u.release(self.release)
        self.pkg.unlink();os.symlink(self.dest/"metadata.json",self.pkg)
        with self.assertRaises(u.UpdateError):u.release(self.release)
    def test_active_or_unconfirmed_never_swaps(self):
        with self.assertRaisesRegex(u.UpdateError,"explicit_inactive"):u.apply(self.release,self.root,False)
        (self.config/"plasma-org.kde.plasma.desktop-appletsrc").write_text("plugin="+u.ID)
        with self.assertRaisesRegex(u.UpdateError,"shell_configured"):u.apply(self.release,self.root,True)
        self.assertEqual(u.installed(self.dest),"1.0.0")
    def test_zip_safety(self):
        for p in ("../escape","contents/../escape","/absolute","contents//bad","contents\\bad","contents/ui/main.qml"):
            with self.subTest(p=p),self.assertRaises(u.UpdateError):u.archive(makezip("1.1.0",(p,b"x")),"1.1.0")
        link=zipfile.ZipInfo("contents/link");link.create_system=3;link.external_attr=(stat.S_IFLNK|0o777)<<16
        with self.assertRaisesRegex(u.UpdateError,"special_zip_entry"):u.archive(makezip("1.1.0",(link,b"/etc/passwd")),"1.1.0")
        with self.assertRaisesRegex(u.UpdateError,"wrong_package_id"):u.archive(makezip("1.1.0",ident="wrong"),"1.1.0")
    def test_atomic_failure_keeps_old(self):
        with patch.object(u,"exchange",side_effect=u.UpdateError("atomic_exchange_unavailable")):
            with self.assertRaises(u.UpdateError):u.apply(self.release,self.root,True)
        self.assertEqual(u.installed(self.dest),"1.0.0")
        self.assertFalse(any((self.root/"plasma/plasmoids").glob(".smooth-stage-*")))
    def test_rollback_bad_token(self):
        with self.assertRaisesRegex(u.UpdateError,"invalid_backup_name"):u.rollback(self.root,"../evil",True)
    def test_manifest_stable_only(self):
        self.m["channel"]="test";(self.release/u.MANIFEST).write_text(json.dumps(self.m))
        with self.assertRaisesRegex(u.UpdateError,"invalid_manifest"):u.release(self.release)

if __name__=="__main__":unittest.main()
