#include "panelpresence.h"
#include <QQmlExtensionPlugin>
#include <qqml.h>
class PresencePlugin final:public QQmlExtensionPlugin{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char* uri) override{qmlRegisterType<PanelPresence>(uri,1,0,"PanelPresence");}
};
#include "presenceplugin.moc"
