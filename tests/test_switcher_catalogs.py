#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Verify versioned static KWin switcher translations against all authored TS entries."""
import argparse,pathlib,json,hashlib,re,xml.etree.ElementTree as ET
p=argparse.ArgumentParser();p.add_argument('generated',type=pathlib.Path);p.add_argument('project',type=pathlib.Path);a=p.parse_args()
g=a.generated;r=a.project;m=json.loads((g/'switcher-manifest.json').read_text())
prefix='switcher/online.zombold.smoothswitcher/contents/ui/'
paths={prefix+'main.qml',prefix+'SwitcherLanguage.js'}
assert m['format']==1 and m['labels']==6 and m['locales']==40 and set(m['assets'])==paths
assert m['domain']==json.loads((g/'catalog-manifest.json').read_text())['domain']
for f,v in m['assets'].items():assert hashlib.sha256((g/'switcher-source'/f).read_bytes()).hexdigest()==v
raw=(r/(prefix+'main.qml')).read_text();assert hashlib.sha256(raw.encode()).hexdigest()==m['source_sha256']
expected=re.sub(r'qsTr\(("(?:(?:\\.)|[^"\\])*")\)',r'SwitcherLanguage.tr(Qt.locale().name, \1)',raw)
expected=expected.replace('import "SwitcherPlacement.js" as Placement\n','import "SwitcherPlacement.js" as Placement\nimport "SwitcherLanguage.js" as SwitcherLanguage\n',1)
actual=(g/'switcher-source'/(prefix+'main.qml')).read_text();assert expected==actual and actual.count('SwitcherLanguage.tr(')==6
js=(g/'switcher-source'/(prefix+'SwitcherLanguage.js')).read_text();table=json.loads(re.search(r'^var translations = (.*)$',js,re.M)[1]);assert len(table)==40
for f in (g/'switcher-ts').glob('*.ts'):
 code={'zh_CN':'zh-cn','zh_TW':'zh-tw'}.get(f.stem,f.stem)
 messages=ET.parse(f).getroot().findall('.//message');assert len(messages)==6
 values={x.findtext('source'):x.findtext('translation') for x in messages};assert table[code]==values and all(v for v in values.values()) and len(values)==6
assert len(list((g/'switcher-ts').glob('*.ts')))==40
print('240/240 exact static switcher labels; six runtime call sites only; prior keyboard/placement code unchanged; versioned hashes verified.')
