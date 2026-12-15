#pragma once
#include <QJsonObject>
#include <QProcess>
#include <QTemporaryDir>
#include <QTimer>
#include <functional>

namespace sidera {
// 练习专用。每次试选从同一个快照启动，独立进程只向自己的临时目录写入。
class PracticeProbe final : public QObject {
public:
    using Result = std::function<void(const QList<QByteArray>&)>;
    PracticeProbe(const QString& engine,const QString& root,QObject* parent,const QString& superPre={});
    ~PracticeProbe() override;
    static QByteArray question(const QByteArray& cache);
    bool start(const QByteArray& question,const QString& input,Result done);
private:
    void next();
    void finish();
    QTemporaryDir dir_;
    QProcess process_;
    QTimer timer_;
    QJsonObject input_;
    QByteArray question_;
    QList<QByteArray> sums_;
    Result done_;
};
}
