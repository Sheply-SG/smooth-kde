#!/usr/bin/env python3
"""Explicit UI-only Plasma panel settings; no panel creation, no arbitrary scripting inputs."""
# SPDX-License-Identifier: GPL-3.0-only
import json
import re
import subprocess
import sys
from pathlib import Path

PLUGIN = re.compile(r"online\.zombold\.smoothshell(?:\.preview[0-9]{1,6})?\Z")
CONNECTOR = re.compile(r"[A-Za-z0-9_.-]{1,64}\Z")
ISLANDS = "ai cpu ram clock pill dock disk gpu network battery btbattery weather wallpaper github screentime diskio desktops tray showDesktop layout".split()
DEFAULTS = "ai cpu ram clock layout pill dock tray disk".split()
EDGES = ["top", "bottom", "left", "right"]
HIDING = ["none", "autohide", "dodgewindows", "windowsgobelow"]
LENGTHS = ["fill", "fit", "custom"]
# The shell verifies and mutates in the same synchronous script. No user-supplied JS.
# Only the fixed IDs and enumerated values below cross the D-Bus boundary.
SCRIPT = r"""
(function(req) {
const allowed=/^online\.zombold\.smoothshell(?:\.preview[0-9]{1,6})?$/;
const keys=["ai","cpu","ram","clock","pill","dock","disk","gpu","network","battery","btbattery","weather","wallpaper","github","screentime","diskio","desktops","tray","showDesktop","layout"];
const defaults=["ai","cpu","ram","clock","layout","pill","dock","tray","disk"];
const edges=["top","bottom","left","right"], hiding=["none","autohide","dodgewindows","windowsgobelow"], lengths=["fill","fit","custom"];
function fail(status){return {ok:false,status:status}}
function safeId(x){return Number.isSafeInteger(x)&&x>=0&&x<=2147483647}
function goodLayout(a){return Array.isArray(a)&&a.length<=keys.length&&a.includes("dock")&&a.every(k=>keys.includes(k))&&new Set(a).size===a.length}
function clean(p,id,widgetId){
 if(!p||Number(p.id)!==id)return null;
 const ids=p.widgetIds;
 if(!ids||ids.length!==1||!safeId(Number(ids[0])))return null;
 const idOfWidget=Number(ids[0]);
 if(widgetId!==undefined&&widgetId!==idOfWidget)return null;
 const w=p.widgetById(idOfWidget);
 if(!w||Number(w.id)!==idOfWidget||!allowed.test(String(w.type)))return null;
 return w;
}
function geometry(screen){
 if(!safeId(screen)||typeof screenGeometry!=="function")return null;
 try{const g=screenGeometry(screen);return g&&g.width>0&&g.height>0?{x:Number(g.x),y:Number(g.y),w:Number(g.width),h:Number(g.height)}:null}catch(e){return null}
}
function connectorMap(){
 const map={};
 if(typeof screenForConnector!=="function")return map;
 for(const c of req.outputs||[]){
   try{
      const s=Number(screenForConnector(c.name)),g=geometry(s);
      // Exact native connector identity and independently supplied Qt geometry.
      if(!safeId(s)||!g||g.x!==c.x||g.y!==c.y||g.w!==c.w||g.h!==c.h)continue;
      if(!(s in map))map[s]=[];
      if(!map[s].includes(c.name))map[s].push(c.name);
   }catch(e){}
 }
 return map;
}
function layout(w){
 w.currentConfigGroup=["General"];
 let a;try{a=JSON.parse(String(w.readConfig("islandLayout",JSON.stringify(defaults))))}catch(e){a=defaults.slice()}
 return goodLayout(a)?a:defaults.slice();
}
function row(p,w,m){
 const screen=Number(p.screen), g=geometry(screen);
 // Disconnected/tearing-down panel views are never queried for screen-relative state.
 if(!safeId(screen)||!g)return {panel:Number(p.id),widget:Number(w.id),plugin:String(w.type),screen:-1,editable:false};
 const edge=String(p.location),hide=String(p.hiding),len=String(p.lengthMode);
 return {panel:Number(p.id),widget:Number(w.id),plugin:String(w.type),screen:screen,geometry:g,
 connector:m[screen]&&m[screen].length===1?m[screen][0]:"",
 editable:!p.locked&&edges.includes(edge)&&hiding.includes(hide)&&lengths.includes(len),
 edge:edge,hide:hide,length:len,layout:layout(w)};
}
if(req.op==="scan"){
 const map=connectorMap(),rows=[];
 for(const raw of Array.from(panelIds||[]).slice(0,128)){
   const id=Number(raw);if(!safeId(id))continue;
   const p=panelById(id),w=clean(p,id);
   if(w)rows.push(row(p,w,map));
 }
 return {ok:true,rows:rows};
}
if(req.op!=="apply"||!safeId(req.panel)||!safeId(req.widget)||!safeId(req.screen)||!allowed.test(req.plugin))return fail("invalid");
const p=panelById(req.panel),w=clean(p,req.panel,req.widget);
if(!w||String(w.type)!==req.plugin||Number(p.screen)!==req.screen||p.locked||!geometry(req.screen))return fail("panel_changed");
const old=row(p,w,{});if(!old.editable)return fail("panel_changed");
// Recheck the selected field only and reject stale edits; one field is set per UI action.
if(req.field==="edge"){
 if(!edges.includes(req.value)||old.edge!==req.previous)return fail("stale");
 p.location=req.value;
}else if(req.field==="hide"){
 if(!hiding.includes(req.value)||old.hide!==req.previous)return fail("stale");
 p.hiding=req.value;
}else if(req.field==="length"){
 if(!["fill","fit"].includes(req.value)||old.length!==req.previous)return fail("stale");
 p.lengthMode=req.value;
}else if(req.field==="layout"){
 if(!goodLayout(req.value)||JSON.stringify(old.layout)!==JSON.stringify(req.previous))return fail("stale");
 w.currentConfigGroup=["General"];
 w.writeConfig("islandLayout",JSON.stringify(req.value));
 w.reloadConfig();
}else return fail("invalid");
const current=row(p,w,connectorMap());
const ok=JSON.stringify(current[req.field])===JSON.stringify(req.value);
return {ok:ok,status:ok?"applied":"not_confirmed",row:current};
})(REQUEST)
"""
def valid_id(v):
    return type(v) is int and 0 <= v <= 2147483647

