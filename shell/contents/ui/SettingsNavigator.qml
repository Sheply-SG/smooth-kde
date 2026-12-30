// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import "SettingsSearchLogic.js" as SettingsSearch

ColumnLayout {
    id:pane
    Layout.fillWidth:true;Layout.minimumWidth:0
    ThemePalette{id:colors}
    property string query:""
    property string sectionKey:"appearance"
    property string resetGroup:"appearance"
    property string pendingReset:""
    signal navigate(string key)
    signal resetConfirmed(string group)
    signal resetCancelled()
    readonly property var sections:[
        {key:"appearance",label:i18n("Оформление")},
        {key:"islands",label:i18n("Островки панели")},
        {key:"clock",label:i18n("Часы и капсула")},
        {key:"status",label:i18n("Индикаторы панели и часы")},
        {key:"panel",label:i18n("Панель KDE")},
        {key:"dock",label:i18n("Приложения и окна")},
        {key:"shortcuts",label:i18n("Горячие клавиши")},
        {key:"quick",label:i18n("Быстрые переключатели")},
        {key:"extras",label:i18n("Дополнительные системные плитки")},
        {key:"audio",label:i18n("Микшер звука")},
        {key:"tray",label:i18n("Системный трей")},
        {key:"notifications",label:i18n("Уведомления")},
        {key:"media",label:i18n("Музыка и капсула")},
        {key:"devices",label:i18n("Устройства")},
        {key:"metrics",label:i18n("Ресурсы системы")},
        {key:"system",label:i18n("Настройки KDE")},
        {key:"updates",label:i18n("Обновления Smooth")},
        {key:"backup",label:i18n("Экспорт оформления")},
        {key:"start",label:i18n("Пуск и поиск")},
        {key:"privacy",label:i18n("Приватность и статистика")},
        {key:"home",label:i18n("Домашняя панель")},
        {key:"ai",label:i18n("Лимиты ИИ")},
        {key:"clipboard",label:i18n("Буфер и файлы")}
    ]
    readonly property var resetSections:[
        {key:"appearance",label:i18n("Оформление")},
        {key:"islands",label:i18n("Островки панели")},
        {key:"clock",label:i18n("Часы и капсула")},
        {key:"dock",label:i18n("Приложения и окна")},
        {key:"quick",label:i18n("Быстрые переключатели")},
        {key:"capsule",label:i18n("Отображение уведомлений и музыки")},
        {key:"start",label:i18n("Вид меню Пуск")},
        {key:"calendar",label:i18n("Отображение календаря и время напоминания")}
    ]
    function details(key){
        switch(key){
        case "appearance":return i18n("Тема, акцент, стекло, скругление, рамка, тени, анимации и шрифт.")
        case "islands":return i18n("Видимость, порядок и группы островков.")
        case "clock":return i18n("Форматы часов, даты и пустой капсулы. Пользовательский текст сохраняется.")
        case "dock":return i18n("Группировка окон, колесо мыши, переключение рабочих столов и видимость корзины.")
        case "quick":return i18n("Порядок и состав быстрых плиток.")
        case "capsule":return i18n("Вид музыкальной капсулы, длительность и позиция уведомлений.")
        case "start":return i18n("Плитки или список приложений, размер и режим алфавита. Скрытые приложения и недавние записи сохраняются.")
        case "calendar":return i18n("Основной и второй календарь, первый день недели, время напоминания. События остаются.")
        default:return ""
        }
    }
    function title(key){return (resetSections.find(x=>x.key===key)||sections.find(x=>x.key===key))?.label??""}
    function entry(key,label,section,aliases){return {key:key,label:label,section:title(section),aliases:aliases}}
    readonly property var entries:[
        entry("appearance",i18n("Тема и прозрачность"),"appearance","theme dark light auto appearance glass tint opacity contrast corners radius border shadows language locale язык фон стекло цвет скругление углы тени рамка тонировка прозрачное стекло"),
        entry("typeface",i18n("Шрифт Smooth"),"appearance","font typeface typography system Inter гарнитура шрифты"),
        entry("animation",i18n("Скорость анимаций"),"appearance","animation motion speed calm power saver motion скорость эффекты"),
        entry("islands",i18n("Островки и их порядок"),"islands","islands bars order drag arrange layout groups left center right top bottom переставить расположение группы слева справа по центру"),
        entry("clock",i18n("Формат часов, секунды и дата"),"clock","clock time date seconds 12 24 calendar weekday формат часы дата"),
        entry("status",i18n("Показатели GPU, батарея и значки"),"status","meter ring compact number GPU VRAM temperature battery icons status clock видеокарта видеопамять температура процент батарея индикаторы значки кольца"),
        entry("clock",i18n("Режим пустой капсулы"),"clock","pill idle resting greeting date weather dot hidden custom капсула приветствие"),
        entry("panel",i18n("Положение и скрытие панели"),"panel","bar panel edge hide autohide monitor native KDE положение автоскрытие"),
        entry("dock",i18n("Поведение окон и дока"),"dock","dock apps windows middle click wheel group titles separate recent окна иконки колесо группировка окон"),
        entry("dock",i18n("Корзина в панели приложений"),"dock","trash recycle bin dock корзина файлы удаление"),
        entry("desktop",i18n("Рабочие столы"),"dock","desktop workspace overview wheel виртуальные столы обзор"),
        entry("shortcuts",i18n("Горячие клавиши Smooth"),"shortcuts","hotkeys keyboard shortcuts key Win Alt Tab сочетания"),
        entry("quick",i18n("Порядок быстрых переключателей"),"quick","quick settings tiles order wifi bluetooth power focus переключатели плитки снимок экран скриншот"),
        entry("extras",i18n("VPN, точка доступа, ночной цвет"),"extras","vpn hotspot airplane radio night light keyboard microphone extra раскладка клавиатура переключение"),
        entry("audio",i18n("Микшер звука"),"audio","audio mixer output sink pipewire pulse volume playback per app звук выход громкость"),
        entry("tray",i18n("Системный трей"),"tray","tray SNI status notifier hide pin order значки"),
        entry("notifications",i18n("Правила и отображение уведомлений"),"notifications","notification rules alerts quiet DND fullscreen seconds position codes уведомления баннеры коды"),
        entry("media",i18n("Управление музыкой в капсуле"),"media","media music player progress hover keys volume MPRIS музыка плеер ход"),
        entry("media",i18n("Индикаторы микрофона и камеры"),"media","privacy indicator microphone camera device активный микрофон камера"),
        entry("devices",i18n("Заряд Bluetooth и съёмные носители"),"devices","bluetooth battery storage removable USB заряд устройства"),
        entry("metrics",i18n("CPU, RAM, GPU, батареи, сеть и диски"),"metrics","cpu ram gpu vram metrics disk network uptime battery temperature ресурсы мониторинг"),
        entry("system",i18n("Системные настройки и диспетчер задач"),"system","KDE native system settings task manager display sound brightness системные настройки"),
        entry("updates",i18n("Локальные и подписанные обновления"),"updates","updates releases remote local signed SHA versions обновление релизы"),
        entry("backup",i18n("Экспорт и импорт оформления"),"backup","backup export import settings preferences оформление"),
        entry("start",i18n("Поисковая система и вид Пуска"),"start","start search menu engine browser files list grid tiles search пуск поиск"),
        entry("startmenu",i18n("Кнопка Пуск и место открытия"),"start","start button icon picture squares smooth placement pill middle button пуск кнопка значок картинка открытие положение капсула"),
        entry("startmenu",i18n("Размер меню, закреплённые и скрытые приложения"),"start","start size small normal large hidden apps pinned all alphabet recent files меню размер алфавит недавние приложения скрытые"),
        entry("privacy",i18n("Учёт времени приложений (локально)"),"privacy","screen time tracking activity history privacy статистика экранное время приложений"),
        entry("start",i18n("Запоминать выбор в поиске"),"start","learn search history ranking remember локально запоминать выбранные приложения"),
        entry("home",i18n("Календарь, таймер, фокус"),"home","calendar timer focus reminder meeting events home week start first day календарь таймер первый день недели понедельник суббота воскресенье"),
        entry("ai",i18n("Квоты и задачи ИИ"),"ai","AI limits quotas agents Codex Claude OpenCode usage provider"),
        entry("clipboard",i18n("Буфер обмена, QR и OCR"),"clipboard","clipboard history Klipper KWallet OCR QR preview буфер файлы"),
        entry("reset",i18n("Сбросить раздел"),"appearance","reset defaults restore settings сброс восстановить по умолчанию")
    ]
    readonly property var results:SettingsSearch.matches(query,entries)
    function go(key){query="";pendingReset="";navigate(key)}
    function beginReset(group){if(SettingsSearch.defaults(group)){resetGroup=group;pendingReset=group;query=""}}
    function cancelReset(){pendingReset="";resetCancelled()}
    function confirmReset(){const group=pendingReset;if(!SettingsSearch.defaults(group))return;pendingReset="";resetConfirmed(group)}
    function clear(){query="";pendingReset=""}
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Настройки Smooth");font.family:colors.fontFamily;color:colors.fg;font.bold:colors.headingBold;font.pixelSize:colors.px(16)}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        GlassField{id:find;objectName:"settingsFind";Layout.fillWidth:true;fullHint:i18n("Найти настройку…");text:pane.query;onTextEdited:{pane.query=text;pane.pendingReset=""}onAccepted:if(pane.results.length)pane.go(pane.results[0].key)}
        GlassButton{text:"×";visible:!!pane.query;Accessible.name:i18n("Очистить поиск");onClicked:{pane.query="";find.forceActiveFocus()}}
    }
    Repeater{
        model:pane.query.trim()?pane.results:[]
        GlassButton{required property var modelData;Layout.fillWidth:true;Layout.minimumWidth:0;leadingLabel:true;text:modelData.label+" · "+modelData.section;onClicked:pane.go(modelData.key)}
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:!!pane.query.trim()&&!pane.results.length;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;text:i18n("Настройки не найдены")}
    RowLayout{
        visible:!pane.query.trim();Layout.fillWidth:true;Layout.minimumWidth:0
        SmoothComboBox{id:sectionPicker;Layout.fillWidth:true;textRole:"label";valueRole:"key";model:pane.sections;syncKey:pane.sectionKey;onActivated:{pane.sectionKey=currentValue;pane.go(currentValue)}}
        GlassButton{text:i18n("Перейти");onClicked:pane.go(sectionPicker.currentValue)}
    }
    RowLayout{
        visible:!pane.query.trim();Layout.fillWidth:true;Layout.minimumWidth:0
        SmoothComboBox{Layout.fillWidth:true;textRole:"label";valueRole:"key";model:pane.resetSections;syncKey:pane.resetGroup;onActivated:{pane.resetGroup=currentValue;pane.pendingReset=""}}
        GlassButton{text:i18n("Сбросить раздел");onClicked:pane.beginReset(pane.resetGroup)}
    }
    Rectangle{
        visible:!!pane.pendingReset;Layout.fillWidth:true;Layout.minimumWidth:0
        color:colors.tile;border.color:colors.border;radius:8;implicitHeight:confirmBox.implicitHeight+16
        ColumnLayout{id:confirmBox;anchors.fill:parent;anchors.margins:8
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;wrapMode:Text.WordWrap;font.bold:true;text:i18n("Сбросить настройки раздела «%1»?",pane.title(pane.pendingReset))}
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;wrapMode:Text.WordWrap;text:pane.details(pane.pendingReset)}
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Только настройки Smooth. Закрепления, личные данные, приватные источники и настройки KDE не меняются.")}
            ActionFlow{
                ActionButton{text:i18n("Отмена");onClicked:pane.cancelReset()}
                ActionButton{text:i18n("Сбросить");onClicked:pane.confirmReset()}
            }
        }
    }
}
