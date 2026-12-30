#!/usr/bin/env python3
"""Stage a fresh English-source KDE QML translation layer and native KI18n catalogs."""
# SPDX-License-Identifier: GPL-3.0-only
import argparse, collections, gettext, hashlib, json, pathlib, re, struct, tomllib, xml.etree.ElementTree as ET
def domain_for_version(version):
    if not isinstance(version,str) or not re.fullmatch(r"(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})",version):
        raise ValueError("Invalid release version")
    a,b,c=version.split(".")
    return "smooth_kde_ui_v"+(a+b if a=="0" and c=="0" else "_".join((a,b,c)))
def release_identity(project):
    version=tomllib.loads((project/"Cargo.toml").read_text())["package"]["version"]
    if json.loads((project/"shell/metadata.json").read_text())["KPlugin"]["Version"]!=version:
        raise ValueError("Cargo/shell release version mismatch")
    return version,domain_for_version(version)
DOMAIN = None
CALL = re.compile(r'\b(?:i18n|qsTr)\(\s*"((?:\\.|[^"\\])*)"')
DYNAMIC = re.compile(r'\b(?:i18n|qsTr)\((?!\s*")')
CHAINED_FORMAT = re.compile(r'\b(?:i18n|qsTr)\(\s*"(?:\\.|[^"\\])*"\s*\)\s*\.arg\s*\(')
PH = re.compile(r'%L?\d+|%n')
BRACE = re.compile(r'\{[^{}]*\}')
TRANSFORMS = {"identity","colon","colon_space","chevron","single_arg"}
def placeholder(s): return collections.Counter(PH.findall(s))
def verified_translation(value,ru,operation):
    """Only reviewed formatting adjustments; never translate or guess missing words."""
    if not value:return None
    if operation=="single_arg":
        # Anonymous upstream interpolation maps safely only to one explicit Qt argument.
        if BRACE.findall(value)!=["{}"] or placeholder(value):return None
        value=value.replace("{}","%1")
    elif BRACE.search(value):
        return None
    if operation in {"colon","colon_space"}:
        value=value.rstrip()
        if not value.endswith((":", "：")):value+=":"
        if operation=="colon_space":value+=" "
    elif operation=="chevron":
        if not value.startswith("‹ "):value="‹ "+value
    if BRACE.search(value) or placeholder(value)!=placeholder(ru):return None
    return value
def semantic_matches(path,dictionaries):
    out={}
    if not path.is_file():raise ValueError("Missing reviewed semantic mapping file: "+str(path))
    for line in path.read_text().splitlines():
        if not line or line.startswith("#"):continue
        ru,en,key,original_ru,operation,evidence=line.split("\t")
        if ru in out or not evidence or operation not in TRANSFORMS:raise ValueError("Invalid reviewed mapping: "+ru)
        if dictionaries["ru"].get(key)!=original_ru:raise ValueError("Original dictionary changed; review mapping: "+ru)
        if placeholder(en)!=placeholder(ru):raise ValueError("Reviewed EN placeholder mismatch: "+ru)
        if verified_translation(key,ru,operation) is None or verified_translation(original_ru,ru,operation) is None:
            raise ValueError("Reviewed upstream placeholder mismatch: "+ru)
        out[ru]=(en,key,operation)
    return out
def source_string(s): return json.loads('"'+s+'"')
def q(s): return json.dumps(s,ensure_ascii=False)
def dicts(project):
    # This public source contains byte-identical verified upstream dictionaries.
    # No bundled archive or KDE catalog excerpts are required.
    out={}
    manifest=json.loads((project/"upstream/dictionary-manifest.json").read_text())
    root=project/"src/lang"
    if manifest.get("format")!=1 or manifest.get("upstream")!="Smooth v0.7.1":
        raise ValueError("Invalid upstream dictionary manifest")
    paths=sorted(root.glob("*.txt"))
    if len(paths)!=40 or set(manifest["files"])!={p.name for p in paths}:
        raise ValueError("Expected 40 original Smooth dictionaries")
    for path in paths:
        raw=path.read_bytes()
        if hashlib.sha256(raw).hexdigest()!=manifest["files"][path.name]:
            raise ValueError("Original dictionary differs: "+path.name)
        local={}
        for line in raw.decode().splitlines():
            if line.startswith("@") or " = " not in line:continue
            k,v=line.split(" = ",1);v=v.strip()
            if "|" not in k and v:local[k]=v
        out[path.stem]=local
    if "ru" not in out or "en" not in out:raise ValueError("Missing original RU/EN dictionary")
    return out
