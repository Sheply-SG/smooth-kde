#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtCore/QTimer>
#include <QtCore/QVariant>
#include <QtCore/QSet>
#include <QtCore/QHash>
#include <QtGui/QPainterPath>
#include <QtGui/QRegion>
#include <QtGui/QWindow>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickWindow>
#include <QtQml/QQmlExtensionPlugin>
#include <QtQml/qqml.h>
#include <KWindowEffects>

class BlurRegion : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickItem* anchor READ anchor WRITE setAnchor NOTIFY anchorChanged)
    Q_PROPERTY(QVariantList islands READ islands WRITE setIslands NOTIFY islandsChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(int regionPixels READ regionPixels NOTIFY regionChanged)
    Q_PROPERTY(int regionRects READ regionRects NOTIFY regionChanged)
public:
    explicit BlurRegion(QObject *parent=nullptr):QObject(parent) {
        timer.setSingleShot(true);
        timer.setInterval(16);
        connect(&timer,&QTimer::timeout,this,&BlurRegion::refresh);
    }
    ~BlurRegion() override { release(); }
    QQuickItem* anchor() const { return root; }
    QVariantList islands() const {
        QVariantList result;
        for(auto item:items) if(item) result << QVariant::fromValue(item.data());
        return result;
    }
    bool enabled() const {return allowed;}
    bool active() const {return on;}
    int regionPixels() const { return pixels; }
    int regionRects() const { return rects; }
    void setAnchor(QQuickItem *value) {
        if(root == value) return;
        release(); root=value; reconnect(); emit anchorChanged(); schedule();
    }
    void setIslands(const QVariantList &value) {
        QList<QPointer<QQuickItem>> next;
        for(auto v:value) {
            auto *item=qobject_cast<QQuickItem*>(v.value<QObject*>());
            if(item && !next.contains(item)) next.append(item);
            if(next.size()>=48) break;
        }
        if(next==items) return;
        items=next; reconnect(); emit islandsChanged(); schedule();
    }
    void setEnabled(bool value) {
        if(allowed==value) return;
        allowed=value; if(!allowed) release(); emit enabledChanged(); schedule();
    }
    Q_INVOKABLE bool contains(int x,int y) const { return region.contains(QPoint(x,y)); }
signals:
    void anchorChanged();
    void islandsChanged();
    void enabledChanged();
    void activeChanged();
    void regionChanged();
private:
    QPointer<QQuickItem> root;
    QList<QPointer<QQuickItem>> items;
    QList<QMetaObject::Connection> connections;
    QPointer<QQuickWindow> claimed;
    static inline QHash<QQuickWindow*,BlurRegion*> owner;
    QRegion region, sent;
    bool allowed=false,on=false;
    int pixels=0,rects=0;
    QTimer timer;
    void schedule() { if(!timer.isActive())timer.start(); }
    void setActive(bool value) {if(on==value)return;on=value;emit activeChanged();}
    void release() {
        if(claimed && owner.value(claimed)==this) {
            if(claimed->handle()) KWindowEffects::enableBlurBehind(claimed,false);
            owner.remove(claimed);
        }
        claimed=nullptr;sent=QRegion();setActive(false);
    }
    void reconnect() {
        for(auto c:connections) disconnect(c);
        connections.clear();
        QSet<QQuickItem*> observed;
        auto observe=[&](QQuickItem *item) {
            for(;item;item=item->parentItem()) {
                if(observed.contains(item))break;
                observed.insert(item);
                connections << connect(item,&QQuickItem::xChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::yChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::widthChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::heightChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::visibleChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::rotationChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::scaleChanged,this,&BlurRegion::schedule)
                            << connect(item,&QQuickItem::parentChanged,this,[this]{QTimer::singleShot(0,this,[this]{reconnect();schedule();});})
                            << connect(item,&QQuickItem::windowChanged,this,[this]{release();QTimer::singleShot(0,this,[this]{reconnect();schedule();});})
                            << connect(item,&QObject::destroyed,this,[this]{QTimer::singleShot(0,this,[this]{reconnect();schedule();});});
            }
        };
        observe(root);
        for(auto item:items)if(item)observe(item);
        if(root && root->window()) {
            auto *w=root->window();
            connections << connect(w,&QWindow::visibleChanged,this,&BlurRegion::schedule)
                        << connect(w,&QWindow::widthChanged,this,&BlurRegion::schedule)
                        << connect(w,&QWindow::heightChanged,this,&BlurRegion::schedule)
                        << connect(w,&QObject::destroyed,this,[this,w]{owner.remove(w);claimed=nullptr;sent=QRegion();setActive(false);});
        }
    }
    static QRegion shape(QQuickItem *item, qreal radius) {
        if(!item || item->width()<=0 || item->height()<=0 || !item->isVisible())return {};
        const auto bounds=item->boundingRect();
        if(bounds.width()>32768 || bounds.height()>32768)return {};
        QPainterPath path;
        radius=qBound(qreal(0),radius,qMin(bounds.width(),bounds.height())/2);
        if(radius>0)path.addRoundedRect(bounds,radius,radius);
        else path.addRect(bounds);
        QPolygonF polygon;
        for(auto p:path.toFillPolygon()) polygon << item->mapToScene(p);
        return QRegion(polygon.toPolygon());
    }
    void refresh() {
        auto *w=root?root->window():nullptr;
        if(claimed && claimed!=w)release();
        QRegion next;
        if(allowed && root && root->isVisible() && w && w->isVisible()) {
            for(auto item:items) {
                if(!item || item->window()!=w || (item!=root && !root->isAncestorOf(item)))continue;
                if(!item->isVisible())continue;
                auto part=shape(item,item->property("radius").toReal());
                for(auto *ancestor=item->parentItem();ancestor && !part.isEmpty();ancestor=ancestor->parentItem()) {
                    if(ancestor->clip())part&=shape(ancestor,0);
                }
                next|=part;
            }
            next &= QRegion(QRect(0,0,w->width(),w->height()));
        }
        if(region!=next) {
            region=next;
            pixels=0;rects=region.rectCount();
            for(auto rect:region) pixels+=rect.width()*rect.height();
            emit regionChanged();
        }
        // Never send an empty region with enable=true: KDE interprets it as entire-window blur.
        if(!allowed || !w || !w->handle() || next.isEmpty() || !KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind)) {
            release();return;
        }
        if(owner.contains(w)&&owner.value(w)!=this) {setActive(false);return;}
        if(claimed==w && sent==next && on)return;
        owner.insert(w,this);claimed=w;sent=next;
        KWindowEffects::enableBlurBehind(w,true,next);
        setActive(true);
    }
};
class BlurPlugin final:public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override { qmlRegisterType<BlurRegion>(uri,1,0,"BlurRegion"); }
};
#include "blurplugin.moc"
