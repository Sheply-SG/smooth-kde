#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Explicit local stable-package updates. No network, no shell restart, no automatic install."""
import argparse, ctypes, errno, fcntl, hashlib, io, json, os, re, secrets, shutil, stat, sys, tempfile, time, zipfile, subprocess, urllib.parse, signal
from pathlib import Path, PurePosixPath

ID = "online.zombold.smoothshell"
MAX_ARCHIVE = 64 * 1024**2
MAX_EXPANDED = 128 * 1024**2
MAX_ENTRY = 64 * 1024**2
MAX_FILES = 1024
MANIFEST = "release.json"
VERSION = re.compile(r"(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\Z")
PACKAGE = re.compile(r"Smooth-Shell-[0-9]+\.[0-9]+\.[0-9]+\.plasmoid\Z")
BACKUP = re.compile(r"shell-local-[0-9]+-[0-9a-f]{16}\Z")

class UpdateError(Exception): pass

def require(cond, reason):
    if not cond: raise UpdateError(reason)

def ver(s):
    require(isinstance(s, str) and VERSION.fullmatch(s), "invalid_version")
    return tuple(map(int,s.split(".")))

def strict_json(data):
    def pairs(xs):
        result = {}
        for k,v in xs:
            require(k not in result, "duplicate_json_key")
            result[k]=v
        return result
    try:
        v=json.loads(data,object_pairs_hook=pairs,parse_constant=lambda _: (_ for _ in ()).throw(UpdateError("invalid_json")))
    except (ValueError,UnicodeError): raise UpdateError("invalid_json")
    require(isinstance(v,dict),"invalid_json")
    return v

def regular(path, cap):
    # No final symlink, FIFO, device, or unbounded read, even after a replacement race.
    try:
        fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC)
        with os.fdopen(fd,"rb") as f:
            s=os.fstat(f.fileno())
            require(stat.S_ISREG(s.st_mode) and s.st_size<=cap,"invalid_file")
            b=f.read(cap+1)
            require(len(b)<=cap,"file_too_large")
            return b
    except OSError: raise UpdateError("file_unavailable")

def real_dir(path):
    require(path.is_absolute() and ".." not in path.parts,"invalid_directory")
    try:
        require(path.resolve(strict=True)==path and path.is_dir(),"unsafe_directory")
    except OSError: raise UpdateError("directory_unavailable")
    return path

def metadata(data, expected=None):
    v=strict_json(data)
    k=v.get("KPlugin")
    require(isinstance(k,dict) and k.get("Id")==ID and v.get("KPackageStructure")=="Plasma/Applet","wrong_package_id")
    version=k.get("Version")
    ver(version)
    if expected is not None: require(version==expected,"package_version_mismatch")
    return version

def archive(data, version):
    require(len(data)<=MAX_ARCHIVE,"archive_too_large")
    try:
        z=zipfile.ZipFile(io.BytesIO(data))
        with z:
            infos=z.infolist()
            require(0<len(infos)<=MAX_FILES,"invalid_entry_count")
            paths=set(); lower=set(); seen_files=set(); dirs=set(); files={}
            total=0
            for i in infos:
                name=i.filename
                require(name==i.orig_filename and len(name)<=240 and "\\" not in name and ":" not in name and not any(ord(c)<32 or ord(c)==127 for c in name),"invalid_zip_path")
                raw=name.rstrip("/") if i.is_dir() else name
                parts=raw.split("/")
                require(raw and all(p not in ("",".","..") for p in parts) and not name.startswith("/"),"invalid_zip_path")
                require(raw=="metadata.json" or parts[0]=="contents","unexpected_archive_root")
                require(raw not in paths and raw.casefold() not in lower,"duplicate_zip_path")
                paths.add(raw);lower.add(raw.casefold())
                mode=(i.external_attr>>16)&0xffff
                kind=stat.S_IFMT(mode)
                require(kind in (0,stat.S_IFDIR if i.is_dir() else stat.S_IFREG),"special_zip_entry")
                require(not i.flag_bits&1,"encrypted_archive")
                require(i.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED),"unsupported_compression")
                if i.is_dir(): dirs.add(raw);continue
                require(i.file_size<=MAX_ENTRY and i.file_size<=max(4096,250*i.compress_size),"zip_size_limit")
                total+=i.file_size
                require(total<=MAX_EXPANDED,"zip_size_limit")
                b=z.read(i) # verifies CRC; never extract to filesystem via ZipFile.extract
                require(len(b)==i.file_size,"zip_size_mismatch")
                files[raw]=b
                seen_files.add(raw)
            for raw in paths:
                parent=PurePosixPath(raw).parent
                while str(parent)!=".":
                    require(str(parent) not in seen_files,"zip_file_directory_conflict")
                    parent=parent.parent
            require("metadata.json" in files and "contents/ui/main.qml" in files and "contents/bin/smooth-kde-core" in files,"missing_package_file")
            metadata(files["metadata.json"],version)
            require(files["contents/bin/smooth-kde-core"].startswith(b"\x7fELF"),"invalid_linux_backend")
            return files
    except (zipfile.BadZipFile,RuntimeError,NotImplementedError,OverflowError,OSError) as exc:
        raise UpdateError("invalid_zip") from exc

