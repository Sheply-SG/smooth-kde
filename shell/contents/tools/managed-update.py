#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Explicit signed stable upgrade; only the native user Plasma shell service is restarted."""
import argparse, gettext, hashlib, importlib.util, io, json, os, re, secrets, shutil, stat, subprocess, sys, tempfile, time, signal
from pathlib import Path
spec=importlib.util.spec_from_file_location("smooth_local_update",Path(__file__).with_name("local-update.py"))
local=importlib.util.module_from_spec(spec);spec.loader.exec_module(local)
SERVICE="plasma-plasmashell.service"
UNIT="smooth-plasma-managed-update"
CATROOT="contents/update-catalogs/"
STATUS="smooth-plasma-update"
ID=local.ID
def require(ok, reason):local.require(ok,reason)

def status_path(root):
    d=root/STATUS
    d.mkdir(mode=0o700,exist_ok=True)
    require(local.real_dir(d)==d and d.stat().st_uid==os.getuid() and not d.stat().st_mode&0o077,"unsafe_update_status")
    return d/"status.json"

def progress(root,state,version,**extra):
    path=status_path(root)
    raw=json.dumps({"state":state,"version":version,**extra},separators=(",",":")).encode()
    fd,tmp=tempfile.mkstemp(prefix=".status-",dir=path.parent)
    try:
        with os.fdopen(fd,"wb") as stream:stream.write(raw);stream.flush();os.fsync(stream.fileno())
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)

def read_status(root):
    path=root/STATUS/"status.json"
    if not path.exists():return {"available":False,"state":"none"}
    local.real_dir(path.parent)
    v=local.strict_json(local.regular(path,4096))
    require(v.get("state") in {"queued","preparing","installing","checking","installed","rolled_back","failed","recovery_required"},"invalid_update_status")
    local.ver(v.get("version"))
    return {"available":True,**v}

def stable_configured():
    path=local.config_root()/"plasma-org.kde.plasma.desktop-appletsrc"
    raw=local.regular(path,8*1024**2)
    return bool(re.search(rb"(?m)^plugin="+re.escape(ID.encode())+rb"\s*$",raw))

def catalog_plan(files,version):
    """The signed plasmoid must contain its immutable catalogs; no unsigned sidecar."""
    require(CATROOT+"catalog-manifest.json" in files,"signed_catalogs_missing")
    m=local.strict_json(files[CATROOT+"catalog-manifest.json"])
    parts=version.split(".")
    domain="smooth_kde_ui_v"+(parts[0]+parts[1] if parts[0]=="0" and parts[2]=="0" else "_".join(parts))
    require(m.get("format")==1 and m.get("version")==version and m.get("domain")==domain,"signed_catalog_manifest_invalid")
    cats=m.get("catalogs");require(isinstance(cats,dict) and len(cats)==40,"signed_catalog_manifest_invalid")
    out={}
    for lang,digest in cats.items():
        require(isinstance(lang,str) and re.fullmatch(r"[A-Za-z0-9_@-]+",lang) and isinstance(digest,str) and re.fullmatch(r"[a-f0-9]{64}",digest),"signed_catalog_manifest_invalid")
        rel=f"locale/{lang}/LC_MESSAGES/{domain}.mo"
        raw=files.get(CATROOT+rel)
        require(isinstance(raw,bytes) and len(raw)<=2*1024**2 and hashlib.sha256(raw).hexdigest()==digest,"signed_catalog_digest_mismatch")
        try:gettext.GNUTranslations(io.BytesIO(raw))
        except (OSError,ValueError,UnicodeError):raise local.UpdateError("signed_catalog_invalid")
        out[rel]=raw
    require(all(p==CATROOT+"catalog-manifest.json" or p[len(CATROOT):] in out for p in files if p.startswith(CATROOT)),"unexpected_signed_catalog_file")
    return out

def install_catalogs(root,plan):
    # Preflight all conflicts before publishing immutable files; never replace any domain.
    for rel,raw in plan.items():
        dest=root/rel
        require(not any(p.is_symlink() for p in [dest,dest.parent,dest.parent.parent,root/"locale"]),"unsafe_catalog_path")
        if dest.exists():require(local.regular(dest,2*1024**2)==raw,"immutable_catalog_conflict")
    for rel,raw in plan.items():
        dest=root/rel;dest.parent.mkdir(parents=True,exist_ok=True);require(local.real_dir(dest.parent)==dest.parent,"unsafe_catalog_path")
        fd,tmp=tempfile.mkstemp(prefix=".smooth-i18n-",dir=dest.parent)
        try:
            with os.fdopen(fd,"wb") as stream:stream.write(raw);stream.flush();os.fchmod(stream.fileno(),0o644);os.fsync(stream.fileno())
            try:os.link(tmp,dest)
            except FileExistsError:require(local.regular(dest,2*1024**2)==raw,"immutable_catalog_conflict")
        finally:os.unlink(tmp)

