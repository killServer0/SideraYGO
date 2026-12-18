#include "side_room.h"
#include "card_tone_provider.h"
#include "resource_update.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSettings>
#include <QTemporaryDir>

using namespace sidera;

int main(int argc, char **argv) {
    QGuiApplication app(argc,argv);
    const bool check=app.arguments().contains("--check");
    if(check && (app.platformName()!="offscreen" || qgetenv("QT_QUICK_BACKEND")!="software"))return 2;
    QTemporaryDir profile;
    if(!profile.isValid())return 2;
    app.setOrganizationName("SRDS.Tests");
    app.setApplicationName("SideraSideLab");
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,profile.path());
    QQuickStyle::setStyle("Basic");

    QDir repo(app.applicationDirPath());
    if(!repo.cd("../.."))return 2;
    const auto home=repo.filePath("build/sideraygo-portable/resources");
    QString root,extra,scripts;
    if(!check || app.arguments().contains("--snapshot")) {
        try {
            root=activeResourceRoot(home);
            extra=activeSuperPreRoot(home);
            scripts=replayScriptRoot(home);
        } catch(const std::exception&) {root.clear();}
    }
    if(root.isEmpty()) {
        root=repo.filePath("build/dev-data");
        extra.clear();
        scripts.clear();
    }
    ClientController client;
    client.setManagedUserRoot(profile.path());
    if(!client.loadResources(QUrl::fromLocalFile(root),extra,scripts)) {
        qCritical("Side Lab: missing card database");
        return 3;
    }
    client.duelSession().setProbeDataRoot({});
    client.enableHome();
    SideRoom room(client,root,extra,scripts,profile.path());
    QQmlApplicationEngine engine;
    engine.addImageProvider("cardtone",new CardToneProvider);
    auto *context=engine.rootContext();
    context->setContextProperty("client",&client);
    context->setContextProperty("lab",&room);
    context->setContextProperty("labCheck",check);
    context->setContextProperty("deckFolder",QUrl::fromLocalFile(home+"/user/deck"));
    context->setContextProperty("replayFolder",QUrl::fromLocalFile(home+"/user/replay"));
    engine.load(QUrl::fromLocalFile(repo.filePath("tools/side-lab/SideLab.qml")));
    if(engine.rootObjects().isEmpty())return 4;
    if(check) {
        auto *window=qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        return checkSideLab(window,room,client,QDir(repo.filePath("build/dev-data")))?0:5;
    }
    return app.exec();
}
