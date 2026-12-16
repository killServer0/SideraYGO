#include "player_files.h"
#include "resource_update.h"
#include <QDateTime>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QTemporaryFile>
#include <QRegularExpression>

namespace sidera {
QString playerFileBaseName(QString name, const QString& extension) {
    name=name.trimmed();
    if(name.endsWith(extension,Qt::CaseInsensitive))name.chop(extension.size());
    name=name.trimmed();
    static const QRegularExpression forbidden(R"([\\/:*?"<>|\x00-\x1f])");
    static const QRegularExpression device(R"(^(?:con|prn|aux|nul|com[1-9]|lpt[1-9]) *(?:\.|$))",
                                           QRegularExpression::CaseInsensitiveOption);
    if(name.isEmpty() || name.startsWith('.') || name.endsWith('.') || name.contains(forbidden) || name.contains(device))
        return {};
    return name;
}

bool writeNewPlayerFile(const QUrl& target, const QByteArray& bytes) {
    if(!target.isLocalFile() || bytes.isEmpty())return false;
    const QFileInfo info(target.toLocalFile());
    if(info.exists() || info.isSymLink() || info.isJunction())return false;
    // 先在同一目录完整写入，最后改名。即使重名检查后又出现同名文件也不覆盖。
    QTemporaryFile temp(info.dir().filePath(".player-XXXXXX"));
    if(!temp.open() || temp.write(bytes)!=bytes.size() || !temp.flush() || !temp.rename(info.filePath()))return false;
    temp.setAutoRemove(false);
    return true;
}

bool inPlayerDirectory(const QString& directory, const QUrl& file) {
    if (!file.isLocalFile() || directory.isEmpty()) return false;
    const auto path = QDir::cleanPath(file.toLocalFile());
    const auto relative = QDir(directory).relativeFilePath(path);
    if (QDir::isAbsolutePath(relative) || relative == ".." || relative.startsWith("../")) return false;
    const auto actual = QFileInfo(path).canonicalFilePath();
    const auto root = QFileInfo(directory).canonicalFilePath();
    if (actual.isEmpty() || root.isEmpty()) return false;
    const auto resolved = QDir(root).relativeFilePath(actual);
    return !QDir::isAbsolutePath(resolved) && resolved != ".." && !resolved.startsWith("../");
}

QUrl keepPlayerFile(const QString& directory, const QUrl& source, const QString& suffix, QString& error,
                    const QByteArray& expectedHash) {
    if (directory.isEmpty()) return source;
    const QFileInfo info(source.toLocalFile());
    const bool hasSuffix = info.suffix().compare(suffix, Qt::CaseInsensitive) == 0;
    if (hasSuffix && inPlayerDirectory(directory, source)) return source;

    auto fail = [&error](const QString& reason) {
        error = QStringLiteral("无法将文件留存在本地数据目录：%1").arg(reason);
        return QUrl();
    };
    try { validateResourceLocation(directory); }
    catch (const std::exception& e) { return fail(QString::fromUtf8(e.what())); }
    const QDir folder(directory);
    if (!QDir().mkpath(directory)) return fail(QStringLiteral("目录不可写"));
    QFile input(info.absoluteFilePath());
    const int limit = suffix == "ydk" ? 65536 : 2 * 1024 * 1024;
    if (!source.isLocalFile() || !info.isFile() || !input.open(QIODevice::ReadOnly))
        return fail(QStringLiteral("源文件无法读取"));
    const auto bytes = input.read(limit + 1);
    if (bytes.size() > limit || bytes.size() != info.size() || input.error() != QFile::NoError)
        return fail(QStringLiteral("源文件过大或读取不完整"));

    if (!expectedHash.isEmpty() && QCryptographicHash::hash(bytes,QCryptographicHash::Sha256)!=expectedHash)
        return fail(QStringLiteral("源文件已变动"));

    const auto base = hasSuffix ? info.completeBaseName() : info.fileName();
    QString target;
    for (int index = 1; ; ++index) {
        const auto number = index == 1 ? QString() : QStringLiteral(" (%1)").arg(index);
        target = folder.filePath(base + number + "." + suffix);
        const QFileInfo existing(target);
        if (existing.isSymLink() || existing.isJunction()) continue;
        if (!existing.exists()) break;
        QFile file(target);
        if (existing.isFile() && existing.size() == bytes.size() && file.open(QIODevice::ReadOnly)
            && file.read(limit + 1) == bytes && file.error() == QFile::NoError)
            return QUrl::fromLocalFile(target);
    }
    // 临时文件在同一目录，rename 不覆盖已有文件。保留原修改时间供禁限表和录像排序使用。
    QTemporaryFile copy(folder.filePath(".import-XXXXXX"));
    if (!copy.open() || copy.write(bytes) != bytes.size() || !copy.flush()) return fail(copy.errorString());
    copy.setFileTime(info.lastModified(), QFileDevice::FileModificationTime);
    if (!copy.rename(target)) return fail(copy.errorString());
    copy.setAutoRemove(false);
    return QUrl::fromLocalFile(target);
}
}
