#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Validate the generated immutable per-instance language layer against every compiled MO."""
import argparse,gettext,hashlib,json,pathlib,re
p=argparse.ArgumentParser()
p.add_argument("generated",type=pathlib.Path)
d=p.parse_args().generated
manifest=json.loads((d/"language-manifest.json").read_text())
catalogs=json.loads((d/"catalog-manifest.json").read_text())
assert manifest["domain"]==catalogs["domain"]
assert len(catalogs["catalogs"])==40
for rel,sha in manifest["assets"].items():
 assert hashlib.sha256((d/"qml-source"/rel).read_bytes()).hexdigest()==sha
asset=d/"qml-source/shell/contents/ui/SmoothLanguage.js"
data=asset.read_text()
meta=json.loads(re.search(r'^var languages = (.*)$',data,re.M)[1])
sparse=json.loads(re.search(r'^var overrides = (.*)$',data,re.M)[1])
domain=manifest["domain"]
def catalog(code):
 mo=d/"locale"/code/"LC_MESSAGES"/(domain+".mo")
 assert hashlib.sha256(mo.read_bytes()).hexdigest()==catalogs["catalogs"][code]
 return gettext.GNUTranslations(mo.open("rb"))._catalog
en=catalog("en")
keys=sorted((k for k in en if isinstance(k,str) and k.startswith("Smooth label: ")),key=lambda k:k.split("\x04")[0].removeprefix("Smooth label: "))
assert len(meta)==40 and len(sparse)==40 and len(keys)==manifest["labels"]
for lang,rows in sparse.items():
 code={"zh-cn":"zh_CN","zh-tw":"zh_TW"}.get(lang,lang)
 cat=catalog(code)
 assert all(str(i).isdigit() and 0<=int(i)<len(keys) for i in rows)
 assert meta[lang]["locale"]==cat["Smooth UI locale\x04en_US"]
 assert meta[lang]["rtl"]==(cat["Smooth UI direction\x04ltr"]=="rtl")
 for i,k in enumerate(keys):assert rows.get(str(i),en[k])==cat[k],(lang,i,k)
coverage=json.loads((d/"coverage.json").read_text())
for lang in ("ru","en"):assert coverage["languages"][lang]["english_fallback"]==0
print(f"Verified {len(keys)*len(meta)} exact catalog values, 40 language metadata rows and both package asset hashes.")