def layout(v):
    return type(v) is list and 0 < len(v) <= len(ISLANDS) and all(type(x) is str and x in ISLANDS for x in v) and len(set(v)) == len(v) and "dock" in v

def validate(r):
    if type(r) is not dict or r.get("op") not in ("scan", "apply"):
        raise ValueError()
    outputs = r.get("outputs", [])
    if type(outputs) is not list or len(outputs)>32:
        raise ValueError()
    for c in outputs:
        if type(c) is not dict or set(c)!={"name","x","y","w","h"} or type(c["name"]) is not str or not CONNECTOR.fullmatch(c["name"]):
            raise ValueError()
        if not all(type(c[k]) is int and abs(c[k])<=1000000 for k in ("x","y","w","h")) or not 1<=c["w"]<=65536 or not 1<=c["h"]<=65536:
            raise ValueError()
    if r["op"]=="scan":
        if set(r)-{"op","outputs"}: raise ValueError()
        return r
    if set(r)-{"op","outputs","panel","widget","screen","plugin","field","value","previous"}: raise ValueError()
    if not all(valid_id(r.get(k)) for k in ("panel","widget","screen")) or type(r.get("plugin")) is not str or not PLUGIN.fullmatch(r["plugin"]):
        raise ValueError()
    field, val, prev = r.get("field"),r.get("value"),r.get("previous")
    if field=="layout":
        if not layout(val) or not layout(prev): raise ValueError()
    elif field=="edge":
        if val not in EDGES or prev not in EDGES: raise ValueError()
    elif field=="hide":
        if val not in HIDING or prev not in HIDING: raise ValueError()
    elif field=="length":
        if val not in ("fill","fit") or prev not in LENGTHS: raise ValueError()
    else: raise ValueError()
    return r

def script(req):
    # JSON serialization is data only. Prefix with fixed code, no interpolation into syntax beyond value.
    return "print(JSON.stringify("+SCRIPT.replace("REQUEST",json.dumps(validate(req),ensure_ascii=True,separators=(",",":")))+"));"

def main():
    try:
        if len(sys.argv)!=2 or not (0<len(sys.argv[1])<=32768) or not re.fullmatch(r"[a-fA-F0-9]+",sys.argv[1]): raise ValueError()
        raw=json.loads(bytes.fromhex(sys.argv[1]).decode("utf-8"))
        js=script(raw)
        tool=next((x for x in ("/usr/bin/qdbus6","/usr/lib/qt6/bin/qdbus","/usr/bin/qdbus-qt6") if Path(x).is_file()),None)
        if not tool:
            print('{"ok":false,"status":"unavailable"}');return
        p=subprocess.run([tool,"org.kde.plasmashell","/PlasmaShell","org.kde.PlasmaShell.evaluateScript",js],capture_output=True,timeout=4,check=False,text=True)
        if p.returncode!=0 or len(p.stdout)>131072: raise RuntimeError()
        out=json.loads(p.stdout.strip())
        if type(out) is not dict or type(out.get("ok")) is not bool: raise ValueError()
        print(json.dumps(out,ensure_ascii=False,separators=(",",":")))
    except (ValueError,TypeError,KeyError,UnicodeError,OverflowError):
        print('{"ok":false,"status":"invalid"}')
    except (OSError,RuntimeError,subprocess.TimeoutExpired):
        print('{"ok":false,"status":"unavailable"}')
if __name__=="__main__":
    main()
