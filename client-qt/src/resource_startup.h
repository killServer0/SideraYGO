#pragma once
#include <QString>
#include <functional>
class QGuiApplication;
class QQuickWindow;
namespace sidera {
class ResourceUpdate;
struct ResourceStartup {
    QString root;
    bool checkAfterFirstFrame = false;
};
ResourceStartup prepareResources(QGuiApplication& app, const QString& home, bool headless, bool offline,
                                 bool repair = false, ResourceUpdate* updater = nullptr);
void afterFirstFrame(QQuickWindow& window, std::function<void()> action);
int resourceStartupSmoke(QGuiApplication& app,const QString& capture);
}
