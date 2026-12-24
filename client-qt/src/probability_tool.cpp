#include "probability_tool.h"
#include "probability_engine.h"
#include <QDate>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <cmath>

namespace sidera {

struct ProbabilityTool::Job {
    std::atomic<bool> cancelled{false};
    std::function<QVariantMap(Job&)> work;
    QVariantMap result;
    QString kind;
};

ProbabilityTool::ProbabilityTool(QObject* parent) : QObject(parent) {
    pool_.setMaxThreadCount(1);
}

ProbabilityTool::~ProbabilityTool() {
    if (current_) current_->cancelled.store(true);
    pool_.waitForDone();
}

void ProbabilityTool::setRecordsFile(const QString& path) {
    if (recordsFile_ == path) return;
    recordsFile_ = path;
    recordsLoaded_ = false;
    emit recordsFileChanged();
}

void ProbabilityTool::reportProgress(int percent) {
    const int clamped = qBound(0, percent, 100);
    if (progress_.load() == clamped) return;
    progress_.store(clamped);
    QMetaObject::invokeMethod(this, [this] { emit progressChanged(); }, Qt::QueuedConnection);
}

void ProbabilityTool::startJob(int, const QString& kindName, std::function<QVariantMap(Job&)> work) {
    if (busy_.load()) {
        emit calculationFinished(kindName, QVariantMap{{"ok", false}, {"error", QStringLiteral("计算正在进行中，请稍后…")}});
        return;
    }
    auto job = QSharedPointer<Job>::create();
    job->kind = kindName;
    job->work = std::move(work);
    current_ = job;
    busy_.store(true);
    progress_.store(0);
    emit busyChanged();
    emit progressChanged();
    QPointer<ProbabilityTool> self(this);
    pool_.start([self, job] {
        try {
            job->result = job->work(*job);
        } catch (const probability::ProbError& e) {
            job->result = QVariantMap{{"ok", false}, {"error", e.message()}};
        } catch (const std::exception& e) {
            job->result = QVariantMap{{"ok", false}, {"error", QString::fromUtf8(e.what())}};
        } catch (...) {
            job->result = QVariantMap{{"ok", false}, {"error", QStringLiteral("计算失败：未知错误")}};
        }
        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, job] { if (self) self->finishJob(job); }, Qt::QueuedConnection);
    });
}

void ProbabilityTool::finishJob(const QSharedPointer<Job>& job) {
    if (current_ != job) return;
    current_.reset();
    busy_.store(false);
    if (job->result.value("ok").toBool()) progress_.store(100);
    emit busyChanged();
    emit progressChanged();
    emit calculationFinished(job->kind, job->result);
}

void ProbabilityTool::cancel() {
    if (current_) current_->cancelled.store(true);
}

QVariantMap ProbabilityTool::calculateExact(const QVariantList& slotList, int draws, const QString& condition,
    const QVariantMap& builderTree, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot) {
    if (busy_.load()) return {{"ok", false}, {"error", QStringLiteral("计算正在进行中，请稍后…")}};
    startJob(0, QStringLiteral("exact"), [=](Job& job) {
        const probability::ProgressFn fn = [this](int percent) { reportProgress(percent); };
        return probability::exactCalculate(slotList, draws, condition, builderTree, prosperityX, prosperitySlot, desiresTimes, desiresSlot, job.cancelled, fn);
    });
    return {{"ok", true}, {"pending", true}};
}

QVariantMap ProbabilityTool::calculateMonteCarlo(const QVariantList& slotList, int draws, const QString& condition,
    const QVariantMap& builderTree, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot, int simulations) {
    if (busy_.load()) return {{"ok", false}, {"error", QStringLiteral("计算正在进行中，请稍后…")}};
    startJob(1, QStringLiteral("monteCarlo"), [=](Job& job) {
        const probability::ProgressFn fn = [this](int percent) { reportProgress(percent); };
        return probability::monteCarloCalculate(slotList, draws, condition, builderTree, prosperityX, prosperitySlot, desiresTimes, desiresSlot, simulations, job.cancelled, fn);
    });
    return {{"ok", true}, {"pending", true}};
}

QVariantMap ProbabilityTool::calculateFlip(int total, int countA, int countB, int draws, int flipX) const {
    try { return probability::flipCalculate(total, countA, countB, draws, flipX); }
    catch (const probability::ProbError& e) { return {{"ok", false}, {"error", e.message()}}; }
}

QVariantMap ProbabilityTool::analyzeHandRateSingle(int total, int draws, double targetPercent) const {
    try { return probability::rateSingle(total, draws, targetPercent); }
    catch (const probability::ProbError& e) { return {{"ok", false}, {"error", e.message()}}; }
}

QVariantMap ProbabilityTool::analyzeHandRateCombo(const QVariantList& rows, int total, int draws,
    double targetPercent, bool linked, int targetRow) const {
    try { return probability::rateCombo(rows, total, draws, targetPercent, linked, targetRow); }
    catch (const probability::ProbError& e) { return {{"ok", false}, {"error", e.message()}}; }
}

