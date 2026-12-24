#pragma once
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <QThreadPool>
#include <QFutureWatcher>
#include <QPointer>
#include <atomic>
#include <functional>
#include <memory>

namespace sidera {

// 概率工具：与对局状态机无关的纯本地计算模块。内部使用大整数做精确组合枚举，
// 蒙特卡洛与瑞士轮模拟在后台线程执行，进度经由 progressChanged 回传。
class ProbabilityTool final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(int progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(QString recordsFile READ recordsFile NOTIFY recordsFileChanged)
public:
    explicit ProbabilityTool(QObject* parent=nullptr);
    ~ProbabilityTool() override;
    bool busy() const { return busy_.load(); }
    int progress() const { return progress_.load(); }
    QString recordsFile() const { return recordsFile_; }
    void setRecordsFile(const QString& path);

    // 卡位数据：QML 传入 [{name, count}, ...]；名称为空表示未命名卡位。
    Q_INVOKABLE QVariantMap calculateExact(const QVariantList& slotList, int draws, const QString& condition,
        const QVariantMap& builderTree, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot);
    Q_INVOKABLE QVariantMap calculateMonteCarlo(const QVariantList& slotList, int draws, const QString& condition,
        const QVariantMap& builderTree, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot,
        int simulations);
    Q_INVOKABLE QVariantMap calculateFlip(int total, int countA, int countB, int draws, int flipX) const;
    Q_INVOKABLE QVariantMap analyzeHandRateSingle(int total, int draws, double targetPercent) const;
    Q_INVOKABLE QVariantMap analyzeHandRateCombo(const QVariantList& rows, int total, int draws,
        double targetPercent, bool linked, int targetRow) const;
    Q_INVOKABLE QVariantMap compareSide(const QVariantList& mainSlots, const QVariantList& sideSlots,
        const QString& condition, int draws, const QString& swapInName, int swapInCount,
        const QString& swapOutName, int swapOutCount) const;
    Q_INVOKABLE QVariantMap previewCondition(const QVariantList& slotList, const QString& condition) const;
    Q_INVOKABLE QVariantMap runCutline(int players, int rounds, int cuts, double drawPercent, bool drawScores,
        int highPlayers, int lowPlayers, bool lastRoundDraw, bool precise);
    Q_INVOKABLE QVariantMap runDesires(const QVariantList& slotList, const QString& potName, int maxTimes,
        bool secondEnabled, int simulations);
    Q_INVOKABLE void cancel();

    Q_INVOKABLE QVariantList calculationRecords() const;
    Q_INVOKABLE QVariantMap addRecord(const QVariantMap& record);
    Q_INVOKABLE bool removeRecord(int index);
    Q_INVOKABLE void clearRecords();
    Q_INVOKABLE QVariantMap compareRecords(int indexA, int indexB) const;
    Q_INVOKABLE QString exportRecordsCsv() const;
    Q_INVOKABLE bool saveRecordsCsv(const QString& path) const;
    Q_INVOKABLE QString formatNumber(double value, int decimals = 2) const;

signals:
    void busyChanged();
    void progressChanged();
    void recordsFileChanged();
    void recordsChanged();
    void calculationFinished(const QString& kind, const QVariantMap& result);

private:
    struct Job;
    void startJob(int kind, const QString& kindName, std::function<QVariantMap(Job&)> work);
    void finishJob(const QSharedPointer<Job>& job);
    void reportProgress(int percent);
    void ensureRecordsLoaded() const;
    void saveRecords() const;
    QString recordsFile_;
    mutable QVariantList recordsCache_;
    mutable bool recordsLoaded_=false;
    std::atomic<bool> busy_{false};
    std::atomic<int> progress_{0};
    QThreadPool pool_;
    QSharedPointer<Job> current_;
};

}
