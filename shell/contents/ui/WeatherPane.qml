// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import "WeatherData.js" as W
ColumnLayout {
    id:root
    property var info:({available:false})
    property bool showUnavailable:false
    property string chosenDate:""
    readonly property string units:Plasmoid.configuration.weatherUnits==="F"?"F":"C"
    readonly property var dailyScale:W.rangeScale(daily)
    readonly property bool available:info?.available===true
    readonly property string today:W.moment(info?.time).slice(0,10)
    readonly property var daily:available?W.days(info):[]
    readonly property string selectedDate:daily.some(d=>d.date===chosenDate)?chosenDate:daily.find(d=>d.date===today)?.date||daily[0]?.date||today
    readonly property var selected:daily.find(d=>d.date===selectedDate)
    readonly property var hourly:available?W.hours(info,selectedDate):[]
    readonly property bool crossesDay:hourly.some(h=>h.date!==selectedDate)
    readonly property bool airAsked:available&&Object.prototype.hasOwnProperty.call(info,"air")
    readonly property var airEU:W.aqi(info?.air?.european)
    readonly property var airUS:W.aqi(info?.air?.us)
    // Adaptive sizes in logical pixels; a whole card moves to the next grid row.
    readonly property int hourColumns:Math.max(1,Math.min(7,Math.floor((width+colors.unit(4))/(colors.unit(50)+colors.unit(4)))))
    readonly property int factColumns:Math.max(1,Math.min(3,Math.floor((width+colors.unit(5))/(colors.unit(104)+colors.unit(5)))))
    Layout.fillWidth:true;Layout.minimumWidth:0
    visible:available||showUnavailable
    spacing:colors.unit(7)
    ThemePalette{id:colors}
    TextMetrics{id:rangeLabelMetrics;font.family:colors.fontFamily;font.pixelSize:colors.px(12);font.bold:true;text:"-148°"}
    function skyName(v) {
        if(v==="clear")return i18n("Ясно")
        if(v==="partly")return i18n("Переменная облачность")
        if(v==="cloudy")return i18n("Облачно")
        if(v==="fog")return i18n("Туман")
        if(v==="rain")return i18n("Дождь")
        if(v==="snow")return i18n("Снег")
        if(v==="storm")return i18n("Гроза")
        return i18n("Нет актуальных данных")
    }
    function dayName(d){
        if(d===today)return i18n("Сегодня")
        if(!W.date(d))return "—"
        // Construct at noon in the local calendar to preserve the city-local feed date without timezone conversion.
        const dt=new Date(Number(d.slice(0,4)),Number(d.slice(5,7))-1,Number(d.slice(8,10)),12)
        return Qt.locale().dayName(dt.getDay()===0?7:dt.getDay(),Locale.ShortFormat)+" "+W.shortDate(d)
    }
    function hourLabel(h){return W.clock(h.time)}
    function aqLabel(n,us){
        const level=W.aqiLevel(n,us)
        if(level===null)return "—"
        const words=[i18n("хороший"),i18n("средний"),i18n("плохой"),i18n("очень плохой")]
        return Math.round(n)+" · "+words[level]
    }
    function degrees(n,explicit){return W.degrees(n,root.units,explicit===true)}
    function chance(n){return W.formatted(n,"%")}
    readonly property var currentFacts:[
        {label:i18n("Ощущается как"),value:degrees(W.temp(info?.feels))},
        {label:i18n("Ветер"),value:W.value(info?.wind,0,500)===null?"—":Math.round(info.wind)+" "+i18n("км/ч")},
        {label:i18n("Влажность"),value:chance(W.percent(info?.humidity))},
        ...(airAsked?[{label:i18n("AQI (EU)"),value:aqLabel(airEU,false),warning:W.aqiLevel(airEU,false)>=2},{label:i18n("AQI (US)"),value:aqLabel(airUS,true),warning:W.aqiLevel(airUS,true)>=2}]:[])
    ]
    readonly property var dayFacts:[
        {label:i18n("УФ-индекс"),value:W.formatted(selected?.uv??null,"")},
        {label:i18n("Восход"),value:selected?.sunrise||"—"},
        {label:i18n("Закат"),value:selected?.sunset||"—"},
        {label:i18n("Вероятность осадков"),value:chance(selected?.rain??null)}
    ]
    component FactGrid: GridLayout {
        id:factsGrid
        required property var rows
        Layout.fillWidth:true;Layout.minimumWidth:0
        columns:Math.min(root.factColumns,Math.max(1,rows.length));uniformCellWidths:true;columnSpacing:colors.unit(5);rowSpacing:colors.unit(4)
        Repeater{
            model:factsGrid.rows
            Rectangle{
                required property var modelData
                Layout.fillWidth:true;Layout.minimumWidth:0;Layout.preferredHeight:factBox.implicitHeight+colors.unit(10)
                radius:10;color:colors.tile
                ColumnLayout{
                    id:factBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:colors.unit(5);spacing:1
                    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.label;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(10)}
                    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.value;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;color:modelData.warning?colors.warningText:colors.fg;font.family:colors.fontFamily;font.pixelSize:colors.px(13);font.bold:true}
                }
            }
        }
    }
    Text{Layout.fillWidth:true;visible:!root.available;text:i18n("Погода")+": "+i18n("Нет актуальных данных");font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:root.available;spacing:colors.unit(10)
        WeatherGlyph{Layout.preferredWidth:colors.unit(42);Layout.preferredHeight:colors.unit(42);sky:W.sky(root.info?.code);light:W.daylight(root.info?.is_day);ink:colors.fg}
        ColumnLayout{
            Layout.fillWidth:true;Layout.minimumWidth:0;spacing:0
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:typeof root.info?.town==="string"&&root.info.town.trim()?root.info.town.slice(0,160):i18n("Погода");textFormat:Text.PlainText;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.pixelSize:colors.px(16);font.bold:true;font.family:colors.fontFamily;color:colors.fg}
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:root.skyName(W.sky(root.info?.code));wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.pixelSize:colors.px(11);font.family:colors.fontFamily;color:colors.muted}
        }
        Text{text:root.degrees(W.temp(root.info?.temperature),true);font.pixelSize:colors.px(26);font.bold:true;font.family:colors.fontFamily;color:colors.fg}
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:root.available
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Единицы температуры");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
        Repeater{
            model:["C","F"]
            QQC2.Button{
                id:unitButton;required property string modelData
                objectName:"weatherUnit"+modelData
                text:"°"+modelData;checkable:true;checked:root.units===modelData
                onClicked:Plasmoid.configuration.weatherUnits=modelData
                Accessible.name:i18n("Единицы температуры")+": "+text
                Layout.preferredWidth:colors.unit(42);Layout.minimumWidth:colors.unit(42);Layout.maximumWidth:colors.unit(42);Layout.preferredHeight:colors.unit(27)
                padding:colors.unit(3)
                background:Rectangle{radius:8;color:unitButton.checked?Qt.rgba(colors.accentColor.r,colors.accentColor.g,colors.accentColor.b,.15):unitButton.hovered?colors.hover:colors.tile;border.width:unitButton.checked||unitButton.activeFocus?1:0;border.color:colors.accentColor}
                contentItem:Text{text:unitButton.text;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;font.family:colors.fontFamily;font.pixelSize:colors.px(12);font.bold:unitButton.checked;color:colors.fg}
            }
        }
    }
    FactGrid{rows:root.currentFacts;visible:root.available}
    Text{Layout.fillWidth:true;visible:root.available;text:i18n("Прогноз на выбранный день")+(root.selectedDate?" · "+root.dayName(root.selectedDate):"");wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;font.bold:true;color:colors.fg}
    FactGrid{rows:root.dayFacts;visible:root.available}
    Text{Layout.fillWidth:true;visible:root.available;text:i18n("Почасовой прогноз")+(root.selectedDate?" · "+root.dayName(root.selectedDate):"");wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;font.bold:true;color:colors.fg}
    Text{Layout.fillWidth:true;visible:root.available&&root.hourly.length===0;text:i18n("Нет актуальных данных");color:colors.muted;font.family:colors.fontFamily}
    GridLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:root.available&&root.hourly.length>0
        columns:root.hourColumns;uniformCellWidths:true;columnSpacing:colors.unit(4);rowSpacing:colors.unit(4)
        Repeater{
            model:root.hourly
            Rectangle{
                required property var modelData
                Layout.fillWidth:true;Layout.minimumWidth:0;Layout.preferredHeight:hourBox.implicitHeight+colors.unit(8)
                color:colors.tile;radius:10
                ColumnLayout{
                    id:hourBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:colors.unit(4);spacing:2
                    Text{Layout.alignment:Qt.AlignHCenter;text:root.hourLabel(modelData);color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)}
                    Text{Layout.alignment:Qt.AlignHCenter;visible:root.crossesDay;text:modelData.date!==root.selectedDate?W.shortDate(modelData.date):" ";color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(9)}
                    WeatherGlyph{Layout.alignment:Qt.AlignHCenter;Layout.preferredWidth:colors.unit(22);Layout.preferredHeight:colors.unit(22);sky:modelData.sky;light:modelData.light;ink:colors.fg}
                    Text{Layout.alignment:Qt.AlignHCenter;text:root.degrees(modelData.temperature);color:colors.fg;font.family:colors.fontFamily;font.bold:true;font.pixelSize:colors.px(13)}
                    Text{Layout.alignment:Qt.AlignHCenter;text:root.chance(modelData.rain);color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(10)}
                }
                Accessible.name:root.hourLabel(modelData)+" "+root.skyName(modelData.sky)+" "+root.degrees(modelData.temperature)+" · "+i18n("Вероятность осадков")+" "+root.chance(modelData.rain)
            }
        }
    }
    Text{Layout.fillWidth:true;visible:root.available;text:i18n("Прогноз на 7 дней");font.family:colors.fontFamily;font.bold:true;color:colors.fg;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    Text{Layout.fillWidth:true;visible:root.available&&root.daily.length===0;text:i18n("Нет актуальных данных");font.family:colors.fontFamily;color:colors.muted}
    ColumnLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:root.available&&root.daily.length>0;spacing:colors.unit(3)
        Repeater{
            model:root.daily
            QQC2.Button{
                id:dayButton;required property var modelData
                objectName:"weatherRangeRow"
                Layout.fillWidth:true;Layout.minimumWidth:0
                implicitHeight:dayBox.implicitHeight+colors.unit(8)
                checkable:true;checked:root.selectedDate===modelData.date
                padding:colors.unit(4)
                onClicked:root.chosenDate=modelData.date
                Accessible.name:root.dayName(modelData.date)+" · "+root.skyName(modelData.sky)+" · "+root.degrees(modelData.low,true)+" / "+root.degrees(modelData.high,true)+" · "+i18n("Вероятность осадков")+" "+root.chance(modelData.rain)
                background:Rectangle{radius:10;color:dayButton.checked?Qt.rgba(colors.accentColor.r,colors.accentColor.g,colors.accentColor.b,.15):dayButton.hovered?colors.hover:colors.tile;border.width:dayButton.checked||dayButton.activeFocus?1:0;border.color:colors.accentColor}
                contentItem:GridLayout{
                    id:dayBox
                    readonly property bool wide:width>=colors.unit(300)
                    columns:wide?2:1;columnSpacing:colors.unit(6);rowSpacing:colors.unit(3)
                    RowLayout{
                        Layout.fillWidth:!dayBox.wide;Layout.minimumWidth:0;Layout.preferredWidth:dayBox.wide?colors.unit(144):-1;spacing:colors.unit(4)
                        Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:root.dayName(modelData.date);font.family:colors.fontFamily;color:colors.fg;font.pixelSize:colors.px(11);elide:Text.ElideRight}
                        WeatherGlyph{Layout.preferredWidth:colors.unit(19);Layout.preferredHeight:colors.unit(19);sky:modelData.sky;light:1;ink:colors.fg}
                        Text{Layout.preferredWidth:implicitWidth;text:root.chance(modelData.rain);font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10)}
                    }
                    RowLayout{
                        Layout.fillWidth:true;Layout.minimumWidth:0;spacing:colors.unit(4)
                        Text{Layout.preferredWidth:Math.ceil(rangeLabelMetrics.advanceWidth);horizontalAlignment:Text.AlignRight;text:root.degrees(modelData.low);font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(12)}
                        Rectangle{
                            id:track
                            objectName:"weatherRangeTrack"
                            readonly property var span:W.rangePosition(modelData,root.dailyScale)
                            Layout.fillWidth:true;Layout.minimumWidth:0;Layout.preferredHeight:colors.unit(6);radius:height/2;color:colors.field
                            Rectangle{
                                objectName:"weatherRangeBar"
                                visible:!!track.span&&track.width>0
                                width:track.span?Math.min(track.width,Math.max(track.height,(track.span.end-track.span.start)*track.width)):0
                                height:track.height;radius:height/2
                                // Clamp marker/range to the track, including zero-width extrema.
                                x:track.span?Math.max(0,Math.min(track.width-width,track.span.start*track.width-(track.span.end===track.span.start?width/2:0))):0
                                gradient:Gradient{orientation:Gradient.Horizontal;GradientStop{position:0;color:colors.contrast?colors.fg:colors.accentColor}GradientStop{position:1;color:colors.contrast?colors.fg:(colors.light?"#ca692f":"#ffbd84")}}
                            }
                        }
                        Text{Layout.preferredWidth:Math.ceil(rangeLabelMetrics.advanceWidth);horizontalAlignment:Text.AlignRight;text:root.degrees(modelData.high);font.family:colors.fontFamily;color:colors.fg;font.bold:true;font.pixelSize:colors.px(12)}
                    }
                }
                QQC2.ToolTip.visible:hovered
                QQC2.ToolTip.delay:450
                QQC2.ToolTip.text:Accessible.name
            }
        }
    }
}
