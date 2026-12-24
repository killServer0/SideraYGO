#pragma once
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>
#include <functional>
#include <stdexcept>
#include <vector>

namespace sidera::probability {

// 输入参数不合法或计算被取消时抛出，消息直接面向界面。
class ProbError final : public std::runtime_error {
public:
    explicit ProbError(const QString& message) : std::runtime_error(message.toStdString()) {}
    QString message() const { return QString::fromStdString(what()); }
};

using ProgressFn = std::function<void(int)>;

QVariantMap exactCalculate(const QVariantList& slotList, int draws, const QString& condition,
    const QVariantMap& builderTree, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot,
    const std::atomic<bool>& cancelled, const ProgressFn& progress);
QVariantMap monteCarloCalculate(const QVariantList& slotList, int draws, const QString& condition,
    const QVariantMap& builderTree, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot,
    int simulations, const std::atomic<bool>& cancelled, const ProgressFn& progress);
QVariantMap flipCalculate(int total, int countA, int countB, int draws, int flipX);
QVariantMap rateSingle(int total, int draws, double targetPercent);
QVariantMap rateCombo(const QVariantList& rows, int total, int draws, double targetPercent, bool linked, int targetRow);
QVariantMap sideCompare(const QVariantList& mainSlots, const QVariantList& sideSlots, const QString& condition,
    int draws, const QString& swapInName, int swapInCount, const QString& swapOutName, int swapOutCount);
QVariantMap previewCondition(const QVariantList& slotList, const QString& condition);
QVariantMap cutline(int players, int rounds, int cuts, double drawPercent, bool drawScores,
    int highPlayers, int lowPlayers, bool lastRoundDraw, bool precise,
    const std::atomic<bool>& cancelled, const ProgressFn& progress);
QVariantMap desires(const QVariantList& slotList, const QString& potName, int maxTimes, bool secondEnabled,
    int simulations, const std::atomic<bool>& cancelled, const ProgressFn& progress);
// 组合数 C(n, k) 的十进制表示，供校验与记录展示使用。
QString binomial(int n, int k);
QVariantMap compareRecords(const QVariantMap& a, const QVariantMap& b);
QString recordsCsv(const QVariantList& records);

}
