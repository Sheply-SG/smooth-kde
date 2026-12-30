#!/usr/bin/env python3
"""Stage a fresh English-source KDE QML translation layer and native KI18n catalogs."""
# SPDX-License-Identifier: GPL-3.0-only
import argparse, collections, gettext, hashlib, json, pathlib, re, struct, tarfile, tomllib, xml.etree.ElementTree as ET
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
from direct_supplements import merge_direct,identity_approvals,serbian_latin
def direct_translations(path,rows,dictionaries,supplements=None,approvals=None):
    if supplements is None:supplements=sorted(path.with_name("direct-supplements").glob("*.tsv"))
    if approvals is None:approvals=path.with_name("direct-identities.tsv")
    return merge_direct(path,supplements,identity_approvals(approvals),rows,dictionaries)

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
LANGUAGE_ORDER="en id ca cs da de et es fr hr it lv lt hu nl nb pl pt ro sk sl sr fi sv vi tr el bg kk ru uk ar fa hi bn th ja zh-cn zh-tw ko".split()
LANGUAGE_ASSETS=("shell/contents/ui/SmoothLanguage.js","plasmoid/contents/ui/SmoothLanguage.js")
MODE='(Plasmoid.configuration?Plasmoid.configuration.smoothLanguage:"auto")'
def language_names(project):
    names={}
    manifest=json.loads((project/"upstream/dictionary-manifest.json").read_text())
    for path in sorted((project/"src/lang").glob("*.txt")):
        raw=path.read_bytes()
        if hashlib.sha256(raw).hexdigest()!=manifest["files"][path.name]:
            raise ValueError("Original dictionary differs: "+path.name)
        code=path.stem
        name=next((line.split(" = ",1)[1].strip() for line in raw.decode().splitlines() if line.startswith("@name = ")),None)
        if not name or any(ord(c)<32 for c in name):raise ValueError("Invalid native language name "+code)
        names[code]=name
    if set(names)!=set(LANGUAGE_ORDER):raise ValueError("Unexpected language metadata")
    return names
def compact_js(value):
    return json.dumps(value,ensure_ascii=False,separators=(",",":")).replace("\u2028","\\u2028").replace("\u2029","\\u2029")
def language_source(template,metadata,overrides):
    for old,new in [("var available = false","var available = true"),("var languages = {}","var languages = "+compact_js(metadata)),("var overrides = {}","var overrides = "+compact_js(overrides))]:
        if template.count(old)!=1:raise ValueError("Language helper template changed: "+old)
        template=template.replace(old,new,1)
    return template
def needs_runtime_language(relative):
    # Native KDE configuration and its category labels deliberately remain in
    # the system language; their cfg_smoothLanguage still applies to the applet.
    return relative.parts[1:3]==("contents","ui") and relative.name!="configGeneral.qml"
def language_imports(content):
    lines=[]
    if not re.search(r'^import org\.kde\.plasma\.plasmoid\s*$',content,re.M):lines.append("import org.kde.plasma.plasmoid")
    if 'import "SmoothLanguage.js" as SmoothLanguage' not in content:lines.append('import "SmoothLanguage.js" as SmoothLanguage')
    if not lines:return content
    marker=re.search(r'^import ',content,re.M)
    if not marker:raise ValueError("QML imports missing")
    return content[:marker.start()]+"\n".join(lines)+"\n"+content[marker.start():]
def display_locale(expr):
    return f"SmoothLanguage.displayLocale({MODE},{expr})"
