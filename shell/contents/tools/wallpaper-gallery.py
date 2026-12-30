#!/usr/bin/env python3
"""Native Plasma image wallpaper for the exact current Smooth panel screen.
No directory discovery, no remote URLs, no arbitrary code or KConfig writes.
Only query after explicit gallery open; apply after UI confirmation; rollback uses
the captured exact previous native image value and verifies current selection.
"""
# SPDX-License-Identifier: GPL-3.0-only
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit, unquote

PLUGIN_RE = re.compile(r"online\.zombold\.smoothshell(?:\.preview[0-9]{1,6})?\Z")
IMAGE_PLUGIN = "org.kde.image"
ACTIVITY = re.compile(r"[a-zA-Z0-9-]{1,64}\Z")
EXT = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".avif"}
def valid_id(v):
    return type(v) is int and 0 <= v <= 2147483647
def safe_text(v):
    return type(v) is str and 0 < len(v) <= 4096 and not any(ord(c)<32 or ord(c)==127 for c in v)
def local(v):
    if not safe_text(v): raise ValueError()
    if v.startswith("file://"):
        u=urlsplit(v)
        if u.scheme!="file" or u.netloc or u.query or u.fragment: raise ValueError()
        v=unquote(u.path,errors="strict")
    if not safe_text(v) or not v.startswith("/"): raise ValueError()
    return Path(v)
def allowed_image(p):
    p=Path(p)
    if p.suffix.lower() not in EXT or not p.is_file() or p.stat().st_size>40*1024*1024 or p.stat().st_size<12: return False
    # Match the extension and actual file header before rendering. Do not decode,
    # alter, copy, upload, or inspect other files in the chosen directory.
    with p.open("rb") as f: h=f.read(32)
    return (p.suffix.lower()==".png" and h.startswith(b"\x89PNG\r\n\x1a\n") or
            p.suffix.lower() in {".jpg",".jpeg"} and h.startswith(b"\xff\xd8\xff") or
            p.suffix.lower()==".webp" and h[:4]==b"RIFF" and h[8:12]==b"WEBP" or
            p.suffix.lower()==".bmp" and h[:2]==b"BM" or
            p.suffix.lower()==".avif" and h[4:8]==b"ftyp" and h[8:12] in {b"avif",b"avis"})
def rollback_value(v):
    p=local(v)
    # Native package-directory values are retained verbatim for rollback;
    # only already-current package locations can be restored (never explored).
    if allowed_image(p): return True
    return p.is_dir() and len(p.parts)>=3 and p.name not in {".",".."}
def validate_snapshot(x):
    if type(x) is not dict or set(x)!={"screen","desktop","activity","image","plugin"} or x["plugin"]!=IMAGE_PLUGIN or not valid_id(x["screen"]) or not valid_id(x["desktop"]) or type(x["activity"]) is not str or not ACTIVITY.fullmatch(x["activity"]) or not rollback_value(x["image"]):
        raise ValueError()
    return x
def validate(req):
    if type(req) is not dict or req.get("op") not in {"query","preview","apply","undo"}:raise ValueError()
    op=req["op"]
    if op=="preview":
        if set(req)!={"op","path"} or not allowed_image(local(req["path"])):raise ValueError()
        return {"op":op,"path":str(local(req["path"]))}
    if not valid_id(req.get("panel")) or not valid_id(req.get("widget")):raise ValueError()
    fields={"op","panel","widget"}
    if op=="query":
        if set(req)!=fields:raise ValueError()
        return req
    if op=="apply":
        if set(req)!=fields|{"expected","path"}:raise ValueError()
        validate_snapshot(req["expected"])
        path=local(req["path"])
        if not allowed_image(path):raise ValueError()
        req["value"]=path.as_uri()
    else:
        if set(req)!=fields|{"expected","previous"}:raise ValueError()
        validate_snapshot(req["expected"]);validate_snapshot(req["previous"])
        if any(req["expected"][k]!=req["previous"][k] for k in ("screen","desktop","activity","plugin")):raise ValueError()
        req["value"]=req["previous"]["image"]
    return req
