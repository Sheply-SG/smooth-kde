import QtQuick
import QtTest
import "../shell/contents/ui" as Candidate
TestCase {
 name:"BannerFullscreenNativeRuntime"
 Candidate.NotificationBannerFullscreen{id:probe;ownScreen:Qt.rect(0,0,1200,800)}
 function test_empty_private_session(){
     tryVerify(()=>probe.completed&&!!probe.installedFilter,2000)
     compare(probe.installedFilter.filterSkipTaskbar,false)
     compare(probe.installedFilter.filterSkipPager,false)
     compare(probe.stateValue,"unknown")
 }
}
