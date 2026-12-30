.pragma library
// Read-only presentation of the existing Open-Meteo response. Timestamps are
// town-local wall-clock strings, never converted through the host timezone.
function value(v,low,high) {
    return typeof v==="number"&&Number.isFinite(v)&&v>=low&&v<=high?v:null
}
function date(s) {
    if(typeof s!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(s))return ""
    const y=Number(s.slice(0,4)),m=Number(s.slice(5,7)),d=Number(s.slice(8,10))
    if(y<1900||y>2200||m<1||m>12)return ""
    const max=[31,(y%4===0&&(y%100!==0||y%400===0))?29:28,31,30,31,30,31,31,30,31,30,31][m-1]
    return d>=1&&d<=max?s:""
}
function moment(s) {
    if(typeof s!=="string"||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(s)||!date(s.slice(0,10)))return ""
    const h=Number(s.slice(11,13)),m=Number(s.slice(14,16))
    return h>=0&&h<24&&m>=0&&m<60?s:""
}
function shortDate(s) {return date(s)?s.slice(8,10)+"."+s.slice(5,7):"—"}
function clock(s) {return moment(s)?s.slice(11,16):"—"}
function sky(code) {
    if(!Number.isInteger(code))return ""
    if([0,1].includes(code))return "clear"
    if(code===2)return "partly"
    if(code===3)return "cloudy"
    if([45,48].includes(code))return "fog"
    if([51,53,55,56,57,61,63,65,66,67,80,81,82].includes(code))return "rain"
    if([71,73,75,77,85,86].includes(code))return "snow"
    if([95,96,99].includes(code))return "storm"
    return ""
}
function daylight(x) {return x===0?0:x===1?1:null}
function temp(x) {return value(x,-100,100)}
function percent(x) {return value(x,0,100)}
function formatted(x,unit) {return x===null?"—":Math.round(x)+unit}
function aqi(x) {return value(x,0,1000)}
function aqiLevel(v,us) {
    if(v===null)return null
    const steps=us?[50,100,150]:[40,60,80]
    return steps.filter(s=>v>s).length
}
function sunTime(s,day) {const t=moment(s);return t&&t.slice(0,10)===day?clock(t):"—"}
function days(info) {
    if(!info||!Array.isArray(info.daily))return []
    const today=moment(info.time).slice(0,10)
    const out=[],seen={}
    for(const d of info.daily.slice(0,7)){
        if(!d||!date(d.date)||seen[d.date]||(today&&d.date<today))continue
        seen[d.date]=true
        let low=temp(d.low),high=temp(d.high)
        if(low!==null&&high!==null&&low>high){low=null;high=null}
        out.push({date:d.date,low:low,high:high,sky:sky(d.code),rain:percent(d.rain),uv:value(d.uv,0,50),sunrise:sunTime(d.sunrise,d.date),sunset:sunTime(d.sunset,d.date)})
    }
    return out.sort((a,b)=>a.date.localeCompare(b.date))
}
function hours(info,selectedDate) {
    if(!info||!Array.isArray(info.hourly))return []
    const current=moment(info.time)
    if(!current)return []
    const today=current.slice(0,10),currentHour=current.slice(0,13)
    const parity=Number(current.slice(11,13))%2
    const future=date(selectedDate)&&selectedDate>today
    const out=[],seen={}
    for(const h of info.hourly.slice(0,168)){
        if(!h||!moment(h.time)||seen[h.time]||temp(h.temperature)===null)continue
        const n=Number(h.time.slice(11,13))
        if(future?(h.time.slice(0,10)!==selectedDate||n===0||n%3!==0):(h.time.slice(0,13)<currentHour||n%2!==parity))continue
        seen[h.time]=true
        out.push({time:h.time,date:h.time.slice(0,10),temperature:temp(h.temperature),sky:sky(h.code),rain:percent(h.rain),light:daylight(h.is_day)})
    }
    return out.sort((a,b)=>a.time.localeCompare(b.time)).slice(0,7)
}

// Open-Meteo data stays metric. Unit choice is presentation-only.
function degrees(celsius,units,explicit) {
    const n=temp(celsius)
    if(n===null)return "—"
    const f=units==="F"
    return Math.round(f?n*1.8+32:n)+"°"+(explicit?(f?"F":"C"):"")
}
// Shared scale across valid day pairs, independent of display units.
function rangeScale(days) {
    const pairs=Array.isArray(days)?days.filter(d=>d&&temp(d.low)!==null&&temp(d.high)!==null&&d.low<=d.high):[]
    return pairs.length?{low:Math.min(...pairs.map(d=>d.low)),high:Math.max(...pairs.map(d=>d.high))}:null
}
function rangePosition(day,scale) {
    if(!day||!scale||temp(day.low)===null||temp(day.high)===null||day.low>day.high||day.low<scale.low||day.high>scale.high)return null
    if(scale.high===scale.low)return {start:.5,end:.5}
    return {start:(day.low-scale.low)/(scale.high-scale.low),end:(day.high-scale.low)/(scale.high-scale.low)}
}
