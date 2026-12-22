#pragma once
#include <QProcess>
#include <QElapsedTimer>

namespace sidera {
class ClientRelease final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(bool enabled READ enabled NOTIFY changed)
    Q_PROPERTY(QString checkResult READ checkResult NOTIFY changed)
    Q_PROPERTY(int build READ build NOTIFY changed)
public:
    ClientRelease();
    void check();
    bool enabled() const { return !helper_.program().isEmpty(); }
    QString checkResult() const { return checkResult_; }
    Q_INVOKABLE void checkNow();
    void checkAfterEngineFailure();
    QString phase() const { return phase_; }
    int build() const { return build_; }
    Q_INVOKABLE void install();
    Q_INVOKABLE void dismiss();
    Q_INVOKABLE void restart();
    bool restartRequested() const { return restart_; }
    bool launchUpdated() const;
signals:
    void changed();
private:
    void run(bool checkOnly);
    void setPhase(const QString& phase);
    void completed(bool successful);
    QProcess helper_;
    QString phase_,checkResult_;
    QElapsedTimer failureCheck_;
    int build_ = 0;
    bool restart_ = false;
};
}
