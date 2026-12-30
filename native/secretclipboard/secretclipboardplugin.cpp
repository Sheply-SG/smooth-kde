// SPDX-License-Identifier: GPL-3.0-only
#include <QClipboard>
#include <QGuiApplication>
#include <QMimeData>
#include <QPointer>
#include <QQmlExtensionPlugin>
#include <QWindow>
#include <qqml.h>

// Only the explicit selected-row OTP action calls this object. No polling,
// clipboard reads of another owner, clipboard-history calls, or persistence.
class SecretClipboard : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    explicit SecretClipboard(QObject *parent = nullptr):QObject(parent) {}
    bool available() const {
        const auto platform=QGuiApplication::platformName();
        return (platform==QStringLiteral("xcb")||platform.startsWith(QStringLiteral("wayland")))&&QGuiApplication::clipboard();
    }
    Q_INVOKABLE bool copyCode(const QString &code) {
        if(!available()||!QGuiApplication::focusWindow()||code.size()<4||code.size()>8)return false;
        bool hasDigit=false,hasLetter=false;
        for(const auto ch:code){const ushort v=ch.unicode();if(v>='0'&&v<='9')hasDigit=true;else if(v>='A'&&v<='Z')hasLetter=true;else return false;}
        if(!hasDigit||(hasLetter&&code.size()<6))return false;
        auto *clipboard=QGuiApplication::clipboard();
        auto *mime=new QMimeData;
        mime->setText(code);
        // Exact KDE 6.7 hint: Klipper skips insertion. This is not a universal
        // prohibition on sharing; KDE Connect/other sync applications may share.
        mime->setData(QStringLiteral("x-kde-passwordManagerHint"),QByteArrayLiteral("secret"));
        QPointer<QMimeData> owned(mime);
        clipboard->setMimeData(mime,QClipboard::Clipboard);
        // Check our own Qt clipboard source only, not somebody else's text.
        // If ownership cannot be confirmed, fail closed without a fallback.
        return owned&&clipboard->ownsClipboard()&&clipboard->mimeData(QClipboard::Clipboard)==owned.data();
    }
};
class SecretClipboardPlugin final : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {qmlRegisterType<SecretClipboard>(uri,1,0,"SecretClipboard");}
};
#include "secretclipboardplugin.moc"
