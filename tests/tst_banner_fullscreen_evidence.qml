import QtQuick
import QtTest
import "../shell/contents/ui/NotificationBannerFullscreenLogic.js" as E
TestCase {
 name:"BannerFullscreenEvidence"
 readonly property rect screen:Qt.rect(0,0,1461,800)
 readonly property rect other:Qt.rect(1461,0,1000,800)
 function w(active,full,min=false,where=null){return {isWindow:true,active:active,fullscreen:full,minimized:min,screen:where}}
 function proof(rows,index=-1,desktop=null,shape=true){return E.evaluate(shape,rows,index,screen,desktop)}
 function test_valid_normal(){compare(proof([w(true,false)],0),"clear");compare(proof([w(false,false),w(true,false)],1),"clear")}
 function test_true_fullscreen(){compare(proof([w(true,true,false,screen)],0),"fullscreen");compare(proof([w(true,true,false,other)],0),"fullscreen")}
 function test_inactive_veto(){compare(proof([w(true,false),w(false,true,false,screen)],0),"fullscreen");compare(proof([w(true,false),w(false,true,false,Qt.rect(-1,0,1462,800))],0),"fullscreen");compare(proof([w(true,false),w(false,true,false,other)],0),"clear");compare(proof([w(true,false),w(false,true,true,screen)],0),"clear")}
 function test_uncertain(){compare(proof([w(true,false),w(false,true,false,null)],0),"unknown");compare(proof([w(true,false),{isWindow:true,active:false,minimized:false}],0),"unknown");compare(proof([w(true,false,true)],0),"unknown");compare(proof([w(true,false)],-1),"unknown")}
 function test_desktop(){compare(proof([]),"unknown");compare(proof([w(false,false)],-1,false),"unknown");compare(proof([w(false,false)],-1,true),"clear");compare(proof([w(false,true,false,screen)],-1,true),"fullscreen");compare(proof([w(true,true,false,screen)],0,true),"fullscreen")}
 function test_multiple(){compare(proof([w(true,false),w(true,true,false,screen)],0),"unknown");compare(proof([w(true,false),w(true,false)],0,true),"unknown");compare(proof([{isWindow:false,active:true}],-1,true),"unknown")}
 function test_shape_missing(){compare(proof([w(true,false)],0,true,false),"unknown");compare(E.evaluate(true,[w(true,false)],0,Qt.rect(0,0,0,0),true),"unknown");compare(E.evaluate(true,new Array(257).fill(w(false,false)),-1,screen,true),"unknown")}
}
