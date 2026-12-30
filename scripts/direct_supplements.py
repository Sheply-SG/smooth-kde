# SPDX-License-Identifier: GPL-3.0-only
"""Load explicit locale supplements without changing existing translation priorities."""
import re,unicodedata
from collections import Counter
PH=re.compile(r'%L?\d+|%n')
def placeholder(value):return Counter(PH.findall(value))
def clean(s,op,target):
    # Reject markup, control chars, gettext plural forms, KDE grammar scripting,
    # and unexpected placeholder tokens. Only explicit mnemonic adjustment.
    if not isinstance(s,str) or not s or len(s)>500 or any(ord(c)<32 or ord(c)==127 for c in s):return None
    if op=="mnemonic":
        s=re.sub(r"\s*\(&[A-Za-z0-9]\)\s*$","",s)
        if "&&" in s:return None # literal ampersand left untouched by skipping ambiguous case
        s=s.replace("&","")
    if "<" in s or ">" in s or "&" in s or "$[" in s or "|/|" in s or "{" in s or "}" in s or placeholder(s)!=placeholder(target):return None
    return s.strip() or None
def rows_from_tsv(path):
    lines=[line.split('\t') for line in path.read_text().splitlines() if line and not line.startswith('#')]
    if not lines:raise ValueError(f'Empty translation table: {path.name}')
    head=lines[0];seen=set()
    if head==['lang','source','translation']:
        records=lines[1:]
        if any(len(r)!=3 for r in records):raise ValueError(f'Invalid long table: {path.name}')
    elif head[0]=='lang' and len(head)>1:
        keys=head[1:]
        if len(set(keys))!=len(keys):raise ValueError(f'Duplicate wide source: {path.name}')
        records=[];languages=set()
        for row in lines[1:]:
            if len(row)!=len(head) or row[0] in languages:raise ValueError(f'Wrong width/duplicate locale: {path.name}')
            languages.add(row[0]);records.extend((row[0],k,v) for k,v in zip(keys,row[1:]))
    else:raise ValueError(f'Unknown translation table header: {path.name}')
    for lang,source,value in records:
        if (lang,source) in seen:raise ValueError(f'Duplicate translation: {lang}: {source}')
        seen.add((lang,source));yield lang,source,value
def identity_approvals(path):
    lines=[l.split('\t') for l in path.read_text().splitlines() if l and not l.startswith('#')]
    if not lines or lines[0]!=['lang','source','translation','reason']:raise ValueError('Invalid identity review header')
    out={}
    for fields in lines[1:]:
        if len(fields)!=4:raise ValueError('Malformed identity review')
        lang,source,value,reason=fields;k=(lang,source)
        if k in out or not reason.strip() or len(reason)>300:raise ValueError(f'Duplicate/unreviewed identity {k}')
        out[k]=(value,reason)
    return out
def safe_label(source,value,english):
    # Suffix is meaningful in prefix fragments, preserve it exactly. No controls,
    # markup or grammar syntax; two existing numeric inequality labels may use '<'.
    if not value or len(value)>500 or value!=value.lstrip():return False
    def joining_script(c):return (0x600<=ord(c)<=0x8ff or 0x900<=ord(c)<=0x9ff) and unicodedata.category(c)[0] in "LM"
    for i,c in enumerate(value):
        category=unicodedata.category(c)
        if category=="Cf":
            # Persian/Indic orthographic joins only, not directional overrides,
            # LRM/RLM/ALM, BOM, soft hyphens or other invisible controls.
            if c not in "\u200c\u200d" or not 0<i<len(value)-1 or not joining_script(value[i-1]) or not joining_script(value[i+1]):return False
        elif category in {"Cc","Cs","Zl","Zp"}:return False
    if source[len(source.rstrip()):]!=value[len(value.rstrip()):]:return False
    stripped=value.rstrip()
    if source in {'< 1 мин.','<1м'} and stripped.startswith('<'):
        if not re.fullmatch(r'<\s*1\s*[^<>&{}\[\]$|/\\\d\s][^<>&{}\[\]$|/\\\d]*',stripped):return False
        stripped=stripped[1:].lstrip()
    if clean(stripped,'identity',source)!=stripped:return False
    return placeholder(value)==placeholder(english)==placeholder(source)
def merge_direct(base,supplements,approvals,rows,dictionaries):
    out={};used=set()
    for path in [base,*supplements]:
        for lang,source,value in rows_from_tsv(path):
            if lang not in dictionaries or lang in {'ru','en'} or source not in rows:raise ValueError(f'Unknown locale/source: {lang}: {source}')
            lang_rows=out.setdefault(lang,{})
            if source in lang_rows:raise ValueError(f'Duplicate direct source: {lang}: {source}')
            english=rows[source][0]
            if not safe_label(source,value,english):raise ValueError(f'Invalid direct translation: {lang}: {source}')
            if value==english:
                key=(lang,source);proof=approvals.get(key)
                if not proof or proof[0]!=value:raise ValueError(f'Unreviewed English identity: {lang}: {source}')
                used.add(key)
            lang_rows[source]=value
    if set(out)!=set(dictionaries)-{'ru','en'}:raise ValueError('Base direct catalog does not cover every extra locale')
    if used!=set(approvals):raise ValueError(f'Unused identity approvals: {sorted(set(approvals)-used)}')
    return out

# Serbian original language metadata Srpski / sr-Latn: render the Latin script.
# Preserve the explicit Cyrillic alphabet range as a technical label.
_SR_CYR="АБВГДЂЕЖЗИЈКЛЉМНЊОПРСТЋУФХЦЧЏШ"
_SR_LAT=("A","B","V","G","D","Đ","E","Ž","Z","I","J","K","L","Lj","M","N","Nj","O","P","R","S","T","Ć","U","F","H","C","Č","Dž","Š")
_SR_MAP=str.maketrans(dict(zip(_SR_CYR+_SR_CYR.lower(),_SR_LAT+tuple(x.lower() for x in _SR_LAT))))
def serbian_latin(value):
    if value is None:return None
    return "А–Я".join(part.translate(_SR_MAP) for part in value.split("А–Я"))
