// SPDX-License-Identifier: GPL-3.0-only
.pragma library
// Canonical weekdays are Monday=0 ... Sunday=6, as in Rust Date::weekday.
// QML Locale.firstDayOfWeek uses JS numbering (Sunday=0 ... Saturday=6);
// normalize Sunday=7 too for compatibility with native QLocale enumerations.
function first(mode,localeDay){
    if(mode==="saturday")return 5
    if(mode==="sunday")return 6
    if(mode==="auto"&&Number.isInteger(Number(localeDay))&&Number(localeDay)>=0&&Number(localeDay)<=7)return (Number(localeDay)+6)%7
    return 0
}
function checked(firstDay){return Number.isInteger(firstDay)&&firstDay>=0&&firstDay<=6?firstDay:0}
function headers(firstDay){const w=checked(firstDay);return [0,1,2,3,4,5,6].map(i=>(w+i+1)%7)}
function gridStart(year,month,firstDay){
    const first=new Date(year,month,1)
    first.setDate(first.getDate()-(((first.getDay()+6)%7+7-checked(firstDay))%7))
    return first
}
function dayAt(year,month,firstDay,index){const d=gridStart(year,month,firstDay);d.setDate(d.getDate()+index);return d}
function dayLabel(day,locale,format){const name=locale.dayName(day,format);return name.charAt(0).toLocaleUpperCase()+name.slice(1)}
