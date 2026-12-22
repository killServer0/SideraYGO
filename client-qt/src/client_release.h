#pragma once
#include <QProcess>

namespace sidera {
class ClientRelease final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(int build READ build NOTIFY changed)
public:
    ClientRelease();
    void check();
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
    QString phase_;
    int build_ = 0;
    bool restart_ = false;
};
}
