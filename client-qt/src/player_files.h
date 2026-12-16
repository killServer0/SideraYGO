#pragma once
#include <QUrl>

namespace sidera {
QString replayBaseName(QString name);
bool writeNewReplay(const QUrl& target, const QByteArray& bytes);
bool inPlayerDirectory(const QString& directory, const QUrl& file);
// 仅独立资源模式传入目录。返回下一次编辑或打开应使用的本地路径。
QUrl keepPlayerFile(const QString& directory, const QUrl& source, const QString& suffix, QString& error,
                    const QByteArray& expectedHash = {});
}
