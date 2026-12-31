// SPDX-License-Identifier: GPL-3.0-only
#include <QObject>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QElapsedTimer>
#include <QTimer>
#include <QUuid>
#include <QQmlExtensionPlugin>
#include <qqml.h>
class FocusEvidence:public QObject,protected QDBusContext {
 Q_OBJECT
 Q_CLASSINFO("D-Bus Interface","online.zombold.SmoothFocusEvidence")
 Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
 Q_PROPERTY(QString state READ state NOTIFY evidenceChanged)
 Q_PROPERTY(QString readiness READ readiness NOTIFY evidenceChanged)
public:
 explicit FocusEvidence(QObject *parent=nullptr):QObject(parent),bus(QDBusConnection::sessionBus()),watcher(this){
  expiry.setSingleShot(true);expiry.setTimerType(Qt::PreciseTimer);connect(&expiry,&QTimer::timeout,this,[this]{invalidate("stale",true);});
  watcher.setConnection(bus);watcher.setWatchMode(QDBusServiceWatcher::WatchForOwnerChange);
  connect(&watcher,&QDBusServiceWatcher::serviceOwnerChanged,this,[this](const QString&,const QString&,const QString&){if(on)refreshOwners();});
 }
 ~FocusEvidence() override{setEnabled(false);}
 bool enabled() const{return on;}
 QString state() const{return age.isValid()&&age.elapsed()<=1200?value:QStringLiteral("unknown");}
 QString readiness() const{return status==QStringLiteral("fresh")&&state()==QStringLiteral("unknown")?QStringLiteral("unknown"):status;}
 void setEnabled(bool enable){
  if(on==enable)return;on=enable;emit enabledChanged();
  if(!on){++generation;watcher.setWatchedServices({});if(registered){bus.unregisterObject(path);registered=false;}if(claim==this)claim=nullptr;kwin.clear();shell.clear();invalidate("disabled",false);return;}
  if(claim&&claim!=this){invalidate("unavailable",false);return;}
  claim=this;watcher.setWatchedServices({QStringLiteral("org.kde.KWin"),QStringLiteral("org.kde.plasmashell")});refreshOwners();
 }
Q_SIGNALS:
 void enabledChanged();void evidenceChanged();
public Q_SLOTS:
 Q_SCRIPTABLE QString Hello(){
  if(!trusted())return {};
  invalidate("waiting",false);nonce=QUuid::createUuid().toString(QUuid::Id128);return nonce;
 }
 Q_SCRIPTABLE bool Report(const QString &token,const QString &state){
  if(!trusted()||nonce.isEmpty()||token!=nonce)return false;
  if(state!="unknown"&&state!="normal"&&state!="desktop"&&state!="null-clear"&&state!="fullscreen")return false;
  const bool changed=value!=state||status!="fresh"||!age.isValid()||age.elapsed()>1200;
  value=state;status="fresh";age.start();expiry.start(1200);if(changed)emit evidenceChanged();return true;
 }
private:
 const QString path=QStringLiteral("/SmoothFocusEvidence");
 QDBusConnection bus;QDBusServiceWatcher watcher;QElapsedTimer age;QTimer expiry;
 QString kwin,shell,nonce,value="unknown",status="disabled";bool on=false,registered=false;
 quint64 generation=0;static inline FocusEvidence *claim=nullptr;
 bool trusted() const{return on&&registered&&claim==this&&!kwin.isEmpty()&&shell==bus.baseService()&&calledFromDBus()&&message().service()==kwin;}
 void invalidate(const QString &why,bool preserveNonce){
  expiry.stop();age.invalidate();value="unknown";status=why;if(!preserveNonce)nonce.clear();emit evidenceChanged();
 }
 void refreshOwners(){
  const quint64 token=++generation;kwin.clear();shell.clear();if(registered){bus.unregisterObject(path);registered=false;}invalidate("waiting",false);
  if(!on||claim!=this||!bus.isConnected()){invalidate("unavailable",false);return;}
  auto get=[this,token](const QString &name,bool compositor){
   QDBusMessage msg=QDBusMessage::createMethodCall("org.freedesktop.DBus","/org/freedesktop/DBus","org.freedesktop.DBus","GetNameOwner");msg<<name;
   auto *pending=new QDBusPendingCallWatcher(bus.asyncCall(msg,1200),this);
   connect(pending,&QDBusPendingCallWatcher::finished,this,[this,token,compositor](QDBusPendingCallWatcher *w){
    const QDBusPendingReply<QString> reply=*w;w->deleteLater();if(token!=generation||!on)return;
    if(reply.isError()||!reply.value().startsWith(':')){invalidate("unavailable",false);return;}
    if(compositor)kwin=reply.value();else shell=reply.value();
    if(kwin.isEmpty()||shell.isEmpty())return;
    if(shell!=bus.baseService()){invalidate("unavailable",false);return;}
    registered=bus.registerObject(path,this,QDBusConnection::ExportScriptableSlots);
    invalidate(registered?"waiting":"unavailable",false);
   });
  };get(QStringLiteral("org.kde.KWin"),true);get(QStringLiteral("org.kde.plasmashell"),false);
 }
};
class FocusPlugin final:public QQmlExtensionPlugin {
 Q_OBJECT
 Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:void registerTypes(const char *uri) override{qmlRegisterType<FocusEvidence>(uri,1,0,"FocusEvidence");}
};
#include "focusplugin.moc"
