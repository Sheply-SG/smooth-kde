import QtQuick
import QtTest
import "../shell/contents/ui" as UI

Item {
    width: 240; height: 190
    UI.TaskPreviewCard {
        id: card
        width:188; height:141
        caption:"Synthetic fixture"
        iconSource:"application-x-executable"
        windowId:2147483647
        captureEnabled:false
    }
    TestCase {
        name:"ThumbnailCompatibility"
        when:windowShown
        function test_lazy_optional_x11() {
            const loader=findChild(card,"x11ThumbnailLoader")
            const fallback=findChild(card,"thumbnailFallback")
            verify(loader!==null)
            verify(fallback!==null)
            verify(!loader.active)
            compare(loader.status,Loader.Null)
            verify(fallback.visible)
            card.captureEnabled=true
            tryVerify(()=>loader.status===Loader.Ready||loader.status===Loader.Error,2500)
            if(loader.status===Loader.Ready){
                compare(loader.item.winId,2147483647)
                card.windowId=2147483646
                tryCompare(loader.item,"winId",2147483646)
                console.log("OPTIONAL_X11 supported and id binding updated")
            } else {
                verify(loader.item===null)
                verify(fallback.visible)
                console.log("OPTIONAL_X11 unavailable, fallback visible")
            }
            // Even a missing platform thumbnail must leave card selection,
            // close and activation usable. No valid actual window is captured.
            let activated=0,closed=0
            card.activated.connect(()=>activated++)
            card.closeRequested.connect(()=>closed++)
            card.activated()
            card.closeRequested()
            compare(activated,1);compare(closed,1)
            card.captureEnabled=false
            tryCompare(loader,"status",Loader.Null)
            verify(loader.item===null)
            verify(fallback.visible)
        }
    }
}
