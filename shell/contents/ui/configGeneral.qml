import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "SmoothLanguage.js" as SmoothLanguage
Kirigami.FormLayout {
 property string cfg_smoothLanguage:"auto"
 property string cfg_themeMode: "auto"
 onCfg_themeModeChanged:themeChoice.currentIndex=Math.max(0,themeChoice.indexOfValue(cfg_themeMode))
 property string cfg_appDisplayMode: "tiles"
 onCfg_appDisplayModeChanged:appListMode.currentIndex=cfg_appDisplayMode==="list"?1:0
 property alias cfg_transparentPanel: transparentPanel.checked
 property alias cfg_learnSearch: learnSearch.checked
 property alias cfg_waveEnabled: wave.checked
 property alias cfg_notificationCodes: otp.checked
 property alias cfg_steamSearch: steamSearch.checked
 property alias cfg_watchDownloads: watchDownloads.checked
 property alias cfg_screenTracking: screenTrack.checked
 property alias cfg_autoAccent: autoAccent.checked
 property alias cfg_accent: accent.text
 property alias cfg_glassOpacity: opacitySpin.value
 property alias cfg_animate: animation.checked
 property alias cfg_pinList: pins.text
 LanguageChoice{visible:SmoothLanguage.available;Kirigami.FormData.label:i18n("Язык Smooth");selectedKey:cfg_smoothLanguage;onChosen:v=>cfg_smoothLanguage=SmoothLanguage.mode(v)}
 SmoothComboBox{id:themeChoice;Kirigami.FormData.label:i18n("Тема:");textRole:"name";valueRole:"key";model:[{name:i18n("Как в системе"),key:"auto"},{name:i18n("Светлая"),key:"light"},{name:i18n("Тёмная"),key:"dark"}];onActivated:cfg_themeMode=currentValue}
 SmoothCheckBox{id:autoAccent;text:i18n("Акцент из системной темы / обоев KDE")}
 QQC2.TextField { id:accent;enabled:!autoAccent.checked; Kirigami.FormData.label:i18n("Акцент:"); validator:RegularExpressionValidator{regularExpression:/^#[0-9a-fA-F]{6}$/} }
 QQC2.SpinBox {id:opacitySpin; Kirigami.FormData.label:i18n("Прозрачное стекло (%):"); from:20;to:95}
 SmoothComboBox{id:appListMode;Kirigami.FormData.label:i18n("Пуск:");model:[i18n("Плитки"),i18n("Список")];onActivated:cfg_appDisplayMode=currentIndex===1?"list":"tiles"}
 SmoothCheckBox{id:transparentPanel;text:i18n("Прозрачный фон отдельной панели Smooth")}
 SmoothCheckBox{id:learnSearch;text:i18n("Запоминать выбранные приложения при поиске (локально)")}
 SmoothCheckBox{id:wave;text:i18n("Живой спектр только выходного звука (локально)")}
 SmoothCheckBox{id:otp;text:i18n("Распознавать коды в явно открытых уведомлениях (только копирование по кнопке)")}
 SmoothCheckBox{id:steamSearch;text:i18n("Показывать установленные игры Steam (локально)")}
 SmoothCheckBox{id:watchDownloads;text:i18n("Показывать завершённые загрузки (локально, выкл. по умолчанию)")}
 SmoothCheckBox{id:screenTrack;text:i18n("Локальная статистика времени приложений (выключено по умолчанию)")}
 SmoothCheckBox{id:animation;text:i18n("Плавные анимации")}
 QQC2.TextField{id:pins;Kirigami.FormData.label:i18n("Закрепления:");placeholderText:"applications:org.kde.dolphin.desktop;..."}
}
