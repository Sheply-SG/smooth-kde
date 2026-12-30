#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QUrl>
#include <QTimer>
int main(int argc,char**argv){
QGuiApplication app(argc,argv);
QQmlApplicationEngine engine;
QObject::connect(&engine,&QQmlApplicationEngine::objectCreationFailed,&app,[]{QCoreApplication::exit(2);},Qt::QueuedConnection);
QObject::connect(&engine,&QQmlEngine::exit,&app,&QCoreApplication::exit);
engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
QTimer::singleShot(3000,&app,[]{QCoreApplication::exit(3);});
return app.exec();}
