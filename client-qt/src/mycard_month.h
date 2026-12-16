#pragma once

#include <QDate>
#include <QJsonArray>
#include <QVariantMap>
#include <optional>

namespace sidera::mycard {
QVariantMap summarizeMonth(const QJsonArray& records, const QString& player, const QDate& month);
std::optional<double> openingScore(const QDate& month, const QString& player, int status, const QByteArray& body);
}
