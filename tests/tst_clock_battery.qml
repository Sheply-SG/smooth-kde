import QtQuick
import QtTest
import "../shell/contents/ui" as UI
import "../shell/contents/ui/MeterDisplayLogic.js" as M
Item {
    width:280; height:120
    UI.ClockBattery{id:badge;description:"Battery fixture";pixelSize:14}
    TestCase {
    id:test
    name:"ClockBattery"
    when:windowShown
    function init(){badge.shown=true;badge.showPercent=true;badge.vertical=false}
    function test_absent() {
        badge.batteryData=M.clockBattery({battery:null,batteries:[]})
        verify(!badge.visible);compare(badge.implicitWidth,0);compare(badge.implicitHeight,0)
        verify(!M.clockBattery({}).present)
    }
    function test_charge_and_discharge() {
        badge.batteryData=M.clockBattery({battery:76,batteries:[{status:"Charging"}]})
        verify(badge.visible);verify(badge.batteryData.charging);compare(badge.batteryData.status,"Charging")
        compare(findChild(badge,"batteryPercent").text,"76%")
        verify(badge.implicitWidth>=badge.iconWidth+badge.gap+findChild(badge,"batteryPercent").implicitWidth)
        badge.batteryData=M.clockBattery({battery:8,batteries:[{status:"Discharging"}]})
        verify(!badge.batteryData.charging);compare(badge.batteryData.status,"Discharging")
        compare(findChild(badge,"batteryPercent").text,"8%")
        compare(badge.Accessible.name,"Battery fixture")
    }
    function test_zero_unknown_full() {
        verify(M.clockBattery({battery:0,batteries:[]}).present)
        compare(M.clockBattery({battery:100,batteries:[{status:"Full"}]}).status,"Full")
        badge.batteryData=M.clockBattery({battery:null,batteries:[{status:"Unknown"}]})
        verify(badge.visible);compare(findChild(badge,"batteryPercent").text,"—")
    }
    function test_percent_preference_and_vertical() {
        badge.batteryData=M.clockBattery({battery:100,batteries:[{status:"Full"}]})
        badge.showPercent=false
        compare(badge.implicitWidth,badge.iconWidth)
        badge.showPercent=true;badge.vertical=true
        verify(badge.implicitWidth>=findChild(badge,"batteryPercent").implicitWidth)
        compare(badge.implicitHeight,badge.iconHeight+findChild(badge,"batteryPercent").implicitHeight)
        badge.vertical=false
    }
    function test_hidden_geometry_no_binding_cycle() {
        badge.batteryData=M.clockBattery({battery:76,batteries:[{status:"Charging"}]})
        const w=badge.implicitWidth
        badge.shown=false;verify(!badge.visible);compare(badge.implicitWidth,w)
        badge.shown=true;verify(badge.visible)
    }
}
}