def localized_display(relative,content):
    # Native Auto branch returns the exact existing QLocale object. Explicit
    # language only changes labels/date formatting, not system week semantics.
    name=relative.name
    native=f'Qt.locale(i18ndc("{DOMAIN}","Smooth UI locale","en_US"))'
    if native in content:content=content.replace(native,display_locale(native))
    if name=="main.qml" and relative.parts[0]=="shell":
        for prefix in ["ClockPill.timeText(now,","ClockPill.dateText(now,","now.toLocaleDateString(","CalendarWeek.dayLabel(1,","CalendarWeek.dayLabel(6,","CalendarWeek.dayLabel(0,"]:
            content=content.replace(prefix+"Qt.locale()",prefix+display_locale("Qt.locale()"))
        old=f'i18ndc("{DOMAIN}","Smooth UI direction","ltr")==="rtl"||Qt.application.layoutDirection === Qt.RightToLeft'
        content=content.replace(old,f"SmoothLanguage.rtl({MODE},{old})")
    if name in {"AiQuotaDetails.qml","AiQuotaIsland.qml","QuickSettingsExtra.qml","NotificationPane.qml","NotificationRulesPane.qml","WeatherPane.qml"}:
        content=content.replace("Qt.locale()",display_locale("Qt.locale()"))
    return content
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
    parser.add_argument("--direct",type=pathlib.Path,default=pathlib.Path(__file__).with_name("direct-ui-032.tsv"))
    parser.add_argument("--direct-supplement",type=pathlib.Path,action="append",default=None)
    parser.add_argument("--direct-identities",type=pathlib.Path,default=None)
    args=parser.parse_args()
    project=args.project.resolve();out=args.output.resolve()
    if out.exists():raise SystemExit("Output must be a NEW directory; no existing project or locale can be overwritten")
    global DOMAIN
    version,DOMAIN=release_identity(project)
    dictionaries=dicts(project)
    semantic=semantic_matches(args.semantic_matches,dictionaries)
    kde={} # Public source: no frozen KDE catalog excerpts.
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
    for asset in LANGUAGE_ASSETS:
        raw=(project/asset).read_bytes();source_manifest[asset]=hashlib.sha256(raw).hexdigest()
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
    supplements=args.direct_supplement if args.direct_supplement is not None else sorted(args.direct.with_name("direct-supplements").glob("*.tsv"))
    review=args.direct_identities or args.direct.with_name("direct-identities.tsv")
    inputs=[pathlib.Path(__file__),pathlib.Path(__file__).with_name("direct_supplements.py"),args.overrides,args.semantic_matches,args.direct,review,*supplements]
    def input_manifest():
        return {p.relative_to(project).as_posix() if p.is_relative_to(project) else p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (p.resolve() for p in inputs)}
    locked_inputs=input_manifest()
    if len(locked_inputs)!=len(inputs):raise ValueError("Duplicate translation input paths")
    direct=direct_translations(args.direct,rows,dictionaries,supplements,review)
    out.mkdir(parents=True)
    shell_labels=set().union(*(calls for _,(root,_,calls) in files.items() if not root.startswith("switcher/")))
    switch_labels=set().union(*(calls for _,(root,_,calls) in files.items() if root.startswith("switcher/")))
    label_ids={ru:index for index,ru in enumerate(sorted(shell_labels))}
    for ru in shell_labels:
        if any(not re.fullmatch(r"%[1-9]\d*",p) for p in placeholder(ru)):raise ValueError("Unsupported explicit language placeholder "+ru)
    for path,(root,source,calls) in files.items():
        relative=path.relative_to(project)
        if root.startswith("switcher/"):
            # KWin does not reliably load an independent Qt TS translator.
            # Keep source QML untouched; generate a static exact locale table.
            if relative.as_posix()!="switcher/online.zombold.smoothswitcher/contents/ui/main.qml":raise ValueError("Unexpected switcher translation source")
            result=CALL.sub(lambda m:"SwitcherLanguage.tr(Qt.locale().name, "+q(source_string(m.group(1))),source)
            result=result.replace('import "SwitcherPlacement.js" as Placement\n','import "SwitcherPlacement.js" as Placement\nimport "SwitcherLanguage.js" as SwitcherLanguage\n',1)
            if 'import "SwitcherLanguage.js" as SwitcherLanguage' not in result:raise ValueError("Switcher import anchor missing")
            dst=out/"switcher-source"/relative;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_text(result)
            continue
        runtime=needs_runtime_language(relative)
        def replacement(m):
            ru=source_string(m.group(1));en=rows[ru][0]
            default=f"i18ndc({q(DOMAIN)}, {q('Smooth label: '+ru)}, {q(en)}"
            if not runtime:return default
            return f"SmoothLanguage.tr({MODE}, {label_ids[ru]}, i18ndc, {q(DOMAIN)}, {q('Smooth label: '+ru)}, {q(en)}"
        result=CALL.sub(replacement,source)
        if runtime:
            result=localized_display(relative,result)
            if "SmoothLanguage." in result:result=language_imports(result)
        dst=out/"qml-source"/relative;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_text(result)
    coverage={}; catalogs={}; names=language_names(project); sparse={}; metadata={}; missing_by_locale={}; switcher_values={}
    for code,d in sorted(dictionaries.items()):
        lang={"zh-cn":"zh_CN","zh-tw":"zh_TW"}.get(code,code)
        entries={"":hdr(lang)};po=["msgid \"\"\nmsgstr "+q(hdr(lang))+"\n"]
        direction="rtl" if code in {"ar","fa"} else "ltr"
        entries["Smooth UI direction\x04ltr"]=direction
        loccode={"en":"en_US","ru":"ru_RU","sr":"sr_Latn_RS"}.get(code,lang.replace("-","_"))
        entries["Smooth UI locale\x04en_US"]=loccode
        metadata[code]={"name":names[code],"locale":loccode,"rtl":direction=="rtl"}
        sparse[code]={}
        po.append('msgctxt "Smooth UI locale"\nmsgid "en_US"\nmsgstr '+q(loccode)+"\n")
        po.append('msgctxt "Smooth UI direction"\nmsgid "ltr"\nmsgstr '+q(direction)+"\n")
        ts=ET.Element("TS",version="2.1",language=lang,sourcelanguage="ru_RU")
        ctx=ET.SubElement(ts,"context");ET.SubElement(ctx,"name").text="main"
        def tr(ru):
            en,key,operation,_=rows[ru]
            if code=="ru":return ru,"original"
            if code=="en":return en,"original"
            v=d.get(key) if key else None
            value=verified_translation(v,ru,operation)
            if value is not None:return value,"original"
            value=kde.get(ru,(None,{}))[1].get(code)
            if value is not None:return value,"kde"
            return direct.get(code,{}).get(ru),"direct"
        translated=0;kde_translated=0;kde_identity=0;direct_count=0
        missing_by_locale[code]=[]
        for ru in sorted(shell_labels):
            value,origin=tr(ru)
            if code=="sr":value=serbian_latin(value)
            en=rows[ru][0]
            if value is not None:
                translated+=1
                if origin=="direct":direct_count+=1
                if origin=="kde":
                    kde_translated+=1
                    if value==en:kde_identity+=1
            else:
                value=en  # Explicit English fallback; prevents mixed system locale fallback.
                missing_by_locale[code].append({"source":ru,"english":en})
            c="Smooth label: "+ru
            if value!=en:sparse[code][label_ids[ru]]=value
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
        switcher_values[code]={}
        for ru in sorted(switch_labels):
            msg=ET.SubElement(ctx,"message");ET.SubElement(msg,"source").text=ru
            value,_=tr(ru)
            if code=="sr":value=serbian_latin(value)
            translation=ET.SubElement(msg,"translation")
            switcher_values[code][ru]=value if value is not None else rows[ru][0]
            if value is None:translation.set("type","unfinished")
            else:translation.text=value;ts_count+=1
        tsf=out/"switcher-ts"/(lang+".ts");tsf.parent.mkdir(exist_ok=True)
        ET.indent(ts);ET.ElementTree(ts).write(tsf,encoding="utf-8",xml_declaration=True)
        coverage[lang]={"native":translated,"english_fallback":len(entries)-3-translated,"total_native":len(shell_labels),"switcher_ts":ts_count,"total_switcher":len(switch_labels),"kde_catalog_matches":kde_translated,"kde_identical_en":kde_identity,"direct_authored_labels":direct_count}
    switcher_root="switcher/online.zombold.smoothswitcher/contents/ui/"
    switcher_js=out/"switcher-source"/(switcher_root+"SwitcherLanguage.js")
    switcher_js.write_text("// SPDX-License-Identifier: GPL-3.0-only\n// Generated validated static 40-locale switcher labels. No external calls.\n.pragma library\n"+
        "var translations = "+json.dumps(switcher_values,ensure_ascii=False,sort_keys=True,separators=(",",":"))+"\n"+
        """function code(locale) {
    const parts=String(locale||"").toLowerCase().replace(/-/g,"_").split("_")
    const lang=parts[0]
    if(lang==="zh")return parts.includes("hant")||parts.includes("tw")||parts.includes("hk")||parts.includes("mo")?"zh-tw":"zh-cn"
    return Object.prototype.hasOwnProperty.call(translations,lang)?lang:"en"
}
function tr(locale,source) {
    const table=translations[code(locale)]
    if(Object.prototype.hasOwnProperty.call(table,source))return table[source]
    return String(source)
}
""")
    switcher_assets={name:hashlib.sha256((out/"switcher-source"/name).read_bytes()).hexdigest() for name in (switcher_root+"main.qml",switcher_root+"SwitcherLanguage.js")}
    (out/"switcher-manifest.json").write_text(json.dumps({"format":1,"version":version,"domain":DOMAIN,"labels":len(switch_labels),"locales":len(switcher_values),"source_sha256":source_manifest[switcher_root+"main.qml"],"assets":switcher_assets},sort_keys=True,indent=2)+"\n")
    metadata={key:metadata[key] for key in LANGUAGE_ORDER}
    sparse={key:sparse[key] for key in LANGUAGE_ORDER}
    language_hashes={}
    for asset in LANGUAGE_ASSETS:
        target=out/"qml-source"/asset;target.parent.mkdir(parents=True,exist_ok=True)
        generated=language_source((project/asset).read_text(),metadata,sparse)
        target.write_text(generated);language_hashes[asset]=hashlib.sha256(target.read_bytes()).hexdigest()
    (out/"language-manifest.json").write_text(json.dumps({"format":1,"domain":DOMAIN,"labels":len(label_ids),"assets":language_hashes},sort_keys=True,indent=2)+"\n")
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
    if input_manifest()!=locked_inputs:raise ValueError("Translation input changed during generation; regenerate in fresh output")
    (out/"translation-inputs-manifest.json").write_text(json.dumps(locked_inputs,sort_keys=True,indent=2)+"\n")
    (out/"source-manifest.json").write_text(json.dumps(source_manifest,sort_keys=True,indent=2)+"\n")
    (out/"missing-translations.json").write_text(json.dumps(missing_by_locale,ensure_ascii=False,sort_keys=True,indent=2)+"\n")
    (out/"catalog-manifest.json").write_text(json.dumps({"format":1,"version":version,"domain":DOMAIN,"catalogs":catalogs},sort_keys=True,indent=2)+"\n")
    (out/"coverage.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps(report,ensure_ascii=False,indent=2))
if __name__=="__main__":main()
