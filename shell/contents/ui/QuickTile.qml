// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
Item {
    id: tile
    ThemePalette{id:colors}
    property string label:""
    property string detail:""
    property string iconSource:""
    property bool bluetoothGlyph:false
    property color accent:"#805cf6"
    property bool active:false
    property bool toggleEnabled:true
    property bool hasDetails:true
    signal clicked()
    signal details()
    implicitHeight:Math.max(colors.unit(56),titleColumn.implicitHeight+colors.unit(18),colors.unit(50))
    implicitWidth:colors.unit(160)
    Accessible.name:label+" "+detail
    Rectangle{anchors.fill:parent;radius:15;color:mouse.containsMouse?colors.hover:active?(colors.light?"#30805cf6":"#353d3570"):colors.tile}
    RowLayout{
        anchors.fill:parent;anchors.margins:colors.unit(9);spacing:colors.unit(8)
        Rectangle{
            Layout.preferredWidth:colors.unit(32);Layout.preferredHeight:colors.unit(32);radius:width/2
            color:tile.active?tile.accent:colors.hover
            SystemGlyph{anchors.centerIn:parent;width:colors.unit(18);height:width;source:tile.iconSource;ink:tile.active?"#ffffff":colors.fg;fallbackColor:ink;visible:!tile.bluetoothGlyph}
            // A Bluetooth rune, independent of the installed icon theme. Some
            // Plasma themes resolve the requested Bluetooth status icon to a blank file.
            Canvas {
                id:bluetoothMark;anchors.centerIn:parent;width:colors.unit(18);height:width
                visible:tile.bluetoothGlyph;antialiasing:true
                property color stroke:tile.active?"#ffffff":colors.fg
                onStrokeChanged:requestPaint()
                onVisibleChanged:if(visible)requestPaint()
                onWidthChanged:requestPaint()
                onHeightChanged:requestPaint()
                onPaint:{
                    const c=getContext("2d");c.reset();c.save()
                    c.scale(width/24,height/24);c.strokeStyle=stroke;c.lineWidth=2.2;c.lineCap="round";c.lineJoin="round"
                    c.beginPath();c.moveTo(12,2.4);c.lineTo(12,21.6);c.lineTo(18.6,15.2);c.lineTo(5.5,5.5)
                    c.moveTo(12,2.4);c.lineTo(18.6,8.8);c.lineTo(5.5,18.5);c.stroke()
                    c.restore()
                }
            }
        }
        ColumnLayout{id:titleColumn;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:1
            Text{id:titleText;font.family:colors.fontFamily;text:tile.label;textFormat:Text.PlainText;color:colors.fg;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.bold:true;font.pixelSize:colors.px(12)}
            AdaptiveText{id:detailText;font.family:colors.fontFamily;text:tile.detail;color:colors.muted;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;maximumLineCount:2;elide:Text.ElideRight;font.pixelSize:colors.px(11)}
        }
        GlassButton{visible:tile.hasDetails;Layout.preferredWidth:colors.unit(33);Layout.minimumWidth:colors.unit(30);implicitWidth:colors.unit(33);text:"›";onClicked:tile.details()}
    }
    MouseArea{id:mouse;anchors.fill:parent;anchors.rightMargin:tile.hasDetails?colors.unit(48):0;hoverEnabled:true;cursorShape:Qt.PointingHandCursor;enabled:tile.toggleEnabled;onClicked:tile.clicked()}
    Accessible.role:Accessible.Button;activeFocusOnTab:true
    QQC2.ToolTip.visible:mouse.containsMouse&&detailText.truncated;QQC2.ToolTip.text:tile.label+" — "+tile.detail;QQC2.ToolTip.delay:500
    Keys.onReturnPressed:if(toggleEnabled)clicked()
}