SCRIPT=r"""
(function(req) {
const allowed=/^online\.zombold\.smoothshell(?:\.preview[0-9]{1,6})?$/;
function fail(status){return {ok:false,status:status}}
function safeId(s){return Number.isSafeInteger(s)&&s>=0&&s<=2147483647}
function panelScreen(){
 if(typeof panelById!=="function"||typeof screenGeometry!=="function")return -1;
 const p=panelById(req.panel);
 if(!p||Number(p.id)!==req.panel||!Array.from(p.widgetIds||[]).map(Number).includes(req.widget))return -1;
 const w=p.widgetById(req.widget),screen=Number(p.screen);
 if(!w||Number(w.id)!==req.widget||!allowed.test(String(w.type))||!safeId(screen))return -1;
 const g=screenGeometry(screen);
 return g&&g.width>0&&g.height>0?screen:-1;
}
function target(){
 const screen=panelScreen();
 if(screen<0||typeof currentActivity!=="function"||typeof desktopsForActivity!=="function")return null;
 const activity=String(currentActivity());
 if(!/^[a-zA-Z0-9-]{1,64}$/.test(activity))return null;
 const ds=Array.from(desktopsForActivity(activity)||[]).filter(d=>Number(d.screen)===screen);
 if(ds.length!==1)return null;
 const d=ds[0],id=Number(d.id);
 if(!safeId(id)||d.locked===true||String(d.wallpaperPlugin)!=="org.kde.image")return null;
 d.currentConfigGroup=["Wallpaper","org.kde.image","General"];
 const image=String(d.readConfig("Image",""));
 if(!image||image.length>4096||!/^file:\/\/\/|^\//.test(image))return null;
 return {desktop:d,state:{screen:screen,desktop:id,activity:activity,image:image,plugin:"org.kde.image"}};
}
function same(a,b){return a&&b&&["screen","desktop","activity","image","plugin"].every(k=>a[k]===b[k])}
const t=target();
if(!t)return fail("unsupported");
if(req.op==="query")return {ok:true,status:"ready",state:t.state};
if(!["apply","undo"].includes(req.op)||!same(t.state,req.expected))return fail("stale");
if(typeof t.desktop.writeConfig!=="function"||typeof t.desktop.reloadConfig!=="function")return fail("unsupported");
if(typeof req.value!=="string"||!/^file:\/\/\/|^\//.test(req.value)||req.value.length>4096)return fail("invalid");
t.desktop.writeConfig("Image",req.value);
t.desktop.reloadConfig();
const after=target();
if(!after||after.state.image!==req.value||["screen","desktop","activity","plugin"].some(k=>after.state[k]!==t.state[k]))return fail("not_confirmed");
return {ok:true,status:"applied",state:after.state,previous:t.state};
})(REQUEST)
"""
def script(req):
    return "print(JSON.stringify("+SCRIPT.replace("REQUEST",json.dumps(req,ensure_ascii=True,separators=(",",":")))+"));"
def execute(req):
    req=validate(req)
    if req["op"]=="preview":return {"ok":True,"status":"preview","image":Path(req["path"]).as_uri()}
    tool=next((x for x in ("/usr/bin/qdbus6","/usr/lib/qt6/bin/qdbus","/usr/bin/qdbus-qt6") if Path(x).is_file()),None)
    if not tool:raise RuntimeError()
    p=subprocess.run([tool,"org.kde.plasmashell","/PlasmaShell","org.kde.PlasmaShell.evaluateScript",script(req)],capture_output=True,timeout=4,check=False,text=True)
    if p.returncode!=0 or len(p.stdout)>16384:raise RuntimeError()
    out=json.loads(p.stdout.strip())
    if type(out) is not dict or type(out.get("ok")) is not bool:raise ValueError()
    if out["ok"]:
        validate_snapshot(out.get("state"))
        if req["op"]!="query":validate_snapshot(out.get("previous"))
        out["preview"]=Path(local(out["state"]["image"])).as_uri() if allowed_image(local(out["state"]["image"])) else ""
    return out
def main():
    try:
        if len(sys.argv)!=2 or not (0<len(sys.argv[1])<=32768) or not re.fullmatch(r"[a-fA-F0-9]+",sys.argv[1]):raise ValueError()
        req=json.loads(bytes.fromhex(sys.argv[1]).decode("utf-8"))
        out=execute(req)
    except (ValueError,TypeError,KeyError,UnicodeError,OverflowError):
        out={"ok":False,"status":"invalid"}
    except (OSError,RuntimeError,subprocess.TimeoutExpired):
        out={"ok":False,"status":"unavailable"}
    print(json.dumps(out,ensure_ascii=False,separators=(",",":")))
if __name__=="__main__":main()
