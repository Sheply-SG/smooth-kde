import QtQuick
import QtTest
import "../shell/contents/ui" as Ui
import "../shell/contents/ui/ScreenshotLogic.js" as Shot
Item {
 width:400; height:300
 Ui.ScreenshotPill { id: pill; x:40;y:210;width:220;height:48;animated:false;imageUrl:test.fixture;title:"synthetic.png";detail:"Screenshot ready · drag";active:true }
 SignalSpy { id: clickSpy;target:pill;signalName:"annotateRequested" }
 TestCase {
 id:test
 name:"ScreenshotPill"
 when:windowShown
 property string fixture: Qt.resolvedUrl("fixtures/screenshot.png").toString()
 function init(){pill.heldUrl="";pill.imageUrl=fixture;pill.active=true;pill.compact=false;pill.width=220;pill.height=48;wait(20)}
 function row(url,modified,bytes) {return {url:url,modified:modified,bytes:bytes,safe:true,name:"shot.png"}}
 function test_baseline_and_stability(){
   const folder="/tmp/fixture";const a=row("file:///tmp/fixture/a.png",100,120)
   let state=Shot.observe([a],folder,{}, {},false,100)
   verify(!state.notice)
   state=Shot.observe([a],folder,state.seen,state.waiting,true,101);verify(!state.notice)
   const b=row("file:///tmp/fixture/b.png",102,100)
   state=Shot.observe([b,a],folder,state.seen,state.waiting,true,102);verify(!state.notice)
   state=Shot.observe([b,a],folder,state.seen,state.waiting,true,103);compare(state.notice.url,b.url)
   state=Shot.observe([b,a],folder,state.seen,state.waiting,true,104);verify(!state.notice)
 }
 function test_scope(){
   const f="/tmp/fixture"
   verify(Shot.safeUrl(row("file:///tmp/fixture/a%20b.png",1,100),f)!=="")
   for(const u of ["file:///tmp/fixture-other/a.png","file:///tmp/fixture/sub/a.png","file:///tmp/fixture/%2e%2e/a.png","file:///tmp/fixture/.hidden.png","https://example.com/a.png","file:///tmp/fixture/a%0A.png","file:///tmp/fixture/a.exe","file:///tmp/fixture/%GG.png"])compare(Shot.safeUrl(row(u,1,100),f),"")
   compare(Shot.safeUrl(row("file:///tmp/fixture/a.png",1,21*1024*1024),f),"")
   compare(Shot.safeUrl(row("file:///tmp/fixture/a.png",1,100),""),"")
 }
 function test_thumbnail_click_expiry(){
   const thumb=findChild(pill,"screenshotThumbnail")
   tryCompare(thumb,"status",Image.Ready,3000)
   clickSpy.clear();mouseClick(pill,100,24);compare(clickSpy.count,1);compare(clickSpy.signalArguments[0][0],fixture)
   pill.active=false;compare(pill.currentUrl,"");verify(!pill.visible);compare(thumb.source.toString(),"")
   pill.active=true;tryCompare(thumb,"status",Image.Ready,3000)
 }
 function test_drag_snapshot(){
   pill.heldUrl=fixture;compare(pill.Drag.mimeData["text/uri-list"],fixture+"\r\n")
   pill.imageUrl="file:///tmp/other.png";pill.active=false
   verify(pill.visible);compare(pill.Drag.mimeData["text/uri-list"],fixture+"\r\n")
   pill.heldUrl="";verify(!pill.visible);verify(!pill.Drag.mimeData["text/uri-list"])
   pill.imageUrl=fixture;pill.active=true
 }
 function test_vertical_thumbnail(){
   pill.compact=true;pill.width=48;pill.height=48;wait(30)
   const thumb=findChild(pill,"screenshotThumbnail");tryCompare(thumb,"status",Image.Ready,3000);verify(thumb.width<=48&&thumb.height<=48);verify(thumb.width>10)
   pill.compact=false;pill.width=220
 }
}

}
