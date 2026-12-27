#pragma once
#include <QByteArray>
#include <QJsonObject>
#include <QTemporaryDir>
#include <memory>

namespace sidera::replayScripts {
inline constexpr char procedurePath[]="expansions/script/procedure.lua";
inline constexpr char procedureHash[]="c93d986143db7f183ce166171a9b32400243288a953fd3b4f7b9adec8ba72446";
inline constexpr int maxVersions=6;

QString procedureFile(const QString& home);
bool hasProcedure(const QString& home);
QString managedHome(const QString& base,const QString& extra);
// 只在真正切换已安装资源时归档；返回与新快照一起原子发布的索引。
QJsonObject preserve(const QString& home,const QString& base,const QString& extra,
                     const QByteArray& nextBase,const QByteArray& nextExtra);

// 旧脚本只进入本次回放的私有目录。接管仍持有该目录，不依赖此后切换的资源。
using Overlay=std::shared_ptr<QTemporaryDir>;
QList<Overlay> prepare(const QString& base,const QString& extra,const QString& legacy);
}
