#include "mycard_month.h"
#include "mycard_service.h"
#include <QJsonDocument>
#include <QSet>
#include <QTimeZone>
#include <QUrlQuery>
#include <algorithm>
#include <cmath>

namespace sidera {
namespace {
constexpr int window = 1000;
const auto beijing = QTimeZone::fromSecondsAheadOfUtc(8 * 3600);

bool quarterStart(const QDate& month) { return month.month() % 3 == 1; }
}

QVariantMap mycard::summarizeMonth(const QJsonArray& records, const QString& player, const QDate& month) {
    struct Game {
        QDateTime start, end;
        double score, delta;
        bool won;
    };
    QList<Game> games;
    QSet<QStringList> seen;
    for (const auto& value : records) {
        const auto row = value.toObject();
        const auto a = row["usernamea"].toString(), b = row["usernameb"].toString();
        const auto start = QDateTime::fromString(row["start_time"].toString(), Qt::ISODateWithMs);
        if (row["type"] != "athletic" || (player != a && player != b)
            || !start.isValid() || start.timeSpec() == Qt::LocalTime) return {};
        const auto day = start.toTimeZone(beijing).date();
        if (day.year() != month.year() || day.month() != month.month()) continue;

        const auto end = QDateTime::fromString(row["end_time"].toString(), Qt::ISODateWithMs);
        const QString key = player == a ? "pta" : "ptb";
        const auto before = row[key + "_ex"], after = row[key];
        if (!end.isValid() || end.timeSpec() == Qt::LocalTime || end < start
            || !before.isDouble() || !after.isDouble() || !row["winner"].isString()) return {};
        const QStringList id{a, b, row["start_time"].toString(), row["end_time"].toString()};
        if (seen.contains(id)) return {};
        seen.insert(id);
        const double delta = after.toDouble() - before.toDouble();
        if (std::abs(delta) < 1e-9) continue;
        games.append(Game{start, end, after.toDouble(), delta, row["winner"] == player});
    }
    std::stable_sort(games.begin(), games.end(), [](const Game& a, const Game& b) {
        return a.end == b.end ? a.start < b.start : a.end < b.end;
    });
    int wins = 0;
    QVariantList points;
    for (const auto& game : games) {
        wins += game.won;
        points.append(QVariantMap{{"time", game.end.toTimeZone(beijing).toString("MM-dd HH:mm")},
                                  {"score", game.score}, {"delta", game.delta}});
    }
    return {{"month", month.toString(QStringLiteral("yyyy 年 M 月"))}, {"points", points}, {"wins", wins}};
}

std::optional<double> mycard::openingScore(const QDate& month, const QString& player, int status, const QByteArray& body) {
    if (quarterStart(month) || status == 404) return 1000;
    if (status != 200) return {};
    if (body.trimmed().isEmpty() || body.trimmed() == "null") return 1000;
    const auto doc = QJsonDocument::fromJson(body);
    if (!doc.isObject()) return {};
    const auto row = doc.object();
    if (row.isEmpty()) return 1000;
    if (row["username"] != player || row["season"] != month.addMonths(-1).toString("yyyy-MM")) return {};
    const auto pt = row["pt"];
    if (row["rank"].toInt(-1) == 0 && (pt.isNull() || pt.isUndefined() || pt.toDouble(-1) == 0)) return 1000;
    if (!pt.isDouble()) return {};
    const double score = pt.toDouble();
    return score <= 1000 ? score : 1000 + (score - 1000) / 2;
}

QString MyCardService::monthLabel() const {
    return currentMonth_.addMonths(monthOffset_).toString(QStringLiteral("yyyy 年 M 月"));
}

bool MyCardService::hasPreviousMonth() const {
    return monthPages_ * window < monthTotal_ || monthTotal_ < 0
        || (!monthRecords_.isEmpty() && monthRecords_.firstKey() < currentMonth_.addMonths(monthOffset_));
}

void MyCardService::cancelMonthRequest() {
    auto* old = monthReply_.data();
    monthReply_ = nullptr;
    if (old) old->abort();
}

void MyCardService::clearMonth() {
    cancelMonthRequest();
    monthStats_.clear();
    monthRecords_.clear();
    completedMonths_.clear();
    monthPages_ = 0;
    monthTotal_ = -1;
    currentMonth_ = {};
    monthOffset_ = 0;
    emit monthStatsChanged();
}

void MyCardService::refreshMonth() {
    clearMonth();
    if (!loggedIn()) return;
    const auto today = QDateTime::currentDateTimeUtc().toTimeZone(beijing).date();
    currentMonth_ = QDate(today.year(), today.month(), 1);
    selectMonth(0);
}

void MyCardService::selectMonth(int offset) {
    if (!loggedIn() || !currentMonth_.isValid() || offset > 0) return;
    const auto month = currentMonth_.addMonths(offset);
    if (!month.isValid() || month.year() < 1) return;
    cancelMonthRequest();
    monthOffset_ = offset;
    monthStats_ = completedMonths_.value(month);
    if (monthStats_.isEmpty()) loadMonth(month);
    emit monthStatsChanged();
}

// 与最近战绩独立，翻页不改变月度样本，切换身份时丢弃旧请求。
void MyCardService::requestMonth(const QUrl& url, std::function<void(int, const QByteArray&)> done) {
    QNetworkRequest request(url);
    request.setTransferTimeout(15000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    auto* reply = network_.get(request);
    monthReply_ = reply;
    connect(reply, &QNetworkReply::readyRead, this, [reply] {
        if (reply->bytesAvailable() > 2 * 1024 * 1024) reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, done] {
        reply->deleteLater();
        if (reply != monthReply_) return;
        monthReply_ = nullptr;
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 404 || reply->error() == QNetworkReply::NoError) done(status, reply->readAll());
        emit monthStatsChanged();
    });
}

void MyCardService::loadMonth(const QDate& month, bool restarted) {
    // 按开局月份分组。只有读到更早月份或末页，才确认目标月没有被分页截断。
    if (monthTotal_ >= 0 && (monthPages_ * window >= monthTotal_
        || (!monthRecords_.isEmpty() && monthRecords_.firstKey() < month))) {
        monthStats_ = mycard::summarizeMonth(monthRecords_.value(month), username_, month);
        if (monthStats_.isEmpty()) {
            // 无效记录不能继续留在分页缓存里，否则点重试仍会读到同一批坏数据。
            monthPages_ = 0;
            monthTotal_ = -1;
            monthRecords_.clear();
            return;
        }
        if (monthStats_["points"].toList().isEmpty()) completedMonths_.insert(month, monthStats_);
        else loadOpeningScore(month);
        return;
    }
    const int page = monthPages_ + 1;
    auto url = endpoint_.resolved(QUrl("ygopro/arena/history"));
    url.setQuery(QUrlQuery{{"username", username_}, {"type", "1"}, {"page_num", QString::number(window)},
                           {"page", QString::number(page)}});
    requestMonth(url, [this, month, page, restarted](int status, const QByteArray& body) {
        if (status != 200) return;
        const auto payload = QJsonDocument::fromJson(body).object();
        const auto rows = payload["data"].toArray();
        const int total = payload["total"].toInt(-1);
        if (!payload["data"].isArray() || total < rows.size() || rows.size() > window) return;
        // 对局数变化会移动分页边界，重新从第一页读取一次，避免重复或漏计。
        if (page > 1 && total != monthTotal_) {
            monthPages_ = 0;
            monthTotal_ = -1;
            monthRecords_.clear();
            completedMonths_.clear();
            if (!restarted) loadMonth(month, true);
            return;
        }
        if ((total && rows.isEmpty()) || rows.size() > total - (page - 1) * window) return;
        QMap<QDate, QJsonArray> batch;
        for (const auto& value : rows) {
            const auto row = value.toObject();
            const auto start = QDateTime::fromString(row["start_time"].toString(), Qt::ISODateWithMs);
            if (!start.isValid() || start.timeSpec() == Qt::LocalTime || row["type"] != "athletic"
                || (row["usernamea"] != username_ && row["usernameb"] != username_)) return;
            const auto day = start.toTimeZone(beijing).date();
            batch[QDate(day.year(), day.month(), 1)].append(row);
        }
        for (auto it = batch.cbegin(); it != batch.cend(); ++it) {
            auto& records = monthRecords_[it.key()];
            for (const auto& row : it.value()) records.append(row);
        }
        monthPages_ = page;
        monthTotal_ = total;
        loadMonth(month, restarted);
    });
}

void MyCardService::loadOpeningScore(const QDate& month) {
    const auto apply = [this, month](int status, const QByteArray& body) {
        if (const auto score = mycard::openingScore(month, username_, status, body)) {
            monthStats_.insert("opening", *score);
            if (month == currentMonth_) completedMonths_.insert(month, monthStats_);
            else loadMonthRank(month);
        }
    };
    if (quarterStart(month)) {
        apply(200, {});
        return;
    }
    auto url = endpoint_.resolved(QUrl("ygopro/arena/historyScore"));
    url.setQuery(QUrlQuery{{"username", username_}, {"season", month.addMonths(-1).toString("yyyy-MM")}});
    requestMonth(url, apply);
}

void MyCardService::loadMonthRank(const QDate& month) {
    auto url = endpoint_.resolved(QUrl("ygopro/arena/historyScore"));
    const auto season = month.toString("yyyy-MM");
    url.setQuery(QUrlQuery{{"username", username_}, {"season", season}});
    requestMonth(url, [this, month, season](int status, const QByteArray& body) {
        const auto row = QJsonDocument::fromJson(body).object();
        if (status == 200 && row["username"] == username_ && row["season"] == season && row["rank"].toInt() > 0)
            monthStats_.insert("rank", row["rank"].toInt());
        if (status == 200 || status == 404) completedMonths_.insert(month, monthStats_);
    });
}
}
