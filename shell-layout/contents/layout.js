var id="online.zombold.smoothshell";
if(knownWidgetTypes.includes(id)&&!panels().some(function(p){return p.widgets(id).length>0;})){
    var p=new Panel;
    p.location="bottom";p.height=52;p.hiding="none";p.alignment="center";p.lengthMode="fill";
    // Supported on newer Plasma 6; older releases keep their native appearance.
    try{p.floating=true;p.opacity="translucent";}catch(e){}
    p.addWidget(id);
    p.addWidget("org.kde.plasma.systemtray");
    if(knownWidgetTypes.includes("org.kde.plasma.showdesktop"))p.addWidget("org.kde.plasma.showdesktop");
}
