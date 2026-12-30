// SPDX-License-Identifier: GPL-3.0-only
// Only fixed dedicated user-created SmoothClipboard wallet, folder and entry.
// No wallet enumeration/default, password input, account scan, network, or automated unlock.
#include <KWallet>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QEventLoop>
#include <QTimer>
#include <QByteArray>
#include <QString>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <memory>
#include <optional>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cerrno>
#include <unistd.h>

namespace {
constexpr int Limit = 65536;
const QString WalletName=QStringLiteral("SmoothClipboard");
const QString FolderName=QStringLiteral("smooth-pins-v1");
const QString EntryName=QStringLiteral("pins-v1.json");
const QString Service=QStringLiteral("org.kde.kwalletd6");
using Wallet=KWallet::Wallet;
bool output(char code,const QByteArray &data={}) {
    if (::write(STDOUT_FILENO,&code,1)!=1) return false;
    qsizetype pos=0;
    while(pos<data.size()){
        const auto n=::write(STDOUT_FILENO,data.constData()+pos,static_cast<size_t>(data.size()-pos));
        if(n<0&&errno==EINTR) continue;
        if(n<=0) return false;
        pos+=n;
    }
    return true;
}
bool daemonRunning(){
    const auto connection=QDBusConnection::sessionBus();
    auto *iface=connection.interface();
    if(!iface) return false;
    // NameHasOwner only. Do not autostart wallet daemon or query other wallets.
    const QDBusReply<bool> r=iface->isServiceRegistered(Service);
    return r.isValid()&&r.value();
}
bool alreadyOpen(){
    return daemonRunning()&&Wallet::isEnabled()&&Wallet::isOpen(WalletName);
}
std::unique_ptr<Wallet> connectExplicitly(){
    if(!alreadyOpen())return {};
    // User must create and unlock this dedicated wallet in KWalletManager first.
    // App ACL can still prompt natively; no password is supplied or automated.
    std::unique_ptr<Wallet> w(Wallet::openWallet(WalletName,0,Wallet::Asynchronous));
    if(!w)return {};
    QEventLoop loop;
    QTimer timeout;
    timeout.setSingleShot(true);
    bool ok=false;
    QObject::connect(w.get(),&Wallet::walletOpened,&loop,[&](bool success){ok=success;loop.quit();});
    QObject::connect(w.get(),&Wallet::walletClosed,&loop,[&]{ok=false;loop.quit();});
    QObject::connect(&timeout,&QTimer::timeout,&loop,&QEventLoop::quit);
    timeout.start(15000);
    loop.exec();
    if(!ok||!w->isOpen()||w->walletName()!=WalletName||!alreadyOpen())return {};
    return w;
}
bool sameOpen(Wallet &w){return w.isOpen()&&w.walletName()==WalletName&&alreadyOpen();}
enum class ReadResult{Missing,Value,Error};
ReadResult readFixed(Wallet &w,QByteArray &data){
    if(!sameOpen(w))return ReadResult::Error;
    if(!w.hasFolder(FolderName))return sameOpen(w)&&Wallet::folderDoesNotExist(WalletName,FolderName)?ReadResult::Missing:ReadResult::Error;
    if(!w.setFolder(FolderName)||w.currentFolder()!=FolderName||!sameOpen(w))return ReadResult::Error;
    if(!w.hasEntry(EntryName))return sameOpen(w)&&Wallet::keyDoesNotExist(WalletName,FolderName,EntryName)?ReadResult::Missing:ReadResult::Error;
    if(w.entryType(EntryName)!=Wallet::Stream)return ReadResult::Error;
    if(w.readEntry(EntryName,data)!=0||data.size()>Limit||!sameOpen(w)){data.fill(0);data.clear();return ReadResult::Error;}
    return ReadResult::Value;
}
std::optional<QByteArray> inputBounded(){
    QByteArray data;
    char chunk[4096];
    while(true){
        const auto n=::read(STDIN_FILENO,chunk,sizeof(chunk));
        if(n<0&&errno==EINTR)continue;
        if(n<0)return std::nullopt;
        if(n==0)break;
        if(data.size()+n>2*Limit+8)return std::nullopt;
        data.append(chunk,n);
    }
    return data;
}
std::optional<uint32_t> number(const QByteArray &d,int offset){
    if(offset<0||d.size()-offset<4)return {};
    uint32_t v=0;
    for(int i=0;i<4;i++)v=(v<<8)|static_cast<unsigned char>(d[offset+i]);
    return v;
}
struct Cas{bool missing=false;QByteArray expected;QByteArray replacement;};
// Structural guard. The Rust caller separately applies the complete existing pin privacy policy.
bool schemaOk(const QByteArray &data){
    if(data.isEmpty()||data.size()>Limit)return false;
    QJsonParseError err;
    const auto doc=QJsonDocument::fromJson(data,&err);
    if(err.error!=QJsonParseError::NoError||!doc.isObject())return false;
    const auto obj=doc.object();
    if(obj.size()!=2||obj.value(QStringLiteral("format")).toString()!=QStringLiteral("smooth-pins-1")||!obj.value(QStringLiteral("items")).isArray())return false;
    const auto rows=obj.value(QStringLiteral("items")).toArray();
    if(rows.isEmpty()||rows.size()>20)return false;
    for(const auto &row:rows){if(!row.isString()||row.toString().toUtf8().size()>4096)return false;}
    return true;
}
std::optional<Cas> parseCas(const QByteArray &data,bool remove){
    const auto size=number(data,0);if(!size)return {};
    Cas result;result.missing=*size==0xffffffffu;
    if(!result.missing&&*size>Limit)return {};
    int offset=4;
    if(!result.missing){
        if(data.size()-offset<static_cast<int>(*size))return {};
        result.expected=data.mid(offset,*size);offset+=*size;
    }
    if(remove)return (!result.missing&&data.size()==offset)?std::optional<Cas>(result):std::nullopt;
    const auto nextSize=number(data,offset);
    if(!nextSize||*nextSize==0||*nextSize>Limit||data.size()-offset-4!=*nextSize)return {};
    result.replacement=data.mid(offset+4,*nextSize);
    if(!schemaOk(result.replacement))return {};
    return result;
}
int operation(const QByteArray &action){
    if(action=="--status")return output(alreadyOpen()?'O':'L')?0:1;
    const bool read=action=="--read",remove=action=="--compare-remove",write=action=="--compare-write";
    if(!read&&!remove&&!write)return output('E')?0:1;
    std::optional<Cas> cas;
    if(!read){
        auto raw=inputBounded();if(!raw)return output('E')?0:1;
        cas=parseCas(*raw,remove);raw->fill(0);
        if(!cas)return output('E')?0:1;
    }
    auto wallet=connectExplicitly();
    if(!wallet)return output('L')?0:1;
    QByteArray current;
    const auto existing=readFixed(*wallet,current);
    if(existing==ReadResult::Error)return output('E')?0:1;
    if(read){
        const bool ok=existing==ReadResult::Missing?output('M'):output('V',current);
        current.fill(0);return ok?0:1;
    }
    const bool match=cas->missing?existing==ReadResult::Missing:existing==ReadResult::Value&&cas->expected==current;
    current.fill(0);cas->expected.fill(0);
    if(!match||!sameOpen(*wallet))return output('C')?0:1;
    if(remove){
        if(wallet->currentFolder()!=FolderName||!wallet->hasEntry(EntryName)||!sameOpen(*wallet))return output('C')?0:1;
        const bool ok=wallet->removeEntry(EntryName)==0&&wallet->sync()==0&&sameOpen(*wallet)&&!wallet->hasEntry(EntryName);
        return output(ok?'O':'E')?0:1;
    }
    if(!wallet->hasFolder(FolderName)&&(!cas->missing||!sameOpen(*wallet)||!wallet->createFolder(FolderName)))return output('E')?0:1;
    if(!wallet->setFolder(FolderName)||wallet->currentFolder()!=FolderName||!sameOpen(*wallet))return output('E')?0:1;
    // CAS comparison and readback are scoped to one fixed Stream entry.
    bool ok=wallet->writeEntry(EntryName,cas->replacement,Wallet::Stream)==0&&wallet->sync()==0&&sameOpen(*wallet);
    QByteArray verify;
    ok=ok&&readFixed(*wallet,verify)==ReadResult::Value&&verify==cas->replacement;
    verify.fill(0);cas->replacement.fill(0);
    return output(ok?'O':'E')?0:1;
}
}
int main(int argc,char **argv){
    if(argc!=2)return 2;
    const QByteArray action(argv[1]);
    if(action=="--selftest-protocol"){
        // Synthetic framing and payload only; no application, D-Bus or wallet initialization.
        const QByteArray good=R"({"format":"smooth-pins-1","items":["synthetic fixture phrase"]})";
        QByteArray f(4,char(0xff)); uint32_t n=good.size();
        for(int i=3;i>=0;i--)f.append(char((n>>(i*8))&0xff));f.append(good);
        const auto parsed=parseCas(f,false);
        if(!parsed||!parsed->missing||parsed->replacement!=good||parseCas(f,true)||schemaOk(QByteArray("bad"))||schemaOk(QByteArray(Limit+1,'x')))return 1;
        std::fputs("SMOOTH-KWALLET-PROTOCOL-OK\n",stdout);return 0;
    }
    if(action=="--protocol-version"){
        std::fputs("SMOOTH-KWALLET-1\n",stdout);
        return 0; // guaranteed not to initialize Qt/DBus/KWallet
    }
    if(action!="--status"&&action!="--read"&&action!="--compare-remove"&&action!="--compare-write")return 2;
    if(action=="--status"){
        QCoreApplication app(argc,argv);app.setApplicationName(QStringLiteral("smooth-kwallet-helper"));
        return operation(action);
    }
    QGuiApplication app(argc,argv);
    app.setApplicationName(QStringLiteral("smooth-kwallet-helper"));
    return operation(action);
}
