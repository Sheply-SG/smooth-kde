// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as QD
import org.kde.plasma.plasmoid
import "SmoothLanguage.js" as SmoothLanguage

ColumnLayout {
    id:pane
    Layout.fillWidth:true;Layout.minimumWidth:0
    ThemePalette{id:colors}
    readonly property string typeface:Plasmoid.configuration.smoothTypeface||""
    function chooseSystem(){Plasmoid.configuration.smoothTypeface="";Plasmoid.configuration.macTypography=false}
    function chooseInter(){Plasmoid.configuration.smoothTypeface="";Plasmoid.configuration.macTypography=true}
    function useFamily(f){
        const name=String(f||"").trim()
        if(!name||name.length>128||/[\x00-\x1f\x7f]/.test(name))return
        Plasmoid.configuration.smoothTypeface=name
        Plasmoid.configuration.macTypography=false
    }
    QD.FontDialog{
        id:fontChooser
        title:i18n("Выбрать шрифт Smooth")
        onAccepted:pane.useFamily(selectedFont.family)
    }
    Text{Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.fg;font.bold:colors.headingBold;text:i18n("Оформление")}
    RowLayout{
        visible:SmoothLanguage.available;Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Язык Smooth")}
        LanguageChoice{objectName:"smoothLanguageChoice";Layout.fillWidth:true;selectedKey:Plasmoid.configuration.smoothLanguage;onChosen:v=>Plasmoid.configuration.smoothLanguage=SmoothLanguage.mode(v)}
    }
    Text{visible:SmoothLanguage.available;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);text:i18n("Язык меняет только интерфейс Smooth. Системные диалоги KDE остаются на языке системы.")}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Тема")}
        SmoothComboBox{Layout.fillWidth:true;textRole:"label";valueRole:"key";model:[{key:"auto",label:i18n("Как в системе")},{key:"light",label:i18n("Светлая")},{key:"dark",label:i18n("Тёмная")}];syncKey:Plasmoid.configuration.themeMode;onActivated:Plasmoid.configuration.themeMode=currentValue}
    }
    SmoothCheckBox{Layout.fillWidth:true;text:i18n("Акцент из системной темы / обоев KDE");checked:Plasmoid.configuration.autoAccent;onToggled:Plasmoid.configuration.autoAccent=checked}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Цвет акцента")}
        Rectangle{Layout.preferredWidth:24;Layout.preferredHeight:24;radius:5;color:colors.accentColor;border.color:colors.border}
        GlassField{Layout.preferredWidth:110;text:Plasmoid.configuration.accent;enabled:!Plasmoid.configuration.autoAccent;onEditingFinished:if(/^#[a-fA-F0-9]{6}$/.test(text))Plasmoid.configuration.accent=text}
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Тонировка стекла (%)")}
        GlassSpin{from:20;to:95;value:Plasmoid.configuration.glassOpacity;onValueModified:Plasmoid.configuration.glassOpacity=value}
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);text:i18n("Чем выше значение, тем плотнее стекло. Для островков тонировка ограничена 30–95%.")}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Скругление углов (%)")}
        GlassSpin{from:0;to:100;stepSize:5;value:Plasmoid.configuration.glassCorners;onValueModified:Plasmoid.configuration.glassCorners=value}
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Рамка стекла")}
        SmoothComboBox{Layout.fillWidth:true;textRole:"label";valueRole:"key";model:[{key:"normal",label:i18n("Обычная")},{key:"clear",label:i18n("Выразительная")},{key:"off",label:i18n("Без рамки")}];syncKey:Plasmoid.configuration.glassBorderMode;onActivated:Plasmoid.configuration.glassBorderMode=currentValue}
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Тени островков (%)")}
        GlassSpin{from:0;to:100;stepSize:5;value:Plasmoid.configuration.glassShadowStrength;onValueModified:Plasmoid.configuration.glassShadowStrength=value}
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);text:i18n("Тени по умолчанию выключены. Контрастный режим сохраняет читаемую рамку без теней.")}
    SmoothCheckBox{Layout.fillWidth:true;text:i18n("Плавные анимации");checked:Plasmoid.configuration.animate;onToggled:Plasmoid.configuration.animate=checked}
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Шрифт Smooth: %1",pane.typeface||(Plasmoid.configuration.macTypography?"Inter":i18n("Как в системе")))}
    ActionFlow{
        ActionButton{text:i18n("Как в системе");onClicked:pane.chooseSystem()}
        ActionButton{text:"Inter";onClicked:pane.chooseInter()}
        ActionButton{text:i18n("Выбрать шрифт…");onClicked:{fontChooser.selectedFont=Qt.font({family:colors.fontFamily});fontChooser.open()}}
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);text:i18n("Шрифт меняется только внутри Smooth; системный шрифт KDE не изменяется.")}
}
