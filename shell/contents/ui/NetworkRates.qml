// SPDX-License-Identifier: GPL-3.0-only
// On a normal panel show each direction separately. Reclaim the decorative
// glyph before shrinking rate text; the caller provides the complete tooltip.
import QtQuick
import org.kde.kirigami as Kirigami
Item {
    id:rates
    ThemePalette{id:colors}
    property string receive:"—"
    property string transmit:"—"
    property bool glyphEnabled:true
    readonly property string downText:"↓ "+receive
    readonly property string upText:"↑ "+transmit
    readonly property string combinedText:downText+"  "+upText
    readonly property bool stacked:height>=Math.max(30,colors.line(11)*2+4)
    readonly property int textPx:colors.panelPx(11,height,stacked?2:1,4)
    readonly property int padding:Math.max(2,Math.min(colors.unit(8),Math.floor(height/5),Math.floor(width/12)))
    readonly property int glyphExtent:colors.unit(17)
    readonly property int glyphGap:colors.unit(5)
    readonly property real naturalTextWidth:stacked?Math.max(rxMetrics.advanceWidth,txMetrics.advanceWidth):combinedMetrics.advanceWidth
    readonly property bool showGlyph:glyphEnabled&&height>=glyphExtent+4&&width>=2*padding+glyphExtent+glyphGap+naturalTextWidth+1
    readonly property real availableTextWidth:Math.max(0,width-2*padding-(showGlyph?glyphExtent+glyphGap:0))
    implicitWidth:Math.max(colors.unit(glyphEnabled?115:70),Math.ceil(naturalTextWidth)+2*colors.unit(8)+(glyphEnabled?glyphExtent+glyphGap:0)+2)
    Accessible.name:combinedText
    TextMetrics{id:rxMetrics;text:rates.downText;font.family:colors.fontFamily;font.pixelSize:rates.textPx}
    TextMetrics{id:txMetrics;text:rates.upText;font.family:colors.fontFamily;font.pixelSize:rates.textPx}
    TextMetrics{id:combinedMetrics;text:rates.combinedText;font.family:colors.fontFamily;font.pixelSize:rates.textPx}
    SystemGlyph{
        width:rates.glyphExtent;height:width
        x:rates.padding;anchors.verticalCenter:parent.verticalCenter
        visible:rates.showGlyph;source:"network-transmit-receive"
        fallbackMask:true;ink:colors.fg
    }
    Column{
        id:stack
        width:rates.availableTextWidth
        x:rates.padding+(rates.showGlyph?rates.glyphExtent+rates.glyphGap:0)
        anchors.verticalCenter:parent.verticalCenter
        spacing:0
        visible:rates.stacked
        AdaptiveText{
            objectName:"receiveLabel"
            width:parent.width;height:Math.max(0,Math.floor(rates.height/2)-1)
            text:rates.downText;fullTooltip:false;color:colors.fg;font.family:colors.fontFamily
            font.pixelSize:rates.textPx;fontSizeMode:Text.HorizontalFit;minimumPixelSize:8
            verticalAlignment:Text.AlignVCenter;maximumLineCount:1;elide:Text.ElideRight
        }
        AdaptiveText{
            objectName:"transmitLabel"
            width:parent.width;height:Math.max(0,Math.floor(rates.height/2)-1)
            text:rates.upText;fullTooltip:false;color:colors.fg;font.family:colors.fontFamily
            font.pixelSize:rates.textPx;fontSizeMode:Text.HorizontalFit;minimumPixelSize:8
            verticalAlignment:Text.AlignVCenter;maximumLineCount:1;elide:Text.ElideRight
        }
    }
    AdaptiveText{
        objectName:"combinedLabel"
        visible:!rates.stacked
        x:stack.x;anchors.verticalCenter:parent.verticalCenter
        width:rates.availableTextWidth;height:Math.max(0,rates.height-4)
        text:rates.combinedText;fullTooltip:false;color:colors.fg;font.family:colors.fontFamily
        font.pixelSize:rates.textPx;fontSizeMode:Text.HorizontalFit;minimumPixelSize:8
        verticalAlignment:Text.AlignVCenter;maximumLineCount:1;elide:Text.ElideRight
    }
}