def manifest_fields(m):
    require(m.get("schema")=="smooth-kde-release-v1" and m.get("channel")=="stable" and m.get("id")==ID,"invalid_manifest")
    v=m.get("version");ver(v)
    name=m.get("package")
    require(isinstance(name,str) and PACKAGE.fullmatch(name) and name==f"Smooth-Shell-{v}.plasmoid","invalid_package_name")
    sha=m.get("sha256")
    require(isinstance(sha,str) and re.fullmatch(r"[a-f0-9]{64}",sha),"invalid_checksum")
    size=m.get("size")
    require(type(size) is int and 0<size<=MAX_ARCHIVE,"invalid_archive_size")
    return v,name,sha,size

def verified_package(fields,data):
    v,name,sha,size=fields
    require(len(data)==size and hashlib.sha256(data).hexdigest()==sha,"checksum_mismatch")
    return v,archive(data,v)

def release(directory):
    directory=real_dir(directory)
    fields=manifest_fields(strict_json(regular(directory/MANIFEST,65536)))
    return verified_package(fields,regular(directory/fields[1],MAX_ARCHIVE))

def data_root():
    p=Path(os.environ.get("XDG_DATA_HOME") or str(Path.home()/".local/share"))
    return real_dir(p)

def config_root():
    p=Path(os.environ.get("XDG_CONFIG_HOME") or str(Path.home()/".config"))
    require(p.is_absolute() and ".." not in p.parts,"invalid_config_directory")
    return p

def destination(root):
    plasmoids=real_dir(root/"plasma"/"plasmoids")
    return plasmoids, plasmoids/ID

def installed(dest):
    if not dest.exists() and not dest.is_symlink(): return None
    real_dir(dest)
    return metadata(regular(dest/"metadata.json",65536))

def active_guard():
    # The test bundle and stable shell currently share an ID. Refuse when any configured
    # panel uses the ID, because we cannot reliably distinguish a test panel from stable.
    p=config_root()/"plasma-org.kde.plasma.desktop-appletsrc"
    if not p.exists() and not p.is_symlink(): return
    b=regular(p,8*1024**2)
    require(ID.encode() not in b,"shell_configured_remove_widget_first")

def snapshot(directory, root):
    version,_=release(directory)
    _,dest=destination(root)
    current=installed(dest)
    return {"available":True,"installed_version":current,"release_version":version,
            "update_available":current is not None and ver(version)>ver(current),
            "checksum_verified":True,"authenticity":"not_verified","channel":"stable",
            "installable_now":False,"manual_action_required":True}

def exchange(a,b):
    # Linux renameat2(RENAME_EXCHANGE). No fallback to a non-atomic two-move operation.
    fn=getattr(ctypes.CDLL(None,use_errno=True),"renameat2",None)
    require(fn is not None,"atomic_exchange_unavailable")
    fn.argtypes=[ctypes.c_int,ctypes.c_char_p,ctypes.c_int,ctypes.c_char_p,ctypes.c_uint]
    fn.restype=ctypes.c_int
    if fn(-100,os.fsencode(a),-100,os.fsencode(b),2)!=0:
        raise UpdateError("atomic_exchange_unavailable_or_failed")

