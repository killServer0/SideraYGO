#pragma once
#include <QString>
#include <functional>
class QGuiApplication;
class QLockFile;
class QQuickWindow;
namespace sidera {
class ResourceUpdate;
struct ResourceStartup {
    QString root;
    bool checkAfterFirstFrame = false;
    QString error;
};
QString lockResourceHome(const QString& home, QLockFile& lock);
void showStartupError(const QString& message);
ResourceStartup prepareResources(QGuiApplication& app, const QString& home, bool headless, bool offline,
                                 bool repair = false, ResourceUpdate* updater = nullptr);
void afterFirstFrame(QQuickWindow& window, std::function<void()> action);
int resourceStartupSmoke(QGuiApplication& app,const QString& capture);
}
