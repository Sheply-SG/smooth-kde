import QtQuick
import QtTest
import "../shell/contents/ui/NotificationBannerLogic.js" as L
TestCase {
 name:"BannerPrivacy"
 function test_empty(){compare(L.mode(L.clean("{}"),"desktop:a"),"off");compare(L.clean('{"bad":"preview"}'),{})}
 function test_edit(){compare(L.mode(L.clean(L.edit("{}","desktop:a","preview")),"desktop:a"),"preview");compare(L.mode(L.clean(L.edit('{"desktop:a":"preview"}',"desktop:a","off")),"desktop:a"),"off")}
 function test_gate(){
  verify(L.allowed("unlocked","clear",false,true,false))
  for(const l of ["unknown","locked"])verify(!L.allowed(l,"clear",false,true,false))
  for(const f of ["unknown","fullscreen"])verify(!L.allowed("unlocked",f,false,true,false))
  verify(!L.allowed("unlocked","clear",true,true,false));verify(!L.allowed("unlocked","clear",false,false,false));verify(!L.allowed("unlocked","clear",false,true,true))
 }
 function test_native(){verify(L.nativeEligibility("desktop:a",true,true,"normal"));verify(!L.nativeEligibility("desktop:a",false,true,"normal"));verify(!L.nativeEligibility("desktop:a",true,false,"normal"));verify(!L.nativeEligibility("desktop:a",true,true,"mute"));verify(!L.nativeEligibility("desktop:a",true,true,"quiet"))}
 function test_secret(){compare(L.preview("Verification code","123456"),{});compare(L.preview("Код подтверждения","abc"),{});compare(L.preview("News","123456"),{});compare(L.preview("Secret token","hello"),{});compare(L.preview("Long","x".repeat(4097)),{});compare(L.preview("Normal","<b>Hello</b>"),{title:"Normal",body:"Hello"});compare(L.safeIcon("https://x"),"dialog-information")}
 function test_fresh(){verify(L.fresh(10000,15000));verify(!L.fresh(10000,15001));verify(!L.fresh(10000,9999))}
 function test_corner(){compare(L.point(Qt.rect(-900,20,900,600),372,180,"top-right",14),{x:-386,y:34});compare(L.point(Qt.rect(0,0,320,240),292,180,"bottom-left",14),{x:14,y:46})}
}
