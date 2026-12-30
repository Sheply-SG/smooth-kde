// SPDX-License-Identifier: GPL-3.0-only
// Klipper remains the only clipboard history owner. No clipboard monitor or retention in Smooth.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
ColumnLayout {
    id: root
    property int filterChoice:0
    property bool hostActive: false
    property bool typedOpen: false
    onHostActiveChanged:if(!hostActive)typedOpen=false
    function openTyped(){
        if(!hostActive)return
        clearPreview();showingPins=false;pinProposal=null;walletClearRequested()
        typedOpen=true
    }
    function closeTyped(){typedOpen=false}
    property var items: []
    property bool available: false
    property var pinnedItems: []
    property bool pinnedAvailable: false
    property bool showingPins: false
    property bool walletMode: true
    property var walletItems: []
    property bool walletAvailable: false
    property string walletMessage:""
    readonly property var visiblePins:walletMode?walletItems:pinnedItems
    readonly property bool visiblePinsAvailable:walletMode?walletAvailable:pinnedAvailable
    property var pinProposal: null
    property color accent: colors.accentColor
    signal loadRequested()
    signal nativeRequested()
    signal typedPreviewRevealed(var item)
    signal copyRequested(int index, string fingerprint)
    signal copyCloseRequested(int index, string fingerprint)
    signal typedCopyCloseRequested()
    signal previewRequested(int index,string fingerprint,int serial)
    signal selectionQrRequested(int index,string fingerprint,int serial)
    signal nativeOcrRequested()
    property int previewSerial:0
    property string previewStatus:""
    property var previewValue:null
    property var previewQr:null
    property bool previewQrBusy:false
    property string previewQrError:""
    readonly property var selectedRow:available&&!showingPins&&rows.currentIndex>=0&&rows.currentIndex<matches.length?matches[rows.currentIndex]:null
    function clearPreview(){previewSerial++;previewStatus="";previewValue=null;previewQr=null;previewQrBusy=false;previewQrError=""}
    function validRow(row){return row&&row.native!==true&&Number.isInteger(row.index)&&row.index>=0&&/^[0-9a-f]{16}$/.test(String(row.fingerprint))}
    function previewCurrent(){
        const row=selectedRow
        if(!row)return
        if(row.native===true){clearPreview();nativeRequested();return}
        if(!validRow(row))return
        if(previewStatus.length){clearPreview();return}
        clearPreview();previewStatus="loading";previewRequested(row.index,row.fingerprint,previewSerial)
    }
    function previewSelectionQr(){
        const row=selectedRow
        if(!validRow(row)||previewValue?.can_qr!==true||previewQrBusy)return
        previewQr=null;previewQrError="";previewQrBusy=true
        selectionQrRequested(row.index,row.fingerprint,previewSerial)
    }
    function acceptPreview(serial,index,fp,value,mode){
        const row=selectedRow
        if(serial!==previewSerial||!validRow(row)||row.index!==index||row.fingerprint!==fp||!previewStatus.length)return
        if(mode==="qr"&&previewQrBusy){
            previewQrBusy=false
            const q=value
            if(q&&Number.isInteger(q.size)&&q.size>=21&&q.size<=177&&Array.isArray(q.rows)&&q.rows.length===q.size&&q.rows.every(r=>typeof r==="string"&&r.length===q.size&&/^[01]+$/.test(r)))previewQr=q
            else previewQrError=i18n("QR недоступен: запись изменилась или защищена.")
        }else if(mode==="preview"&&previewStatus==="loading"){
            if(value?.available===true&&typeof value.text==="string"&&value.text.length<=4096&&["text","link","color"].includes(value.kind)){
                previewValue={text:value.text,kind:value.kind,swatch:value.swatch,can_qr:value.can_qr===true};previewStatus="ready"
            }else previewStatus="protected"
        }
    }
    onSelectedRowChanged:clearPreview()
    onShowingPinsChanged:clearPreview()

    signal pinsRequested()
    signal pinRequested(int index, string fingerprint)
    signal unpinRequested(string id)
    signal pinnedCopyRequested(string id)
    signal walletListRequested()
    signal walletPinRequested(int index,string fingerprint)
    signal walletUnpinRequested(string id)
    signal walletCopyRequested(string id)
    signal walletStatusRequested()
    signal walletClearRequested()
    property bool configLoad: false
    property bool configUnavailable: false
    function walletClosed(){if(pinProposal?.encrypted===true)pinProposal=null}
    function clear() { typedOpen=false;clearPreview();query.text = ""; root.filterChoice=0;filter.queueSelectionSync(); rows.currentIndex = -1; configLoad = false; configUnavailable = false; showingPins=false;pinProposal=null;walletMode=true }
    function kind(row) { return row && ["text","link","color","files","image"].includes(row.kind) ? row.kind : "text" }
    function label(row) {
        if (kind(row) === "files") return i18n("Файлы из Klipper")
        if (kind(row) === "image") return i18n("Изображение из Klipper") + (row.preview ? " · " + row.preview : "")
        return String(row.preview || "")
    }
    function icon(row) {
        switch (kind(row)) {
        case "files": return "folder-symbolic"
        case "image": return "image-x-generic-symbolic"
        case "link": return "insert-link-symbolic"
        case "color": return "color-select-symbolic"
        default: return "text-x-generic-symbolic"
        }
    }
    function typeLabel(row) {
        switch (kind(row)) {
        case "files": return i18n("Файлы")
        case "image": return i18n("Изображения")
        case "link": return i18n("Ссылки")
        case "color": return i18n("Цвета")
        default: return i18n("Текст")
        }
    }
    readonly property var matches: items.filter(x =>
        (!query.text || label(x).toLowerCase().includes(query.text.toLowerCase())) &&
        (filter.currentIndex === 0 || kind(x) === ["","text","link","color","files","image"][filter.currentIndex]))
    function proposePin(row) { if (row && row.can_pin===true && row.native!==true && Number.isInteger(row.index) && row.index>=0 && /^[0-9a-f]{16}$/.test(String(row.fingerprint))) pinProposal={row:row, removing:false, encrypted:true} }
    function proposeUnpin(row) { if (row && /^[0-9a-f]{16}$/.test(String(row.id))) pinProposal={row:row, removing:true, encrypted:walletMode} }
    function sameTextSelection(a,b) {
        if(!a||!b)return false
        if(a.native===true||b.native===true)return a.native===true&&b.native===true&&a.index===b.index&&a.kind===b.kind
        return validRow(a)&&validRow(b)&&a.index===b.index&&a.fingerprint===b.fingerprint
    }
    function selectIndex(index) {
        if (!hostActive || typedOpen || showingPins || !available || !matches.length || !Number.isInteger(index)) return
        rows.currentIndex = Math.max(0,Math.min(matches.length-1,index))
        rows.positionViewAtIndex(rows.currentIndex,ListView.Contain)
        const selected=selectedRow
        Qt.callLater(()=>{if(hostActive&&!typedOpen&&!showingPins&&sameTextSelection(selectedRow,selected)&&rows.currentItem)rows.currentItem.forceActiveFocus()})
    }
    function select(delta) {selectIndex(rows.currentIndex+delta)}
    function choose(row,closeAfter) {
        if (!available || !row) return
        if (row.native === true) { nativeRequested(); return }
        if (Number.isInteger(row.index) && row.index >= 0 && /^[0-9a-f]{16}$/.test(String(row.fingerprint)))
            if(closeAfter===true)copyCloseRequested(row.index,row.fingerprint);else copyRequested(row.index,row.fingerprint)
    }
    function chooseCurrent() { if (hostActive&&!typedOpen&&!showingPins&&selectedRow&&!pinProposal)choose(selectedRow,true) }
    function resetSelection() { rows.currentIndex = matches.length > 0 ? 0 : -1 }
    onMatchesChanged:{clearPreview();resetSelection()}
    onAvailableChanged:{clearPreview();if(available){resetSelection();query.forceActiveFocus()}}
    ThemePalette { id: colors }
    ActionFlow { Layout.minimumWidth:0; Layout.fillWidth: true
        ActionButton { text: i18n("Загрузить историю");  onClicked:{root.closeTyped();root.clearPreview();root.loadRequested()} }
        ActionButton { text: i18n("Файлы и изображения KDE"); checkable:true; checked:root.typedOpen; onClicked:root.typedOpen?root.closeTyped():root.openTyped() }
        ActionButton { text: "Klipper"; onClicked:{root.closeTyped();root.clearPreview();root.nativeRequested()} }
    }
    Loader {
        id:nativeTypedLoader
        objectName:"nativeTypedClipboardLoader"
        Layout.fillWidth:true;Layout.minimumWidth:0
        active:root.hostActive&&root.typedOpen
        visible:active&&status===Loader.Ready
        source:"NativeTypedClipboard.qml"
        onLoaded:{
            item.nativeRequested.connect(()=>{root.closeTyped();root.nativeRequested()})
            item.closeRequested.connect(()=>root.closeTyped())
            item.previewRevealed.connect(item=>root.typedPreviewRevealed(item))
            item.copyCloseRequested.connect(()=>root.typedCopyCloseRequested())
            item.retentionSettingsRequested.connect(()=>{root.configUnavailable=false;root.configLoad=true})
            // Only explicit openTyped loads this component. Never focus any
            // previous application or synthesize input when history changes.
            Qt.callLater(()=>{if(root.hostActive&&root.typedOpen&&nativeTypedLoader.item===item)item.focusKeyboard()})
        }
    }
    ColumnLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        visible:root.typedOpen&&root.hostActive&&nativeTypedLoader.status===Loader.Error
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Встроенный просмотр файлов и изображений недоступен. Используйте Klipper.");font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
        ActionFlow{Layout.fillWidth:true
            ActionButton{text:"Klipper";onClicked:{root.closeTyped();root.nativeRequested()}}
            ActionButton{text:i18n("Закрыть");onClicked:root.closeTyped()}
        }
    }
    GlassButton {visible:!root.typedOpen;text:root.showingPins?i18n("Назад к истории"):i18n("Закреплённое");Layout.fillWidth:true;onClicked:{root.showingPins=!root.showingPins;root.pinProposal=null;root.walletClearRequested()}
    }
    Text {Layout.minimumWidth:0;font.family:colors.fontFamily;font.pixelSize:colors.px(12)
        Layout.fillWidth: true; color: colors.muted; wrapMode: Text.WordWrap
        visible:!root.typedOpen
        text: i18n("История остаётся в Klipper. Файлы и изображения открываются только по вашему выбору.")
    }
    RowLayout {Layout.minimumWidth:0; visible: !root.typedOpen && root.available && !root.showingPins; Layout.fillWidth: true
        GlassField {
            id: query; objectName:"clipSearch"; fullHint:i18n("Найти в истории…"); Layout.fillWidth:true
            Keys.priority: Keys.BeforeItem
            Keys.onUpPressed: event=> {root.select(-1);event.accepted=true}
            Keys.onDownPressed: event=> {root.select(1);event.accepted=true}
            Keys.onReturnPressed: event=> {if(!event.isAutoRepeat)root.chooseCurrent();event.accepted=true}
            Keys.onEnterPressed: event=> {if(!event.isAutoRepeat)root.chooseCurrent();event.accepted=true}
            Keys.onPressed: event=> {if(event.key===Qt.Key_P && (event.modifiers&Qt.ControlModifier)){root.proposePin(root.matches[Math.max(0,rows.currentIndex)]);event.accepted=true}else if(event.key===Qt.Key_Space&&!text.length&&!(event.modifiers&(Qt.ControlModifier|Qt.AltModifier|Qt.MetaModifier))){root.previewCurrent();event.accepted=true}}
            Keys.onEscapePressed: event=> {if(root.previewStatus.length){root.clearPreview();event.accepted=true}else if (text.length){text="";event.accepted=true}else event.accepted=false}
        }
        SmoothComboBox { id: filter; objectName:"clipFilter"
            model: [i18n("Все"), i18n("Текст"), i18n("Ссылки"), i18n("Цвета"), i18n("Файлы"), i18n("Изображения")]
            syncIndex:root.filterChoice
            onActivated:{root.filterChoice=currentIndex;query.forceActiveFocus()}
        }
    }
    Text{visible:!root.typedOpen&&root.available&&!root.showingPins;Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Enter копирует выбранную запись и закрывает окно. В целевом окне нажмите Ctrl+V.");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    ListView {
        id:rows; objectName:"clipRows"
        Layout.fillWidth: true; Layout.minimumWidth:0
        Layout.preferredHeight: Math.min(contentHeight, colors.unit(290))
        visible: !root.typedOpen && root.available && !root.showingPins && count>0; clip:true; spacing:colors.unit(4)
        boundsBehavior: Flickable.StopAtBounds
        currentIndex:-1; model: root.available ? root.matches : []
        keyNavigationEnabled: false
        QQC2.ScrollBar.vertical:QQC2.ScrollBar {policy:QQC2.ScrollBar.AsNeeded}
        delegate: QQC2.ItemDelegate {
            id:entry
            required property var modelData
            required property int index
            width: ListView.view.width; hoverEnabled:true
            implicitHeight: Math.max(colors.unit(47), contentItem.implicitHeight + colors.unit(12))
            padding:colors.unit(6)
            highlighted:ListView.isCurrentItem
            Accessible.name:root.label(modelData)
            background:Rectangle {radius:colors.unit(10);color:entry.highlighted?Qt.rgba(root.accent.r,root.accent.g,root.accent.b,.22):entry.hovered?colors.hover:colors.tile;border.color:entry.highlighted?root.accent:colors.border}
            contentItem:RowLayout {Layout.minimumWidth:0; spacing:colors.unit(8)
                Rectangle {
                    visible:root.kind(entry.modelData)==="color"; Layout.preferredWidth:colors.unit(24);Layout.preferredHeight:colors.unit(24)
                    radius:colors.unit(5); color:visible && /^#[0-9A-Fa-f]{6}$/.test(String(entry.modelData.swatch)) ? entry.modelData.swatch : "transparent";border.color:colors.border
                }
                Kirigami.Icon {visible:root.kind(entry.modelData)!=="color";source:root.icon(entry.modelData);isMask:true;color:colors.fg;Layout.preferredWidth:colors.unit(24);Layout.preferredHeight:colors.unit(24)}
                ColumnLayout {Layout.minimumWidth:0;Layout.fillWidth:true;spacing:0
                    AdaptiveText {Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;font.pixelSize:colors.px(13);text:root.label(entry.modelData);color:colors.fg;elide:Text.ElideRight;textFormat:Text.PlainText;fullTooltip:false}
                    AdaptiveText {Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;font.pixelSize:colors.px(10);text:root.typeLabel(entry.modelData);color:colors.muted;elide:Text.ElideRight;fullTooltip:false}
                }
                QQC2.ToolButton {
                    objectName:"previewBtn"
                    icon.name:"document-preview";icon.color:colors.fg;text:i18n("Просмотр");display:QQC2.AbstractButton.IconOnly
                    Accessible.name:text;QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:text
                    onClicked:{rows.currentIndex=entry.index;root.previewCurrent()}
                }
                QQC2.ToolButton {
                    objectName:"pinBtn"
                    visible:entry.modelData.can_pin===true && entry.modelData.native!==true
                    icon.name:"pin-symbolic";icon.color:colors.fg; text:i18n("Закрепить");display:QQC2.AbstractButton.IconOnly
                    Accessible.name:text
                    QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:text
                    onClicked:root.proposePin(entry.modelData)
                }
                Kirigami.Icon {source:entry.modelData.native===true?"document-open-symbolic":"edit-copy-symbolic";isMask:true;color:colors.fg;Layout.preferredWidth:colors.unit(18);Layout.preferredHeight:colors.unit(18)}
            }
            onClicked:{rows.currentIndex=index;root.choose(modelData)}
            Keys.priority:Keys.BeforeItem
            Keys.onPressed: event=> {
                if((event.key===Qt.Key_Home||event.key===Qt.Key_End)&&!(event.modifiers&(Qt.ControlModifier|Qt.AltModifier|Qt.MetaModifier|Qt.ShiftModifier))){root.selectIndex(event.key===Qt.Key_Home?0:root.matches.length-1);event.accepted=true}
                else if(event.key===Qt.Key_P && (event.modifiers&Qt.ControlModifier)){root.proposePin(modelData);event.accepted=true}
                else if(event.key===Qt.Key_Space&&!(event.modifiers&(Qt.ControlModifier|Qt.AltModifier|Qt.MetaModifier))){root.previewCurrent();event.accepted=true}
                else if(event.text&&event.text.charCodeAt(0)>=32&&event.text.charCodeAt(0)!==127&&!(event.modifiers&(Qt.ControlModifier|Qt.AltModifier|Qt.MetaModifier))&&event.key!==Qt.Key_Return&&event.key!==Qt.Key_Enter){query.forceActiveFocus();query.text+=event.text;event.accepted=true}
            }
            Keys.onEscapePressed:event=>{root.clearPreview();query.forceActiveFocus();event.accepted=true}
            Keys.onUpPressed: event=> {root.select(-1);event.accepted=true}
            Keys.onDownPressed: event=> {root.select(1);event.accepted=true}
            Keys.onReturnPressed: event=> {if(!event.isAutoRepeat&&root.sameTextSelection(root.selectedRow,modelData))root.chooseCurrent();event.accepted=true}
            Keys.onEnterPressed: event=> {if(!event.isAutoRepeat&&root.sameTextSelection(root.selectedRow,modelData))root.chooseCurrent();event.accepted=true}
        }
    }
    ActionFlow {
        visible:!root.typedOpen&&root.available&&!root.showingPins&&root.selectedRow!==null
        Layout.fillWidth:true;Layout.minimumWidth:0
        ActionButton{text:root.previewStatus.length?i18n("Закрыть просмотр"):i18n("Просмотр");onClicked:root.previewCurrent()}
        ActionButton{visible:root.selectedRow?.kind==="image"&&root.selectedRow?.native===true;text:i18n("OCR: выбрать сохранённый файл");onClicked:root.nativeOcrRequested()}
    }
    Rectangle {
        id:previewCard;objectName:"clipboardPreviewCard"
        visible:!root.typedOpen&&root.available&&!root.showingPins&&root.previewStatus.length>0
        Layout.fillWidth:true;Layout.minimumWidth:0;implicitHeight:previewContents.implicitHeight+colors.unit(16)
        radius:colors.unit(10);color:colors.tile;border.color:colors.border
        ColumnLayout {
            id:previewContents;anchors.fill:parent;anchors.margins:colors.unit(8);spacing:5
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;font.bold:true;text:i18n("Просмотр выбранной записи")}
            Text{visible:root.previewStatus==="loading"||root.previewStatus==="protected";Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;text:root.previewStatus==="loading"?i18n("Проверяю запись…"):i18n("Полный просмотр недоступен: запись изменилась или защищена.")}
            Rectangle{visible:root.previewValue?.kind==="color"&&/^#[a-fA-F0-9]{6}$/.test(String(root.previewValue?.swatch));Layout.preferredWidth:colors.unit(48);Layout.preferredHeight:colors.unit(30);radius:5;border.color:colors.border;color:visible?root.previewValue.swatch:"transparent"}
            QQC2.ScrollView {
                visible:root.previewStatus==="ready";Layout.fillWidth:true;Layout.minimumWidth:0
                Layout.preferredHeight:Math.max(colors.unit(44),Math.min(colors.unit(190),previewText.implicitHeight))
                clip:true
                QQC2.TextArea{
                    id:previewText;objectName:"clipboardPreviewText"
                    text:root.previewValue?.text||"";textFormat:TextEdit.PlainText
                    readOnly:true;selectByMouse:true;wrapMode:TextEdit.Wrap;font.family:colors.fontFamily;color:colors.fg
                    background:Rectangle{color:colors.field;radius:5}
                    Keys.onEscapePressed:event=>{root.clearPreview();query.forceActiveFocus();event.accepted=true}
                }
            }
            ActionFlow{
                visible:root.previewStatus==="ready";Layout.fillWidth:true
                ActionButton{text:i18n("Копировать");onClicked:root.choose(root.selectedRow)}
                ActionButton{text:i18n("Копировать и закрыть");onClicked:root.choose(root.selectedRow,true)}
                ActionButton{visible:root.previewValue?.can_qr===true;text:"QR";enabled:!root.previewQrBusy;onClicked:root.previewSelectionQr()}
                ActionButton{text:i18n("Закрыть");onClicked:{root.clearPreview();query.forceActiveFocus()}}
            }
            Text{visible:root.previewQrBusy||!!root.previewQrError;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;text:root.previewQrBusy?i18n("Подготовка QR…"):root.previewQrError}
            Rectangle{
                visible:!!root.previewQr;Layout.alignment:Qt.AlignHCenter;Layout.preferredWidth:colors.unit(180);Layout.preferredHeight:colors.unit(180);color:"white";radius:6
                Canvas{
                    id:selectionQrCanvas;anchors.fill:parent;anchors.margins:4
                    onPaint:{
                        const ctx=getContext("2d");ctx.reset();ctx.fillStyle="white";ctx.fillRect(0,0,width,height)
                        const q=root.previewQr;if(!q)return
                        const cell=Math.floor(Math.min(width,height)/(q.size+8));if(cell<1)return
                        const x0=Math.floor((width-(q.size+8)*cell)/2)+4*cell,y0=Math.floor((height-(q.size+8)*cell)/2)+4*cell
                        ctx.fillStyle="black";for(let y=0;y<q.size;y++)for(let x=0;x<q.size;x++)if(q.rows[y][x]==="1")ctx.fillRect(x0+x*cell,y0+y*cell,cell,cell)
                    }
                    Connections{target:root;function onPreviewQrChanged(){selectionQrCanvas.requestPaint()}}
                }
            }
        }
    }
    Text {font.family:colors.fontFamily;visible:!root.typedOpen&&root.available && !root.showingPins && root.matches.length===0;color:colors.muted;text:i18n("Нет подходящих записей")}
    Text {Layout.minimumWidth:0;Layout.fillWidth:true;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(12);visible:!root.typedOpen&&root.available && !root.showingPins;wrapMode:Text.WordWrap
        text:i18n("↑↓ — выбор, Space — просмотр, Enter — копировать. Ctrl+P — закрепить. Вставь вручную Ctrl+V в нужном приложении.")}
    Timer {
        interval:2000;repeat:true;running:root.showingPins&&root.walletMode&&root.walletAvailable&&root.visible
        onTriggered:root.walletStatusRequested()
    }
    ColumnLayout {
        visible:!root.typedOpen&&root.showingPins;Layout.fillWidth:true;Layout.minimumWidth:0
        RowLayout {Layout.fillWidth:true;Layout.minimumWidth:0
            GlassButton{text:i18n("KWallet");Layout.fillWidth:true;checked:root.walletMode;onClicked:{root.walletMode=true;root.pinProposal=null;root.walletClearRequested()}}
            GlassButton{text:i18n("Старые локальные");Layout.fillWidth:true;checked:!root.walletMode;onClicked:{root.walletMode=false;root.pinProposal=null;root.walletClearRequested()}}
        }
        Text {Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(12)
            text:root.walletMode?i18n("Вручную создай отдельный кошелёк SmoothClipboard с непустым паролем в KWalletManager и открой его. Не храни в нём другие данные: приложение получает доступ ко всему этому кошельку. До 20 записей / 64 КиБ. При недоступности сохранения нет."):i18n("Старые локальные записи без шифрования. Они не переносятся автоматически. Здесь можно только просмотреть, скопировать или удалить прежние записи.")
        }
        GlassButton {text:root.walletMode?i18n("Разрешить доступ к открытому SmoothClipboard"):i18n("Загрузить старые записи");Layout.fillWidth:true
            onClicked:root.walletMode?root.walletListRequested():root.pinsRequested()}
        Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.walletMode&&root.walletMessage.length>0;color:colors.muted;font.family:colors.fontFamily;wrapMode:Text.WordWrap;text:root.walletMessage;textFormat:Text.PlainText}
        Text {visible:root.visiblePinsAvailable&&root.visiblePins.length===0;color:colors.muted;font.family:colors.fontFamily;text:i18n("Нет закреплённых записей")}
        Repeater {
            model:root.visiblePinsAvailable&&root.showingPins?root.visiblePins:[]
            RowLayout {
                required property var modelData
                Layout.minimumWidth:0;Layout.fillWidth:true
                AdaptiveText {Layout.minimumWidth:0;Layout.fillWidth:true;fullTooltip:false;text:modelData.preview;color:colors.fg;font.family:colors.fontFamily;elide:Text.ElideRight;textFormat:Text.PlainText}
                GlassButton {text:i18n("Копировать");onClicked:if(/^[0-9a-f]{16}$/.test(String(modelData.id))){if(root.walletMode)root.walletCopyRequested(modelData.id);else root.pinnedCopyRequested(modelData.id)}}
                QQC2.ToolButton {icon.name:"list-remove-symbolic";icon.color:colors.fg;text:i18n("Открепить");display:QQC2.AbstractButton.IconOnly;Accessible.name:text;QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:text;onClicked:root.proposeUnpin(modelData)}
            }
        }
    }
    Rectangle {
        visible:root.pinProposal!==null;Layout.fillWidth:true;Layout.minimumWidth:0
        implicitHeight:pinConfirmContents.implicitHeight+colors.unit(16);radius:colors.unit(10);color:colors.tile;border.color:colors.border
        ColumnLayout {
            id:pinConfirmContents;anchors.fill:parent;anchors.margins:colors.unit(8)
            Text {Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.fg;font.pixelSize:colors.px(13);wrapMode:Text.WordWrap
                text:root.pinProposal?.removing===true ? i18n("Удалить выбранную закреплённую запись?") : i18n("Закрепить выбранный текст в отдельном открытом SmoothClipboard? Не храни в этом кошельке другие данные; доступ KWallet предоставляется ко всему кошельку. Без доступа сохранения не будет.")
            }
            AdaptiveText {Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.muted;text:root.pinProposal?.row?.preview||"";elide:Text.ElideRight;fullTooltip:false}
            ActionFlow {
                Layout.minimumWidth:0;Layout.fillWidth:true
                ActionButton {text:i18n("Отмена");onClicked:root.pinProposal=null}
                ActionButton {
                    objectName:"confirmPin"
                    text:root.pinProposal?.removing===true?i18n("Открепить"):i18n("Сохранить в KWallet");Layout.fillWidth:true
                    onClicked:{
                        let p=root.pinProposal
                        root.pinProposal=null
                        if(!p)return
                        if(p.removing && /^[0-9a-f]{16}$/.test(String(p.row.id))){if(p.encrypted)root.walletUnpinRequested(p.row.id);else root.unpinRequested(p.row.id)}
                        else if(!p.removing && p.row.can_pin===true && /^[0-9a-f]{16}$/.test(String(p.row.fingerprint)))root.walletPinRequested(p.row.index,p.row.fingerprint)
                    }
                }
            }
        }
    }
    GlassButton {visible:!root.typedOpen||nativeTypedLoader.status!==Loader.Ready;text:i18n("Настройки истории Klipper");Layout.fillWidth:true;onClicked:{root.configUnavailable=false;root.configLoad=true}}
    Loader {
        id: nativeConfig; active:root.configLoad; source:"NativeClipboardSettings.qml"
        onLoaded:{item.openSettings();Qt.callLater(()=>root.configLoad=false)}
        onStatusChanged:if(status===Loader.Error){root.configUnavailable=true;root.configLoad=false}
    }
    Text {Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.configUnavailable;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap
        text:i18n("Настройки недоступны. Открой настройки Klipper в системном трее.")
    }
    Text {visible:!root.typedOpen||nativeTypedLoader.status!==Loader.Ready;Layout.minimumWidth:0;Layout.fillWidth:true;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap
        text:i18n("Размер и сохранение истории настраиваются в Klipper. Закрепление Smooth не меняет его настройки.")
    }
}
