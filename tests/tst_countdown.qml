import QtQuick
import QtTest
import "../shell/contents/ui" as Smooth
TestCase {
    name:"Countdown";when:windowShown
    width:400;height:100
    property int expiredCount:0
    property double expiredAt:0
    Smooth.NotificationCountdown{id:c;active:false;durationMs:1000;onExpired:{expiredAt=Date.now();expiredCount++;active=false}}
    Rectangle{width:320*c.fraction;height:3;color:"blue"}
    function init(){c.active=false;c.motion=true;c.durationMs=1000;c.sampledRemaining=1;expiredCount=0;expiredAt=0}
    function test_linear(){
      const start=Date.now();c.active=true;let previous=c.fraction,changed=0,maxJump=0
      for(let i=0;i<36;i++){
        wait(20);const next=c.fraction;verify(next<=previous+0.001);if(previous-next>0.0001)changed++
        maxJump=Math.max(maxJump,previous-next);previous=next
        // Deliberately adversarial coarse samples should not alter animated timeline.
        if(i%5===0)c.sampledRemaining=0.1
      }
      verify(changed>=25,"many frame updates: "+changed);verify(maxJump<0.09,"max 20ms step "+maxJump)
      verify(Math.abs(c.fraction-(1-(Date.now()-start)/1000))<0.10)
      tryCompare(c,"active",false,500);compare(expiredCount,1)
      const elapsed=expiredAt-start;verify(elapsed>=950&&elapsed<=1150,"deadline "+elapsed)
      console.log("linear changes="+changed+" maxJump="+maxJump+" elapsed="+elapsed)
    }
    function test_actual_minimum(){c.durationMs=4000;const start=Date.now();c.active=true;wait(1550);verify(Math.abs(c.fraction-(1-(Date.now()-start)/4000))<.035);tryCompare(c,"active",false,2800);compare(expiredCount,1);const elapsed=expiredAt-start;verify(elapsed>=3950&&elapsed<=4120,"actual minimum deadline "+elapsed);console.log("4s actual deadline="+elapsed)}
    function test_reduced(){c.motion=false;c.active=true;wait(180);verify(!c.animating);compare(c.fraction,1);c.sampledRemaining=.65;compare(c.fraction,.65);c.motion=true;wait(100);verify(!c.animating);compare(c.fraction,.65);tryCompare(c,"active",false,1000);compare(expiredCount,1)}
    function test_cancel_restart(){c.active=true;wait(180);c.active=false;verify(!c.animating);wait(100);c.sampledRemaining=1;c.active=true;verify(c.fraction>.96);wait(400);compare(expiredCount,0);tryCompare(c,"active",false,1000);compare(expiredCount,1)}
    function test_mid_motion(){c.active=true;wait(200);verify(c.animating);c.motion=false;verify(!c.animating);c.sampledRemaining=.7;compare(c.fraction,.7);tryCompare(c,"active",false,1000);compare(expiredCount,1)}
}