class Plasma:
    def __init__(self):
        self.systemctl="/usr/bin/systemctl"
        self.qdbus=next((x for x in ("/usr/bin/qdbus6","/usr/lib/qt6/bin/qdbus","/usr/bin/qdbus-qt6") if os.path.isfile(x)),None)
        require(os.path.isfile(self.systemctl) and self.qdbus,"native_plasma_service_unavailable")
    def run(self,argv,timeout=12):
        return subprocess.run(argv,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=timeout,check=False,text=True)
    def active(self):
        try:return self.run([self.systemctl,"--user","is-active",SERVICE],5).stdout.strip()=="active"
        except (OSError,subprocess.TimeoutExpired):return False
    def stopped(self):
        try:return self.run([self.systemctl,"--user","show",SERVICE,"--property=ActiveState","--value"],5).stdout.strip() in {"inactive","failed"}
        except (OSError,subprocess.TimeoutExpired):return False
    def health(self,seconds=25):
        # Native read-only script. Require an actual stable widget, never a preview ID.
        js='var n=0; for(var id of Array.from(panelIds||[])){var p=panelById(id);if(!p)continue;var g=screenGeometry(Number(p.screen));if(!g||g.width<=0||g.height<=0)continue;for(var wid of Array.from(p.widgetIds||[])){var w=p.widgetById(wid);if(w&&String(w.type)==="online.zombold.smoothshell")n++;}} print("SMOOTH_UPDATE_HEALTH:"+n);'
        end=time.monotonic()+seconds
        while time.monotonic()<end:
            if self.active():
                try:
                    r=self.run([self.qdbus,"org.kde.plasmashell","/PlasmaShell","org.kde.PlasmaShell.evaluateScript",js],5)
                    if r.returncode==0 and re.search(r"SMOOTH_UPDATE_HEALTH:[1-9][0-9]*\b",r.stdout):return True
                except (OSError,subprocess.TimeoutExpired):pass
            time.sleep(.5)
        return False
    def stop(self):
        r=self.run([self.systemctl,"--user","stop",SERVICE],20)
        require(r.returncode==0 and self.stopped(),"plasma_stop_failed")
    def start(self):
        r=self.run([self.systemctl,"--user","start",SERVICE],25)
        require(r.returncode==0,"plasma_start_failed")

def atomic_managed(root,version,files,service,configured=stable_configured,notify=progress):
    plan=catalog_plan(files,version)
    require(all(p in files for p in ("contents/tools/managed-update.py","contents/tools/local-update.py")),"managed_helper_missing")
    plasmoids,dest=local.destination(root);fd=local.lock(plasmoids)
    stage=None;backup=None;swapped=False;stopping=False
    try:
        current=local.installed(dest)
        require(current is not None and local.ver(version)>local.ver(current),"not_an_upgrade")
        require(configured() and service.active() and service.health(5),"stable_panel_not_healthy")
        local.safe_tree(dest)
        backups=local.backup_root(root);require(backups.stat().st_dev==plasmoids.stat().st_dev,"backup_filesystem_mismatch")
        backup=backups/f"shell-local-{int(time.time())}-{secrets.token_hex(8)}"
        require(not backup.exists() and not backup.is_symlink(),"backup_collision")
        install_catalogs(root,plan)
        stage=Path(tempfile.mkdtemp(prefix=".smooth-stage-",dir=plasmoids))
        local.write_stage(stage,files)
        # Native helper inside this fixed signed package must be executable, not arbitrary archive entries.
        helper=stage/"contents/bin/smooth-kwallet-helper"
        if helper.exists():require(local.regular(helper,local.MAX_ENTRY).startswith(b"\x7fELF"),"invalid_wallet_helper");os.chmod(helper,0o755)
        require(configured() and local.installed(dest)==current and service.active(),"stable_panel_changed")
        notify(root,"installing",version)
        stopping=True;service.stop()
        require(configured() and local.installed(dest)==current and service.stopped(),"stable_panel_changed")
        local.exchange(stage,dest);swapped=True
        os.rename(stage,backup);stage=None
        notify(root,"checking",version)
        service.start()
        require(service.health(30) and local.installed(dest)==version,"plasma_health_failed")
        notify(root,"installed",version,backup=backup.name)
        return {"ok":True,"version":version,"backup":backup.name,"shell_restarted":True}
    except BaseException:
        if stopping:
            try:
                # Restore the prior package only after the replacement shell is fully stopped.
                if swapped:
                    if not service.stopped():service.stop()
                    old=backup if stage is None else stage
                    require(service.stopped() and old is not None,"rollback_precondition_failed")
                    local.exchange(old,dest);swapped=False
                    if stage is not None:
                        # Rename failure must never prevent starting the restored shell.
                        try:os.rename(stage,backup);stage=None
                        except OSError:pass
                if not service.active():service.start()
                require(service.health(25),"rollback_health_failed")
                notify(root,"rolled_back",version,backup=backup.name if backup and backup.exists() else "")
                return {"ok":False,"rolled_back":True,"version":local.installed(dest),"shell_restarted":True}
            except BaseException:
                notify(root,"recovery_required",version,backup=backup.name if backup and backup.exists() else "")
                raise local.UpdateError("manual_recovery_required")
        raise
    finally:
        if stage is not None and not swapped:shutil.rmtree(stage,ignore_errors=True)
        os.close(fd)

