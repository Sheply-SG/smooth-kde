// SPDX-License-Identifier: GPL-3.0-only
.pragma library
.import "ScreenTimeLogic.js" as Dates

function profile(user){
    return typeof user==="string"&&user.length<=39&&/^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*$/.test(user)?"https://github.com/"+user:""
}
function summarize(calendar,today){
    const map=Object.create(null)
    for(const week of (Array.isArray(calendar.weeks)?calendar.weeks:[])){
        for(const row of (week&&Array.isArray(week.days)?week.days:[])){
            if(!row||!Dates.localDate(row.date)||!Number.isInteger(row.count)||row.count<0)continue
            if(Object.prototype.hasOwnProperty.call(map,row.date)&&map[row.date]!==row.count)map[row.date]=null
            else map[row.date]=row.count
        }
    }
    function total(n){
        let sum=0,known=0
        for(let i=0;i<n;i++){const value=map[Dates.shift(today,-i)];if(Number.isInteger(value)){sum+=value;known++}}
        return {value:known===n?sum:null,known:known,expected:n}
    }
    let streak={value:null,lowerBound:false}
    // Unknown today means yesterday's positive run is a lower bound, but a known zero
    // yesterday with unknown today cannot imply an exact streak of zero.
    const todayValue=map[today]
    let i=Number.isInteger(todayValue)&&todayValue>0?0:1,run=0
    for(;i<400;i++){
        const v=map[Dates.shift(today,-i)]
        if(!Number.isInteger(v)){streak={value:run>0?run:null,lowerBound:run>0};break}
        if(v===0){
            streak={value:Number.isInteger(todayValue)?run:(run>0?run:null),lowerBound:!Number.isInteger(todayValue)&&run>0};break
        }
        run++
    }
    if(i===400)streak={value:run,lowerBound:true}
    return {today:total(1),week:total(7),month:total(30),streak:streak}
}
