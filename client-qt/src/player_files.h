#pragma once
#include <QUrl>

namespace sidera {
QString playerFileBaseName(QString name, const QString& extension);
bool writeNewPlayerFile(const QUrl& target, const QByteArray& bytes);
inline QString replayBaseName(const QString& name) { return playerFileBaseName(name, name.endsWith(".syrp",Qt::CaseInsensitive)?".syrp":".yrp"); }
inline bool writeNewReplay(const QUrl& target, const QByteArray& bytes) { return writeNewPlayerFile(target, bytes); }
bool inPlayerDirectory(const QString& directory, const QUrl& file);
// 仅独立资源模式传入目录。返回下一次编辑或打开应使用的本地路径。
QUrl keepPlayerFile(const QString& directory, const QUrl& source, const QString& suffix, QString& error,
                    const QByteArray& expectedHash = {});
}