def safe_tree(root):
    real_dir(root)
    count=0;total=0
    for p in root.rglob("*"):
        s=p.lstat()
        require(stat.S_ISDIR(s.st_mode) or stat.S_ISREG(s.st_mode),"unsafe_backup_tree")
        count+=1
        if stat.S_ISREG(s.st_mode):total+=s.st_size
        require(count<=MAX_FILES*2 and total<=MAX_EXPANDED,"backup_size_limit")

def backup_root(root):
    path=root/"smooth-plasma-backups"
    path.mkdir(mode=0o700,exist_ok=True)
    return real_dir(path)

def lock(plasmoids):
    fd=os.open(plasmoids/".smooth-local-update.lock",os.O_CREAT|os.O_NOFOLLOW|os.O_NONBLOCK|os.O_CLOEXEC|os.O_RDWR,0o600)
    try:
        require(stat.S_ISREG(os.fstat(fd).st_mode),"unsafe_lock")
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        return fd
    except BaseException: os.close(fd);raise

def write_stage(path,files):
    for name,b in files.items():
        dest=path.joinpath(*name.split("/"))
        dest.parent.mkdir(parents=True,exist_ok=True)
        with dest.open("xb") as f:f.write(b)
        os.chmod(dest,0o755 if name=="contents/bin/smooth-kde-core" else 0o644)

def apply(directory,root,confirmed,verified=None):
    require(confirmed,"explicit_inactive_confirmation_required")
    version,files=release(directory) if verified is None else verified
    plasmoids,dest=destination(root)
    fd=lock(plasmoids)
    stage=None;swapped=False
    try:
        active_guard()
        current=installed(dest);require(current is not None,"stable_package_not_installed")
        require(ver(version)>ver(current),"not_an_upgrade")
        safe_tree(dest)
        backups=backup_root(root)
        require(backups.stat().st_dev==plasmoids.stat().st_dev,"backup_filesystem_mismatch")
        backup=backups/f"shell-local-{int(time.time())}-{secrets.token_hex(8)}"
        require(not backup.exists() and not backup.is_symlink(),"backup_collision")
        stage=Path(tempfile.mkdtemp(prefix=".smooth-stage-",dir=plasmoids))
        write_stage(stage,files)
        # Recheck stable marker and package metadata immediately before swap.
        active_guard();require(installed(dest)==current,"installed_version_changed")
        exchange(stage,dest);swapped=True
        try:
            os.rename(stage,backup)
        except OSError:
            # Leave staged backup intact if exchange-back fails: never delete old version.
            exchange(stage,dest);swapped=False
            raise UpdateError("backup_rename_failed")
        stage=None
        return {"ok":True,"version":version,"backup":backup.name,"shell_restarted":False}
    finally:
        if stage is not None and not swapped:shutil.rmtree(stage)
        os.close(fd)

def rollback(root,name,confirmed):
    require(confirmed,"explicit_inactive_confirmation_required")
    require(isinstance(name,str) and BACKUP.fullmatch(name),"invalid_backup_name")
    plasmoids,dest=destination(root);fd=lock(plasmoids)
    try:
        active_guard()
        old=installed(dest);require(old is not None,"stable_package_not_installed")
        backup=backup_root(root)/name
        previous=installed(backup);require(previous is not None,"backup_unavailable")
        safe_tree(backup);safe_tree(dest)
        active_guard();exchange(backup,dest)
        return {"ok":True,"version":previous,"backup":name,"previous_version":old,"shell_restarted":False}
    finally:os.close(fd)

def make_manifest(directory,version):
    # Explicit release preparation only, no signing; does not install.
    directory=real_dir(directory);ver(version)
    name=f"Smooth-Shell-{version}.plasmoid"
    data=regular(directory/name,MAX_ARCHIVE);archive(data,version)
    m={"schema":"smooth-kde-release-v1","channel":"stable","id":ID,"version":version,"package":name,"size":len(data),"sha256":hashlib.sha256(data).hexdigest()}
    return m

