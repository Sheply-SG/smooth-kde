// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import "VisualMath.js" as Visual
import "SmoothLanguage.js" as SmoothLanguage
QtObject {
    id:palette
    readonly property string mode: Plasmoid.configuration.themeMode || "auto"
    readonly property bool contrast:Plasmoid.configuration.highContrast===true
    readonly property color backdrop: Kirigami.Theme.backgroundColor
    readonly property bool light: mode==="light" || (mode==="auto" && (0.2126*backdrop.r+0.7152*backdrop.g+0.0722*backdrop.b)>0.50)
    readonly property real motionScale:Plasmoid.configuration.animationSpeed==="slow"?1/.72:Plasmoid.configuration.animationSpeed==="fast"?1/1.4:1
    readonly property bool calm:Plasmoid.configuration.calmMotion===true
    readonly property bool motionAllowed:Plasmoid.configuration.animate!==false&&Kirigami.Units.longDuration>0
    // An explicit native highlight may be supplied by a visual parent.
    property color nativeHighlight: Kirigami.Theme.highlightColor
    readonly property color baseAccent:contrast?nativeHighlight:Plasmoid.configuration.wallpaperTint&&/^#[a-fA-F0-9]{6}$/.test(Plasmoid.configuration.wallpaperAccentCache)?Plasmoid.configuration.wallpaperAccentCache:Plasmoid.configuration.autoAccent?nativeHighlight:/^#[a-fA-F0-9]{6}$/.test(Plasmoid.configuration.accent)?Plasmoid.configuration.accent:"#a88bff"
    readonly property color accentColor:contrast?nativeHighlight:Visual.themedAccent(baseAccent,light)
    // Qt already turns logical pixels into physical pixels at the compositor DPI.
    // Only the user's chosen logical font size is applied here; never multiply DPR.
    readonly property font systemFont:Kirigami.Theme.defaultFont
    readonly property real textScale: {
        const f=systemFont
        const base=f.pointSize>0?f.pointSize/9:f.pixelSize>0?f.pixelSize/12:1
        return Math.max(.85,Math.min(1.8,base))
    }
    function px(base){return Math.max(8,Math.round(base*textScale))}
    function unit(base){return Math.round(base*Math.max(1,textScale))}
    // Real font metrics of the selected typeface in logical pixels.
    property FontMetrics logicalMetrics: FontMetrics {font.family:fontFamily;font.pixelSize:12}
    readonly property real lineRatio:Math.max(1.1,logicalMetrics.height/12)
    function line(base){return Math.ceil(px(base)*lineRatio)}
    function panelPx(base,height,lines,margin){
        const density=Math.max(.85,Math.min(1.35,height/42))
        const preferred=Math.round(base*textScale*density)
        const fit=Math.floor(Math.max(0,height-margin)/(Math.max(1,lines)*lineRatio))
        return Math.max(8,Math.min(preferred,fit))
    }
    readonly property string selectedFamily:typeof Plasmoid.configuration.smoothTypeface==="string"&&Plasmoid.configuration.smoothTypeface.length<=128&&!/[\x00-\x1f\x7f]/.test(Plasmoid.configuration.smoothTypeface)?Plasmoid.configuration.smoothTypeface.trim():""
    readonly property string preferredFamily:selectedFamily|| (Plasmoid.configuration.macTypography===true?"Inter Variable":systemFont.family)
    // Only Bengali/Korean select the bundled script font. The configured
    // typeface remains unchanged and is restored when switching locale.
    // FontLoader registers app-local font data, never installs system fonts.
    readonly property string scriptLocale:SmoothLanguage.localeName(Plasmoid.configuration.smoothLanguage,Qt.locale().name).toLowerCase().split(/[-_]/)[0]
    readonly property string scriptExpected:scriptLocale==="bn"?"Noto Sans Bengali":scriptLocale==="ko"?"Noto Sans KR":""
    property FontLoader scriptFont:FontLoader {
        source:palette.scriptLocale==="bn"?Qt.resolvedUrl("../fonts/NotoSansBengali.ttf"):palette.scriptLocale==="ko"?Qt.resolvedUrl("../fonts/NotoSansKR-Regular.otf"):""
    }
    property FontLoader scriptBoldFont:FontLoader {
        source:palette.scriptLocale==="ko"?Qt.resolvedUrl("../fonts/NotoSansKR-Bold.otf"):""
    }
    readonly property bool scriptFontReady:scriptExpected.length>0&&scriptFont.status===FontLoader.Ready&&scriptFont.name.startsWith(scriptExpected)&&(scriptLocale!=="ko"||(scriptBoldFont.status===FontLoader.Ready&&scriptBoldFont.name.startsWith(scriptExpected)))
    readonly property string fontFamily:scriptFontReady?scriptExpected:preferredFamily
    readonly property bool headingBold:scriptLocale!=="bn"||scriptFontReady
    readonly property color fg: contrast ? Kirigami.Theme.textColor : light ? "#16161a" : "#f6f6f8"
    // Opaque secondary foreground: avoids compounding alpha over translucent glass.
    // Tested with the default popup glass opacity (62% setting + 12%).
    readonly property color muted: contrast ? Kirigami.Theme.textColor : light ? "#474152" : "#ddd6e5"
    readonly property color warningText: contrast ? Kirigami.Theme.textColor : light ? "#7a3012" : "#ffdbbf"
    readonly property color errorText: contrast ? Kirigami.Theme.textColor : light ? "#861e2c" : "#ffced0"
    readonly property color subtle: contrast ? Kirigami.Theme.disabledTextColor : light ? Qt.rgba(0,0,0,.56) : Qt.rgba(1,1,1,.48)
    readonly property color tile: contrast ? Kirigami.Theme.backgroundColor : light ? Qt.rgba(1,1,1,.46) : Qt.rgba(1,1,1,.065)
    readonly property color hover: contrast ? nativeHighlight : light ? Qt.rgba(0,0,0,.045) : Qt.rgba(1,1,1,.065)
    readonly property color border: contrast ? Kirigami.Theme.textColor : light ? Qt.rgba(0,0,0,.08) : Qt.rgba(1,1,1,.09)
    readonly property color field: contrast ? Kirigami.Theme.backgroundColor : light ? Qt.rgba(0,0,0,.055) : Qt.rgba(1,1,1,.065)
    readonly property color surface: contrast ? Kirigami.Theme.backgroundColor : Visual.glass(baseAccent,.95,light,true).solid
}
