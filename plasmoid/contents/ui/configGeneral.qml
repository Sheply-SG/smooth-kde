import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "SmoothLanguage.js" as SmoothLanguage
Kirigami.FormLayout {
    property string cfg_smoothLanguage:"auto"
    property alias cfg_islandType: island.currentIndex
    property alias cfg_refreshSeconds: refresh.value
    property alias cfg_tint: tint.text
    property alias cfg_glassOpacity: opacitySpin.value
    property alias cfg_animate: animate.checked
    QQC2.ComboBox {
        id:language;visible:SmoothLanguage.available;Kirigami.FormData.label:i18n("Язык Smooth")
        model:SmoothLanguage.options(i18n("Как в системе"));textRole:"label";valueRole:"key"
        readonly property int desiredIndex:Math.max(0,model.findIndex(x=>x.key===SmoothLanguage.mode(cfg_smoothLanguage)))
        currentIndex:desiredIndex
        function reconcile(){if(count>0&&desiredIndex<count&&currentIndex!==desiredIndex)currentIndex=desiredIndex}
        onDesiredIndexChanged:Qt.callLater(reconcile)
        onCountChanged:Qt.callLater(reconcile)
        Component.onCompleted:Qt.callLater(reconcile)
        onActivated:cfg_smoothLanguage=SmoothLanguage.mode(valueAt(currentIndex))
    }
    QQC2.ComboBox { id: island; Kirigami.FormData.label: i18n("Содержимое:"); model: [i18n("Мониторинг системы"), i18n("Медиаплеер")] }
    QQC2.SpinBox { id: refresh; Kirigami.FormData.label: i18n("Обновление (сек):"); from: 2; to: 15 }
    QQC2.TextField { id: tint; Kirigami.FormData.label: i18n("Цвет акцента (#RRGGBB):"); placeholderText: "#a88bff"; validator: RegularExpressionValidator { regularExpression: /^#[0-9a-fA-F]{6}$/ } }
    QQC2.SpinBox { id: opacitySpin; Kirigami.FormData.label: i18n("Непрозрачность (%):"); from: 20; to: 95 }
    QQC2.CheckBox { id: animate; text: i18n("Плавные переходы") }
}