# Optional remote release mode. Signed manifest format is identical to local release.json.
# Its detached signature is exactly 64 raw Ed25519 bytes at release.json.sig.
# A pinned key is explicit user configuration, not supplied by the release server.
REMOTE_MANIFEST_MAX=65536
REMOTE_KEY=re.compile(r"[a-f0-9]{64}\Z")
REMOTE_TOKEN=re.compile(r"release-(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})-[a-f0-9]{64}\Z")
PUBKEY_DER_PREFIX=bytes.fromhex("302a300506032b6570032100")

def manifest_url(value):
    require(isinstance(value,str) and 1<=len(value)<=2048 and value.isascii() and all(32<ord(c)<127 for c in value),"invalid_remote_url")
    require(value.startswith("https://") and not any(c in value for c in "\\%?#@"),"invalid_remote_url")
    try:
        u=urllib.parse.urlsplit(value)
        port=u.port
    except ValueError:raise UpdateError("invalid_remote_url")
    host=u.hostname
    require(u.scheme=="https" and host and u.username is None and u.password is None and not u.query and not u.fragment,"invalid_remote_url")
    # Conservative ASCII DNS name (including standard dotted IPv4, if TLS validates).
    require(not u.netloc.endswith(":") and u.netloc.lower()==host+(":"+str(port) if port is not None else ""),"invalid_remote_url")
    require(len(host)<=253 and all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?",p) for p in host.split(".")),"invalid_remote_url")
    require(port is None or 1<=port<=65535,"invalid_remote_url")
    parts=u.path.split("/")
    require(parts[0]=="" and parts[-1]==MANIFEST and all(p not in ("",".","..") and re.fullmatch(r"[A-Za-z0-9._~-]+",p) for p in parts[1:]),"invalid_remote_url")
    return value

def remote_config():
    p=config_root()/"smooth-plasma"/"update.json"
    if not p.exists() and not p.is_symlink():return None
    c=strict_json(regular(p,65536))
    if c.get("remote_enabled") is not True:return None
    url=manifest_url(c.get("remote_manifest_url"))
    key=c.get("pinned_ed25519_public_key")
    require(isinstance(key,str) and REMOTE_KEY.fullmatch(key),"invalid_pinned_public_key")
    return url,key

def fetch(url,cap,seconds):
    # Fixed curl, no shell, curlrc, proxies, inherited credentials, netrc or redirects.
    # Require exactly HTTP 200 after transfer. Body is bounded even for chunked responses.
    args=["/usr/bin/timeout","--kill-after=1s",f"{seconds+2}s","/usr/bin/curl","--disable","--silent","--show-error","--fail","--proto","=https","--proto-redir","=https","--max-redirs","0","--noproxy","*","--connect-timeout","5","--max-time",str(seconds),"--max-filesize",str(cap),"--user-agent","Smooth-KDE/local-update","--header","Accept-Encoding: identity","--write-out","\n%{http_code}","--url",url]
    proc=subprocess.Popen(args,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,env={"PATH":"/usr/bin:/bin","LC_ALL":"C"},start_new_session=True)
    def stop():
        if proc.poll() is None:
            try:os.killpg(proc.pid,signal.SIGKILL)
            except ProcessLookupError:pass
            proc.wait()
    try:
        out=proc.stdout.read(cap+5)
        if len(out)>cap+4:
            stop();raise UpdateError("download_size_limit")
        status=proc.wait(timeout=seconds+2)
        require(status==0 and out.endswith(b"\n200"),"https_or_http_failure")
        return out[:-4]
    except subprocess.TimeoutExpired:
        stop();raise UpdateError("download_timeout")
    finally:
        stop()
        proc.stdout.close()

def signature_ok(manifest,sig,key):
    require(isinstance(key,str) and REMOTE_KEY.fullmatch(key),"invalid_pinned_public_key")
    require(len(manifest)<=REMOTE_MANIFEST_MAX and len(sig)==64,"invalid_signature_length")
    # OpenSSL raw Ed25519 verification of exact bytes. Public key is raw hex in config.
    # Temporary files contain only signed metadata, detached signature and public key.
    with tempfile.TemporaryDirectory(prefix="smooth-signature-") as d:
        path=Path(d);(path/"manifest").write_bytes(manifest);(path/"signature").write_bytes(sig);(path/"public.der").write_bytes(PUBKEY_DER_PREFIX+bytes.fromhex(key))
        args=["/usr/bin/openssl","pkeyutl","-verify","-pubin","-keyform","DER","-inkey",str(path/"public.der"),"-rawin","-in",str(path/"manifest"),"-sigfile",str(path/"signature")]
        try:
            r=subprocess.run(args,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=5,env={"PATH":"/usr/bin:/bin","LC_ALL":"C","OPENSSL_CONF":"/dev/null"})
        except (OSError,subprocess.TimeoutExpired):raise UpdateError("signature_verifier_unavailable")
        require(r.returncode==0,"signature_verification_failed")

def signed_fields(manifest,sig,key):
    signature_ok(manifest,sig,key)
    m=strict_json(manifest)
    require(set(m)=={"schema","channel","id","version","package","size","sha256"},"invalid_signed_manifest_fields")
    return manifest_fields(m)

def remote_plan(remote,get=fetch):
    url,key=remote
    url=manifest_url(url)
    require(isinstance(key,str) and REMOTE_KEY.fullmatch(key),"invalid_pinned_public_key")
    raw=get(url,REMOTE_MANIFEST_MAX,10)
    require(len(raw)<=REMOTE_MANIFEST_MAX,"manifest_size_limit")
    sig=get(url+".sig",64,10)
    fields=signed_fields(raw,sig,key)
    # Package name is validated exact stable basename; derive sibling URL, never trust URLs from manifest.
    return fields,raw,sig,url.rsplit("/",1)[0]+"/"+fields[1]

def remote_check(remote,root,get=fetch):
    fields,_,_,_=remote_plan(remote,get)
    _,dest=destination(root);current=installed(dest);v,_,sha,size=fields
    return {"available":True,"installed_version":current,"release_version":v,"update_available":current is not None and ver(v)>ver(current),"release_sha256":sha,"package_size":size,"signature_verified":True,"checksum_verified":False,"package_downloaded":False,"authenticity":"pinned_ed25519_key","channel":"stable","manual_action_required":True,"installable_now":False}

def inbox(root,create=False):
    p=root/"smooth-plasma-release-inbox"
    if create:p.mkdir(mode=0o700,exist_ok=True)
    return real_dir(p)

def rename_noreplace(a,b):
    fn=getattr(ctypes.CDLL(None,use_errno=True),"renameat2",None)
    require(fn is not None,"atomic_publish_unavailable")
    fn.argtypes=[ctypes.c_int,ctypes.c_char_p,ctypes.c_int,ctypes.c_char_p,ctypes.c_uint]
    fn.restype=ctypes.c_int
    if fn(-100,os.fsencode(a),-100,os.fsencode(b),1)!=0:raise UpdateError("atomic_publish_failed_or_exists")

def prepared_release(remote,root,token):
    require(isinstance(token,str) and REMOTE_TOKEN.fullmatch(token),"invalid_release_token")
    d=real_dir(inbox(root)/token)
    raw=regular(d/MANIFEST,REMOTE_MANIFEST_MAX);sig=regular(d/(MANIFEST+".sig"),64)
    fields=signed_fields(raw,sig,remote[1])
    v,name,sha,size=fields
    require(token==f"release-{v}-{sha}","release_token_mismatch")
    return verified_package(fields,regular(d/name,size))

def remote_prepare(remote,root,get=fetch,expected=None):
    fields,raw,sig,url=remote_plan(remote,get);v,name,sha,size=fields
    if expected is not None:require(expected==(v,sha),"candidate_changed_recheck")
    _,dest=destination(root);current=installed(dest)
    require(current is not None and ver(v)>ver(current),"not_an_upgrade")
    body=get(url,size,60)
    verified_package(fields,body)  # SHA, exact size, metadata and archive safety before any persistent write.
    store=inbox(root,True);token=f"release-{v}-{sha}";target=store/token
    if target.exists() or target.is_symlink():
        # Reuse only independently re-verified identical release; never overwrite existing inbox entry.
        prepared_release(remote,root,token)
    else:
        stage=Path(tempfile.mkdtemp(prefix=".incoming-",dir=store))
        try:
            for file,data in ((MANIFEST,raw),(MANIFEST+".sig",sig),(name,body)):
                with (stage/file).open("xb") as f:
                    f.write(data);f.flush();os.fsync(f.fileno())
                os.chmod(stage/file,0o600)
            fd=os.open(stage,os.O_RDONLY|os.O_DIRECTORY|os.O_CLOEXEC)
            try:os.fsync(fd)
            finally:os.close(fd)
            rename_noreplace(stage,target)
            fd=os.open(store,os.O_RDONLY|os.O_DIRECTORY|os.O_CLOEXEC)
            try:os.fsync(fd)
            finally:os.close(fd)
        finally:
            if stage.exists():shutil.rmtree(stage)
    return {"available":True,"ok":True,"installed_version":current,"release_version":v,"signature_verified":True,"checksum_verified":True,"package_downloaded":True,"authenticity":"pinned_ed25519_key","inbox_release":token,"applied":False,"shell_restarted":False,"manual_action_required":True}

def apply_prepared(remote,root,token,confirmed):
    # Explicit manual installation only. Reverify inbox bytes with the CURRENT pinned key;
    # pass verified bytes into original atomic installer without reading package a second time.
    require(confirmed,"explicit_inactive_confirmation_required")
    verified=prepared_release(remote,root,token)
    return apply(None,root,True,verified)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest="action",required=True)
    check=sub.add_parser("check");check.add_argument("release_dir",type=Path)
    sub.add_parser("check-config")
    sub.add_parser("check-remote-config")
    prep=sub.add_parser("prepare-remote-config");prep.add_argument("--confirm-download",action="store_true");prep.add_argument("--expect-version",required=True);prep.add_argument("--expect-sha256",required=True)
    rp=sub.add_parser("apply-prepared");rp.add_argument("release");rp.add_argument("--confirm-stable-inactive",action="store_true")
    mf=sub.add_parser("manifest");mf.add_argument("release_dir",type=Path);mf.add_argument("version")
    a=sub.add_parser("apply");a.add_argument("release_dir",type=Path);a.add_argument("--confirm-stable-inactive",action="store_true")
    rb=sub.add_parser("rollback");rb.add_argument("backup");rb.add_argument("--confirm-stable-inactive",action="store_true")
    args=parser.parse_args()
    try:
        if args.action=="manifest":result=make_manifest(args.release_dir,args.version)
        elif args.action=="check-config":
            p=config_root()/"smooth-plasma"/"update.json"
            if not p.exists():result={"available":False,"reason":"not_configured"}
            else:
                c=strict_json(regular(p,65536))
                if c.get("enabled") is not True:result={"available":False,"reason":"disabled"}
                else:
                    d=c.get("release_dir");require(isinstance(d,str) and len(d)<=4096,"invalid_config")
                    result=snapshot(Path(d),data_root())
        elif args.action in ("check-remote-config","prepare-remote-config","apply-prepared"):
            remote=remote_config()
            if remote is None:result={"available":False,"reason":"remote_not_configured_or_disabled"}
            elif args.action=="check-remote-config":result=remote_check(remote,data_root())
            elif args.action=="prepare-remote-config":
                require(args.confirm_download,"explicit_download_confirmation_required")
                ver(args.expect_version);require(REMOTE_KEY.fullmatch(args.expect_sha256),"invalid_expected_checksum")
                result=remote_prepare(remote,data_root(),expected=(args.expect_version,args.expect_sha256))
            else:
                require(args.confirm_stable_inactive,"explicit_inactive_confirmation_required")
                result=apply_prepared(remote,data_root(),args.release,True)
        elif args.action=="check":result=snapshot(args.release_dir,data_root())
        elif args.action=="apply":result=apply(args.release_dir,data_root(),args.confirm_stable_inactive)
        else:result=rollback(data_root(),args.backup,args.confirm_stable_inactive)
        print(json.dumps(result,ensure_ascii=False,separators=(",",":")))
        return 0
    except UpdateError as e:
        print(json.dumps({"available":False,"ok":False,"reason":str(e)}));return 2
    except (OSError,ValueError,TypeError):
        print(json.dumps({"available":False,"ok":False,"reason":"local_operation_failed"}));return 2

if __name__=="__main__":sys.exit(main())
