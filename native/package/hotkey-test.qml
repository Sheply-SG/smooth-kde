import QtQuick
import QtQuick.Window
Window{
    visible:true;width:100;height:100
    HotkeyBridge{id:test}
    Component.onCompleted:{
        console.log("default",test.hotkeysEnabled,"requested",test.requested.length,"registered",test.registered.length)
        if(test.hotkeysEnabled||test.requested.length!==24||test.registered.length!==0){Qt.exit(4);return}
        test.hotkeysEnabled=true
        console.log("isolated no service",test.registered.length,test.unavailable.length)
        if(test.registered.length!==0||test.unavailable.length!==24){Qt.exit(5);return}
        test.hotkeysEnabled=false
        if(test.registered.length!==0||test.unavailable.length!==0){Qt.exit(6);return}
        console.log("PASS default disabled and no registration if service absent");Qt.exit(0)
    }
}
