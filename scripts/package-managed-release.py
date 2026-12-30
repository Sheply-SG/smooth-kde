#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Create a new unsigned stable plasmoid with its generated immutable catalogs embedded."""
import argparse, importlib.util, os, re, sys, tempfile, zipfile
from pathlib import Path
spec=importlib.util.spec_from_file_location("managed",Path(__file__).with_name("managed-update.py"))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);u=m.local

def package(source,catalogs,output,version):
    u.ver(version);require=u.require
    require(source.resolve()!=output.resolve() and not output.exists() and not output.is_symlink(),"output_must_be_new")
    data=u.regular(source,u.MAX_ARCHIVE);files=u.archive(data,version)
    require(not any(p.startswith(m.CATROOT) for p in files),"catalogs_already_embedded")
    cats=u.real_dir(catalogs);raw=u.regular(cats/"catalog-manifest.json",65536);manifest=u.strict_json(raw)
    require(isinstance(manifest.get("catalogs"),dict) and len(manifest["catalogs"])==40,"invalid_catalog_manifest")
    domain=manifest.get("domain");require(isinstance(domain,str) and re.fullmatch(r"smooth_kde_ui_v[0-9_]+",domain),"invalid_catalog_domain")
    files[m.CATROOT+"catalog-manifest.json"]=raw
    for lang in manifest["catalogs"]:
        require(isinstance(lang,str) and re.fullmatch(r"[A-Za-z0-9_@-]+",lang),"invalid_catalog_language")
        rel=f"locale/{lang}/LC_MESSAGES/{domain}.mo"
        files[m.CATROOT+rel]=u.regular(cats/rel,2*1024**2)
    m.catalog_plan(files,version)
    require("contents/tools/managed-update.py" in files,"managed_helper_missing")
    output.parent.mkdir(parents=True,exist_ok=True)
    fd,tmp=tempfile.mkstemp(prefix=".smooth-release-",dir=output.parent);os.close(fd)
    try:
        with zipfile.ZipFile(tmp,"w",zipfile.ZIP_DEFLATED) as z:
            for path,raw in sorted(files.items()):
                entry=zipfile.ZipInfo(path)
                entry.create_system=3;entry.external_attr=(0o100755 if path in {"contents/bin/smooth-kde-core","contents/bin/smooth-kwallet-helper"} else 0o100644)<<16
                entry.compress_type=zipfile.ZIP_DEFLATED
                z.writestr(entry,raw)
        final=u.regular(Path(tmp),u.MAX_ARCHIVE);u.archive(final,version);os.link(tmp,output)
    finally:os.unlink(tmp)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("source",type=Path);p.add_argument("catalogs",type=Path);p.add_argument("output",type=Path);p.add_argument("version")
    a=p.parse_args()
    try:package(a.source,a.catalogs,a.output,a.version);return 0
    except (u.UpdateError,OSError,ValueError,TypeError):
        print("Managed release packaging failed; no replacement was made.",file=sys.stderr);return 2
if __name__=="__main__":sys.exit(main())
