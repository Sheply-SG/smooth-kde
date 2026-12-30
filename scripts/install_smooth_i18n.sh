#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu
[ "$#" -eq 1 ] || { echo "Usage: $0 GENERATED_DIRECTORY" >&2; exit 2; }
# The catalog is immutable for a released domain. A different payload requires
# a new release version, never an in-place replacement in a running process.
python3 - "$1" <<'PY'
import gettext,hashlib,io,json,os,pathlib,re,sys,tempfile
src=pathlib.Path(sys.argv[1])
m=json.loads((src/"catalog-manifest.json").read_text())
version=m.get("version")
if m.get("format") != 1 or not isinstance(version,str) or not re.fullmatch(r"(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})",version):
    raise SystemExit("Invalid catalog manifest")
a,b,c=version.split(".")
domain="smooth_kde_ui_v"+(a+b if a=="0" and c=="0" else "_".join((a,b,c)))
if m.get("domain")!=domain or not isinstance(m.get("catalogs"),dict) or len(m["catalogs"])!=40:
    raise SystemExit("Invalid catalog manifest")
data=pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home()/".local/share")
if not data.is_absolute(): raise SystemExit("XDG_DATA_HOME must be absolute")
planned=[]
for lang,digest in sorted(m["catalogs"].items()):
    if not re.fullmatch(r"[A-Za-z0-9_@-]+",lang) or not isinstance(digest,str) or not re.fullmatch(r"[a-f0-9]{64}",digest):
        raise SystemExit("Invalid catalog manifest")
    cat=src/"locale"/lang/"LC_MESSAGES"/(domain+".mo")
    if cat.is_symlink() or not cat.is_file(): raise SystemExit("Missing or unsafe source catalog")
    raw=cat.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=digest: raise SystemExit("Catalog digest mismatch")
    gettext.GNUTranslations(io.BytesIO(raw))
    target=data/"locale"/lang/"LC_MESSAGES"/(domain+".mo")
    if any(p.is_symlink() for p in (target,target.parent,target.parent.parent,data/"locale")):
        raise SystemExit("Refusing symbolic link")
    if target.exists() and (not target.is_file() or target.read_bytes()!=raw):
        raise SystemExit("Immutable domain conflict: "+str(target)+"; bump release version")
    planned.append((target,raw))
# Preflight every catalog before creating any files. Publish fully written
# catalog atomically without replacing any pre-existing directory entry.
for target,raw in planned:
    target.parent.mkdir(parents=True,exist_ok=True)
    fd,tmp=tempfile.mkstemp(prefix=".smooth-i18n.",dir=target.parent)
    try:
        with os.fdopen(fd,"wb") as stream:
            stream.write(raw);stream.flush();os.fchmod(stream.fileno(),0o644);os.fsync(stream.fileno())
        try: os.link(tmp,target)
        except FileExistsError:
            if target.is_symlink() or not target.is_file() or target.read_bytes()!=raw:
                raise SystemExit("Immutable domain conflict: "+str(target))
    finally: os.unlink(tmp)
print(f"Verified {len(planned)} immutable Smooth catalogs for {domain}; previous domains retained.")
PY
