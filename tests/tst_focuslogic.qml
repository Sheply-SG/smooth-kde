import QtQuick
import QtTest
import "../shell/contents/ui/NotificationBannerLogic.js" as L
TestCase {
    name:"FocusEvidence"
    function test_combination_data(){return [
        {tag:"disabled-native",en:false,n:"clear",b:"unknown",want:"clear"},
        {tag:"disabled-unknown",en:false,n:"unknown",b:"normal",want:"unknown"},
        {tag:"active-normal",en:true,n:"unknown",b:"normal",want:"clear"},
        {tag:"active-desktop",en:true,n:"unknown",b:"desktop",want:"clear"},
        {tag:"active-null",en:true,n:"unknown",b:"null-clear",want:"clear"},
        {tag:"missing",en:true,n:"clear",b:"unknown",want:"unknown"},
        {tag:"native-veto",en:true,n:"fullscreen",b:"normal",want:"fullscreen"},
        {tag:"bridge-veto",en:true,n:"clear",b:"fullscreen",want:"fullscreen"},
        {tag:"invalid",en:true,n:"clear",b:"bad",want:"unknown"}
    ]}
    function test_combination(d){compare(L.fullscreenEvidence(d.en,d.n,d.b),d.want)}
    function test_privacy(){verify(L.allowed("unlocked","clear",false,true,false));verify(!L.allowed("unknown","clear",false,true,false));verify(!L.allowed("locked","clear",false,true,false));verify(!L.allowed("unlocked","clear",true,true,false));verify(!L.allowed("unlocked","clear",false,false,false));verify(!L.allowed("unlocked","clear",false,true,true))}
}
