// SPDX-License-Identifier: GPL-3.0-only
// Read-only observer scoped to the caller's own native PanelView. Never consumes an event.
#pragma once
#include <QObject>
#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>
#include <QEvent>
#include <QEnterEvent>
#include <QMouseEvent>
#include <QMetaProperty>
#include <QMetaEnum>

class PanelPresence:public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickItem* anchor READ anchor WRITE setAnchor NOTIFY anchorChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool available READ available NOTIFY stateChanged)
    Q_PROPERTY(bool autoHide READ autoHide NOTIFY stateChanged)
    Q_PROPERTY(bool exposed READ exposed NOTIFY stateChanged)
public:
    explicit PanelPresence(QObject *parent=nullptr):QObject(parent){}
    ~PanelPresence() override {detach();}
    QQuickItem* anchor() const{return item;}
    bool enabled() const{return watching;}
    bool available() const{return window && window->inherits("PanelView") && modeProperty.isValid() && configureProperty.isValid();}
    bool autoHide() const {
        if(!available())return false;
        const auto m=modeProperty.enumerator();
        const int value=modeProperty.read(window).toInt();
        const char* key=m.valueToKey(value);
        return key && QByteArray(key)=="AutoHide";
    }
    bool exposed() const{return available()&&window->isVisible()&&window->isExposed();}
    void setAnchor(QQuickItem *next){
        if(item==next)return;
        detach();disconnect(anchorConnection);disconnect(anchorDestroyed);
        item=next;
        if(item){
            anchorConnection=connect(item,&QQuickItem::windowChanged,this,[this]{reconnect();});
            anchorDestroyed=connect(item,&QObject::destroyed,this,[this]{item=nullptr;detach();emit anchorChanged();});
        }
        reconnect();emit anchorChanged();
    }
    void setEnabled(bool value){
        if(value==watching)return;
        watching=value;reconnect();emit enabledChanged();
    }
signals:
    void anchorChanged();void enabledChanged();void stateChanged();
    void localLeft(QPointF point);
    void localEntered(QPointF point);
    void suspended();
protected:
    bool eventFilter(QObject* watched,QEvent* ev) override {
        if(watched!=window||!watching||!available()||!item||item->window()!=window)return false;
        switch(ev->type()){
        case QEvent::Enter:{
            inside=true;
            const auto *e=static_cast<QEnterEvent*>(ev);
            last=item->mapFromScene(e->position());
            emit localEntered(last);break;
        }
        case QEvent::MouseMove:{
            if(!inside)inside=true;
            const auto *e=static_cast<QMouseEvent*>(ev);
            last=item->mapFromScene(e->position());
            break;
        }
        case QEvent::Leave:{
            const bool mayHint=inside&&!dragging&&autoHide()&&exposed()&&!configureProperty.read(window).toBool();
            inside=false;
            if(mayHint)emit localLeft(last);
            else emit suspended();
            break;
        }
        case QEvent::DragEnter:case QEvent::DragMove:
            dragging=true;emit suspended();break;
        case QEvent::DragLeave:case QEvent::Drop:
            dragging=false;inside=false;emit suspended();break;
        case QEvent::MouseButtonPress:case QEvent::MouseButtonRelease:case QEvent::TouchBegin:case QEvent::KeyPress:
            emit suspended();break;
        case QEvent::Hide:
            inside=false;dragging=false;emit suspended();emit stateChanged();break;
        case QEvent::Expose:
            if(!window->isExposed()){inside=false;dragging=false;emit suspended();}
            emit stateChanged();break;
        default: break;
        }
        return false; // no input interception, no synthetic event, no alteration of the panel.
    }
private slots:
    void configurationChanged(){emit stateChanged();if(!autoHide()||!exposed()||configureProperty.read(window).toBool())emit suspended();}
private:
    QPointer<QQuickItem> item;
    QPointer<QQuickWindow> window;
    QMetaProperty modeProperty,configureProperty;
    bool watching=false,inside=false,dragging=false;
    QPointF last;
    QMetaObject::Connection anchorConnection,anchorDestroyed,modeConnection,configureConnection,windowDestroyed,visibleConnection;
    void detach(){
        if(window)window->removeEventFilter(this);
        disconnect(modeConnection);disconnect(configureConnection);disconnect(windowDestroyed);disconnect(visibleConnection);
        window=nullptr;modeProperty=QMetaProperty();configureProperty=QMetaProperty();
        inside=false;dragging=false;emit suspended();emit stateChanged();
    }
    void reconnect(){
        detach();
        auto *w=watching&&item?item->window():nullptr;
        // Exact native class and meta properties. A standalone/test viewer or generic
        // QQuickWindow may not advertise this contract; such windows stay unavailable.
        if(!w||!w->inherits("PanelView"))return;
        const auto *mo=w->metaObject();
        int i=mo->indexOfProperty("visibilityMode"),j=mo->indexOfProperty("userConfiguring");
        if(i<0||j<0)return;
        const auto mp=mo->property(i),cp=mo->property(j);
        if(!mp.isReadable()||!mp.isEnumType()||mp.enumerator().keyToValue("AutoHide")==-1||!cp.isReadable()||cp.metaType().id()!=QMetaType::Bool)return;
        modeProperty=mp;configureProperty=cp;window=w;
        const auto method=metaObject()->method(metaObject()->indexOfSlot("configurationChanged()"));
        if(mp.hasNotifySignal())modeConnection=connect(w,mp.notifySignal(),this,method);
        if(cp.hasNotifySignal())configureConnection=connect(w,cp.notifySignal(),this,method);
        windowDestroyed=connect(w,&QObject::destroyed,this,[this]{window=nullptr;inside=false;dragging=false;emit suspended();emit stateChanged();});
        visibleConnection=connect(w,&QWindow::visibleChanged,this,[this]{configurationChanged();});
        w->installEventFilter(this);emit stateChanged();
    }
};