def worker(root,version,sha):
    try:
        notify=progress;notify(root,"preparing",version)
        remote=local.remote_config();require(remote is not None,"remote_not_configured_or_disabled")
        # Confirmed exact signed version and package hash, no automatic version substitution.
        package=local.remote_prepare(remote,root,expected=(version,sha))
        v,files=local.prepared_release(remote,root,package["inbox_release"]);require(v==version,"candidate_changed_recheck")
        return atomic_managed(root,v,files,Plasma())
    except (local.UpdateError,OSError,ValueError,TypeError,subprocess.TimeoutExpired):
        try:
            if read_status(root).get("state")!="recovery_required":progress(root,"failed",version)
        except Exception:pass
        raise

def enqueue(root,version,sha):
    # Only the actual installed stable package can launch this reviewed helper.
    _,dest=local.destination(root)
    require(Path(__file__).resolve()==dest/"contents/tools/managed-update.py","stable_installed_helper_required")
    require(local.remote_config() is not None and stable_configured(),"stable_panel_or_source_unavailable")
    require(Plasma().health(5),"stable_panel_not_healthy")
    require(local.installed(dest) is not None and local.ver(version)>local.ver(local.installed(dest)),"not_an_upgrade")
    require(os.path.isfile("/usr/bin/systemd-run"),"native_worker_unavailable")
    # systemd user unit owns the worker, so restarting plasmashell cannot kill it.
    argv=["/usr/bin/systemd-run","--user","--quiet","--collect","--unit="+UNIT,"--property=Type=exec",
          "--setenv=XDG_DATA_HOME="+str(root),"--setenv=XDG_CONFIG_HOME="+str(local.config_root()),
          "/usr/bin/python3",str(Path(__file__).resolve()),"run","--expect-version",version,"--expect-sha256",sha,"--confirm-restart"]
    r=subprocess.run(argv,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=12,check=False)
    require(r.returncode==0,"managed_worker_unavailable_or_busy")
    return {"ok":True,"queued":True,"version":version}

def main():
    parser=argparse.ArgumentParser(description=__doc__);sub=parser.add_subparsers(dest="action",required=True)
    sub.add_parser("status")
    for cmd in ("enqueue","run"):
        p=sub.add_parser(cmd);p.add_argument("--expect-version",required=True);p.add_argument("--expect-sha256",required=True);p.add_argument("--confirm-restart",action="store_true")
    args=parser.parse_args()
    try:
        root=local.data_root()
        if args.action=="status":result=read_status(root)
        else:
            require(args.confirm_restart,"explicit_restart_confirmation_required")
            local.ver(args.expect_version);require(local.REMOTE_KEY.fullmatch(args.expect_sha256),"invalid_expected_checksum")
            if args.action=="enqueue":result=enqueue(root,args.expect_version,args.expect_sha256)
            else:
                _,dest=local.destination(root)
                require(Path(__file__).resolve()==dest/"contents/tools/managed-update.py","stable_installed_helper_required")
                def interrupted(signum,frame):raise local.UpdateError("managed_worker_interrupted")
                signal.signal(signal.SIGTERM,interrupted);signal.signal(signal.SIGINT,interrupted)
                result=worker(root,args.expect_version,args.expect_sha256)
        print(json.dumps(result,separators=(",",":")));return 0
    except (local.UpdateError,OSError,ValueError,TypeError,subprocess.TimeoutExpired):
        print(json.dumps({"ok":False,"available":False,"reason":"managed_update_unavailable"}));return 2
if __name__=="__main__":sys.exit(main())
