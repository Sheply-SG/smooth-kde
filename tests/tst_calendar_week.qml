// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtTest
import "../shell/contents/ui/CalendarWeekLogic.js" as Week
TestCase {
 name:"CalendarWeek"
 function key(d){return Qt.formatDate(d,"yyyy-MM-dd")}
 function test_locale(){
   compare(Week.first("auto",Qt.locale("en_US").firstDayOfWeek),6)
   compare(Week.first("auto",Qt.locale("ru_RU").firstDayOfWeek),0)
   compare(Week.first("auto",Qt.locale("fa_IR").firstDayOfWeek),5)
   for(let d=0;d<=6;d++)compare(Week.first("auto",d),(d+6)%7)
   compare(Week.first("auto",7),6)
   compare(Week.first("auto",-1),0)
   compare(Week.first("auto",8),0)
   compare(Week.first("invalid",0),0)
   compare(Week.first("monday",0),0)
   compare(Week.first("saturday",0),5)
   compare(Week.first("sunday",1),6)
 }
 function test_grid(){
   for(let w=0;w<=6;w++){
     const days=Week.headers(w)
     compare(days.length,7)
     compare(days[0],(w+1)%7)
     for(const month of [[2026,0],[2024,1],[2026,2],[2026,11]]){
       const d=Week.gridStart(month[0],month[1],w)
       compare(d.getDay(),days[0])
       const first=key(new Date(month[0],month[1],1))
       const last=key(new Date(month[0],month[1]+1,0))
       const rows=[]
       for(let i=0;i<42;i++){
         const x=Week.dayAt(month[0],month[1],w,i)
         compare(x.getDay(),days[i%7])
         rows.push(key(x))
         if(i>0){const prev=Week.dayAt(month[0],month[1],w,i-1);prev.setDate(prev.getDate()+1);compare(key(prev),rows[i])}
       }
       compare(new Set(rows).size,42)
       verify(rows.includes(first));verify(rows.includes(last))
     }
   }
   compare(key(Week.gridStart(2026,0,0)),"2025-12-29")
   compare(key(Week.gridStart(2026,0,5)),"2025-12-27")
   compare(key(Week.gridStart(2026,0,6)),"2025-12-28")
   verify(Array.from({length:42},(_,i)=>key(Week.dayAt(2024,1,6,i))).includes("2024-02-29"))
 }
}
