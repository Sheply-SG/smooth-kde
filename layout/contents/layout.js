// SPDX-License-Identifier: GPL-3.0-or-later
// Runs only when the user explicitly chooses this template from Add Panel.
var id = "online.zombold.smoothplasma";
var already = panels().some(function(p) { return p.widgets(id).length >= 2; });
if (!already && knownWidgetTypes.includes(id)) {
    var panel = new Panel;
    panel.location = "bottom";
    panel.height = 52;
    panel.hiding = "none";
    panel.alignment = "center";
    panel.lengthMode = "fill";
    var stats = panel.addWidget(id);
    stats.currentConfigGroup = ["General"];
    stats.writeConfig("islandType",0);
    panel.addWidget("org.kde.plasma.panelspacer");
    panel.addWidget("org.kde.plasma.kickoff");
    panel.addWidget("org.kde.plasma.icontasks");
    panel.addWidget("org.kde.plasma.panelspacer");
    var player = panel.addWidget(id);
    player.currentConfigGroup = ["General"];
    player.writeConfig("islandType",1);
    panel.addWidget("org.kde.plasma.systemtray");
    panel.addWidget("org.kde.plasma.digitalclock");
}