QVariantMap ProbabilityTool::compareSide(const QVariantList& mainSlots, const QVariantList& sideSlots,
    const QString& condition, int draws, const QString& swapInName, int swapInCount,
    const QString& swapOutName, int swapOutCount) const {
    try { return probability::sideCompare(mainSlots, sideSlots, condition, draws, swapInName, swapInCount, swapOutName, swapOutCount); }
    catch (const probability::ProbError& e) { return {{"ok", false}, {"error", e.message()}}; }
}

QVariantMap ProbabilityTool::previewCondition(const QVariantList& slotList, const QString& condition) const {
    return probability::previewCondition(slotList, condition);
}

QVariantMap ProbabilityTool::runCutline(int players, int rounds, int cuts, double drawPercent, bool drawScores,
    int highPlayers, int lowPlayers, bool lastRoundDraw, bool precise) {
    if (busy_.load()) return {{"ok", false}, {"error", QStringLiteral("计算正在进行中，请稍后…")}};
    startJob(2, QStringLiteral("cutline"), [=](Job& job) {
        const probability::ProgressFn fn = [this](int percent) { reportProgress(percent); };
        return probability::cutline(players, rounds, cuts, drawPercent, drawScores, highPlayers, lowPlayers, lastRoundDraw, precise, job.cancelled, fn);
    });
    return {{"ok", true}, {"pending", true}};
}

QVariantMap ProbabilityTool::runDesires(const QVariantList& slotList, const QString& potName, int maxTimes,
    bool secondEnabled, int simulations) {
    if (busy_.load()) return {{"ok", false}, {"error", QStringLiteral("计算正在进行中，请稍后…")}};
    startJob(3, QStringLiteral("desires"), [=](Job& job) {
        const probability::ProgressFn fn = [this](int percent) { reportProgress(percent); };
        return probability::desires(slotList, potName, maxTimes, secondEnabled, simulations, job.cancelled, fn);
    });
    return {{"ok", true}, {"pending", true}};
}

// ---------- 计算记录 ----------
void ProbabilityTool::ensureRecordsLoaded() const {
    if (recordsLoaded_) return;
    recordsLoaded_ = true;
    recordsCache_.clear();
    if (recordsFile_.isEmpty()) return;
    QFile file(recordsFile_);
    if (!file.open(QIODevice::ReadOnly)) return;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    if (!doc.isArray()) return;
    for (const QJsonValue& v : doc.array()) recordsCache_.append(v.toObject().toVariantMap());
}

void ProbabilityTool::saveRecords() const {
    if (recordsFile_.isEmpty()) return;
    QSaveFile file(recordsFile_);
    if (!file.open(QIODevice::WriteOnly)) return;
    QJsonArray array;
    for (const QVariant& v : recordsCache_) array.append(QJsonObject::fromVariantMap(v.toMap()));
    file.write(QJsonDocument(array).toJson(QJsonDocument::Indented));
    file.commit();
}

QVariantList ProbabilityTool::calculationRecords() const {
    ensureRecordsLoaded();
    return recordsCache_;
}

QVariantMap ProbabilityTool::addRecord(const QVariantMap& recordIn) {
    ensureRecordsLoaded();
    QVariantMap record = recordIn;
    if (!record.contains("date")) record["date"] = QDateTime::currentDateTime().toString("yyyy-MM-dd HH:mm:ss");
    if (!record.contains("createdAt")) record["createdAt"] = QDateTime::currentMSecsSinceEpoch();
    recordsCache_.append(record);
    saveRecords();
    emit recordsChanged();
    return record;
}

bool ProbabilityTool::removeRecord(int index) {
    ensureRecordsLoaded();
    if (index < 0 || index >= recordsCache_.size()) return false;
    recordsCache_.removeAt(index);
    saveRecords();
    emit recordsChanged();
    return true;
}

void ProbabilityTool::clearRecords() {
    ensureRecordsLoaded();
    recordsCache_.clear();
    saveRecords();
    emit recordsChanged();
}

QVariantMap ProbabilityTool::compareRecords(int indexA, int indexB) const {
    ensureRecordsLoaded();
    if (indexA < 0 || indexB < 0 || indexA >= recordsCache_.size() || indexB >= recordsCache_.size())
        return {{"ok", false}, {"error", QStringLiteral("记录不存在，请刷新列表")}};
    return probability::compareRecords(recordsCache_.at(indexA).toMap(), recordsCache_.at(indexB).toMap());
}

QString ProbabilityTool::exportRecordsCsv() const {
    ensureRecordsLoaded();
    return probability::recordsCsv(recordsCache_);
}

bool ProbabilityTool::saveRecordsCsv(const QString& path) const {
    ensureRecordsLoaded();
    if (recordsCache_.isEmpty()) return false;
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) return false;
    file.write(probability::recordsCsv(recordsCache_).toUtf8());
    return file.commit();
}

QString ProbabilityTool::formatNumber(double value, int decimals) const {
    if (std::isnan(value) || std::isinf(value)) return QStringLiteral("—");
    return QString::number(value, 'f', decimals);
}

}
