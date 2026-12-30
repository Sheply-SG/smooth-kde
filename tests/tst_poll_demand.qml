import QtQuick
import QtTest
import "../shell/contents/ui/PollDemand.js" as D
TestCase {
    name:"PollDemand"
    function test_defaultPanel() {
        const islands=["ai","cpu","ram","clock","layout","pill","dock","tray","disk"]
        compare(D.metrics(islands,true,false,true),"--metrics-panel 19")
        compare(D.controls(islands,true,false,true,true,"none"),"--controls-panel 7")
        verify(D.media(islands,true,false,false))
    }
    function test_allMeters() {
        const islands=["cpu","ram","network","diskio","battery","gpu"]
        compare(D.metrics(islands,true,false,false),"--metrics-panel 63")
        compare(D.metrics(["clock"],true,false,false),"")
        compare(D.metrics(["clock"],true,false,true),"--metrics-panel 16")
    }
    function test_openSettingsAndHome() {
        compare(D.metrics([],false,true,false),"--metrics")
        compare(D.controls([],false,true,false,false,"none"),"--controls")
        verify(D.media([],false,true,false))
    }
    function test_calendarBattery() {
        compare(D.metrics([],false,false,true,true),"--metrics-panel 16")
        compare(D.metrics([],true,false,true,true),"--metrics-panel 16")
        compare(D.metrics(["cpu"],true,false,true,true),"--metrics-panel 17")
        compare(D.metrics([],false,false,false,true),"")
        compare(D.metrics([],true,false,false,true),"")
    }
    function test_hiddenDisabled() {
        compare(D.metrics(["cpu","gpu"],false,false,true),"")
        compare(D.controls(["pill","disk"],false,false,true,true,"volume"),"")
        verify(!D.media(["pill"],false,false,false))
        verify(!D.media(["dock"],true,false,false))
        verify(D.media(["dock"],true,false,true))
    }
    function test_controlMasks() {
        compare(D.controls(["clock"],true,false,false,false,"none"),"")
        compare(D.controls(["clock"],true,false,true,false,"none"),"--controls-panel 1")
        compare(D.controls(["disk"],true,false,false,false,"none"),"--controls-panel 4")
        compare(D.controls([],true,false,false,true,"none"),"--controls-panel 2")
        compare(D.controls([],true,false,false,false,"volume"),"--controls-panel 1")
    }
    function test_epoch() {
        verify(D.current("--metrics",5,"--metrics",5))
        verify(!D.current("--metrics",4,"--metrics",5))
        verify(!D.current("--metrics",5,"--metrics-panel 1",5))
    }
}
