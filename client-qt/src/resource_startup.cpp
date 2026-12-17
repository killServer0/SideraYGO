#include "resource_startup.h"
#include "resource_update.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QEventLoop>
#include <QTimer>
#include <QImage>
#include <QDebug>

namespace sidera {
void afterFirstFrame(QQuickWindow& window, std::function<void()> action) {
    // 渲染线程只发信号，首帧交付后在界面线程调度一次后台任务。
    QObject::connect(&window, &QQuickWindow::frameSwapped, &window, std::move(action),
                     Qt::ConnectionType(Qt::QueuedConnection | Qt::SingleShotConnection));
}

ResourceStartup prepareResources(QGuiApplication& app,const QString& home,bool headless,bool offline,bool repair,ResourceUpdate* updater) {
    QString existing;
    try { if(!activeSuperPreRoot(home).isEmpty())existing=activeResourceRoot(home); }
    catch(const std::exception& e){qWarning("%s",e.what());return {};}
    if(offline){if(existing.isEmpty())qWarning("尚未下载资源，无法离线启动。");return {existing};}
    if (!headless && !existing.isEmpty()) return {existing, true};
    ResourceUpdate defaultUpdate(home,repair);auto& update=updater?*updater:defaultUpdate;QEventLoop loop;QString result;
    QQmlApplicationEngine engine;QObject* window=nullptr;
    const bool quitOnClose=app.quitOnLastWindowClosed();app.setQuitOnLastWindowClosed(false);
    if(!headless){
        engine.loadFromModule("Sidera.Client","ResourceStartup");
        if(engine.rootObjects().isEmpty()){app.setQuitOnLastWindowClosed(quitOnClose);return {};}
        window=engine.rootObjects().first();
        QObject::connect(&update,&ResourceUpdate::packState,window,[window](int current,int completed){
            window->setProperty("currentPack",current);
            window->setProperty("completedPacks",completed);
        });
        QObject::connect(&update,&ResourceUpdate::waitingForPackage,window,[window](const QString& label){
            window->setProperty("waitingPack",label);
        });
        QObject::connect(window,SIGNAL(retryRequested()),&update,SLOT(start()));
        QObject::connect(window,SIGNAL(quitRequested()),&loop,SLOT(quit()));
    }
    QObject::connect(&update,&ResourceUpdate::started,&loop,[&]{if(window){window->setProperty("currentPack",0);window->setProperty("completedPacks",0);window->setProperty("failed",false);window->setProperty("fraction",-1.0);window->setProperty("statusText",QStringLiteral("正在检查资源…"));}});
    QObject::connect(&update,&ResourceUpdate::progress,&loop,[&](const QString& text,double fraction){
        if(window){window->setProperty("waitingPack","");window->setProperty("statusText",text);window->setProperty("fraction",fraction);}else if(fraction<0 || fraction==1)qInfo().noquote()<<text;
    });
    QObject::connect(&update,&QThread::finished,&loop,[&]{
        if(update.succeeded){result=update.resultRoot;loop.quit();}
        else if(headless){qWarning().noquote()<<update.error;loop.quit();}
        else{qWarning().noquote()<<update.error;window->setProperty("waitingPack","");window->setProperty("failed",true);window->setProperty("statusText",update.error);}
    });
    update.start();
    loop.exec();
    update.requestInterruption();
    update.wait();
    app.setQuitOnLastWindowClosed(quitOnClose);
    return {result, !headless && !result.isEmpty() && update.deferredBaseCheck};
}
int resourceStartupSmoke(QGuiApplication& app,const QString& capture) {
    QQmlApplicationEngine engine;engine.loadFromModule("Sidera.Client","ResourceStartup");
    if(engine.rootObjects().isEmpty())return 2;
    auto window=qobject_cast<QQuickWindow*>(engine.rootObjects().first());if(!window)return 2;
    window->setProperty("currentPack",2);window->setProperty("completedPacks",1);
    window->setProperty("statusText",QStringLiteral("正在下载超先行卡包  8.7 / 19.1 MB"));window->setProperty("fraction",0.454);
    QTimer::singleShot(500,&app,[&]{const auto image=window->grabWindow();app.exit(!image.isNull() && (capture.isEmpty() || image.save(capture))?0:2);});
    return app.exec();
}
}