def mo(entries):
    # Standard GNU MO, UTF-8, no hash table. Context keys have U+0004 separator.
    pairs=sorted((k.encode(),v.encode()) for k,v in entries.items())
    n=len(pairs);o=28;t=28+n*8;base=28+16*n
    a=b"";b=b"";ot=[];tt=[]
    for k,v in pairs:
        ot.append((len(k),base+len(a)));a+=k+b"\0"
    for k,v in pairs:
        tt.append((len(v),base+len(a)+len(b)));b+=v+b"\0"
    return struct.pack("<7I",0x950412de,0,n,o,t,0,0)+b"".join(struct.pack("<2I",*x) for x in ot+tt)+a+b
def hdr(code):
    return "Project-Id-Version: Smooth KDE\nLanguage: "+code+"\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nContent-Transfer-Encoding: 8bit\n"
def preprocess(relative,source):
    # These are reviewed display-only hardcoded strings, never protocol identifiers.
    name=relative.name
    if name=="main.qml" and relative.parts[0]=="shell":
        source=source.replace('Qt.locale("ru_RU")',f'Qt.locale(i18ndc("{DOMAIN}","Smooth UI locale","en_US"))')
        marker='   id:flyout\n'
        if source.count(marker)!=1:raise ValueError("Flyout layout changed: review RTL binding")
        source=source.replace(marker,marker+f'   LayoutMirroring.enabled:i18ndc("{DOMAIN}","Smooth UI direction","ltr")==="rtl"||Qt.application.layoutDirection === Qt.RightToLeft\n   LayoutMirroring.childrenInherit:true\n')
        clean={
          'Math.floor(n/3600)+"ч "+Math.floor(n/60)%60+"м"':'i18n("%1 ч %2 м",Math.floor(n/3600),Math.floor(n/60)%60)',
          '(v/1048576).toFixed(1)+" МБ/с"':'i18n("%1 МБ/с",(v/1048576).toFixed(1))',
          'Math.round(v/1024)+" КБ/с"':'i18n("%1 КБ/с",Math.round(v/1024))',
          'root.hex("Таймер завершён")':'root.hex(i18n("Таймер завершён"))',
          '"Wi-Fi вкл."':'i18n("Wi-Fi вкл.")','"Wi-Fi выкл."':'i18n("Wi-Fi выкл.")',
          '"Bluetooth вкл."':'i18n("Bluetooth вкл.")','"Bluetooth выкл."':'i18n("Bluetooth выкл.")',
          'GlassButton{text:modelData;enabled:root.ctl.power!==""':'GlassButton{text:modelData==="power-saver"?i18n("Экономия энергии"):modelData==="balanced"?i18n("Сбалансированный"):i18n("Производительность");enabled:root.ctl.power!==""'
        }
        for a,b in clean.items():source=source.replace(a,b)
    if name=="GlassCalendar.qml":
        source=source.replace('Qt.locale()',f'Qt.locale(i18ndc("{DOMAIN}","Smooth UI locale","en_US"))')
        source=source.replace('Qt.locale("ru_RU")',f'Qt.locale(i18ndc("{DOMAIN}","Smooth UI locale","en_US"))')
        source=source.replace('["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]',f'[1,2,3,4,5,6,7].map(d=>Qt.locale(i18ndc("{DOMAIN}","Smooth UI locale","en_US")).dayName(d,Locale.ShortFormat))')
    if name=="TaskDock.qml":
        source=source.replace('", " + model.ChildCount + " окон"', '", " + i18n("Окна: %1",model.ChildCount)')
    if name=="QuickSettingsExtra.qml":
        source=source.replace('(modelData.bytes/1073741824).toFixed(1)+" ГБ"','i18n("%1 ГБ",(modelData.bytes/1073741824).toFixed(1))')
    return source

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--project",type=pathlib.Path,required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    parser.add_argument("--overrides",type=pathlib.Path,default=pathlib.Path(__file__).with_name("en-overrides.tsv"))
    parser.add_argument("--semantic-matches",type=pathlib.Path,default=pathlib.Path(__file__).with_name("semantic-matches.tsv"))
    args=parser.parse_args()
    project=args.project.resolve();out=args.output.resolve()
    if out.exists():raise SystemExit("Output must be a NEW directory; no existing project or locale can be overwritten")
    global DOMAIN
    version,DOMAIN=release_identity(project)
    dictionaries=dicts(project)
    semantic=semantic_matches(args.semantic_matches,dictionaries)
    kde={}  # No third-party KDE translation excerpts in public source; English fallback.
    manual={}
    for line in args.overrides.read_text().splitlines():
        if not line:continue
        ru,en=line.split("\t",1)
        if ru in manual:raise ValueError("Duplicate override: "+ru)
        manual[ru]=en
    originals=collections.defaultdict(list)
    for k,v in dictionaries["ru"].items():originals[v].append(k)
    roots=["shell","plasmoid","switcher/online.zombold.smoothswitcher"]
    files={}; labels=set(); source_manifest={}
    for root in roots:
        for p in (project/root).rglob("*.qml"):
            raw=p.read_bytes(); source_manifest[p.relative_to(project).as_posix()]=hashlib.sha256(raw).hexdigest()
            content=preprocess(p.relative_to(project),raw.decode("utf-8"))
            if re.search(r'i18ndc\(\s*"smooth_kde_ui(?:_v[0-9_]+)?"',raw.decode("utf-8")):raise ValueError(f"{p} already transformed; generate from the original source checkout")
            if DYNAMIC.search(content):raise ValueError(f"Nonliteral translation call in {p}; review manually")
            if CHAINED_FORMAT.search(content):raise ValueError(f"Pass placeholder arguments directly to i18n before KI18n conversion: {p}")
            calls={source_string(m.group(1)) for m in CALL.finditer(content)}
            if calls or content!=raw.decode("utf-8"):files[p]=(root,content,calls);labels.update(calls)
    rows={};missing=[]
    for ru in sorted(labels):
        matches=originals[ru]
        key=matches[0] if len(matches)==1 and placeholder(matches[0])==placeholder(ru) else None
        en=manual.get(ru,key)
        if en is None:
            # English-only labels are identity, but require explicit mapping of all Cyrillic.
            if re.search(r"[А-Яа-яЁё]",ru):missing.append(ru);continue
            en=ru
        if placeholder(en)!=placeholder(ru):raise ValueError(f"Placeholder mismatch: {ru!r} -> {en!r}")
        operation="identity"; reviewed=False
        if ru in semantic:
            expected,key,operation=semantic[ru]
            if en!=expected:raise ValueError(f"English label changed; review mapping: {ru!r}: {en!r} != {expected!r}")
            reviewed=True
        if ru in kde and kde[ru][0]!=en:raise ValueError(f"KDE reviewed label changed: {ru!r}")
        rows[ru]=(en,key,operation,reviewed)
    if missing:raise SystemExit("Untranslated KDE labels:\n"+"\n".join(missing))
    out.mkdir(parents=True)
    shell_labels=set();switch_labels=set()
    for path,(root,source,calls) in files.items():
        relative=path.relative_to(project)
        if root.startswith("switcher/"):
            # KWin translator loading differs by version. Keep qsTr Russian existing source,
            # generate TS catalogs only; do not silently change its runtime default.
            switch_labels.update(calls);continue
        shell_labels.update(calls)
        def replacement(m):
            ru=source_string(m.group(1));en=rows[ru][0]
            return f"i18ndc({q(DOMAIN)}, {q('Smooth label: '+ru)}, {q(en)}"
        result=CALL.sub(replacement,source)
        dst=out/"qml-source"/relative;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_text(result)
    coverage={}; catalogs={}
    for code,d in sorted(dictionaries.items()):
        lang={"zh-cn":"zh_CN","zh-tw":"zh_TW"}.get(code,code)
        entries={"":hdr(lang)};po=["msgid \"\"\nmsgstr "+q(hdr(lang))+"\n"]
        direction="rtl" if code in {"ar","fa"} else "ltr"
        entries["Smooth UI direction\x04ltr"]=direction
        loccode={"en":"en_US","ru":"ru_RU"}.get(code,lang.replace("-","_"))
        entries["Smooth UI locale\x04en_US"]=loccode
        po.append('msgctxt "Smooth UI locale"\nmsgid "en_US"\nmsgstr '+q(loccode)+"\n")
        po.append('msgctxt "Smooth UI direction"\nmsgid "ltr"\nmsgstr '+q(direction)+"\n")
        ts=ET.Element("TS",version="2.1",language=lang,sourcelanguage="ru_RU")
        ctx=ET.SubElement(ts,"context");ET.SubElement(ctx,"name").text="main"
        def tr(ru):
            en,key,operation,_=rows[ru]
            if code=="ru":return ru,False
            if code=="en":return en,False
            v=d.get(key) if key else None
            value=verified_translation(v,ru,operation)
            if value is not None:return value,False
            return kde.get(ru,(None,{}))[1].get(code),True
        translated=0;kde_translated=0;kde_identity=0
        for ru in sorted(shell_labels):
            value,from_kde=tr(ru)
            en=rows[ru][0]
            if value is not None:
                translated+=1
                if from_kde:
                    kde_translated+=1
                    if value==en:kde_identity+=1
            else:value=en  # Explicit English fallback; prevents mixed system locale fallback.
            c="Smooth label: "+ru
            entries[c+"\x04"+en]=value
            po.append("msgctxt "+q(c)+"\nmsgid "+q(en)+"\nmsgstr "+q(value)+"\n")
        loc=out/"locale"/lang/"LC_MESSAGES";loc.mkdir(parents=True)
        (loc/(DOMAIN+".mo")).write_bytes(mo(entries))
        catalogs[lang]=hashlib.sha256((loc/(DOMAIN+".mo")).read_bytes()).hexdigest()
        pof=out/"po"/(lang+".po");pof.parent.mkdir(exist_ok=True);pof.write_text("\n".join(po))
        # Verify exact compiled translations before reporting.
        with (loc/(DOMAIN+".mo")).open("rb") as f:g=gettext.GNUTranslations(f)
        for k,v in entries.items():
            if k and g._catalog.get(k)!=v:raise AssertionError(k)
        ts_count=0
        for ru in sorted(switch_labels):
            msg=ET.SubElement(ctx,"message");ET.SubElement(msg,"source").text=ru
            value,_=tr(ru); translation=ET.SubElement(msg,"translation")
            if value is None:translation.set("type","unfinished")
            else:translation.text=value;ts_count+=1
        tsf=out/"switcher-ts"/(lang+".ts");tsf.parent.mkdir(exist_ok=True)
        ET.indent(ts);ET.ElementTree(ts).write(tsf,encoding="utf-8",xml_declaration=True)
        coverage[lang]={"native":translated,"english_fallback":len(entries)-3-translated,"total_native":len(shell_labels),"switcher_ts":ts_count,"total_switcher":len(switch_labels),"kde_catalog_matches":kde_translated,"kde_identical_en":kde_identity}
    report={"native_labels":len(shell_labels),"switcher_labels":len(switch_labels),"all_unique_labels":len(labels),
            "verified_original_matches":sum(rows[x][1] is not None for x in shell_labels),
            "verified_exact_matches":sum(rows[x][1] is not None and not rows[x][3] for x in shell_labels),
            "verified_semantic_matches":sum(rows[x][3] for x in shell_labels),
            "verified_semantic_switcher_matches":sum(rows[x][3] for x in switch_labels),
            "qml_files":len(files),
            "reviewed_kde_catalog_labels":sum(x in kde for x in shell_labels),
            "languages":coverage}
    for relative,digest in source_manifest.items():
        if hashlib.sha256((project/relative).read_bytes()).hexdigest()!=digest:
            raise SystemExit("Source changed during generation; regenerate in fresh output: "+relative)
    (out/"source-manifest.json").write_text(json.dumps(source_manifest,sort_keys=True,indent=2)+"\n")
    (out/"catalog-manifest.json").write_text(json.dumps({"format":1,"version":version,"domain":DOMAIN,"catalogs":catalogs},sort_keys=True,indent=2)+"\n")
    (out/"coverage.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps(report,ensure_ascii=False,indent=2))
if __name__=="__main__":main()
