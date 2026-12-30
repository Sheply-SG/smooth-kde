import QtQuick
import QtTest
import "../shell/contents/ui/LyricAssociation.js" as L
TestCase {
 name:"LyricAssociation"
 function media(id,owner,title,duration){return {available:true,player:"org.mpris.MediaPlayer2.Mock",owner:owner||":1.42",track:id,title:title||"Synthetic",artist:"Fixture",duration:duration||180}}
 function lines(s){return [{at:0,text:s},{at:1.2,text:"synthetic second"}]}
 function test_exact_return(){
  let a=media("/mock/trackA"), b=media("/mock/trackB")
  let entries=L.remember([],L.key(a),lines("fixture A"))
  compare(L.recall(entries,L.key(b)).length,0)
  entries=L.remember(entries,L.key(b),lines("fixture B"))
  compare(L.recall(entries,L.key(a))[0].text,"fixture A")
  compare(L.recall(entries,L.key(b))[0].text,"fixture B")
  entries=L.forget(entries,L.key(a))
  compare(L.recall(entries,L.key(a)).length,0)
  compare(L.recall(entries,L.key(b)).length,2)
 }
 function test_identity_guard(){
  let a=media("/mock/trackA")
  let entries=L.remember([],L.key(a),lines("fixture A"))
  compare(L.recall(entries,L.key(media("/mock/trackA",":1.43"))).length,0)
  compare(L.recall(entries,L.key(media("/mock/trackA",":1.42","Different"))).length,0)
  compare(L.recall(entries,L.key(media("/mock/trackA",":1.42","Synthetic",181))).length,0)
  compare(L.key(media("/org/mpris/MediaPlayer2/TrackList/NoTrack")),"")
  compare(L.key(media("")),"")
  compare(L.identity({available:false}),"")
  compare(L.remember([],L.key(media("")),lines("synthetic")).length,0)
 }
 function test_bounds(){
  let entries=[]
  for(let i=0;i<11;i++)entries=L.remember(entries,L.key(media("/mock/track"+i)),lines("synthetic "+i))
  compare(entries.length,8)
  compare(L.recall(entries,L.key(media("/mock/track0"))).length,0)
  compare(L.recall(entries,L.key(media("/mock/track10"))).length,2)
  compare(L.remember([],L.key(media("/mock/track1")),[{at:2,text:"x"},{at:1,text:"y"}]).length,0)
  compare(L.remember([],L.key(media("/mock/track1")),[{at:0,text:"x".repeat(2001)}]).length,0)
  let oversized=Array.from({length:300},(_,i)=>({at:i,text:"x".repeat(1000)}))
  compare(L.remember([],L.key(media("/mock/track1")),oversized).length,0)
 }
}
