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

void MyCardService::clearMonth() {
    auto* old = monthReply_.data();
    monthReply_ = nullptr;
    if (old) old->abort();
    monthStats_.clear();
    emit monthStatsChanged();
}

void MyCardService::refreshMonth() {
    clearMonth();
    if (!loggedIn()) return;
    loadMonth(QDateTime::currentDateTimeUtc().toTimeZone(beijing).date(), window, 1);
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

void MyCardService::loadMonth(const QDate& month, int limit, int attempt) {
    auto url = endpoint_.resolved(QUrl("ygopro/arena/history"));
    url.setQuery(QUrlQuery{{"username", username_}, {"type", "1"}, {"page_num", QString::number(limit)}});
    requestMonth(url, [this, month, limit, attempt](int status, const QByteArray& body) {
        if (status != 200) return;
        const auto payload = QJsonDocument::fromJson(body).object();
        auto rows = payload["data"].toArray();
        const int total = payload["total"].toInt(-1);
        if (!payload["data"].isArray() || total < rows.size() || rows.size() > limit || (total && rows.isEmpty())) return;
        // 官方计数可能包含合并前的重复行。与网站一样，最多补查两次扩大后的前缀。
        const int missing = std::min(total, window) - int(rows.size());
        if (missing > 0 && limit < total) {
            const int next = std::min({total, window * 2, limit + missing});
            if (attempt < 3 && next > limit) loadMonth(month, next, attempt + 1);
            return;
        }
        while (rows.size() > window) rows.removeLast();
        monthStats_ = mycard::summarizeMonth(rows, username_, month);
        if (!monthStats_.isEmpty() && !monthStats_["points"].toList().isEmpty()) loadOpeningScore(month);
    });
}

void MyCardService::loadOpeningScore(const QDate& month) {
    const auto apply = [this, month](int status, const QByteArray& body) {
        if (const auto score = mycard::openingScore(month, username_, status, body))
            monthStats_.insert("opening", *score);
    };
    if (quarterStart(month)) {
        apply(200, {});
        return;
    }
    auto url = endpoint_.resolved(QUrl("ygopro/arena/historyScore"));
    url.setQuery(QUrlQuery{{"username", username_}, {"season", month.addMonths(-1).toString("yyyy-MM")}});
    requestMonth(url, apply);
}
}
