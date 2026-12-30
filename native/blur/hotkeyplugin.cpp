#include <QObject>
#include <QAction>
#include <QKeySequence>
#include <QStringList>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QQmlExtensionPlugin>
#include <qqml.h>
#include <KGlobalAccel>
#include <KGlobalShortcutInfo>

class SmoothHotkeys : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QStringList registered READ registered NOTIFY statusChanged)
    Q_PROPERTY(QStringList unavailable READ unavailable NOTIFY statusChanged)
    Q_PROPERTY(QStringList requested READ requested CONSTANT)
public:
    explicit SmoothHotkeys(QObject *parent=nullptr):QObject(parent){}
    ~SmoothHotkeys() override { release(); }
    bool enabled() const{return on;}
    QStringList registered() const{return accepted;}
    QStringList unavailable() const{return declined;}
    QStringList requested() const {QStringList result; for(auto s:bindings())result << s.first; return result;}
    void setEnabled(bool value) {
        if(value==on)return;
        on=value;
        if(value) acquire(); else release();
        emit enabledChanged();
    }
signals:
    void enabledChanged();
    void statusChanged();
    void invoked(QString action);
private:
    static inline SmoothHotkeys *owner=nullptr;
    static constexpr auto component="org.zombold.smooth.kde.hotkeys";
    bool on=false;
    QList<QAction*> actions;
    QStringList accepted,declined;
    using Binding=QPair<QString,QString>;
    QList<Binding> bindings() const {
        QList<Binding> result={{"Meta+A","quick"},{"Meta+N","notifications"},{"Meta+V","clipboard"},{"Meta+B","tray"},{"Meta+Ctrl+V","sound"},{"Meta+X","system"}};
        for(int i=1;i<=9;++i) {
            result.append(Binding{QString("Meta+%1").arg(i),QString("task-%1").arg(i)});
            result.append(Binding{QString("Meta+Shift+%1").arg(i),QString("task-new-%1").arg(i)});
        }
        return result;
    }
    void acquire() {
        accepted.clear();declined.clear();
        // Never start or change a desktop shortcut service from the optional bridge.
        auto *bus=QDBusConnection::sessionBus().interface();
        QDBusReply<bool> service;
        if(bus)service=bus->isServiceRegistered(QStringLiteral("org.kde.kglobalaccel"));
        if(!bus || !service.isValid() || !service.value() || (owner && owner!=this) || KGlobalAccel::isComponentActive(QString::fromLatin1(component))) {
            declined=requested();emit statusChanged();return;
        }
        owner=this;
        for(auto binding:bindings()) {
            QKeySequence seq=QKeySequence::fromString(binding.first,QKeySequence::PortableText);
            if(seq.isEmpty() || !KGlobalAccel::isGlobalShortcutAvailable(seq) ||
              !KGlobalAccel::globalShortcutsByKey(seq,KGlobalAccel::Equal).isEmpty() ||
              !KGlobalAccel::globalShortcutsByKey(seq,KGlobalAccel::Shadows).isEmpty() ||
              !KGlobalAccel::globalShortcutsByKey(seq,KGlobalAccel::Shadowed).isEmpty()) {
                declined<<binding.first;continue;
            }
            auto *action=new QAction(QStringLiteral("Smooth: ")+binding.second,this);
            action->setObjectName(QStringLiteral("smooth-kde-")+binding.second);
            action->setProperty("componentName",QString::fromLatin1(component));
            action->setProperty("componentDisplayName",QStringLiteral("Smooth KDE"));
            auto *manager=KGlobalAccel::self();
            // The component is new and uses explicit original bindings. NoAutoloading prevents
            // stale assignments from introducing another key; KDE itself rejects race conflicts.
            if(!manager->setShortcut(action,{seq},KGlobalAccel::NoAutoloading) ||
               !manager->shortcut(action).contains(seq)) {
                if(manager->hasShortcut(action))manager->removeAllShortcuts(action);
                delete action;declined<<binding.first;continue;
            }
            actions.append(action);accepted<<binding.first;
            connect(action,&QAction::triggered,this,[this,name=binding.second]{
                if(on)emit invoked(name);
            });
        }
        emit statusChanged();
    }
    void release() {
        if(owner==this) {
            for(auto *action:actions) {
                KGlobalAccel::self()->removeAllShortcuts(action);
                delete action;
            }
            owner=nullptr;
        }
        actions.clear();accepted.clear();declined.clear();emit statusChanged();
    }
};
class HotkeyPlugin final : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char* uri) override {qmlRegisterType<SmoothHotkeys>(uri,1,0,"SmoothHotkeys");}
};
#include "hotkeyplugin.moc"
